package dev.svindland.stadig.lift.shared

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** What a screen reader hears of the dock when an answer changes it: the next question, or that what was tapped is logged. */
class DockSpeechTest {
    private val cardio = LiveFixtures.logger(setID = "cardio-set", itemID = "cardio", stage = CardioStage.Confirming)
    private val set = LiveFixtures.logger(setID = "set-1", itemID = "squat")

    private fun cardio(stage: CardioStage) = LiveFixtures.logger(setID = "cardio-set", itemID = "cardio", stage = stage)

    private fun live(
        logger: LoggerView?,
        done: List<String> = emptyList(),
    ) = LiveFixtures
        .live(LiveFixtures.dock(if (logger == null) DockKind.Done else DockKind.Logger, logger = logger))
        .copy(others = listOf("squat", "cardio", "stretch").map { LiveFixtures.row(it, done = it in done) })

    private fun said(
        from: LoggerView,
        to: LiveView,
        tapped: LoggerView? = null,
    ) = DockSpeech.said(DockSpeech.place(live(from)), to, tapped)

    @Test
    fun eachOfCardiosQuestionsIsSaidAsItsAsked() {
        assertEquals(DockSaying.HowDidItGo, said(cardio(CardioStage.Running), live(cardio(CardioStage.Confirming))))
        // Done with no Start, and Back from how far.
        assertEquals(DockSaying.HowDidItGo, said(cardio(CardioStage.Ready), live(cardio(CardioStage.Confirming))))
        assertEquals(DockSaying.HowDidItGo, said(cardio(CardioStage.HowFar), live(cardio(CardioStage.Confirming))))
        assertEquals(DockSaying.HowFar, said(cardio, live(cardio(CardioStage.HowFar)), tapped = cardio))
        // The clock says itself.
        assertNull(said(cardio(CardioStage.Ready), live(cardio(CardioStage.Running))))
        assertNull(said(cardio, live(cardio(CardioStage.Running))))
    }

    @Test
    fun aNumberPutRightSaysNoQuestionAgain() {
        assertNull(said(cardio, live(cardio)))
    }

    @Test
    fun aLoggedPieceIsSaidToBe() {
        val stretch = LiveFixtures.logger(setID = "stretch-set", itemID = "stretch")
        assertEquals(DockSaying.Logged, said(cardio, live(stretch, done = listOf("cardio")), tapped = cardio))
        assertEquals(DockSaying.Logged, said(cardio, live(null, done = listOf("cardio")), tapped = cardio))
    }

    /** Swift takes a rating in the question's first half second as a second tap on Done, and changes nothing. */
    @Test
    fun aRatingSwiftIgnoredIsNeverSaidToBeLogged() {
        val stretch = LiveFixtures.logger(setID = "stretch-set", itemID = "stretch")
        // Skipped, or another exercise put in front: the piece isn't done.
        assertNull(said(cardio, live(stretch), tapped = cardio))
        // Swapped, so its set is another one.
        val bike = LiveFixtures.logger(setID = "bike-set", itemID = "cardio", stage = CardioStage.Ready)
        assertNull(said(cardio, live(bike), tapped = cardio))
        assertNull(said(cardio, live(cardio(CardioStage.Running)), tapped = cardio))
    }

    /** A set's exercise has more of them, so it needn't be done for one to be logged. */
    @Test
    fun aLoggedSetIsSaidToBe() {
        val next = LiveFixtures.logger(setID = "set-2", itemID = "squat")
        assertEquals(DockSaying.Logged, said(set, live(next), tapped = set))
        assertEquals(DockSaying.Logged, said(set, live(null), tapped = set))
        assertNull(said(set, live(next)))
    }

    /** A test has no rest after it and the next drill is up at once, so what's said is that it was kept, as iOS says it. */
    @Test
    fun aSavedTestIsSaidToBe() {
        val test = LiveFixtures.testLogger(setID = "test-set", itemID = "cardio", LiveFixtures.ratedTest(rating = 2))
        val stretch = LiveFixtures.logger(setID = "stretch-set", itemID = "stretch")
        assertEquals(DockSaying.Saved, said(test, live(stretch, done = listOf("cardio")), tapped = test))
        // The last thing in the session.
        assertEquals(DockSaying.Saved, said(test, live(null, done = listOf("cardio")), tapped = test))
        // Skipped, or another exercise put in front: nothing was kept.
        assertNull(said(test, live(stretch), tapped = test))
        // Picked, not saved.
        assertNull(said(test, live(test)))
    }

    /** Coming to a piece left at a question is coming to an exercise: the page says it. */
    @Test
    fun anotherExerciseInFrontSaysNoQuestion() {
        assertNull(said(set, live(cardio)))
    }
}
