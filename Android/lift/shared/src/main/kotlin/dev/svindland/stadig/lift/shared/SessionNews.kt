package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.AppProblem

/**
 * What came of ending the session, of a set or of a hold, on [LiftAppModel.sessionNews]. Back is quicker than Swift, so the page it was tapped on
 * can have gone, and the root hears it whoever is showing.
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

    /**
     * [work] wasn't saved, and the session goes on. The page of the ViewModel it was done [on] says so itself while it shows; null when it
     * hasn't the words, or shows what the set waits for instead. [made] is the place it has among all that's done ([LiftAppModel.nextMade]).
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
