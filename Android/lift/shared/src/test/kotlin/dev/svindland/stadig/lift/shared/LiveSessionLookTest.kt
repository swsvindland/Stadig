package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import dev.svindland.stadig.lift.shared.LiveFixtures.START
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/**
 * The exercise the session's page looks at, as the ViewModel keeps it: named in every request for as long as Swift says it shows,
 * kept through a recreate, and forgotten once a screen comes without it.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class LiveSessionLookTest {
    private val fake = FakeLiftAppBridge()
    private val dispatcher = StandardTestDispatcher()

    @BeforeTest
    fun setMain() = Dispatchers.setMain(dispatcher)

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun TestScope.viewModel(handle: SavedStateHandle = SavedStateHandle()): LiveSessionViewModel {
        val clock = { START + testScheduler.currentTime }
        val model =
            LiftAppModel(
                fake,
                clock,
                MutableStateFlow("Europe/Oslo"),
                {},
                CoroutineScope(dispatcher),
                FakeRestAlarm(fake.log),
                { true },
            )
        return LiveSessionViewModel(model, handle, clock, clock)
    }

    private fun asked() = fake.sessionCalls.map { it.action to it.look }

    private fun LiveSessionViewModel.shown() =
        state.value.screen
            ?.live
            ?.look
            ?.itemID

    private fun ready() {
        fake.statusAnswers += BridgeResult.Ok(LiveFixtures.status())
        fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
    }

    @Test
    fun everyRequestNamesTheExerciseLookedAt() =
        runTest {
            ready()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.lookScreen("row"))
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.lookScreen("row", revision = 2))
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            val viewModel = viewModel()
            runCurrent()
            viewModel.look("row")
            runCurrent()
            assertEquals("row", viewModel.shown())
            viewModel.send(SessionRequest.of(SessionActions.REST_MORE))
            runCurrent()
            assertEquals("row", viewModel.shown())
            viewModel.look(null)
            runCurrent()
            assertNull(viewModel.shown())
            assertEquals(
                listOf(
                    SessionActions.SHOW to null,
                    SessionActions.LOOK to "row",
                    SessionActions.REST_MORE to "row",
                    SessionActions.LOOK to null,
                ),
                asked(),
            )
        }

    @Test
    fun aRecreateKeepsTheLook() =
        runTest {
            ready()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.lookScreen("row"))
            val handle = SavedStateHandle()
            viewModel(handle).look("row")
            runCurrent()
            // The process made again: a new ViewModel over what the handle saved, whose first request already names it.
            fake.sessionCalls.clear()
            val again = viewModel(SavedStateHandle(handle.keys().associateWith { handle[it] }))
            runCurrent()
            assertEquals(SessionActions.SHOW to "row", asked().first())
            assertEquals("row", again.shown())
        }

    /** Swift says when a look is over: the requests already waiting behind the one that ended it don't open it again. */
    @Test
    fun aLookThatEndedIsForgotten() =
        runTest {
            ready()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.lookScreen("row"))
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 3))
            val handle = SavedStateHandle()
            val viewModel = viewModel(handle)
            runCurrent()
            viewModel.look("row")
            runCurrent()
            val gate = CompletableDeferred<Unit>()
            fake.sessionHold = gate
            viewModel.send(SessionRequest.of(SessionActions.DO_NOW, itemID = "row"))
            viewModel.send(SessionRequest.of(SessionActions.DO_NOW, itemID = "row"))
            viewModel.send(SessionRequest.of(SessionActions.UNDO))
            runCurrent()
            gate.complete(Unit)
            runCurrent()
            assertEquals(
                listOf(SessionActions.DO_NOW to "row", SessionActions.DO_NOW to null, SessionActions.UNDO to null),
                asked().takeLast(3),
            )
            assertNull(viewModel.shown())
            // Nor does a page made again.
            fake.sessionCalls.clear()
            viewModel(SavedStateHandle(handle.keys().associateWith { handle[it] }))
            runCurrent()
            assertEquals(SessionActions.SHOW to null, asked().first())
        }

    @Test
    fun tryAgainOpensTheLookThatFailed() =
        runTest {
            ready()
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.lookScreen("row"))
            val viewModel = viewModel()
            runCurrent()
            viewModel.look("row")
            runCurrent()
            assertEquals(BridgeProblem.Unexpected, viewModel.state.value.problem)
            assertNull(viewModel.shown())
            viewModel.retry()
            runCurrent()
            assertEquals("row", viewModel.shown())
            assertNull(viewModel.state.value.problem)
        }

    /** The page still shows what it did before the look that failed, so that is what the next request names: a tap on something else. */
    @Test
    fun anActionAfterALookThatFailedKeepsThePageWhereItIs() =
        runTest {
            ready()
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            val viewModel = viewModel()
            runCurrent()
            viewModel.look("row")
            runCurrent()
            viewModel.send(SessionRequest.of(SessionActions.REPS, step = 1))
            runCurrent()
            assertEquals(SessionActions.REPS to null, asked().last())
            assertNull(viewModel.state.value.problem)
            // That one was answered, so there's no failure left to try again: the look is over, not waiting.
            viewModel.retry()
            runCurrent()
            assertEquals(SessionActions.SHOW to null, asked().last())
        }

    /** The other way round: a Back that failed leaves the page on the exercise looked at, and the next request says so. */
    @Test
    fun aBackThatFailedStaysOnTheLook() =
        runTest {
            ready()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.lookScreen("row"))
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.lookScreen("row", revision = 2))
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            val viewModel = viewModel()
            runCurrent()
            viewModel.look("row")
            runCurrent()
            viewModel.look(null)
            runCurrent()
            assertEquals("row", viewModel.shown())
            viewModel.send(SessionRequest.of(SessionActions.REST_MORE))
            runCurrent()
            assertEquals(SessionActions.REST_MORE to "row", asked().last())
            assertEquals("row", viewModel.shown())
            // Failed again, Try again is the way back that was asked for.
            viewModel.look(null)
            runCurrent()
            viewModel.retry()
            runCurrent()
            assertEquals(SessionActions.LOOK to null, asked().last())
            assertNull(viewModel.shown())
        }

    /** Another request that fails after the look did is the one Try again is about: it asks for the screen as it is. */
    @Test
    fun tryAgainIsAboutTheNewestFailure() =
        runTest {
            ready()
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            val viewModel = viewModel()
            runCurrent()
            viewModel.look("row")
            viewModel.send(SessionRequest.of(SessionActions.REPS, step = 1))
            runCurrent()
            viewModel.retry()
            runCurrent()
            assertEquals(SessionActions.SHOW to null, asked().last())
        }

    /** The rest's end is asked for by the ViewModel itself, and the page stays where it is. */
    @Test
    fun theRestsEndKeepsTheLook() =
        runTest {
            fake.statusAnswers += BridgeResult.Ok(LiveFixtures.status())
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.restScreen(endsAtMillis = START + 90_000))
            val resting = LiveFixtures.restScreen(endsAtMillis = START + 90_000)
            val look = LiveFixtures.lookScreen("row").live?.look
            fake.sessionAnswers += LiveFixtures.ok(resting.copy(live = resting.live?.copy(look = look)))
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.lookScreen("row", revision = 2))
            val viewModel = viewModel()
            runCurrent()
            viewModel.look("row")
            runCurrent()
            testScheduler.advanceTimeBy(90_051)
            runCurrent()
            assertEquals(SessionActions.SHOW to "row", asked().last())
            assertEquals(3, fake.sessionCalls.size)
            assertEquals("row", viewModel.shown())
        }
}
