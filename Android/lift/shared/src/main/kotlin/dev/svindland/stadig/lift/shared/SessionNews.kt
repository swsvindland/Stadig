package dev.svindland.stadig.lift.shared

/**
 * What came of ending the session, or of a set, on [LiftAppModel.sessionNews]. Back is quicker than Swift, so the page it was tapped on
 * can have gone, and the root hears it whoever is showing.
 */
sealed interface SessionNews {
    /** There's no session any more. */
    data class Over(
        val ended: Ended,
    ) : SessionNews

    /**
     * [work] wasn't saved, and the session goes on. The page of the ViewModel it was done [on] says so itself while it shows; null when the
     * page has no words for it. [made] is the place it has among all that's done ([LiftAppModel.nextMade]).
     */
    class NotSaved(
        val work: SessionWork,
        val on: LiveSessionViewModel?,
        val problem: AppProblem,
        val made: Long,
    ) : SessionNews
}

/** What of a session the root says wasn't saved. */
sealed interface SessionWork {
    /** Finishing or discarding it. */
    data object End : SessionWork

    /** A set or a cardio piece, a test or a sauna, or the correction of one. */
    data class Logged(
        val setID: String?,
    ) : SessionWork
}
