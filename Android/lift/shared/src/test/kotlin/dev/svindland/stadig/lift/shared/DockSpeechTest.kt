package dev.svindland.stadig.lift.shared

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** What a screen reader hears of the dock when an answer changes it: the next question, or that a set was logged. */
class DockSpeechTest {
    private val cardio = cardio(CardioStage.Confirming)
    private val set = LiveFixtures.logger(setID = "set-1", itemID = "squat")
    private val stretch = LiveFixtures.logger(setID = "stretch-set", itemID = "stretch")

    private fun cardio(stage: CardioStage) = LiveFixtures.logger(setID = "cardio-set", itemID = "cardio", stage = stage)

    /** The dock with [logger] in it, or every set done; [logged] is the set Swift names as the one last logged. */
    private fun live(
        logger: LoggerView?,
        logged: String? = null,
    ) = LiveFixtures.live(
        LiveFixtures.dock(if (logger == null) DockKind.Done else DockKind.Logger, logger = logger, logged = logged),
    )

    private fun said(
        from: LiveView,
        to: LiveView,
        undoing: String? = null,
    ) = DockSpeech.said(DockSpeech.place(from), to, undoing)

    @Test
    fun eachOfCardiosQuestionsIsSaidAsItsAsked() {
        assertEquals(DockSaying.HowDidItGo, said(live(cardio(CardioStage.Running)), live(cardio)))
        // Done with no Start, and Back from how far.
        assertEquals(DockSaying.HowDidItGo, said(live(cardio(CardioStage.Ready)), live(cardio)))
        assertEquals(DockSaying.HowDidItGo, said(live(cardio(CardioStage.HowFar)), live(cardio)))
        assertEquals(DockSaying.HowFar, said(live(cardio), live(cardio(CardioStage.HowFar))))
        // The set before it was logged a while ago.
        assertEquals(DockSaying.HowFar, said(live(cardio, "set-1"), live(cardio(CardioStage.HowFar), "set-1")))
        // The clock says itself.
        assertNull(said(live(cardio(CardioStage.Ready)), live(cardio(CardioStage.Running))))
        assertNull(said(live(cardio), live(cardio(CardioStage.Running))))
    }

    @Test
    fun aNumberPutRightSaysNoQuestionAgain() {
        assertNull(said(live(cardio), live(cardio)))
    }

    @Test
    fun aLoggedSetIsSaidToBe() {
        val next = LiveFixtures.logger(setID = "set-2", itemID = "squat")
        assertEquals(DockSaying.Logged, said(live(set), live(next, "set-1")))
        assertEquals(DockSaying.Logged, said(live(next, "set-1"), live(cardio, "set-2")))
        assertEquals(DockSaying.Logged, said(live(cardio, "set-2"), live(stretch, "cardio-set")))
        // The last one in the session.
        assertEquals(DockSaying.Logged, said(live(set), live(null, "set-1")))
    }

    /** Skipped, swapped or left for another exercise, whatever was tapped before that and held: Swift names no set, or the one before. */
    @Test
    fun aSetLeftIsntSaidToBeLogged() {
        assertNull(said(live(set), live(stretch)))
        assertNull(said(live(set, "set-0"), live(stretch, "set-0")))
        assertNull(said(live(set, "set-0"), live(null, "set-0")))
        assertNull(said(live(cardio), live(stretch)))
        val bike = LiveFixtures.logger(setID = "bike-set", itemID = "cardio", stage = CardioStage.Ready)
        assertNull(said(live(cardio), live(bike)))
    }

    /** Undo says so once the set is open again. One that failed leaves the dock as it was, or the rest it was in runs out. */
    @Test
    fun aSetIsSaidToBeUndoneOnceItIs() {
        assertEquals(DockSaying.Undone, said(live(stretch, "set-1"), live(set), undoing = "set-1"))
        assertEquals(DockSaying.Undone, said(live(null, "set-1"), live(set), undoing = "set-1"))
        // It goes back to the rest before it, with no set in the dock.
        val rest = LiveFixtures.live(LiveFixtures.dock(DockKind.Rest, rest = LiveFixtures.rest(endsAtMillis = 5_000)))
        assertEquals(DockSaying.Undone, said(live(null, "set-1"), rest, undoing = "set-1"))
        assertNull(said(live(null, "set-1"), live(null, "set-1"), undoing = "set-1"))
        val next = LiveFixtures.logger(setID = "set-2", itemID = "squat")
        assertNull(said(live(null, "set-1"), live(next, "set-1"), undoing = "set-1"))
    }

    /** Taken back it isn't logged any more. Logged again, it's news again. */
    @Test
    fun aSetTakenBackAndLoggedAgainIsSaidAgain() {
        assertNull(said(live(stretch, "set-1"), live(set)))
        assertEquals(DockSaying.Logged, said(live(set), live(stretch, "set-1")))
    }

    /** A test has no rest after it and the next drill is up at once, so what's said is that it was kept, as iOS says it. */
    @Test
    fun aSavedTestIsSaidToBe() {
        val test = LiveFixtures.testLogger(setID = "test-set", itemID = "cardio", LiveFixtures.ratedTest(rating = 2))
        assertEquals(DockSaying.Saved, said(live(test, "set-1"), live(stretch, "test-set")))
        // The last thing in the session.
        assertEquals(DockSaying.Saved, said(live(test), live(null, "test-set")))
        // Skipped, or another exercise put in front: nothing was kept.
        assertNull(said(live(test), live(stretch)))
        // Picked, not saved.
        assertNull(said(live(test), live(test)))
    }

    /** Coming to a piece left at a question is coming to an exercise: the page says it. */
    @Test
    fun anotherExerciseInFrontSaysNoQuestion() {
        assertNull(said(live(set), live(cardio)))
    }
}
