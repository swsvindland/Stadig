package dev.svindland.stadig.lift.shared

/**
 * What came of ending the session, by Finish or by Discard, on [LiftAppModel.sessionEnd]. Back is quicker than Swift, so the page it was
 * tapped on can have gone, and the root hears it whoever is showing.
 */
sealed interface SessionEnd {
    /** There's no session any more. */
    data class Over(
        val ended: Ended,
    ) : SessionEnd

    /** It wasn't saved, and the session goes on. */
    class Failed(
        val problem: AppProblem,
    ) : SessionEnd
}

/** What a finish or a discard that failed is about. */
internal val SESSION_END = Any()
