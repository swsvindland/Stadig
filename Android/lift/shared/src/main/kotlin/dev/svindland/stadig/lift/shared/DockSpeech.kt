package dev.svindland.stadig.lift.shared

/** What the session's dock says aloud when an answer changes what it asks: the dock has the words. */
enum class DockSaying {
    /** The set or the piece just tapped is logged. */
    Logged,

    /** The mobility test is saved. */
    Saved,

    /** The set Undo was tapped for is open again. */
    Undone,

    /** A cardio piece's heading, now that it asks how it went. */
    HowDidItGo,

    /** The heading after "Didn't finish". */
    HowFar,
}

/** What the dock has in front (the set, whether it's the mobility test, and how far a cardio piece has got), and the set last logged. */
data class DockPlace(
    val setID: String?,
    val stage: CardioStage?,
    val isTest: Boolean,
    val logged: String?,
)

object DockSpeech {
    fun place(live: LiveView): DockPlace {
        val logger = live.dock.logger
        return DockPlace(
            setID = logger?.setID,
            stage = logger?.conditioning?.stage,
            isTest = logger?.test != null,
            logged = live.dock.logged,
        )
    }

    /**
     * What to say now that [live] has replaced what was at [before]. Swift names the set a tap logged ([DockView.logged]), so nothing here
     * guesses it from a tap, which may have been held or ignored: a set skipped, swapped or left for another exercise isn't logged. Nor is
     * one taken back because Undo was tapped for it: [undoing] is that set, which isn't the one logged any more once it's done. The dock can
     * have gone back to the rest before it, so it isn't always the set in front.
     */
    fun said(
        before: DockPlace,
        live: LiveView,
        undoing: String?,
    ): DockSaying? {
        val now = place(live)
        if (undoing != null && before.logged == undoing && now.logged == null) return DockSaying.Undone
        if (now.logged != null && now.logged != before.logged) {
            return if (before.isTest && before.setID == now.logged) DockSaying.Saved else DockSaying.Logged
        }
        if (now.setID != before.setID) return null
        return when (now.stage.takeIf { it != before.stage }) {
            CardioStage.Confirming -> DockSaying.HowDidItGo
            CardioStage.HowFar -> DockSaying.HowFar
            else -> null
        }
    }
}
