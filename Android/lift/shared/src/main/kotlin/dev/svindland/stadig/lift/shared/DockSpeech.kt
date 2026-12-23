package dev.svindland.stadig.lift.shared

/** What the session's dock says aloud when an answer changes what it asks: the dock has the words. */
enum class DockSaying {
    /** The set or the piece just tapped is logged. */
    Logged,

    /** The mobility test is saved. */
    Saved,

    /** A cardio piece's heading, now that it asks how it went. */
    HowDidItGo,

    /** The heading after "Didn't finish". */
    HowFar,
}

/** What the dock has in front: the set, and how far a cardio piece has got. */
data class DockPlace(
    val setID: String?,
    val stage: CardioStage?,
)

object DockSpeech {
    fun place(live: LiveView): DockPlace {
        val logger = live.dock.logger
        return DockPlace(logger?.setID, logger?.conditioning?.stage)
    }

    /**
     * What to say now that [live] has replaced what was at [before]; [tapped] is the logger a tap meant to log since then, if one
     * did. Swift ignores a rating in a cardio question's first half second, so with another set in front a piece is logged only
     * when its row says it's done: skipped, swapped or left for another exercise, it isn't. Nor is a mobility test, which is saved.
     */
    fun said(
        before: DockPlace,
        live: LiveView,
        tapped: LoggerView?,
    ): DockSaying? {
        val now = place(live)
        if (now.setID != before.setID) {
            if (tapped == null || !isLogged(tapped, live)) return null
            return if (tapped.test == null) DockSaying.Logged else DockSaying.Saved
        }
        return when (now.stage.takeIf { it != before.stage }) {
            CardioStage.Confirming -> DockSaying.HowDidItGo
            CardioStage.HowFar -> DockSaying.HowFar
            else -> null
        }
    }

    private fun isLogged(
        tapped: LoggerView,
        live: LiveView,
    ): Boolean {
        if (tapped.conditioning == null && tapped.test == null) return true
        return live.others.any { it.itemID == tapped.itemID && it.done }
    }
}
