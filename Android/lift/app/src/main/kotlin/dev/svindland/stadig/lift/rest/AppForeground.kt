package dev.svindland.stadig.lift.rest

import java.util.concurrent.atomic.AtomicInteger

/**
 * How many of the app's activities are resumed, which says whether Stadig Lift is on screen: the rest's notification is for
 * when it isn't. MainActivity calls [resumed] and [paused].
 */
object AppForeground {
    private val count = AtomicInteger(0)

    fun resumed() {
        count.incrementAndGet()
    }

    fun paused() {
        // Never below zero: a pause without its resume (a test's) mustn't leave the app "behind".
        count.updateAndGet { if (it > 0) it - 1 else 0 }
    }

    val inFront: Boolean get() = count.get() > 0
}
