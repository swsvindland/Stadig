package dev.svindland.stadig.macro.shared

/** A tap that logs, as it went out: its [request], and what the screen [said] would be logged. */
internal data class MacroSentTap<Request>(
    val request: Request,
    val said: List<Any>,
    /** The [stretch][MacroAppModel.stretch] it was made in. */
    val stretch: Int,
)

/**
 * The taps of one place that nothing is known of what came of. The same again has its id, or several foods could go in twice, but only
 * for as long as the failure can be tried again: it logs to the day and the time that one had. So it's the same tap only while the screen
 * says the same and in the same stretch. Once that failure has been dismissed, or something else has taken its place, it's a new one.
 *
 * [actionOf] is a request's id, and [plain] the request without it and whatever else tells two taps for the same apart.
 */
internal class MacroLostTaps<Request>(
    private val model: MacroAppModel,
    private val actionOf: (Request) -> String,
    private val plain: (Request) -> Request,
) {
    private val lost = mutableListOf<MacroSentTap<Request>>()

    /** Whether one of them is on its way again: nothing else goes out meanwhile. */
    val isTriedAgain get() = lost.any { model.isTryingAgain(actionOf(it.request)) }

    /** [tap], or the one that it is again. */
    fun again(tap: MacroSentTap<Request>): MacroSentTap<Request> {
        lost.removeAll { !model.canTryAgain(actionOf(it.request)) }
        return lost.find { it.copy(request = plain(it.request)) == tap.copy(request = plain(tap.request)) } ?: tap
    }

    /** [tap] had no answer. */
    fun lost(tap: MacroSentTap<Request>) {
        if (tap !in lost) lost += tap
    }
}
