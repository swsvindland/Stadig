package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModelStore
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * The taps on Today that write, over a fake that keeps the week's answers as Swift does: the effort given already takes it back.
 * One is out at a time, and the next waits for the page to show it.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class TodayTapsTest {
    private val fake = FakeLiftAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()

    /** The efforts Swift has kept, by session, how recovering went, and the writes it has made. */
    private val efforts = mutableMapOf<String, String>()
    private var recovered: String? = null
    private var revision = 1L

    /** What the page says next: Swift's answers as they are when it asks. With every question answered there are none, as in Swift. */
    private fun page(): TodayScreen {
        val golden = golden<TodayScreen>("today-screen.json")
        val week = checkNotNull(golden.weekQuestions)
        val sessions = week.sessions.map { it.copy(effort = efforts[it.id]) }
        val answered = recovered != null && sessions.all { it.effort != null }
        val asked = week.copy(sessions = sessions, recovered = recovered)
        return golden.copy(weekQuestions = asked.takeUnless { answered })
    }

    private fun status() = AppStatus(onboarded = true, revision = revision, summary = null, today = "2026-10-21")

    @BeforeTest
    fun setUp() {
        Dispatchers.setMain(dispatcher)
        fake.statusOf = { status() }
        fake.todayNow = { BridgeResult.Ok(page()) }
        fake.tapNow = { request ->
            val session = request.sessionID
            val effort = request.effort
            if (session != null && effort != null) {
                if (efforts[session] == effort) efforts.remove(session) else efforts[session] = effort
            }
            request.recovered?.let { recovered = it.takeIf { tapped -> tapped != recovered } }
            revision += 1
            BridgeResult.Ok(status())
        }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    /** Made on first use, once [setUp] has given the fake its answers: it reads the status at once. */
    private val model by lazy {
        LiftAppModel(
            fake,
            { 0L },
            MutableStateFlow("Europe/Oslo"),
            {},
            CoroutineScope(dispatcher),
            FakeRestAlarm(fake.log),
            { true },
        )
    }

    /** Today with its page showing, as it is until the job is cancelled. */
    private fun TestScope.viewModel() = TodayViewModel(model, SavedStateHandle()).also { show(it) }

    private fun TestScope.show(today: TodayViewModel): Job =
        backgroundScope.launch(dispatcher) { today.state.collect {} }

    private fun TodayViewModel.effort(session: String): String? =
        state.value.screen
            ?.weekQuestions
            ?.sessions
            ?.single { it.id == session }
            ?.effort

    private val nothing =
        TodayRequest(
            action = "",
            rooms = null,
            week = null,
            sessionID = null,
            effort = null,
            recovered = null,
            recurringID = null,
            day = null,
            went = null,
            actionID = null,
        )

    /** Each waits for the page to show the last, and there's no page to: the person has gone to Plan. None may wait there with them. */
    @Test
    fun whatWasTappedIsSentWithTodayHidden() =
        runTest {
            val today = TodayViewModel(model, SavedStateHandle())
            val page = show(today)
            val out = CompletableDeferred<Unit>().also { fake.tapHold = it }
            today.tapEffort(WEEK, UPPER, "easy")
            today.tapRecovered(WEEK, "yes")
            page.cancel()
            out.complete(Unit)
            assertEquals(mapOf(UPPER to "easy"), efforts)
            assertEquals("yes", recovered)
            // They're in, and Today is as quiet as any page that's hidden.
            val asked = fake.todayCalls.size
            revision += 1
            model.refresh()
            assertEquals(asked, fake.todayCalls.size)
        }

    /** It waits for a page that couldn't be read, and holds Today as asked for: another tab and back has nothing read. */
    @Test
    fun anAnswerThatWaitsIsSentOnceTheSessionEnds() =
        runTest {
            val today = TodayViewModel(model, SavedStateHandle())
            val page = show(today)
            repeat(2) { fake.todayAnswers += BridgeResult.Failed(BridgeProblem.Storage) }
            revision += 1
            model.refresh()
            today.tapEffort(WEEK, UPPER, "easy")
            assertEquals(emptyMap(), efforts)
            page.cancel()
            today.sessionEnded()
            assertEquals(mapOf(UPPER to "easy"), efforts)
        }

    @Test
    fun aTapIsSentAsATap() =
        runTest {
            val today = viewModel()
            today.answerRecovery(listOf("sauna"))
            today.tapEffort(WEEK, UPPER, "easy")
            today.tapRecovered(WEEK, "yes")
            today.answerClass(WEEK, "bjj-1", "2026-10-13", went = false)
            today.putWeekAway(WEEK)
            today.deloadNow("deload-2026-10-21")
            assertEquals(
                listOf(
                    nothing.copy(action = "recovery", rooms = listOf("sauna")),
                    nothing.copy(action = "effort", week = WEEK, sessionID = UPPER, effort = "easy"),
                    nothing.copy(action = "recovered", week = WEEK, recovered = "yes"),
                    nothing.copy(
                        action = "class",
                        week = WEEK,
                        recurringID = "bjj-1",
                        day = "2026-10-13",
                        went = false,
                    ),
                    nothing.copy(action = "putAway", week = WEEK),
                    nothing.copy(action = "deloadNow", actionID = "deload-2026-10-21"),
                ),
                fake.tapCalls,
            )
        }

    @Test
    fun answersGoOneAtATimeInOrder() =
        runTest {
            val today = viewModel()
            val first = CompletableDeferred<Unit>().also { fake.tapHold = it }
            today.tapEffort(WEEK, UPPER, "easy")
            today.tapEffort(WEEK, LOWER, "aboutRight")
            today.putWeekAway(WEEK)
            assertEquals(1, fake.tapCalls.size)
            first.complete(Unit)
            assertEquals(listOf("effort", "effort", "putAway"), fake.tapCalls.map { it.action })
            assertEquals(listOf(UPPER, LOWER, null), fake.tapCalls.map { it.sessionID })
            assertEquals("easy", today.effort(UPPER))
            assertEquals("aboutRight", today.effort(LOWER))
        }

    /** The answer has come, and the page that shows it hasn't. */
    @Test
    fun theNextTapWaitsForThePageToShowTheLast() =
        runTest {
            val today = viewModel()
            val pageHold = CompletableDeferred<Unit>().also { fake.todayHold = it }
            today.tapEffort(WEEK, UPPER, "easy")
            today.tapEffort(WEEK, LOWER, "easy")
            assertNull(today.effort(UPPER))
            assertEquals(1, fake.tapCalls.size)
            pageHold.complete(Unit)
            assertEquals("easy", today.effort(UPPER))
            assertEquals(2, fake.tapCalls.size)
        }

    /** The person taps "Easy", sees nothing yet, and taps it again: both mean Easy, and Swift would take the second as taking it back. */
    @Test
    fun aSecondTapBeforeThePageHasCaughtUpDoesntUndoTheFirst() =
        runTest {
            val today = viewModel()
            val pageHold = CompletableDeferred<Unit>().also { fake.todayHold = it }
            today.tapEffort(WEEK, UPPER, "easy")
            today.tapEffort(WEEK, UPPER, "easy")
            pageHold.complete(Unit)
            assertEquals("easy", today.effort(UPPER))
            assertEquals(1, fake.tapCalls.size)
        }

    /** The same for one tapped off twice: taken back once, and not given again. */
    @Test
    fun aSecondTapToTakeItBackDoesntGiveItAgain() =
        runTest {
            efforts[UPPER] = "easy"
            val today = viewModel()
            val pageHold = CompletableDeferred<Unit>().also { fake.todayHold = it }
            today.tapEffort(WEEK, UPPER, "easy")
            today.tapEffort(WEEK, UPPER, "easy")
            pageHold.complete(Unit)
            assertNull(today.effort(UPPER))
            assertEquals(1, fake.tapCalls.size)
        }

    @Test
    fun aTapOnTheAnswerThePageShowsTakesItBack() =
        runTest {
            val today = viewModel()
            today.tapEffort(WEEK, UPPER, "easy")
            assertEquals("easy", today.effort(UPPER))
            today.tapEffort(WEEK, UPPER, "easy")
            assertNull(today.effort(UPPER))
            assertEquals(2, fake.tapCalls.size)
        }

    /** The questions go with the last answer, so the page can't say that it's in: the second tap still takes nothing back. */
    @Test
    fun aDoubleTapOnTheWeeksLastEffortKeepsIt() =
        runTest {
            efforts[LOWER] = "hard"
            recovered = "yes"
            val today = viewModel()
            val first = CompletableDeferred<Unit>().also { fake.tapHold = it }
            today.tapEffort(WEEK, UPPER, "easy")
            today.tapEffort(WEEK, UPPER, "easy")
            first.complete(Unit)
            assertEquals("easy", efforts[UPPER])
            assertNull(
                today.state.value.screen
                    ?.weekQuestions,
            )
            assertEquals(1, fake.tapCalls.size)
        }

    @Test
    fun aDoubleTapOnHowTheWeekWentKeepsItWhenItsTheLast() =
        runTest {
            efforts[UPPER] = "easy"
            efforts[LOWER] = "hard"
            val today = viewModel()
            val pageHold = CompletableDeferred<Unit>().also { fake.todayHold = it }
            today.tapRecovered(WEEK, "mostly")
            today.tapRecovered(WEEK, "mostly")
            pageHold.complete(Unit)
            assertEquals("mostly", recovered)
            assertNull(
                today.state.value.screen
                    ?.weekQuestions,
            )
            assertEquals(1, fake.tapCalls.size)
        }

    /** The page has read that nothing is asked any more, and the finger is on the button that was there a frame ago. */
    @Test
    fun aTapOnAQuestionThatHasJustGoneTakesNothingBack() =
        runTest {
            efforts[LOWER] = "hard"
            recovered = "yes"
            val today = viewModel()
            today.tapEffort(WEEK, UPPER, "easy")
            assertNull(
                today.state.value.screen
                    ?.weekQuestions,
            )
            today.tapEffort(WEEK, UPPER, "easy")
            assertEquals("easy", efforts[UPPER])
        }

    /** Another answer to the last question, tapped before the page has let it go, is a change of mind and not a double tap. */
    @Test
    fun aChangeOfMindOnTheLastQuestionWins() =
        runTest {
            efforts[LOWER] = "hard"
            recovered = "yes"
            val today = viewModel()
            val first = CompletableDeferred<Unit>().also { fake.tapHold = it }
            today.tapEffort(WEEK, UPPER, "easy")
            today.tapEffort(WEEK, UPPER, "aboutRight")
            first.complete(Unit)
            assertEquals("aboutRight", efforts[UPPER])
        }

    /** The page still shows Easy, because About right wasn't saved: back to Easy changes nothing, and Swift isn't asked to undo it. */
    @Test
    fun aChangeOfMindBackBehindOneThatFailedChangesNothing() =
        runTest {
            efforts[UPPER] = "easy"
            val today = viewModel()
            val first = CompletableDeferred<Unit>().also { fake.tapHold = it }
            fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            today.tapEffort(WEEK, UPPER, "aboutRight")
            today.tapEffort(WEEK, UPPER, "easy")
            first.complete(Unit)
            assertEquals("easy", today.effort(UPPER))
        }

    /** Another answer to the same question, tapped before the first shows, is the one that stays. */
    @Test
    fun aChangeOfMindBehindATapWins() =
        runTest {
            val today = viewModel()
            val first = CompletableDeferred<Unit>().also { fake.tapHold = it }
            today.tapEffort(WEEK, UPPER, "easy")
            today.tapEffort(WEEK, UPPER, "aboutRight")
            first.complete(Unit)
            assertEquals("aboutRight", today.effort(UPPER))
        }

    /** Easy is what the page shows when it's tapped, and by its turn it isn't: back to Easy is what the last tap says, not About right. */
    @Test
    fun aChangeOfMindBackToWhatThePageShowsWins() =
        runTest {
            efforts[UPPER] = "easy"
            val today = viewModel()
            val first = CompletableDeferred<Unit>().also { fake.tapHold = it }
            today.tapEffort(WEEK, UPPER, "aboutRight")
            today.tapEffort(WEEK, UPPER, "easy")
            first.complete(Unit)
            assertEquals("easy", today.effort(UPPER))
        }

    /** It wasn't saved: the page stays, the problem says so, and its button sends the same answer. */
    @Test
    fun aFailedAnswerKeepsThePage() =
        runTest {
            val today = viewModel()
            val before = today.state.value
            fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            today.tapEffort(WEEK, UPPER, "easy")
            assertEquals(before, today.state.value)
            val problem = checkNotNull(model.problem.value)
            assertTrue(problem.write)
            assertEquals(BridgeProblem.Storage, problem.problem)

            model.tryAgain()
            assertEquals("easy", today.effort(UPPER))
            assertEquals(2, fake.tapCalls.size)
            assertEquals(fake.tapCalls[0], fake.tapCalls[1])
            // It got through, so nothing says any more that it wasn't saved.
            assertNull(model.problem.value)
            model.tryAgain()
            assertEquals(2, fake.tapCalls.size)
        }

    @Test
    fun aTapBehindAFailedOneStillGoes() =
        runTest {
            val today = viewModel()
            val first = CompletableDeferred<Unit>().also { fake.tapHold = it }
            fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            today.tapEffort(WEEK, UPPER, "easy")
            today.tapEffort(WEEK, LOWER, "easy")
            first.complete(Unit)
            assertEquals("easy", today.effort(LOWER))
            // The one that failed can still be sent again.
            model.tryAgain()
            assertEquals("easy", today.effort(UPPER))
            assertNull(model.problem.value)
        }

    /** Neither is lost: one press sends both, as they were tapped, and a read that fails in between hides nothing. */
    @Test
    fun twoAnswersThatFailedAreBothSentAgain() =
        runTest {
            val today = viewModel()
            repeat(2) { fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage) }
            today.tapEffort(WEEK, UPPER, "easy")
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            model.refresh()
            today.tapEffort(WEEK, LOWER, "hard")
            assertEquals(emptyMap(), efforts)
            assertEquals(true, model.problem.value?.write)

            model.tryAgain()
            assertEquals(mapOf(UPPER to "easy", LOWER to "hard"), efforts)
            assertEquals(listOf(UPPER, LOWER, UPPER, LOWER), fake.tapCalls.map { it.sessionID })
            assertNull(model.problem.value)
        }

    /** The first gets through and the second doesn't: it's still said, and the next press sends only that. */
    @Test
    fun whatFailsAgainIsStillSaid() =
        runTest {
            val today = viewModel()
            repeat(2) { fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage) }
            today.tapEffort(WEEK, UPPER, "easy")
            today.tapEffort(WEEK, LOWER, "hard")
            val first = CompletableDeferred<Unit>().also { fake.tapHold = it }
            model.tryAgain()
            fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            first.complete(Unit)
            assertEquals(mapOf(UPPER to "easy"), efforts)
            assertEquals(true, model.problem.value?.write)
            model.tryAgain()
            assertEquals(mapOf(UPPER to "easy", LOWER to "hard"), efforts)
            assertEquals(5, fake.tapCalls.size)
            assertNull(model.problem.value)
        }

    /** The words are still there while it's on its way, and so is the button: pressed twice, Swift would take the answer back. */
    @Test
    fun tryAgainPressedTwiceSendsItOnce() =
        runTest {
            val today = viewModel()
            fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            today.tapEffort(WEEK, UPPER, "easy")
            val again = CompletableDeferred<Unit>().also { fake.tapHold = it }
            model.tryAgain()
            model.tryAgain()
            again.complete(Unit)
            assertEquals("easy", today.effort(UPPER))
            assertEquals(2, fake.tapCalls.size)
        }

    /** The page couldn't be read since: it's read again too, so the answer isn't left waiting for the page's own button. */
    @Test
    fun tryAgainReadsAPageThatFailed() =
        runTest {
            val today = viewModel()
            fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            today.tapEffort(WEEK, UPPER, "easy")
            fake.todayAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            today.retry()
            assertNotNull(today.state.value.problem)
            model.tryAgain()
            assertEquals("easy", today.effort(UPPER))
            assertNull(model.problem.value)
        }

    @Test
    fun aDismissedAnswerIsntSentWithTheNextOne() =
        runTest {
            val today = viewModel()
            repeat(3) { fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage) }
            today.tapEffort(WEEK, UPPER, "easy")
            today.tapEffort(WEEK, LOWER, "hard")
            model.dismiss()
            assertNull(model.problem.value)
            today.tapRecovered(WEEK, "yes")
            assertEquals(true, model.problem.value?.write)
            model.tryAgain()
            assertEquals(emptyMap(), efforts)
            assertEquals("yes", recovered)
            assertEquals(4, fake.tapCalls.size)
        }

    /** Tried again on a page that still can't be read, it waits for it. Dismissed meanwhile, it isn't sent when the page comes back. */
    @Test
    fun anAnswerDismissedWhileItWaitsIsntSentLater() =
        runTest {
            val today = viewModel()
            fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            today.tapEffort(WEEK, UPPER, "easy")
            revision += 1
            repeat(2) { fake.todayAnswers += BridgeResult.Failed(BridgeProblem.Storage) }
            model.refresh()
            assertNotNull(today.state.value.problem)
            model.tryAgain()
            assertEquals(1, fake.tapCalls.size)
            model.dismiss()
            today.retry()
            assertNull(today.state.value.problem)
            assertNull(today.effort(UPPER))
            assertEquals(1, fake.tapCalls.size)
            // The person can still give it.
            today.tapEffort(WEEK, UPPER, "easy")
            assertEquals("easy", today.effort(UPPER))
        }

    /** Another answer to the same question waits behind it: that one still goes, and is said when it fails. */
    @Test
    fun dismissingAnAnswerLeavesTheOneGivenSince() =
        runTest {
            val today = viewModel()
            fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            today.tapEffort(WEEK, UPPER, "easy")
            revision += 1
            // Trying again and tapping both read the page again first.
            repeat(3) { fake.todayAnswers += BridgeResult.Failed(BridgeProblem.Storage) }
            model.refresh()
            model.tryAgain()
            today.tapEffort(WEEK, UPPER, "hard")
            assertEquals(1, fake.tapCalls.size)
            model.dismiss()
            fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            today.retry()
            assertEquals(2, fake.tapCalls.size)
            assertEquals(true, model.problem.value?.write)
            model.tryAgain()
            assertEquals("hard", today.effort(UPPER))
            assertNull(model.problem.value)
        }

    /** Out already when it's dismissed, it can't be called back; but the person has let go of it, so nothing more is said of it. */
    @Test
    fun anAnswerDismissedOnItsWayIsntSaidAgain() =
        runTest {
            val today = viewModel()
            repeat(2) { fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage) }
            today.tapEffort(WEEK, UPPER, "easy")
            val hold = CompletableDeferred<Unit>()
            fake.tapHold = hold
            model.tryAgain()
            model.dismiss()
            fake.tapHold = null
            hold.complete(Unit)
            assertEquals(2, fake.tapCalls.size)
            assertNull(model.problem.value)
            today.tapEffort(WEEK, UPPER, "easy")
            assertEquals("easy", today.effort(UPPER))
        }

    /** Dismissed with its second try out, then given again: that's a new answer, not the other half of a double tap. */
    @Test
    fun theSameAnswerGivenAgainAfterADismissalIsItsOwn() =
        runTest {
            for (lands in listOf(true, false)) {
                efforts.clear()
                fake.tapCalls.clear()
                val today = viewModel()
                fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage)
                today.tapEffort(WEEK, UPPER, "easy")
                val out = CompletableDeferred<Unit>().also { fake.tapHold = it }
                if (!lands) repeat(2) { fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage) }
                model.tryAgain()
                model.dismiss()
                today.tapEffort(WEEK, UPPER, "easy")
                out.complete(Unit)
                if (lands) {
                    // It got there after all, so the second has nothing left to do.
                    assertEquals(2, fake.tapCalls.size)
                    assertNull(model.problem.value)
                } else {
                    assertEquals(3, fake.tapCalls.size)
                    assertEquals(true, model.problem.value?.write)
                    model.tryAgain()
                }
                assertEquals("easy", today.effort(UPPER))
            }
        }

    /** Its question was answered another way, and that's on its way: Try again doesn't put the older answer over it. */
    @Test
    fun tryAgainLeavesAnAnswerGivenSinceAlone() =
        runTest {
            val today = viewModel()
            fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            today.tapEffort(WEEK, UPPER, "easy")
            val since = CompletableDeferred<Unit>().also { fake.tapHold = it }
            today.tapEffort(WEEK, UPPER, "aboutRight")
            model.tryAgain()
            since.complete(Unit)
            assertEquals("aboutRight", today.effort(UPPER))
            assertNull(model.problem.value)
        }

    /** The app was closed with the model still held: there's nobody left to send it, and a button that does nothing would stay for good. */
    @Test
    fun whatNobodyCanSendAgainIsntSaid() =
        runTest {
            val today = viewModel()
            val screens = ViewModelStore().apply { put("today", today) }
            fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            today.tapEffort(WEEK, UPPER, "easy")
            assertNotNull(model.problem.value)
            screens.clear()
            assertNull(model.problem.value)
        }

    /** The person answered the question again themselves: the old failure is over, and its button can't undo what they said since. */
    @Test
    fun aFailedAnswerGivenAgainIsOver() =
        runTest {
            val today = viewModel()
            fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            today.tapEffort(WEEK, UPPER, "easy")
            assertNotNull(model.problem.value)
            today.tapEffort(WEEK, UPPER, "aboutRight")
            assertNull(model.problem.value)
            model.tryAgain()
            assertEquals("aboutRight", today.effort(UPPER))
            assertEquals(2, fake.tapCalls.size)
        }

    /** A page that couldn't be read doesn't show the last answer: the taps behind it are kept until it can. */
    @Test
    fun tapsWaitForAPageThatFailedToRead() =
        runTest {
            val today = viewModel()
            val pageHold = CompletableDeferred<Unit>().also { fake.todayHold = it }
            fake.todayAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            today.tapEffort(WEEK, UPPER, "easy")
            today.tapEffort(WEEK, UPPER, "easy")
            pageHold.complete(Unit)
            assertEquals(BridgeProblem.Storage, today.state.value.problem)
            assertEquals(1, fake.tapCalls.size)
            today.retry()
            assertEquals("easy", today.effort(UPPER))
            assertEquals(1, fake.tapCalls.size)
        }

    /** One made while the page says it couldn't be read has it read again, so it isn't left waiting for a button. */
    @Test
    fun aTapOnAPageThatFailedReadsItAgain() =
        runTest {
            val today = viewModel()
            fake.todayAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            today.tapEffort(WEEK, UPPER, "easy")
            assertEquals(BridgeProblem.Storage, today.state.value.problem)
            today.tapEffort(WEEK, LOWER, "easy")
            assertNull(today.state.value.problem)
            assertEquals("easy", today.effort(UPPER))
            assertEquals("easy", today.effort(LOWER))
        }

    /** A tap that changed nothing (the sauna answered already) moves no revision, and the next isn't left waiting for one. */
    @Test
    fun aTapThatChangesNothingHoldsUpNothing() =
        runTest {
            val today = viewModel()
            fake.tapAnswers += BridgeResult.Ok(status())
            today.answerRecovery(emptyList())
            today.tapEffort(WEEK, UPPER, "easy")
            assertEquals("easy", today.effort(UPPER))
        }

    private companion object {
        const val WEEK = "2026-10-12"
        const val UPPER = "1B7A3E52-0C6D-4F8E-9A21-5D3C8B7F6E10"
        const val LOWER = "2C8B4F63-1D7E-4A9F-8B32-6E4D9C8A7F21"
    }
}
