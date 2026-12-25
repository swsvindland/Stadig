package dev.svindland.stadig.lift.shared

/**
 * What came of ending the session or of a hold, on [LiftAppModel.sessionNews]. Back is quicker than Swift, so the page it was tapped on can
 * have gone, and the root hears it whoever is showing. What wasn't saved is [SessionUnsaved]'s.
 */
sealed interface SessionNews {
    /** There's no session any more. */
    data class Over(
        val ended: Ended,
    ) : SessionNews

    /** A hold's time was up and it was stopped, all [seconds] of it that count. Someone holding on isn't looking, whichever page is up. */
    data class HoldRanOut(
        val seconds: Int,
    ) : SessionNews
}
