package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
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
        return golden.copy(weekQuestions = week.copy(sessions = sessions, recovered = recovered).takeUnless { answered })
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

    private fun viewModel() = TodayViewModel(model, SavedStateHandle())

    private fun TodayViewModel.effort(session: String): String? =
        state.value.screen
            ?.weekQuestions
            ?.sessions
            ?.single { it.id == session }
            ?.effort

    private fun TestScope.said(): List<AppProblem?> =
        mutableListOf<AppProblem?>().also { all ->
            backgroundScope.launch(dispatcher) { model.problems.collect { all += it } }
        }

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
            val said = said()
            val before = today.state.value
            fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            today.tapEffort(WEEK, UPPER, "easy")
            assertEquals(before, today.state.value)
            val problem = checkNotNull(said.single())
            assertTrue(problem.write)
            assertEquals(BridgeProblem.Storage, problem.problem)

            problem.again()
            assertEquals("easy", today.effort(UPPER))
            assertEquals(2, fake.tapCalls.size)
            assertEquals(fake.tapCalls[0], fake.tapCalls[1])
            // It got through, so nothing says any more that it wasn't saved.
            assertEquals(listOf(problem, null), said)
            problem.again()
            assertEquals(2, fake.tapCalls.size)
        }

    @Test
    fun aTapBehindAFailedOneStillGoes() =
        runTest {
            val today = viewModel()
            val said = said()
            val first = CompletableDeferred<Unit>().also { fake.tapHold = it }
            fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            today.tapEffort(WEEK, UPPER, "easy")
            today.tapEffort(WEEK, LOWER, "easy")
            first.complete(Unit)
            assertEquals("easy", today.effort(LOWER))
            // The one that failed can still be sent again.
            checkNotNull(said.single()).again()
            assertEquals("easy", today.effort(UPPER))
        }

    /** The person answered the question again themselves: the old failure is over, and its button can't undo what they said since. */
    @Test
    fun aFailedAnswerGivenAgainIsOver() =
        runTest {
            val today = viewModel()
            val said = said()
            fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            today.tapEffort(WEEK, UPPER, "easy")
            today.tapEffort(WEEK, UPPER, "aboutRight")
            assertEquals(2, said.size)
            assertNull(said.last())
            checkNotNull(said.first()).again()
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
