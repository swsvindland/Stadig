package dev.svindland.stadig.swift

import org.swift.swiftkit.core.ClosableSwiftArena
import org.swift.swiftkit.core.SwiftArena

/**
 * A Swift object, made on first use in an arena of its own, and used and closed only on [SwiftThread]: Swift's objects
 * aren't safe to share between threads, and a confined arena in swiftkit-core 0.7.0 doesn't check the thread itself,
 * so this does.
 *
 * [open] builds the object from the arena, so it runs on the Swift thread, not on the main thread that built the
 * handle. If it throws (a store file a newer app wrote), the arena is kept for the next try, so a retry doesn't leave
 * one behind. [newArena] is for tests.
 */
class SwiftHandle<T : Any>(
    private val open: (SwiftArena) -> T,
    private val newArena: () -> ClosableSwiftArena = { SwiftArena.ofConfined() },
) {
    private var arena: ClosableSwiftArena? = null
    private var value: T? = null
    private var closed = false

    /** Whether [close] has run: for a call that needs two handles to say which one is closed before it opens either. */
    val isClosed: Boolean get() = closed

    /**
     * Runs [call] with the object, opened if this is its first use. Throws [IllegalStateException] off the Swift thread
     * or after [close]: call it inside a [bridgeCall], which turns that into a problem rather than a crash.
     */
    fun <R> use(call: (T) -> R): R {
        check(
            SwiftThread.isCurrent(),
        ) { "A Swift object was used off the Swift thread (on ${Thread.currentThread().name})" }
        check(!closed) { "The Swift object was closed" }
        val existing = value
        if (existing != null) return call(existing)
        val opened = open(arena ?: newArena().also { arena = it })
        value = opened
        return call(opened)
    }

    /** Frees the object's memory by closing its arena, once; before the first use there is none, and a second call does nothing. */
    fun close() {
        check(
            SwiftThread.isCurrent(),
        ) { "A Swift object was closed off the Swift thread (on ${Thread.currentThread().name})" }
        closed = true
        val toClose = arena
        arena = null
        value = null
        toClose?.close()
    }
}
