package dev.svindland.stadig.lift.shared

/**
 * What shows the running session outside the app's window: its notification. The model tells it of the session after every answer that has
 * one ([LiftAppModel]), so it never needs a rule of its own. Both are quick and are called from the main thread.
 */
interface RunningSession {
    /** Shows [live] as it stands. */
    fun show(live: LiveView)

    /** The session is over, or about to be: nothing is said of it any more. */
    fun gone()

    /** Nothing outside the window: in tests, and in a launch that keeps nothing. */
    object None : RunningSession {
        override fun show(live: LiveView) = Unit

        override fun gone() = Unit
    }
}
