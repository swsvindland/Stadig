package dev.svindland.stadig.lift.shared

/** What shows the session outside the window, writing down what it was told and when, in the order of [log]'s other calls. */
class FakeRunningSession(
    private val log: MutableList<String> = mutableListOf(),
) : RunningSession {
    /** What's up now; null for nothing. */
    var shown: LiveView? = null
        private set

    override fun show(live: LiveView) {
        log += "notice.show"
        shown = live
    }

    override fun gone() {
        log += "notice.gone"
        shown = null
    }
}
