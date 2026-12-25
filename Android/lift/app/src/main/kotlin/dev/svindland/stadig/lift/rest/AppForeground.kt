package dev.svindland.stadig.lift.rest

import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.asSharedFlow
import java.util.concurrent.atomic.AtomicInteger

/**
 * How many of the app's activities are resumed, which says whether Stadig Lift is on screen: the rest's notification is for
 * when it isn't, and what waits by the clock goes on only while it is. MainActivity calls [resumed] and [paused].
 */
object AppForeground {
    private val count = AtomicInteger(0)
    private val returns =
        MutableSharedFlow<Unit>(extraBufferCapacity = 1, onBufferOverflow = BufferOverflow.DROP_OLDEST)

    /** Tells whoever listens of each time it comes on screen. */
    val cameToFront: SharedFlow<Unit> = returns.asSharedFlow()

    fun resumed() {
        count.incrementAndGet()
        returns.tryEmit(Unit)
    }

    fun paused() {
        // Never below zero: a pause without its resume (a test's) mustn't leave the app "behind".
        count.updateAndGet { if (it > 0) it - 1 else 0 }
    }

    val inFront: Boolean get() = count.get() > 0
}
