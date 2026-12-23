package dev.svindland.stadig.swift

import kotlinx.coroutines.runBlocking
import org.swift.swiftkit.core.ClosableSwiftArena
import org.swift.swiftkit.core.SwiftInstance
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertSame
import kotlin.test.assertTrue

/** The handle's rules on the JVM, with a counting arena for Swift's: when it opens, what a failed open keeps, and where it may be used. */
class SwiftHandleTest {
    private class CountingArena : ClosableSwiftArena {
        var closes = 0

        override fun register(instance: SwiftInstance) = Unit

        override fun close() {
            closes += 1
        }
    }

    private val arenas = mutableListOf<CountingArena>()

    private fun newArena() = CountingArena().also { arenas += it }

    private fun onSwift(block: () -> Unit) = runBlocking(SwiftThread.dispatcher) { block() }

    @Test
    fun opensOnFirstUseOnly() =
        onSwift {
            var opened = 0
            val handle = SwiftHandle({ opened += 1 }, ::newArena)
            handle.use { }
            handle.use { }
            assertEquals(1, opened)
        }

    @Test
    fun aFailedOpenKeepsTheArenaForTheRetry() =
        onSwift {
            var tries = 0
            var seen: Any? = null
            val handle =
                SwiftHandle(
                    open = { arena ->
                        tries += 1
                        if (tries == 1) error("a newer file")
                        seen = arena
                        "store"
                    },
                    newArena = ::newArena,
                )
            assertFailsWith<IllegalStateException> { handle.use { } }
            assertEquals("store", handle.use { it })
            assertSame(arenas.single(), seen)
            assertEquals(1, arenas.size)
        }

    @Test
    fun closeClosesTheArenaOnce() =
        onSwift {
            val handle = SwiftHandle({ "x" }, ::newArena)
            handle.use { }
            handle.close()
            handle.close()
            assertEquals(1, arenas.single().closes)
        }

    @Test
    fun useAfterCloseFails() =
        onSwift {
            val handle = SwiftHandle({ "x" }, ::newArena)
            handle.use { }
            handle.close()
            assertFailsWith<IllegalStateException> { handle.use { } }
        }

    @Test
    fun useOffTheSwiftThreadFails() {
        val handle = SwiftHandle({ "x" }, ::newArena)
        val failure = assertFailsWith<IllegalStateException> { handle.use { } }
        assertTrue("off the Swift thread" in failure.message.orEmpty(), failure.message)
        assertTrue(arenas.isEmpty())
    }

    @Test
    fun closeBeforeUseClosesNothing() =
        onSwift {
            val handle = SwiftHandle({ "x" }, ::newArena)
            handle.close()
            assertEquals(0, arenas.sumOf { it.closes })
        }
}
