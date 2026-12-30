package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModelStore
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.lift.shared.LiveFixtures.START
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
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
 * The session page's ViewModel over a fake bridge on virtual time: requests go one at a time in the order made, the two clocks
 * (the rest's end and the mobility question's minute) ask again by themselves, the page ends once, and a failure keeps the
 * screen it has.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class LiveSessionViewModelTest {
    private val fake = FakeLiftAppBridge()
    private val alarm = FakeRestAlarm(fake.log)
    private val dispatcher = StandardTestDispatcher()

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    /** What the phone has slept: its clock went on, and nothing that waits did. */
    private var slept = 0L

    /** How far the phone's time has been set, which is none of its steady clock's doing. */
    private var set = 0L

    private var inFront = true
    private val cameToFront = MutableSharedFlow<Unit>(extraBufferCapacity = 1)

    private fun comeBack() {
        inFront = true
        cameToFront.tryEmit(Unit)
    }

    private fun TestScope.now() = START + testScheduler.currentTime + slept + set

    private fun TestScope.model() =
        LiftAppModel(
            fake,
            { now() },
            MutableStateFlow("Europe/Oslo"),
            {},
            CoroutineScope(dispatcher),
            alarm,
            { inFront },
            cameToFront,
        )

    private fun TestScope.viewModel(model: LiftAppModel = model()) =
        LiveSessionViewModel(model, SavedStateHandle(), { now() }, { testScheduler.currentTime + slept })

    private fun readyStatus() = BridgeResult.Ok(LiveFixtures.status())

    private fun shows() = fake.sessionCalls.count { it.action == SessionActions.SHOW }

    private fun cancels() = fake.sessionCalls.count { it.action == SessionActions.EDIT_CANCEL }

    @Test
    fun requestsGoOneAtATimeInOrder() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 1))
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 3))
            val viewModel = viewModel()
            runCurrent()
            val gate = CompletableDeferred<Unit>()
            fake.sessionHold = gate
            viewModel.send(SessionRequest.of(SessionActions.LOAD, step = 1))
            viewModel.send(SessionRequest.of(SessionActions.REPS, step = -1))
            runCurrent()
            // The first is out and held: the second is not sent until it is answered.
            assertEquals(listOf(SessionActions.SHOW, SessionActions.LOAD), fake.sessionCalls.map { it.action })
            gate.complete(Unit)
            advanceUntilIdle()
            assertEquals(
                listOf(SessionActions.SHOW, SessionActions.LOAD, SessionActions.REPS),
                fake.sessionCalls.map { it.action },
            )
            assertEquals(
                3L,
                viewModel.state.value.screen
                    ?.status
                    ?.revision,
            )
        }

    @Test
    fun aSecondFinishWhileOneIsOutIsIgnored() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            val viewModel = viewModel()
            runCurrent()
            val gate = CompletableDeferred<Unit>()
            fake.finishHold = gate
            fake.finishAnswers += BridgeResult.Ok(FinishResult(LiveFixtures.status(revision = 2), "session-1"))
            viewModel.finish(energy = 3, soreness = 2, joints = listOf("knee"))
            viewModel.finish(energy = 1, soreness = 1, joints = emptyList())
            runCurrent()
            assertTrue(viewModel.state.value.finishing)
            gate.complete(Unit)
            advanceUntilIdle()
            assertEquals(1, fake.finishCalls.size)
            assertEquals(
                FinishRequest("session-1", 3, 2, listOf("knee"), tappedMillis = START),
                fake.finishCalls.single(),
            )
            assertEquals(Ended.Summary("session-1"), viewModel.state.value.ended)
            assertEquals(false, viewModel.state.value.finishing)
        }

    @Test
    fun theRestsEndAsksAgain() =
        runTest {
            fake.statusAnswers += readyStatus()
            val ends = START + 90_000
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.restScreen(endsAtMillis = ends))
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            val viewModel = viewModel()
            runCurrent()
            assertEquals(1, shows())
            // Nothing before endsAt + 50, then a show.
            advanceTimeBy(90_049)
            runCurrent()
            assertEquals(1, shows())
            advanceTimeBy(1)
            runCurrent()
            assertEquals(2, shows())
            assertEquals(
                DockKind.Logger,
                viewModel.state.value.screen
                    ?.live
                    ?.dock
                    ?.kind,
            )
        }

    /** A hold in front, begun at [START]: running until [ends], or [held]. */
    private fun holdScreen(
        ends: Long? = null,
        held: Int? = null,
        revision: Long = 1,
    ): BridgeResult<LiveSessionScreen> {
        val test =
            LiveFixtures.ratedTest().copy(
                timed = true,
                holdStartedMillis = START,
                holdEndsAtMillis = ends,
                heldSeconds = held,
            )
        val logger = LiveFixtures.testLogger("hold", "item", test)
        return LiveFixtures.ok(
            LiveFixtures.screen(
                LiveFixtures.live(LiveFixtures.dock(DockKind.Logger, logger = logger)),
                LiveFixtures.status(revision),
            ),
        )
    }

    private fun stops() = fake.sessionCalls.filter { it.action == SessionActions.TEST_STOP }

    /** The page with its clock is under an exercise's, and somebody is still holding on. */
    @Test
    fun aHoldThatRunsOutUnseenIsStoppedAndTold() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += holdScreen(ends = START + 60_000)
            fake.sessionAnswers += holdScreen(ends = START + 60_000)
            fake.sessionAnswers += holdScreen(held = 60, revision = 2)
            val model = model()
            val viewModel = viewModel(model)
            runCurrent()
            // Asked again meanwhile, it's the same hold.
            advanceTimeBy(30_000)
            viewModel.send(SessionRequest.of(SessionActions.SHOW))
            runCurrent()
            advanceTimeBy(30_049)
            runCurrent()
            assertEquals(0, stops().size)
            advanceTimeBy(1)
            runCurrent()
            assertEquals(listOf("item" to "hold"), stops().map { it.itemID to it.setID })
            assertEquals(listOf<SessionNews>(SessionNews.HoldRanOut(60)), model.sessionNews.value)
            model.heard(model.sessionNews.value.single())
            assertEquals(emptyList(), model.sessionNews.value)
            assertNull(model.problem.value)
        }

    /** The root tells of it there too, so there's one that does wherever they are. */
    @Test
    fun aHoldOnThePageThatShowsIsStoppedAndToldTheSame() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += holdScreen(ends = START + 60_000)
            fake.sessionAnswers += holdScreen(held = 60, revision = 2)
            val model = model()
            val viewModel = viewModel(model)
            val shown = launch { viewModel.state.collect {} }
            advanceTimeBy(120_000)
            runCurrent()
            assertEquals(1, stops().size)
            assertEquals(listOf<SessionNews>(SessionNews.HoldRanOut(60)), model.sessionNews.value)
            shown.cancel()
        }

    /** The phone locks after thirty seconds, and nobody would hear of it: they're told as they come back. */
    @Test
    fun aHoldThatRunsOutWithTheAppAwayIsToldOfOnComingBack() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += holdScreen(ends = START + 60_000)
            fake.sessionAnswers += holdScreen(held = 60, revision = 2)
            val model = model()
            viewModel(model)
            inFront = false
            advanceTimeBy(120_000)
            runCurrent()
            assertEquals(0, stops().size)
            comeBack()
            advanceTimeBy(1_000)
            runCurrent()
            assertEquals(1, stops().size)
            assertEquals(listOf<SessionNews>(SessionNews.HoldRanOut(60)), model.sessionNews.value)
            advanceTimeBy(120_000)
            runCurrent()
            assertEquals(1, stops().size, "Once")
        }

    /** A wait stands still while the phone sleeps, and its clock doesn't. */
    @Test
    fun aHoldThatRanOutAsThePhoneSleptIsStoppedOnceItsAwake() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += holdScreen(ends = START + 60_000)
            fake.sessionAnswers += holdScreen(held = 60, revision = 2)
            viewModel()
            advanceTimeBy(10_000)
            slept = 300_000
            advanceTimeBy(1_000)
            runCurrent()
            assertEquals(1, stops().size)
        }

    @Test
    fun aRestThatRanOutAsThePhoneSleptIsAskedAboutOnceItsAwake() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.restScreen(endsAtMillis = START + 90_000))
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            viewModel()
            advanceTimeBy(10_000)
            assertEquals(1, shows())
            slept = 300_000
            advanceTimeBy(1_000)
            runCurrent()
            assertEquals(2, shows())
        }

    /** The phone's clock put right by an hour doesn't leave them holding on for one. */
    @Test
    fun aClockSetBackDoesntHoldItUp() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += holdScreen(ends = START + 60_000)
            fake.sessionAnswers += holdScreen(held = 60, revision = 2)
            viewModel()
            advanceTimeBy(10_000)
            set = -3_600_000
            advanceTimeBy(50_049)
            runCurrent()
            assertEquals(0, stops().size)
            advanceTimeBy(1)
            runCurrent()
            assertEquals(1, stops().size)
        }

    /** Nor does one set forward cut it short. */
    @Test
    fun aClockSetForwardDoesntEndAHoldEarly() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += holdScreen(ends = START + 60_000)
            fake.sessionAnswers += holdScreen(held = 60, revision = 2)
            viewModel()
            advanceTimeBy(10_000)
            set = 3_600_000
            advanceTimeBy(50_049)
            runCurrent()
            assertEquals(0, stops().size)
            advanceTimeBy(1)
            runCurrent()
            assertEquals(1, stops().size)
        }

    /** Swift counts whole seconds, so a stop a millisecond short of the minute has 59 of them. */
    @Test
    fun aHoldIsStoppedOnceItsTimeIsFull() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += holdScreen(ends = START + 60_000)
            fake.sessionAnswers += holdScreen(held = 60, revision = 2)
            viewModel()
            advanceTimeBy(60_049)
            runCurrent()
            assertEquals(0, stops().size)
            advanceTimeBy(1)
            runCurrent()
            assertEquals(1, stops().size)
        }

    /** They let go just before the minute was up, and Swift was slow to say so: they know that they stopped. */
    @Test
    fun aStopByHandStillOutAtTheEndIsNoNews() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += holdScreen(ends = START + 60_000)
            fake.sessionAnswers += holdScreen(held = 59, revision = 2)
            val model = model()
            val viewModel = viewModel(model)
            advanceTimeBy(59_900)
            val held = CompletableDeferred<Unit>().also { fake.sessionHold = it }
            viewModel.send(SessionRequest.of(SessionActions.TEST_STOP, itemID = "item", setID = "hold"))
            advanceTimeBy(5_000)
            held.complete(Unit)
            advanceTimeBy(5_000)
            assertEquals(1, stops().size)
            assertEquals(emptyList(), model.sessionNews.value)
        }

    /** By hand or not, it isn't over until Swift says so. */
    @Test
    fun aHoldThatRunsOnAfterAStopByHandIsWaitedForAgain() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += List(2) { holdScreen(ends = START + 60_000) }
            fake.sessionAnswers += holdScreen(held = 60, revision = 2)
            val viewModel = viewModel()
            advanceTimeBy(10_000)
            viewModel.send(SessionRequest.of(SessionActions.TEST_STOP, itemID = "item", setID = "hold"))
            runCurrent()
            assertEquals(1, stops().size)
            advanceTimeBy(60_000)
            assertEquals(2, stops().size)
        }

    /** Left with a rest on, the app can be in a pocket for hours, and nothing here wakes the phone for it. */
    @Test
    fun nothingTicksWithTheAppAway() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.restScreen(endsAtMillis = START + 90_000))
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            viewModel()
            advanceTimeBy(10_000)
            inFront = false
            advanceTimeBy(1_000)
            val before = testScheduler.currentTime
            advanceUntilIdle()
            assertEquals(before, testScheduler.currentTime)
            assertEquals(1, shows())
            slept = 300_000
            comeBack()
            runCurrent()
            assertEquals(2, shows())
        }

    /** Try again only reads. The hold is still running then, so it's stopped then. */
    @Test
    fun aStopThatFailedIsAskedForAgain() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += holdScreen(ends = START + 60_000)
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.sessionAnswers += holdScreen(ends = START + 60_000)
            fake.sessionAnswers += holdScreen(held = 60, revision = 2)
            val model = model()
            val viewModel = viewModel(model)
            advanceTimeBy(60_050)
            runCurrent()
            assertEquals(1, stops().size)
            assertEquals(emptyList(), model.sessionNews.value)
            advanceTimeBy(60_000)
            assertEquals(1, stops().size, "Not again and again")
            viewModel.retry()
            runCurrent()
            assertEquals(2, stops().size)
            assertEquals(listOf<SessionNews>(SessionNews.HoldRanOut(60)), model.sessionNews.value)
        }

    /** Dismissed at the root, it's over: the page they come back to doesn't say it again. */
    @Test
    fun whatWasDismissedIsntSaidOnThePageEither() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            val model = model()
            val viewModel = viewModel(model)
            runCurrent()
            viewModel.finish(energy = 3, soreness = 2, joints = emptyList())
            runCurrent()
            assertNotNull(viewModel.state.value.problem)
            model.dismiss()
            assertNull(viewModel.state.value.problem)
        }

    /** What's said on the page since is another failure, and nobody has let go of that. */
    @Test
    fun aNewerFailureOnThePageStays() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += List(2) { BridgeResult.Failed(BridgeProblem.Storage) }
            val model = model()
            val viewModel = viewModel(model)
            runCurrent()
            viewModel.send(SET)
            viewModel.send(SessionRequest.of(SessionActions.LOAD, step = 1))
            runCurrent()
            model.dismiss()
            assertNotNull(viewModel.state.value.problem)
            assertEquals(false, viewModel.state.value.unsaved)
        }

    /** Stopped by hand before that, or a minute that never got to Swift: there's nothing to tell. */
    @Test
    fun aHoldThatWasStoppedIsntStoppedAgain() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += holdScreen(ends = START + 60_000)
            fake.sessionAnswers += holdScreen(held = 20, revision = 2)
            val model = model()
            val viewModel = viewModel(model)
            runCurrent()
            advanceTimeBy(20_000)
            viewModel.send(SessionRequest.of(SessionActions.TEST_STOP, itemID = "item", setID = "hold"))
            advanceTimeBy(100_000)
            runCurrent()
            assertEquals(1, stops().size)
            assertEquals(emptyList(), model.sessionNews.value)
        }

    /** Said by the root while another page was over it, and by the page itself from when that shows again. */
    @Test
    fun whatThePageSaysItselfIsNoLongerSaidHere() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            val model = model()
            val viewModel = viewModel(model)
            runCurrent()
            viewModel.finish(energy = 3, soreness = 2, joints = emptyList())
            runCurrent()
            assertEquals(true, model.problem.value?.write)
            model.sessionShows(true)
            assertNull(model.problem.value)
            assertEquals(true, viewModel.state.value.unsaved)
            model.sessionShows(false)
            assertEquals(true, model.problem.value?.write)
        }

    /** The page asks again, for the rest's end say, and gets through. The set still isn't in, so that's still said, and in one place. */
    @Test
    fun aSetIsSaidNotToBeInUntilItIs() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            val model = model()
            model.sessionShows(true)
            val viewModel = viewModel(model)
            runCurrent()
            viewModel.send(SET)
            runCurrent()
            viewModel.send(SessionRequest.of(SessionActions.SHOW))
            runCurrent()
            assertEquals(true, viewModel.state.value.unsaved)
            assertNull(model.problem.value)
            model.sessionShows(false)
            val said = assertNotNull(model.problem.value)
            // A read that fails under an exercise's page is no news of the set.
            viewModel.send(SessionRequest.of(SessionActions.SHOW))
            runCurrent()
            assertEquals(said, model.problem.value)
        }

    /** Swift has no meaning for the set, and never will. Try again sends what can go in, and what's left is said by itself, to be put away. */
    @Test
    fun aSetThatCantGoInIsDismissed() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.InvalidInput)
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(saved = true))
            val model = model()
            model.sessionShows(true)
            val viewModel = viewModel(model)
            runCurrent()
            viewModel.send(SET)
            runCurrent()
            assertEquals(true to false, viewModel.state.value.run { unsaved to canTryAgain })
            viewModel.send(NEXT_SET)
            runCurrent()
            assertEquals(true to true, viewModel.state.value.run { unsaved to canTryAgain })
            viewModel.retry()
            runCurrent()
            assertEquals("set-2", fake.sessionCalls.last().setID)
            assertEquals(true to false, viewModel.state.value.run { unsaved to canTryAgain })
            val asked = fake.sessionCalls.size
            viewModel.dismissProblem()
            runCurrent()
            assertNull(viewModel.state.value.problem)
            assertEquals(asked, fake.sessionCalls.size)
            model.sessionShows(false)
            assertNull(model.problem.value)
        }

    /** The set was over at the tap, and so was the session, however much later they're saved: Swift times both by that. */
    @Test
    fun whatIsSentAgainSaysWhenItWasTapped() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            val viewModel = viewModel()
            runCurrent()
            val held = SessionRequest.of(SessionActions.LOG_TIMED, itemID = "item-1", setID = "set-1")
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            viewModel.send(held)
            advanceTimeBy(20_000)
            fake.sessionAnswers += saved(revision = 2)
            viewModel.retry()
            runCurrent()
            assertEquals(
                List(2) { held.copy(tappedMillis = START) },
                fake.sessionCalls.filter { it.action == SessionActions.LOG_TIMED },
            )

            fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            viewModel.finish(3, 3, emptyList())
            advanceTimeBy(1_800_000)
            fake.finishAnswers += BridgeResult.Ok(FinishResult(LiveFixtures.status(revision = 3), "session-1"))
            viewModel.retry()
            runCurrent()
            assertEquals(List(2) { START + 20_000 }, fake.finishCalls.map { it.tappedMillis })
        }

    /** A set or a Finish sent again behind any of these goes by when that was done, so it's said of each. */
    @Test
    fun whateverTheyLogSaysWhenItWasTapped() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            val viewModel = viewModel()
            runCurrent()
            val logging =
                listOf(
                    SessionActions.LOG,
                    SessionActions.LOG_TIMED,
                    SessionActions.EDIT_SAVE,
                    SessionActions.CARDIO_RATE,
                    SessionActions.CARDIO_LOG,
                    SessionActions.HEAT_RATE,
                    SessionActions.TEST_SAVE,
                )
            for ((place, action) in logging.withIndex()) {
                fake.sessionAnswers += saved(revision = 2L + place)
                viewModel.send(SessionRequest.of(action, itemID = "item-1", setID = "set-1"))
                runCurrent()
                advanceTimeBy(1_000)
            }
            assertEquals(
                logging.mapIndexed { place, action -> action to START + place * 1_000L },
                fake.sessionCalls.filter { it.action in logging }.map { it.action to it.tappedMillis },
            )
        }

    /** Tapped again in place of Try again, with another answer to how it was: the session was over the first time. */
    @Test
    fun aFinishTappedAgainByHandIsOfTheFirstTap() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.finishAnswers += finished()
            val viewModel = viewModel()
            runCurrent()
            viewModel.finish(3, 3, emptyList())
            advanceTimeBy(1_800_000)
            viewModel.finish(4, 3, emptyList())
            runCurrent()
            assertEquals(listOf(3 to START, 4 to START), fake.finishCalls.map { it.energy to it.tappedMillis })
        }

    /** They went on after all, so the session wasn't over then. */
    @Test
    fun aFinishAfterOneMoreSetIsOfItsOwnTap() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.finishAnswers += finished()
            val viewModel = viewModel()
            runCurrent()
            viewModel.finish(3, 3, emptyList())
            advanceTimeBy(60_000)
            fake.sessionAnswers += saved(revision = 2)
            viewModel.send(SET)
            advanceTimeBy(60_000)
            viewModel.finish(3, 3, emptyList())
            runCurrent()
            assertEquals(listOf(START, START + 120_000), fake.finishCalls.map { it.tappedMillis })
        }

    /** Whoever taps the rating again in place of Try again was as done with the set the first time. */
    @Test
    fun theSameTappedAgainByHandIsOfTheFirstTap() =
        runTest {
            val first = now()
            val viewModel = failedOnItsPage(model())
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.sessionAnswers += List(3) { saved(revision = 2) }
            repeat(2) {
                advanceTimeBy(20_000)
                viewModel.send(SET)
                runCurrent()
            }
            assertEquals(listOf(0L, 0L, 0L), taps(first))
            // It's in now, and taken back: rated the same once more, that's another set they've done.
            advanceTimeBy(20_000)
            viewModel.send(SessionRequest.of(SessionActions.UNDO, setID = "set-1"))
            viewModel.send(SET)
            runCurrent()
            assertEquals(60_000L, taps(first).last())
        }

    @Test
    fun withAnythingChangedTheLaterTapCounts() =
        runTest {
            val step = SessionRequest.of(SessionActions.LOAD, itemID = "item-1", setID = "set-1", step = 1)
            for ((between, again) in listOf(
                step to SET,
                step.copy(action = SessionActions.TYPE_REPS, step = null, text = "9") to SET,
                SessionRequest.of(SessionActions.DO_NOW, itemID = "item-2") to SET,
                null to SET.copy(rating = "orange"),
            )) {
                val first = now()
                val viewModel = failedOnItsPage(model())
                fake.sessionAnswers += List(2) { saved(revision = 2) }
                advanceTimeBy(20_000)
                between?.let(viewModel::send)
                viewModel.send(again)
                runCurrent()
                assertEquals(listOf(0L, 20_000L), taps(first), "${between?.action}, ${again.rating}")
                fake.sessionAnswers.clear()
                fake.sessionCalls.clear()
            }
        }

    /** They've let go of it, on its page or at the root. An hour later the same set is another. */
    @Test
    fun aSetRatedTheSameOnceItsFailureIsDismissedIsOfItsOwnTap() =
        runTest {
            for (atTheRoot in listOf(true, false)) {
                val first = now()
                val model = model()
                // The page has Dismiss only for what can't be sent again.
                val viewModel =
                    failedOnItsPage(model, problem = if (atTheRoot) BridgeProblem.Storage else BridgeProblem.NewerData)
                fake.sessionAnswers += saved(revision = 2)
                advanceTimeBy(3_600_000)
                if (atTheRoot) {
                    model.sessionShows(false)
                    model.dismiss()
                    model.sessionShows(true)
                } else {
                    viewModel.dismissProblem()
                }
                viewModel.send(SET)
                runCurrent()
                assertEquals(listOf(0L, 3_600_000L), taps(first), "At the root: $atTheRoot")
                fake.sessionAnswers.clear()
                fake.sessionCalls.clear()
            }
        }

    @Test
    fun aFinishOnceTheFirstIsDismissedIsOfItsOwnTap() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.finishAnswers += finished()
            val model = model()
            val viewModel = viewModel(model)
            runCurrent()
            viewModel.finish(3, 3, emptyList())
            runCurrent()
            model.dismiss()
            advanceTimeBy(3_600_000)
            viewModel.finish(3, 3, emptyList())
            runCurrent()
            assertEquals(listOf(START, START + 3_600_000), fake.finishCalls.map { it.tappedMillis })
        }

    /** The number moved while the set was still out, so by the time it fails it's not what they'd log again. */
    @Test
    fun whatChangedBeforeItFailedCountsToo() =
        runTest {
            fake.yieldInSession = true
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.sessionAnswers += List(2) { LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2)) }
            val viewModel = viewModel()
            runCurrent()
            val first = now()
            viewModel.send(SET)
            viewModel.send(SessionRequest.of(SessionActions.LOAD, itemID = "item-1", setID = "set-1", step = 1))
            runCurrent()
            advanceTimeBy(20_000)
            viewModel.send(SET)
            runCurrent()
            assertEquals(listOf(0L, 20_000L), taps(first))
        }

    /** Missed asks how many on the way to the same answer. Another answer is another set. */
    @Test
    fun aMissedSetPickedAgainIsOfTheFirstTapWithTheSameReps() =
        runTest {
            val missed = SET.copy(rating = "red")
            for ((picked, tapped) in listOf(8 to 0L, 7 to 20_000L)) {
                val first = now()
                val viewModel = failedOnItsPage(model(), missed.copy(reps = 8))
                fake.sessionAnswers += inFront("set-1", saved = false, asksMissed = true)
                fake.sessionAnswers += inFront("set-1")
                fake.sessionAnswers += saved(revision = 2)
                advanceTimeBy(20_000)
                viewModel.send(missed)
                viewModel.send(SessionRequest.of(SessionActions.MISSED_CLOSE, itemID = "item-1", setID = "set-1"))
                viewModel.send(missed.copy(reps = picked))
                runCurrent()
                assertEquals(listOf(0L, 20_000L, tapped), taps(first), "$picked reps")
                fake.sessionCalls.clear()
            }
        }

    /** How long after [first] each set they rated is said to have been tapped. */
    private fun taps(first: Long) =
        fake.sessionCalls.filter { it.action == SessionActions.LOG }.map { it.tappedMillis?.minus(first) }

    /**
     * Undo, Skip, a swap and the like go by what's in front of them, so they aren't sent again. Said as a read, and with Try again under it
     * that only reads, they'd look to be put right.
     */
    @Test
    fun whatTheyDidThatDidntHappenIsTheirsToDoAgain() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            val viewModel = viewModel()
            runCurrent()
            for (action in listOf(
                SessionActions.UNDO,
                SessionActions.REST_SKIP,
                SessionActions.SKIP_ITEM,
                SessionActions.SWAP,
                SessionActions.ADD_SET,
                SessionActions.CONDITIONING_START,
                SessionActions.CONDITIONING_DONE,
                SessionActions.CARDIO_KEEP_GOING,
            )) {
                fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
                viewModel.send(SessionRequest.of(action, itemID = "item-1"))
                runCurrent()
                val said = viewModel.state.value
                assertEquals(BridgeProblem.Storage, said.problem, action)
                assertEquals(Triple(true, false, false), said.run { Triple(lost, unsaved, canTryAgain) }, action)
                // A read that comes by itself, as at a rest's end, isn't them having seen it.
                fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
                viewModel.send(SessionRequest.of(SessionActions.SHOW))
                runCurrent()
                assertEquals(true, viewModel.state.value.lost, action)
                viewModel.dismissProblem()
                assertEquals(null to false, viewModel.state.value.run { problem to lost }, action)
            }
        }

    @Test
    fun goingOnLetsGoOfWhatDidntHappen() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            val viewModel = viewModel()
            runCurrent()
            viewModel.send(SessionRequest.of(SessionActions.UNDO))
            viewModel.send(SessionRequest.of(SessionActions.UNDO))
            runCurrent()
            assertEquals(null to false, viewModel.state.value.run { problem to lost })
        }

    /** A number isn't in the session until its set is: that's said as a read, and Try again reads. */
    @Test
    fun aNumberThatDidntMoveIsStillARead() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            val viewModel = viewModel()
            runCurrent()
            viewModel.send(SessionRequest.of(SessionActions.LOAD, step = 1))
            runCurrent()
            assertEquals(Triple(false, false, true), viewModel.state.value.run { Triple(lost, unsaved, canTryAgain) })
        }

    /** What only reads has nothing to let go of but its words. */
    @Test
    fun aReadThatCantWorkIsDismissed() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.NewerData)
            val viewModel = viewModel()
            runCurrent()
            viewModel.send(SessionRequest.of(SessionActions.SHOW))
            runCurrent()
            assertEquals(BridgeProblem.NewerData to false, viewModel.state.value.run { problem to canTryAgain })
            viewModel.dismissProblem()
            assertNull(viewModel.state.value.problem)
            assertNotNull(viewModel.state.value.screen)
        }

    @Test
    fun theMobilityQuestionAsksEachMinute() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.mobilityScreen())
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.mobilityScreen())
            // The third answer has the person on to the next thing, so no wait is left for the test to drain.
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            val viewModel = viewModel()
            runCurrent()
            assertEquals(1, shows())
            advanceTimeBy(59_999)
            runCurrent()
            assertEquals(1, shows())
            advanceTimeBy(1)
            runCurrent()
            assertEquals(2, shows())
            advanceTimeBy(60_000)
            runCurrent()
            assertEquals(3, shows())
            advanceTimeBy(300_000)
            runCurrent()
            assertEquals(3, shows())
            assertNotNull(viewModel.state.value.screen)
        }

    @Test
    fun noSessionEndsThePage() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.noSession())
            val viewModel = viewModel()
            runCurrent()
            assertEquals(Ended.Gone, viewModel.state.value.ended)
        }

    @Test
    fun anEndedSessionOpensItsSummary() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.noSession(ended = "session-1"))
            val viewModel = viewModel()
            runCurrent()
            assertEquals(Ended.Summary("session-1"), viewModel.state.value.ended)
        }

    @Test
    fun theEndStaysOnceItIsSet() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.noSession(ended = "session-1"))
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.noSession(ended = null, revision = 3))
            val viewModel = viewModel()
            runCurrent()
            viewModel.send(SessionRequest.of(SessionActions.SHOW))
            runCurrent()
            assertEquals(Ended.Summary("session-1"), viewModel.state.value.ended)
        }

    @Test
    fun aFailureShowsTryAgainAndKeepsTheScreen() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 1))
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            val viewModel = viewModel()
            runCurrent()
            viewModel.send(SessionRequest.of(SessionActions.LOG, rating = "green"))
            runCurrent()
            assertEquals(BridgeProblem.Unexpected, viewModel.state.value.problem)
            assertEquals(
                1L,
                viewModel.state.value.screen
                    ?.status
                    ?.revision,
            )
            viewModel.retry()
            runCurrent()
            assertNull(viewModel.state.value.problem)
            assertEquals(
                2L,
                viewModel.state.value.screen
                    ?.status
                    ?.revision,
            )
        }

    private fun TestScope.correcting(
        vararg then: BridgeResult<LiveSessionScreen>,
        model: LiftAppModel = model(),
    ): LiveSessionViewModel {
        fake.statusAnswers += readyStatus()
        fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.correctionScreen("set"))
        fake.sessionAnswers += then
        return viewModel(model).also { runCurrent() }
    }

    private val cancel = SessionRequest.of(SessionActions.EDIT_CANCEL, itemID = "item", setID = "set")
    private val save = SessionRequest.of(SessionActions.EDIT_SAVE, itemID = "item", setID = "set")
    private val open = SessionRequest.of(SessionActions.EDIT_OPEN, itemID = "item", setID = "set")

    private fun LiveSessionViewModel.correction() =
        state.value.screen
            ?.edit
            ?.setID

    /** Its sheet has gone down by the time Swift is told, so it's over whatever comes of that. */
    @Test
    fun aCorrectionWhoseCancelFailedIsOver() =
        runTest {
            val viewModel = correcting(BridgeResult.Failed(BridgeProblem.Storage))
            assertEquals("set", viewModel.correction())
            viewModel.send(cancel)
            runCurrent()
            assertNull(viewModel.correction())
            assertEquals(BridgeProblem.Storage, viewModel.state.value.problem)
        }

    /** Swift still has it open with the numbers that were cancelled, and would open it again with those. */
    @Test
    fun aCancelThatFailedGoesAheadOfTheNextRequest() =
        runTest {
            val viewModel =
                correcting(
                    BridgeResult.Failed(BridgeProblem.Storage),
                    LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2)),
                    LiveFixtures.ok(LiveFixtures.correctionScreen("set")),
                )
            viewModel.send(cancel)
            viewModel.send(open)
            runCurrent()
            assertEquals(
                listOf(
                    SessionActions.SHOW,
                    SessionActions.EDIT_CANCEL,
                    SessionActions.EDIT_CANCEL,
                    SessionActions.EDIT_OPEN,
                ),
                fake.sessionCalls.map { it.action },
            )
            assertEquals("set", viewModel.correction())
            assertNull(viewModel.state.value.problem)
            // It has it now, and isn't told again.
            viewModel.send(SessionRequest.of(SessionActions.REPS, step = 1))
            runCurrent()
            assertEquals(SessionActions.REPS, fake.sessionCalls.last().action)
            assertEquals(2, cancels())
        }

    /**
     * Something else that goes through brings a screen with the correction still in it. That isn't shown, and doesn't say the Cancel is in:
     * the problem stays, with its Try again, until it is.
     */
    @Test
    fun aCorrectionWhoseCancelFailsAgainStaysOver() =
        runTest {
            val viewModel =
                correcting(
                    BridgeResult.Failed(BridgeProblem.Storage),
                    BridgeResult.Failed(BridgeProblem.Storage),
                    LiveFixtures.ok(LiveFixtures.correctionScreen("set", revision = 2)),
                    BridgeResult.Failed(BridgeProblem.Storage),
                    LiveFixtures.ok(LiveFixtures.correctionScreen("set", revision = 2)),
                    LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 3)),
                )
            viewModel.send(cancel)
            viewModel.send(SessionRequest.of(SessionActions.REPS, step = 1))
            runCurrent()
            assertEquals(2, cancels())
            assertEquals(
                2L,
                viewModel.state.value.screen
                    ?.status
                    ?.revision,
            )
            assertNull(viewModel.correction())
            assertEquals(BridgeProblem.Storage, viewModel.state.value.problem)
            viewModel.retry()
            runCurrent()
            assertEquals(3, cancels())
            assertNull(viewModel.correction())
            assertEquals(BridgeProblem.Storage, viewModel.state.value.problem)
            viewModel.retry()
            runCurrent()
            assertEquals(4, cancels())
            assertNull(viewModel.state.value.problem)
        }

    /** The page goes back to Today and is opened again, while Swift's session is the one it was: the correction isn't over it again. */
    @Test
    fun aCancelThatFailedOutlivesItsPage() =
        runTest {
            val model = model()
            val left = correcting(BridgeResult.Failed(BridgeProblem.Storage), model = model)
            left.send(cancel)
            runCurrent()
            left.viewModelScope.cancel()
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.correctionScreen("set"))
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            val viewModel = viewModel(model)
            runCurrent()
            assertNotNull(viewModel.state.value.screen)
            assertNull(viewModel.correction())
            assertEquals(BridgeProblem.Storage, viewModel.state.value.problem)
            viewModel.retry()
            runCurrent()
            assertEquals(3, cancels())
            assertNull(viewModel.state.value.problem)
        }

    /** With the session over there's no correction left to cancel, so the next one's page isn't held up by it. */
    @Test
    fun aCancelThatFailedGoesWithItsSession() =
        runTest {
            val overs =
                mapOf<String, suspend (LiftAppModel) -> Unit>(
                    "finished" to {
                        fake.finishAnswers +=
                            BridgeResult.Ok(FinishResult(LiveFixtures.status(revision = 2), "session-1"))
                        it.finish(FinishRequest("session-1", 3, 2, emptyList(), tappedMillis = START))
                    },
                    "discarded" to {
                        fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.noSession())
                        it.session(DISCARD)
                    },
                )
            for ((name, over) in overs) {
                val model = model()
                correcting(BridgeResult.Failed(BridgeProblem.Storage), model = model).send(cancel)
                runCurrent()
                assertEquals("set", model.untoldCancel?.setID, name)
                over(model)
                assertNull(model.untoldCancel, name)
                runCurrent()
            }
        }

    /** The field lets go of a half typed number once the sheet is down, which is after Cancel was sent. */
    @Test
    fun aNumberLeftInACancelledCorrectionIsntSent() =
        runTest {
            val viewModel = correcting(BridgeResult.Failed(BridgeProblem.Storage))
            viewModel.send(cancel)
            viewModel.send(
                SessionRequest.of(
                    SessionActions.TYPE_LOAD,
                    itemID = "item",
                    setID = "set",
                    text = "9",
                    draft = SessionActions.DRAFT_EDIT,
                ),
            )
            runCurrent()
            assertEquals(SessionActions.EDIT_CANCEL, fake.sessionCalls.last().action)
            assertEquals(BridgeProblem.Storage, viewModel.state.value.problem)
        }

    /** The same set would open with the numbers that were cancelled, or not at all: it waits, with the failure said, for the next tap. */
    @Test
    fun nothingIsOpenedWhileACancelKeepsFailing() =
        runTest {
            val viewModel =
                correcting(
                    BridgeResult.Failed(BridgeProblem.Storage),
                    BridgeResult.Failed(BridgeProblem.Storage),
                    LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2)),
                    LiveFixtures.ok(LiveFixtures.correctionScreen("set", revision = 3)),
                )
            viewModel.send(cancel)
            viewModel.send(open)
            runCurrent()
            assertEquals(SessionActions.EDIT_CANCEL, fake.sessionCalls.last().action)
            assertEquals(BridgeProblem.Storage, viewModel.state.value.problem)
            viewModel.send(open)
            runCurrent()
            assertEquals("set", viewModel.correction())
            assertNull(viewModel.state.value.problem)
        }

    @Test
    fun aFailedFinishKeepsThePageAndLetsItBeTriedAgain() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            fake.finishAnswers += BridgeResult.Ok(FinishResult(LiveFixtures.status(revision = 2), null))
            val viewModel = viewModel()
            runCurrent()
            viewModel.finish(3, 3, emptyList())
            runCurrent()
            assertEquals(BridgeProblem.Unexpected, viewModel.state.value.problem)
            assertEquals(false, viewModel.state.value.finishing)
            assertNull(viewModel.state.value.ended)
            viewModel.finish(3, 3, emptyList())
            runCurrent()
            assertEquals(Ended.Gone, viewModel.state.value.ended)
        }

    /** The ViewModel in a store of its own, which is cleared as its page is left. */
    private fun TestScope.paged(model: LiftAppModel): Pair<ViewModelStore, LiveSessionViewModel> {
        val page = ViewModelStore()
        val viewModel = viewModel(model)
        page.put("session", viewModel)
        return page to viewModel
    }

    /** Back is quicker than Swift: the session is over all the same, and the app has to know. */
    @Test
    fun aFinishOutlivesItsPage() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            val model = model()
            val (page, viewModel) = paged(model)
            runCurrent()
            val gate = CompletableDeferred<Unit>().also { fake.finishHold = it }
            fake.finishAnswers += BridgeResult.Ok(FinishResult(LiveFixtures.status(revision = 2), "session-1"))
            viewModel.finish(3, 3, emptyList())
            runCurrent()
            page.clear()
            gate.complete(Unit)
            advanceUntilIdle()
            assertEquals(2L, model.mark?.revision)
            assertEquals(listOf(SessionNews.Over(Ended.Summary("session-1"))), model.sessionNews.value)
        }

    /** A set just logged is still on its way as the session is finished: it goes first, and neither is lost with the page. */
    @Test
    fun whatWasTappedBeforeAFinishGoesFirstWithThePageGone() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            val model = model()
            val (page, viewModel) = paged(model)
            runCurrent()
            val gate = CompletableDeferred<Unit>().also { fake.sessionHold = it }
            fake.finishAnswers += BridgeResult.Ok(FinishResult(LiveFixtures.status(revision = 3), "session-1"))
            fake.log.clear()
            viewModel.send(SessionRequest.of(SessionActions.LOG))
            viewModel.finish(3, 3, emptyList())
            runCurrent()
            page.clear()
            gate.complete(Unit)
            advanceUntilIdle()
            assertEquals(
                listOf("session:log", "finish"),
                fake.log.filter { it == "finish" || it.startsWith("session") },
            )
            assertEquals(3L, model.mark?.revision)
        }

    @Test
    fun aDiscardOutlivesItsPage() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.noSession(revision = 2))
            val model = model()
            val (page, viewModel) = paged(model)
            runCurrent()
            val gate = CompletableDeferred<Unit>().also { fake.sessionHold = it }
            viewModel.send(DISCARD)
            runCurrent()
            page.clear()
            gate.complete(Unit)
            advanceUntilIdle()
            assertEquals(2L, model.mark?.revision)
            assertEquals(listOf(SessionNews.Over(Ended.Gone)), model.sessionNews.value)
        }

    /** A finish that failed once its page had gone, and what the root was told of it. */
    private fun TestScope.failedWithoutItsPage(model: LiftAppModel) {
        fake.statusAnswers += readyStatus()
        fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
        fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Storage)
        val (page, viewModel) = paged(model)
        runCurrent()
        viewModel.finish(3, 2, listOf("knee"))
        page.clear()
        runCurrent()
    }

    /** Nobody else is there to say it, and its Try again sends the same finish, once. */
    @Test
    fun aFinishThatFailedWithItsPageGoneIsSaidAndSentAgain() =
        runTest {
            val model = model()
            failedWithoutItsPage(model)
            assertEquals(emptyList(), model.sessionNews.value)
            assertEquals(true, model.problem.value?.write)

            val gate = CompletableDeferred<Unit>().also { fake.finishHold = it }
            fake.finishAnswers += BridgeResult.Ok(FinishResult(LiveFixtures.status(revision = 2), "session-1"))
            model.tryAgain()
            model.tryAgain()
            runCurrent()
            gate.complete(Unit)
            runCurrent()
            assertEquals(List(2) { FinishRequest("session-1", 3, 2, listOf("knee"), START) }, fake.finishCalls)
            assertEquals(listOf(SessionNews.Over(Ended.Summary("session-1"))), model.sessionNews.value)
            assertNull(model.problem.value)
        }

    /** The page says so itself. */
    @Test
    fun aFinishThatFailedOnItsPageIsntSaidTwice() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            val model = model()
            model.sessionShows(true)
            val viewModel = viewModel(model)
            runCurrent()
            viewModel.finish(3, 2, emptyList())
            runCurrent()
            assertEquals(BridgeProblem.Storage, viewModel.state.value.problem)
            assertNull(model.problem.value)
            assertEquals(emptyList(), model.sessionNews.value)
        }

    /** Dismissed while it's out again, and it fails: the person has heard that once. */
    @Test
    fun aFinishThatWasLetGoIsntSaidAgain() =
        runTest {
            val model = model()
            failedWithoutItsPage(model)
            val gate = CompletableDeferred<Unit>().also { fake.finishHold = it }
            fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            model.tryAgain()
            runCurrent()
            model.dismiss()
            gate.complete(Unit)
            runCurrent()
            assertEquals(2, fake.finishCalls.size)
            assertEquals(emptyList(), model.sessionNews.value)
            assertNull(model.problem.value)
        }

    /** Left and opened again, the page says it in the root's place, and the same button sends it. */
    @Test
    fun aPageOpenedAgainSaysWhatFailedOnTheOneBefore() =
        runTest {
            val model = model()
            failedWithoutItsPage(model)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.finishAnswers += finished()
            model.sessionShows(true)
            val next = viewModel(model)
            runCurrent()
            assertNull(model.problem.value)
            assertEquals(true, next.state.value.unsaved)
            next.retry()
            runCurrent()
            assertEquals(2, fake.finishCalls.size)
            assertEquals(Ended.Summary("session-1"), next.state.value.ended)
        }

    /** Opened again before the finish was answered, the page finds no session. The summary is still there to be opened. */
    @Test
    fun aSummaryIsHeardThoughTheNextPageFoundNoSession() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.noSession(revision = 2))
            val model = model()
            val (page, viewModel) = paged(model)
            runCurrent()
            val gate = CompletableDeferred<Unit>().also { fake.finishHold = it }
            fake.finishAnswers += BridgeResult.Ok(FinishResult(LiveFixtures.status(revision = 2), "session-1"))
            viewModel.finish(3, 3, emptyList())
            runCurrent()
            page.clear()
            val next = viewModel(model)
            runCurrent()
            gate.complete(Unit)
            advanceUntilIdle()
            assertEquals(Ended.Gone, next.state.value.ended)
            assertEquals(listOf(Ended.Summary("session-1"), Ended.Gone).map(SessionNews::Over), model.sessionNews.value)
        }

    /** Discarded, and another started before the page had faded: it's the same page, and the new session has an end of its own. */
    @Test
    fun anotherSessionOnTheSamePageHasAnEndOfItsOwn() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.noSession())
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            fake.finishAnswers += BridgeResult.Ok(FinishResult(LiveFixtures.status(revision = 3), "session-2"))
            val model = model()
            val viewModel = viewModel(model)
            runCurrent()
            assertEquals(Ended.Gone, viewModel.state.value.ended)
            model.heard(model.sessionNews.value.single())
            viewModel.send(SessionRequest.of(SessionActions.SHOW))
            runCurrent()
            assertNull(viewModel.state.value.ended)
            viewModel.finish(3, 3, emptyList())
            runCurrent()
            assertEquals(listOf(SessionNews.Over(Ended.Summary("session-2"))), model.sessionNews.value)
        }

    /** A set tapped as the page was left, that couldn't be saved. */
    private fun TestScope.setFailedWithoutItsPage(model: LiftAppModel) {
        fake.statusAnswers += readyStatus()
        fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
        fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
        val (page, viewModel) = paged(model)
        runCurrent()
        viewModel.send(SET)
        page.clear()
        runCurrent()
    }

    /** It's the person's training. It names its set, so sent again it can't be logged twice. */
    @Test
    fun aSetThatFailedWithItsPageGoneIsSaidAndSentAgain() =
        runTest {
            val model = model()
            setFailedWithoutItsPage(model)
            assertEquals(true, model.problem.value?.write)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2, saved = true))
            model.tryAgain()
            runCurrent()
            assertEquals(List(2) { SET }, fake.sessionCalls.untimed().filter { it.action == SessionActions.LOG })
            assertNull(model.problem.value)
        }

    /** Whoever finishes with the message up has read it. The session is over then, and there's nothing left to send the set to. */
    @Test
    fun aFinishTappedOnceTheSetsFailureIsSaidGoes() =
        runTest {
            val model = model()
            setFailedWithoutItsPage(model)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.finishAnswers += finished()
            val next = viewModel(model)
            runCurrent()
            next.finish(3, 3, emptyList())
            runCurrent()
            assertEquals(1, fake.finishCalls.size)
            assertNull(model.problem.value)
        }

    /** The same on the page the set was tapped on, which says so itself. */
    @Test
    fun aFinishTappedOnceThePageSaysSoGoes() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.finishAnswers += finished()
            val viewModel = viewModel()
            runCurrent()
            viewModel.send(SET)
            runCurrent()
            assertEquals(BridgeProblem.Storage, viewModel.state.value.problem)
            viewModel.finish(3, 3, emptyList())
            runCurrent()
            assertEquals(Ended.Summary("session-1"), viewModel.state.value.ended)
        }

    /** The other way to end it is to throw it away, sets and all. */
    @Test
    fun aDiscardGoesWhateverFailed() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.noSession())
            val viewModel = viewModel()
            runCurrent()
            viewModel.send(SET)
            viewModel.send(DISCARD)
            runCurrent()
            assertEquals(Ended.Gone, viewModel.state.value.ended)
        }

    /** Whatever they went on with, a Discard tried again would take that too, and a Finish would end it: whether it got to Swift or not. */
    @Test
    fun anEndThatFailedIsLetGoAsTheyGoOn() =
        runTest {
            val later =
                listOf(
                    SET,
                    SessionRequest.of(SessionActions.UNDO),
                    SessionRequest.of(SessionActions.ADD_SET, itemID = "item"),
                    SessionRequest.of(SessionActions.TYPE_LOAD, text = "80"),
                )
            val answers = listOf(BridgeResult.Failed(BridgeProblem.Storage), saved(revision = 2))
            for (request in later) {
                for (answer in answers) {
                    for ((leaves, finishes) in listOf(false to false, false to true, true to false, true to true)) {
                        val (model, viewModel) = endFailed(leaves, finishes)
                        fake.sessionAnswers += answer
                        viewModel.send(request)
                        runCurrent()
                        fake.sessionAnswers += saved(revision = 3)
                        model.tryAgain()
                        viewModel.retry()
                        runCurrent()
                        assertEquals(1, ends(), "$request, $answer, left: $leaves, a finish: $finishes")
                        assertNull(viewModel.state.value.ended)
                    }
                }
            }
        }

    /** Try again comes before the set's answer: it's the tap on the set that has let go of the end. */
    @Test
    fun anEndBehindASetJustTappedIsntSentAgain() =
        runTest {
            for ((leaves, finishes) in listOf(false to false, false to true, true to false, true to true)) {
                val (model, viewModel) = endFailed(leaves, finishes)
                val gate = CompletableDeferred<Unit>().also { fake.sessionHold = it }
                fake.sessionAnswers += saved(revision = 2)
                fake.sessionAnswers += saved(revision = 3)
                viewModel.send(SET)
                runCurrent()
                viewModel.retry()
                model.tryAgain()
                gate.complete(Unit)
                advanceUntilIdle()
                assertEquals(1, ends(), "left: $leaves, a finish: $finishes")
            }
        }

    /** Another exercise looked at is nothing done, nor is what the page reads for itself. */
    @Test
    fun lookingLetsGoOfNothing() =
        runTest {
            val (model, viewModel) = endFailed(leaves = true, finishes = false)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            viewModel.look("item-2")
            runCurrent()
            assertEquals(true, model.problem.value?.write)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.noSession(revision = 3))
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(2, ends())
            assertNull(model.problem.value)
        }

    private fun saved(revision: Long) = LiveFixtures.ok(LiveFixtures.loggerScreen(revision = revision, saved = true))

    /** The Discards and the Finishes sent. */
    private fun ends() = fake.finishCalls.size + fake.sessionCalls.count { it.action == SessionActions.DISCARD }

    /** A Discard, or a Finish, that failed: on the page that still shows, or on one left before this one was opened. */
    private fun TestScope.endFailed(
        leaves: Boolean,
        finishes: Boolean,
    ): Pair<LiftAppModel, LiveSessionViewModel> {
        fake.sessionAnswers.clear()
        fake.sessionCalls.clear()
        fake.finishCalls.clear()
        fake.statusAnswers += readyStatus()
        fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
        val model = model()
        model.sessionShows(true)
        val (page, first) = paged(model)
        runCurrent()
        if (finishes) {
            fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            first.finish(energy = 3, soreness = 3, joints = emptyList())
        } else {
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            first.send(DISCARD)
        }
        runCurrent()
        if (!leaves) return model to first
        model.sessionShows(false)
        page.clear()
        fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
        return model to viewModel(model).also { runCurrent() }
    }

    /** Two sets of another exercise later it's still to be saved: another set in doesn't put that one in. */
    @Test
    fun aSetThatFailedTwoSetsAgoIsStillSent() =
        runTest {
            val model = model()
            val viewModel = failedOnItsPage(model)
            fake.sessionAnswers += inFront("other-1", revision = 2)
            fake.sessionAnswers += inFront("other-2", revision = 3, saved = true)
            fake.sessionAnswers += inFront("other-3", revision = 4, saved = true)
            viewModel.send(SessionRequest.of(SessionActions.DO_NOW, itemID = "item-2"))
            for (set in listOf("other-1", "other-2")) viewModel.send(SET.copy(itemID = "item-2", setID = set))
            runCurrent()
            assertEquals(true, viewModel.state.value.unsaved)
            fake.sessionCalls.clear()
            // It isn't in front any more, so Swift can't put it in.
            fake.sessionAnswers += inFront("other-3", revision = 4, saved = false)
            viewModel.retry()
            runCurrent()
            assertEquals(listOf(SET), fake.sessionCalls.untimed())
            assertNull(viewModel.state.value.problem, "The page has nothing more to try")
            assertEquals(true, model.problem.value?.inTheSession, "It still isn't in")
        }

    /** What Swift says with [setID] in front, and what it asks about it. */
    private fun inFront(
        setID: String,
        revision: Long = 1,
        saved: Boolean? = null,
        stage: CardioStage? = null,
        asksMissed: Boolean = false,
    ): BridgeResult<LiveSessionScreen> {
        val logger = LiveFixtures.logger(setID, "item", stage).copy(asksMissed = asksMissed)
        val live = LiveFixtures.live(LiveFixtures.dock(DockKind.Logger, logger = logger))
        return LiveFixtures.ok(LiveFixtures.screen(live, LiveFixtures.status(revision), saved = saved))
    }

    /** [request], which failed on the page that shows, over its set. */
    private fun TestScope.failedOnItsPage(
        model: LiftAppModel,
        request: SessionRequest = SET,
        problem: BridgeProblem = BridgeProblem.Storage,
    ): LiveSessionViewModel {
        fake.statusAnswers += readyStatus()
        fake.sessionAnswers += inFront("set-1")
        fake.sessionAnswers += BridgeResult.Failed(problem)
        model.sessionShows(true)
        val viewModel = viewModel(model)
        runCurrent()
        viewModel.send(request)
        runCurrent()
        assertEquals(true, viewModel.state.value.unsaved)
        return viewModel
    }

    /** Try again tapped, and Swift not answering yet. The gate lets it. */
    private fun TestScope.tryingAgain(
        viewModel: LiveSessionViewModel,
        answer: BridgeResult<LiveSessionScreen>,
    ): CompletableDeferred<Unit> {
        val gate = CompletableDeferred<Unit>().also { fake.sessionHold = it }
        fake.sessionAnswers += answer
        viewModel.retry()
        runCurrent()
        return gate
    }

    /** They knew that it had failed, and then sent it again: how that goes they can't know yet, as the first time. */
    @Test
    fun aFinishTappedWhileTryAgainIsOutWaitsForTheSet() =
        runTest {
            val model = model()
            val viewModel = failedOnItsPage(model)
            val gate = tryingAgain(viewModel, BridgeResult.Failed(BridgeProblem.Storage))
            viewModel.finish(3, 3, emptyList())
            gate.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf("session:log", "session:log"), loggedAndFinished())
            assertEquals(false, viewModel.state.value.finishing)
            assertEquals(true, viewModel.state.value.unsaved)
            // And with it in, both go.
            fake.sessionAnswers += saved(revision = 2)
            fake.finishAnswers += finished()
            viewModel.retry()
            advanceUntilIdle()
            assertEquals(Ended.Summary("session-1"), viewModel.state.value.ended)
        }

    @Test
    fun aFinishTappedWhileTryAgainIsOutGoesOnceTheSetIsIn() =
        runTest {
            val viewModel = failedOnItsPage(model())
            val gate = tryingAgain(viewModel, saved(revision = 2))
            fake.finishAnswers += finished()
            viewModel.finish(3, 3, emptyList())
            gate.complete(Unit)
            advanceUntilIdle()
            assertEquals(Ended.Summary("session-1"), viewModel.state.value.ended)
        }

    /** A set that failed isn't sent for as long as one before it fails: they know no more of that one than of the first. */
    @Test
    fun aFinishTappedWhileTryAgainIsOutWaitsForTheSetsItHasntGotTo() =
        runTest {
            val viewModel = failedOnItsPage(model())
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            viewModel.send(NEXT_SET)
            runCurrent()
            val gate = tryingAgain(viewModel, saved(revision = 2))
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            viewModel.finish(3, 3, emptyList())
            gate.complete(Unit)
            advanceUntilIdle()
            assertEquals(emptyList(), fake.finishCalls)
            assertEquals(true, viewModel.state.value.unsaved)
        }

    /** The finish failed too, with the set known to be out. Sent again with it, it's meant to have the set in it. */
    @Test
    fun aFinishSentAgainWithASetThatStillIsntInWaits() =
        runTest {
            val model = model()
            val viewModel = failedOnItsPage(model)
            fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            viewModel.finish(3, 3, emptyList())
            runCurrent()
            assertEquals(1, fake.finishCalls.size)
            fake.sessionAnswers += inFront("other-1", revision = 2, saved = false)
            fake.finishAnswers += finished()
            viewModel.retry()
            advanceUntilIdle()
            assertEquals(1, fake.finishCalls.size)
            assertEquals(true, model.problem.value?.inTheSession)
            // They know by now.
            viewModel.finish(3, 3, emptyList())
            advanceUntilIdle()
            assertEquals(Ended.Summary("session-1"), viewModel.state.value.ended)
        }

    /** Nothing on the page is about it any more, so the root says so, and a finish after that goes without. */
    @Test
    fun aSetSentAgainFromItsPageThatIsntInFrontAnyMoreIsStillSaid() =
        runTest {
            val model = model()
            val viewModel = failedOnItsPage(model)
            fake.sessionAnswers += inFront("other-1", revision = 2)
            viewModel.send(SessionRequest.of(SessionActions.DO_NOW, itemID = "item-2"))
            fake.sessionAnswers += inFront("other-1", revision = 2, saved = false)
            viewModel.retry()
            runCurrent()
            assertEquals(true, model.problem.value?.inTheSession)
            assertNull(viewModel.state.value.problem)
            // What the page is asked for next doesn't take that away.
            fake.sessionAnswers += inFront("other-2", revision = 3, saved = true)
            viewModel.send(SET.copy(itemID = "item-2", setID = "other-1"))
            runCurrent()
            assertEquals(true, model.problem.value?.inTheSession)
        }

    /** The amount is blank, so a rating asks how far they got: the piece is in front, and the dock says so. */
    @Test
    fun aCardioPieceSentAgainFromItsPageThatAsksHowFarIsntToldOf() =
        runTest {
            val model = model()
            val rate = SessionRequest.of(SessionActions.CARDIO_RATE, itemID = "item", setID = "set-1", rating = "green")
            val viewModel = failedOnItsPage(model, rate)
            fake.sessionAnswers += inFront("set-1", revision = 2, saved = false, stage = CardioStage.HowFar)
            viewModel.retry()
            runCurrent()
            assertNull(model.problem.value)
            assertNull(viewModel.state.value.problem)
        }

    /** Its Save is out once more as they swipe the sheet away: they take it to be in, and it can't be sent after that. */
    @Test
    fun aCorrectionSwipedAwayWhileTryAgainIsOutIsSaid() =
        runTest {
            val model = model()
            val viewModel = correcting(BridgeResult.Failed(BridgeProblem.Storage), model = model)
            model.sessionShows(true)
            viewModel.send(save)
            runCurrent()
            val gate = tryingAgain(viewModel, BridgeResult.Failed(BridgeProblem.Storage))
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            viewModel.send(cancel)
            gate.complete(Unit)
            advanceUntilIdle()
            assertEquals(true, model.problem.value?.inTheSession)
            assertNull(viewModel.state.value.problem)
        }

    /** Swift won't have a number in it, which only the sheet would have said, and that's gone. */
    @Test
    fun aSaveThatsRefusedUnderACancelIsSaid() =
        runTest {
            val model = model()
            val viewModel =
                correcting(
                    LiveFixtures.ok(LiveFixtures.correctionScreen("set").copy(saved = false)),
                    LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2)),
                    model = model,
                )
            model.sessionShows(true)
            viewModel.send(save)
            viewModel.send(cancel)
            advanceUntilIdle()
            assertEquals(true, model.problem.value?.inTheSession)
            assertNull(viewModel.state.value.problem)
        }

    /** With the sheet still up it says so itself. */
    @Test
    fun aSaveThatsRefusedOnItsSheetIsntToldOf() =
        runTest {
            val model = model()
            val viewModel = correcting(BridgeResult.Failed(BridgeProblem.Storage), model = model)
            model.sessionShows(true)
            viewModel.send(save)
            runCurrent()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.correctionScreen("set").copy(saved = false))
            viewModel.retry()
            advanceUntilIdle()
            assertNull(model.problem.value)
            assertNull(viewModel.state.value.problem)
        }

    /** What failed can't be sent, and the page opened again has nothing on it: its button reads the page. */
    @Test
    fun aPageThatCouldntBeReadIsReadAgainWhateverCantBeSent() =
        runTest {
            for (problem in listOf(BridgeProblem.NewerData, BridgeProblem.InvalidInput)) {
                fake.sessionAnswers.clear()
                fake.sessionCalls.clear()
                val model = model()
                fake.statusAnswers += readyStatus()
                fake.sessionAnswers += inFront("set-1")
                fake.sessionAnswers += BridgeResult.Failed(problem)
                model.sessionShows(true)
                val (page, first) = paged(model)
                runCurrent()
                first.send(SET)
                runCurrent()
                page.clear()
                fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
                val next = viewModel(model)
                runCurrent()
                assertNull(next.state.value.screen)
                fake.sessionAnswers += inFront("set-1", revision = 2)
                next.retry()
                runCurrent()
                assertNotNull(next.state.value.screen, "$problem")
                assertEquals(1, fake.sessionCalls.count { it.action == SessionActions.LOG }, "$problem")
                assertEquals(problem, next.state.value.problem, "Which there's now only to dismiss")
            }
        }

    /**
     * A set, the finish and the same set again, all before the [first] answer. What's sent after that gets [then]. Before it comes they
     * can do [more], or leave the page.
     */
    private fun TestScope.tappedAgainBehindAFinish(
        model: LiftAppModel,
        vararg then: BridgeResult<LiveSessionScreen>,
        first: BridgeResult<LiveSessionScreen> = BridgeResult.Failed(BridgeProblem.Storage),
        more: SessionRequest? = null,
        leaves: Boolean = false,
    ): LiveSessionViewModel {
        fake.statusAnswers += readyStatus()
        fake.sessionAnswers += inFront("set-1")
        model.sessionShows(true)
        val (page, viewModel) = paged(model)
        runCurrent()
        val gate = CompletableDeferred<Unit>().also { fake.sessionHold = it }
        fake.sessionAnswers += first
        fake.sessionAnswers += then
        viewModel.send(SET)
        runCurrent()
        viewModel.finish(3, 3, emptyList())
        viewModel.send(SET)
        more?.let(viewModel::send)
        if (leaves) {
            model.sessionShows(false)
            page.clear()
        }
        gate.complete(Unit)
        advanceUntilIdle()
        return viewModel
    }

    /** Tapped again it's the same set, and it has yet to be answered. The finish goes behind it, once. */
    @Test
    fun aFinishBehindASetTappedAgainIsntSentWithoutIt() =
        runTest {
            val model = model()
            fake.finishAnswers += finished()
            val viewModel = tappedAgainBehindAFinish(model, saved(revision = 2))
            assertEquals(listOf("session:log", "session:log", "finish"), loggedAndFinished())
            assertEquals(Ended.Summary("session-1"), viewModel.state.value.ended)
            assertNull(model.problem.value)
        }

    /** The set isn't in the second time either: the two are said together, and go together. */
    @Test
    fun aFinishBehindASetThatFailedTwiceIsSaidWithIt() =
        runTest {
            val model = model()
            val viewModel = tappedAgainBehindAFinish(model, BridgeResult.Failed(BridgeProblem.Storage))
            assertEquals(emptyList(), fake.finishCalls)
            assertEquals(false, viewModel.state.value.finishing)
            assertEquals(true, viewModel.state.value.unsaved)
            assertNull(model.problem.value)
            fake.sessionAnswers += saved(revision = 2)
            fake.finishAnswers += finished()
            viewModel.retry()
            advanceUntilIdle()
            assertEquals(Ended.Summary("session-1"), viewModel.state.value.ended)
        }

    /** The set is in and the finish isn't: with nothing said, they'd take the session to be over. */
    @Test
    fun aFinishThatFailsBehindASetTappedAgainIsSaid() =
        runTest {
            val model = model()
            fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            val viewModel = tappedAgainBehindAFinish(model, saved(revision = 2))
            assertEquals(1, fake.finishCalls.size)
            assertEquals(false, viewModel.state.value.finishing)
            assertEquals(true, viewModel.state.value.unsaved)
        }

    /** Back is quicker than Swift: the finish goes all the same, once the set is in. */
    @Test
    fun aFinishBehindASetTappedAgainOutlivesItsPage() =
        runTest {
            val model = model()
            fake.finishAnswers += finished()
            val _ = tappedAgainBehindAFinish(model, saved(revision = 2), leaves = true)
            assertEquals(listOf("session:log", "session:log", "finish"), loggedAndFinished())
            assertEquals(listOf(SessionNews.Over(Ended.Summary("session-1"))), model.sessionNews.value)
            assertNull(model.problem.value)
        }

    /** The root has the two to say, and Try again there sends the two. */
    @Test
    fun aFinishBehindASetThatFailedTwiceIsSaidWithItOnceThePageIsLeft() =
        runTest {
            val model = model()
            val _ = tappedAgainBehindAFinish(model, BridgeResult.Failed(BridgeProblem.Storage), leaves = true)
            assertEquals(emptyList(), fake.finishCalls)
            assertEquals(true, model.problem.value?.write)
            fake.sessionAnswers += saved(revision = 2)
            fake.finishAnswers += finished()
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(List(3) { "session:log" } + "finish", loggedAndFinished())
            assertEquals(listOf(SessionNews.Over(Ended.Summary("session-1"))), model.sessionNews.value)
        }

    /** They've gone on to another exercise: Try again is for the set, and the session stays open. */
    @Test
    fun aFinishBehindASetTappedAgainIsLetGoOfAsTheyGoOn() =
        runTest {
            val model = model()
            val failed = BridgeResult.Failed(BridgeProblem.Storage)
            val another = SessionRequest.of(SessionActions.DO_NOW, itemID = "item-2")
            val viewModel = tappedAgainBehindAFinish(model, failed, inFront("set-1"), more = another)
            assertEquals(true, viewModel.state.value.unsaved)
            assertEquals(false, viewModel.state.value.finishing)
            fake.sessionAnswers += saved(revision = 3)
            viewModel.retry()
            advanceUntilIdle()
            assertEquals(List(3) { "session:log" }, loggedAndFinished())
            assertEquals(false, viewModel.state.value.unsaved)
            assertNull(viewModel.state.value.ended)
        }

    /** The first tap had put the set in. The second of them mustn't leave the finish that failed with nobody to say it. */
    @Test
    fun aFinishThatFailsAfterASetThatWasInAtTheFirstTapIsSaid() =
        runTest {
            val model = model()
            fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            val viewModel = tappedAgainBehindAFinish(model, saved(revision = 3), first = saved(revision = 2))
            assertEquals(1, fake.finishCalls.size)
            assertEquals(true, viewModel.state.value.unsaved)
            assertEquals(true, viewModel.state.value.canTryAgain)
            fake.finishAnswers += finished()
            viewModel.retry()
            advanceUntilIdle()
            assertEquals(Ended.Summary("session-1"), viewModel.state.value.ended)
        }

    /** They've thought better of it: the end they asked for last is the one there is. */
    @Test
    fun aDiscardAfterASetTappedAgainIsTheOnlyEnd() =
        runTest {
            val model = model()
            val over = LiveFixtures.ok(LiveFixtures.noSession(revision = 3))
            val viewModel = tappedAgainBehindAFinish(model, saved(revision = 2), over, more = DISCARD)
            assertEquals(emptyList(), fake.finishCalls)
            assertEquals(1, ends())
            assertEquals(Ended.Gone, viewModel.state.value.ended)
            assertNull(model.problem.value)
        }

    /**
     * Its sheet goes while Try again is still at the set before it, which fails again. Opened anew the correction has other numbers, and
     * nobody has tapped Save on those.
     */
    @Test
    fun aSaveThatTryAgainDidntGetToGoesWithItsSheet() =
        runTest {
            val model = model()
            val failed = BridgeResult.Failed(BridgeProblem.Storage)
            val viewModel = correcting(failed, failed, model = model)
            model.sessionShows(true)
            viewModel.send(SET)
            viewModel.send(save)
            runCurrent()
            val gate = tryingAgain(viewModel, failed)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            viewModel.send(cancel)
            gate.complete(Unit)
            advanceUntilIdle()
            assertEquals(true, model.problem.value?.inTheSession, "It isn't in, and only they can see to that")
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.correctionScreen("set"))
            viewModel.send(open)
            fake.sessionAnswers += saved(revision = 3)
            viewModel.retry()
            advanceUntilIdle()
            assertEquals(1, fake.sessionCalls.count { it.action == SessionActions.EDIT_SAVE })
        }

    /** Swift had thrown it away the first time, and leaves the one that's running since alone: the old one is over, and that's all. */
    @Test
    fun aDiscardThatFindsAnotherSessionIsOver() =
        runTest {
            val (model, _) = endFailed(leaves = true, finishes = false)
            val other = LiveFixtures.loggerScreen(revision = 5)
            fake.sessionAnswers += LiveFixtures.ok(other.copy(live = other.live?.copy(id = "session-2")))
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(
                List(2) { DISCARD },
                fake.sessionCalls.untimed().filter { it.action == SessionActions.DISCARD },
            )
            assertNull(model.problem.value)
            assertEquals(emptyList(), model.sessionNews.value)
        }

    /** A session started from Today, whose page they haven't opened: the last one's Discard, sent now, would throw that away. */
    @Test
    fun aNewSessionLetsGoOfTheLastOnesDiscard() =
        runTest {
            val (model, _) = endFailed(leaves = true, finishes = false)
            assertEquals(true, model.problem.value?.write)
            val other = LiveFixtures.loggerScreen(revision = 5)
            fake.sessionAnswers += LiveFixtures.ok(other.copy(live = other.live?.copy(id = "session-2")))
            model.session(SessionRequest.of(SessionActions.START))
            assertNull(model.problem.value)
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(1, ends())
        }

    /** Logged again by hand, it's that one that counts, and it's in. */
    @Test
    fun theSameSetTappedAgainTakesItsPlace() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.sessionAnswers += saved(revision = 2)
            val model = model()
            val viewModel = viewModel(model)
            runCurrent()
            viewModel.send(SET)
            runCurrent()
            assertEquals(true, model.problem.value?.write)
            viewModel.send(SET)
            runCurrent()
            assertNull(model.problem.value)
            assertNull(viewModel.state.value.problem)
        }

    /** They closed the correction it was for, so there's nothing left to save and nothing for a finish to wait for. */
    @Test
    fun aCancelledCorrectionHoldsNothingBack() =
        runTest {
            val model = model()
            val viewModel = correcting(BridgeResult.Failed(BridgeProblem.Storage), model = model)
            viewModel.send(save)
            runCurrent()
            assertEquals(true, viewModel.state.value.unsaved)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            fake.finishAnswers += finished()
            viewModel.send(cancel)
            runCurrent()
            viewModel.finish(3, 3, emptyList())
            runCurrent()
            assertEquals(1, fake.finishCalls.size)
            assertEquals(Ended.Summary("session-1"), viewModel.state.value.ended)
            assertNull(model.problem.value)
        }

    /** Swiped away while its Save was out, they take it to be in. It can't be sent again, with the correction closed. */
    @Test
    fun aSaveThatFailsUnderACancelIsSaidWithoutTryAgain() =
        runTest {
            val model = model()
            val viewModel =
                correcting(
                    BridgeResult.Failed(BridgeProblem.Storage),
                    LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2)),
                    model = model,
                )
            model.sessionShows(true)
            viewModel.send(save)
            viewModel.send(cancel)
            runCurrent()
            assertEquals(true, model.problem.value?.inTheSession)
            assertNull(viewModel.state.value.problem)
            model.dismiss()
            assertNull(model.problem.value)
        }

    /** A set that failed, on a page left and opened again: one message for it and the finish, and both go. */
    @Test
    fun aFinishOnTheNextPageIsSaidOnceWithTheSetBeforeIt() =
        runTest {
            val model = model()
            setFailedWithoutItsPage(model)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            model.sessionShows(true)
            val next = viewModel(model)
            runCurrent()
            assertNull(model.problem.value)
            assertEquals(true, next.state.value.unsaved)
            fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            next.finish(3, 3, emptyList())
            runCurrent()
            assertNull(model.problem.value)
            // The exercise's page over it, and the root's button.
            model.sessionShows(false)
            fake.log.clear()
            fake.sessionAnswers += saved(revision = 2)
            fake.finishAnswers += finished()
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(listOf("session:log", "finish"), loggedAndFinished())
            assertEquals(listOf(SessionNews.Over(Ended.Summary("session-1"))), model.sessionNews.value)
        }

    /** Another session has other sets: Try again would send this one's to nobody. It's only said then. */
    @Test
    fun withAnotherSessionTheLastOnesCantBeSentAgain() =
        runTest {
            val model = model()
            setFailedWithoutItsPage(model)
            assertNotNull(model.problem.value)
            val other = LiveFixtures.loggerScreen(revision = 5)
            fake.sessionAnswers += LiveFixtures.ok(other.copy(live = other.live?.copy(id = "session-2")))
            viewModel(model)
            runCurrent()
            assertEquals(true to false, model.problem.value?.run { write to canTryAgain })
        }

    private fun finished() = BridgeResult.Ok(FinishResult(LiveFixtures.status(revision = 9), "session-1"))

    private fun loggedAndFinished() = fake.log.filter { it == "finish" || it == "session:log" }

    /** A set and then the finish, tapped before the set was answered, which failed. Both are said, by the root or, with [onItsPage], there. */
    private fun TestScope.setFailedWithAFinishBehindIt(
        model: LiftAppModel,
        onItsPage: Boolean = false,
    ): LiveSessionViewModel {
        fake.yieldInSession = true
        fake.statusAnswers += readyStatus()
        fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
        fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
        model.sessionShows(onItsPage)
        val (page, viewModel) = paged(model)
        advanceUntilIdle()
        viewModel.send(SET)
        viewModel.finish(3, 3, emptyList())
        if (!onItsPage) page.clear()
        advanceUntilIdle()
        return viewModel
    }

    /** The session would be recorded without the set, and nobody told. It's still there to go back to. */
    @Test
    fun aFinishBehindASetThatFailedIsntSent() =
        runTest {
            val model = model()
            setFailedWithAFinishBehindIt(model)
            assertEquals(listOf("session:log"), loggedAndFinished())
            assertEquals(true, model.problem.value?.write)
            // Dismiss lets go of both.
            model.dismiss()
            assertNull(model.problem.value)
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(listOf("session:log"), loggedAndFinished())
            assertTrue(model.sessionNews.value.none { it is SessionNews.Over })
        }

    /** The page says it once, and its Finish can be tapped again: the person knows by then. */
    @Test
    fun aFinishHeldBackOnItsPageIsSaidThere() =
        runTest {
            val model = model()
            val viewModel = setFailedWithAFinishBehindIt(model, onItsPage = true)
            assertEquals(listOf("session:log"), loggedAndFinished())
            assertEquals(BridgeProblem.Storage, viewModel.state.value.problem)
            assertEquals(false, viewModel.state.value.finishing)
            assertNull(model.problem.value)
            fake.finishAnswers += finished()
            viewModel.finish(3, 3, emptyList())
            advanceUntilIdle()
            assertEquals(listOf("session:log", "finish"), loggedAndFinished())
        }

    /** The set first and then the finish, though both were sent once the page had gone. */
    @Test
    fun whatFailedWithItsPageGoneIsSentAgainInOrder() =
        runTest {
            val model = model()
            setFailedWithAFinishBehindIt(model)
            fake.log.clear()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2, saved = true))
            fake.finishAnswers += finished()
            val held = CompletableDeferred<Unit>().also { fake.sessionHold = it }
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(listOf("session:log"), loggedAndFinished())
            held.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf("session:log", "finish"), loggedAndFinished())
            assertEquals(listOf(SessionNews.Over(Ended.Summary("session-1"))), model.sessionNews.value)
        }

    /** Both are said again, and the next time the set can be in. */
    @Test
    fun tryAgainStopsAtTheSetThatFailsAgain() =
        runTest {
            val model = model()
            setFailedWithAFinishBehindIt(model)
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.log.clear()
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(listOf("session:log"), loggedAndFinished())
            assertEquals(true, model.problem.value?.write)

            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2, saved = true))
            fake.finishAnswers += finished()
            fake.log.clear()
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(listOf("session:log", "finish"), loggedAndFinished())
        }

    /** A finish meant as it was tapped, on the page opened after the set's. That failed too, and then the set could still be saved. */
    @Test
    fun tryAgainStopsAtTheSetOfThePageBefore() =
        runTest {
            fake.yieldInSession = true
            val model = model()
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            val (before, first) = paged(model)
            advanceUntilIdle()
            first.send(SET)
            before.clear()
            advanceUntilIdle()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            val (page, next) = paged(model)
            advanceUntilIdle()
            next.finish(3, 3, emptyList())
            page.clear()
            advanceUntilIdle()
            assertEquals(listOf("session:log", "finish"), loggedAndFinished())

            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.log.clear()
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(listOf("session:log"), loggedAndFinished())
        }

    /** Let go of while the set is out again: the finish still waits, so it's never sent. */
    @Test
    fun aFinishLetGoOfBeforeItsTurnIsntSent() =
        runTest {
            val model = model()
            setFailedWithAFinishBehindIt(model)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2, saved = true))
            fake.log.clear()
            val held = CompletableDeferred<Unit>().also { fake.sessionHold = it }
            model.tryAgain()
            advanceUntilIdle()
            model.dismiss()
            held.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf("session:log"), loggedAndFinished())
            assertEquals(emptyList(), model.sessionNews.value)
        }

    /** Swift answers it all the same: the set isn't in front any more, a number was refused, or Missed asks how many. */
    @Test
    fun aSetSentAgainThatStillIsntInIsStillSaid() =
        runTest {
            val model = model()
            setFailedWithAFinishBehindIt(model)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2, saved = false))
            fake.log.clear()
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(listOf("session:log"), loggedAndFinished(), "Nor does the finish go without it")
            model.sessionShows(true)
            assertEquals(true, model.problem.value?.inTheSession, "The page has no words for it")
            // There's nothing more to try from here, and in the session there is.
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(listOf("session:log"), loggedAndFinished())
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            fake.finishAnswers += finished()
            val next = viewModel(model)
            advanceUntilIdle()
            next.finish(3, 3, emptyList())
            advanceUntilIdle()
            assertEquals(listOf("session:log", "finish"), loggedAndFinished())
        }

    /** The first time, the page shows why: that's no failure. */
    @Test
    fun aSetThatAsksHowManyIsntSaidToHaveFailed() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(saved = false))
            val model = model()
            val viewModel = viewModel(model)
            runCurrent()
            viewModel.send(SET)
            runCurrent()
            assertEquals(emptyList(), model.sessionNews.value)
            assertNull(viewModel.state.value.problem)
        }

    /** Missed asks how many, and the finish was tapped before it could: the session would be recorded without the set. */
    @Test
    fun aFinishBehindASetThatIsntInYetIsntSent() =
        runTest {
            fake.yieldInSession = true
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(saved = false))
            fake.finishAnswers += finished()
            val model = model()
            model.sessionShows(true)
            val viewModel = viewModel(model)
            advanceUntilIdle()
            viewModel.send(SET)
            viewModel.finish(3, 3, emptyList())
            advanceUntilIdle()
            assertEquals(listOf("session:log"), loggedAndFinished())
            assertEquals(false, viewModel.state.value.finishing)
            assertEquals(true, model.problem.value?.inTheSession)
            // Now they know, and go without it.
            viewModel.finish(3, 3, emptyList())
            advanceUntilIdle()
            assertEquals(listOf("session:log", "finish"), loggedAndFinished())
        }

    /** They saw what it asked, and closed it. */
    @Test
    fun aFinishTappedOnceThePageAsksHowManyGoes() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(saved = false))
            fake.finishAnswers += finished()
            val viewModel = viewModel()
            runCurrent()
            viewModel.send(SET)
            runCurrent()
            viewModel.finish(3, 3, emptyList())
            runCurrent()
            assertEquals(listOf("session:log", "finish"), loggedAndFinished())
        }

    /** The next answer doesn't take the page's message away. So whoever finishes has read it, and goes without the set. */
    @Test
    fun aFinishTappedAWhileAfterTheSetFailedGoes() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            fake.finishAnswers += finished()
            val viewModel = viewModel()
            runCurrent()
            viewModel.send(SET)
            runCurrent()
            viewModel.send(SessionRequest.of(SessionActions.LOAD, step = 1))
            runCurrent()
            assertEquals(true, viewModel.state.value.unsaved)
            viewModel.finish(3, 3, emptyList())
            runCurrent()
            assertEquals(listOf("session:log", "finish"), loggedAndFinished())
        }

    /** The second in would pass the first by, and that would never be said again. */
    @Test
    fun tryAgainStopsAtTheFirstOfTwoSets() =
        runTest {
            fake.yieldInSession = true
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += List(3) { BridgeResult.Failed(BridgeProblem.Storage) }
            val model = model()
            val (page, viewModel) = paged(model)
            advanceUntilIdle()
            viewModel.send(SET)
            viewModel.send(NEXT_SET)
            page.clear()
            advanceUntilIdle()
            fake.sessionCalls.clear()
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(listOf(SET), fake.sessionCalls.untimed())

            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2, saved = true))
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 3, saved = true))
            fake.sessionCalls.clear()
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(listOf(SET, NEXT_SET), fake.sessionCalls.untimed())
            assertNull(model.problem.value)
        }

    /** Then the set is over with, and only the finish is still to be made. */
    @Test
    fun theSetGetsInAndTheFinishFails() =
        runTest {
            val model = model()
            setFailedWithAFinishBehindIt(model)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2, saved = true))
            fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.log.clear()
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(listOf("session:log", "finish"), loggedAndFinished())
            assertEquals(true, model.problem.value?.write)
            assertEquals(false, model.problem.value?.inTheSession)

            fake.finishAnswers += finished()
            fake.log.clear()
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(listOf("finish"), loggedAndFinished())
            assertNull(model.problem.value)
        }

    /** As the root's does, and not only a read that takes the message away. */
    @Test
    fun thePagesTryAgainSendsTheSet() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2, saved = true))
            val viewModel = viewModel()
            runCurrent()
            viewModel.send(SET)
            runCurrent()
            viewModel.retry()
            viewModel.retry()
            runCurrent()
            assertEquals(List(2) { SET }, fake.sessionCalls.untimed().filter { it.action == SessionActions.LOG })
            assertEquals(1, shows())
            assertNull(viewModel.state.value.problem)
        }

    /** The words go with what the button does: "That wasn't saved." sends, and "Couldn't reach your session." reads. */
    @Test
    fun thePageTellsWhatWasntSavedFromWhatWasntRead() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += List(3) { BridgeResult.Failed(BridgeProblem.Storage) }
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            val viewModel = viewModel()
            runCurrent()
            viewModel.send(SessionRequest.of(SessionActions.LOAD, step = 1))
            runCurrent()
            assertEquals(false, viewModel.state.value.unsaved)
            viewModel.send(SET)
            runCurrent()
            assertEquals(true, viewModel.state.value.unsaved)
            viewModel.send(SessionRequest.of(SessionActions.LOAD, step = 1))
            runCurrent()
            assertEquals(true, viewModel.state.value.unsaved, "The set still isn't in")
            viewModel.send(SessionRequest.of(SessionActions.SHOW))
            runCurrent()
            assertEquals(true, viewModel.state.value.unsaved, "Nor does a read put it in")
            fake.sessionAnswers += saved(revision = 2)
            viewModel.send(SET)
            runCurrent()
            assertEquals(false, viewModel.state.value.unsaved)
            assertNull(viewModel.state.value.problem)
        }

    /** The page shows what it asks by then, and "Check the session." is for whoever isn't there. */
    @Test
    fun aSetSentAgainFromItsPageThatAsksHowManyIsntToldOf() =
        runTest {
            val model = model()
            val viewModel = failedOnItsPage(model)
            fake.sessionAnswers += inFront("set-1", saved = false, asksMissed = true)
            viewModel.retry()
            runCurrent()
            assertEquals(2, fake.sessionCalls.count { it.action == SessionActions.LOG })
            assertNull(model.problem.value)
            assertNull(viewModel.state.value.problem)
        }

    /** What they went on from isn't thrown away with the set they went on to. */
    @Test
    fun thePagesTryAgainLeavesADiscardTheyWentOnFrom() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += List(2) { BridgeResult.Failed(BridgeProblem.Storage) }
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2, saved = true))
            val viewModel = viewModel()
            runCurrent()
            viewModel.send(DISCARD)
            runCurrent()
            viewModel.send(SET)
            runCurrent()
            fake.sessionCalls.clear()
            viewModel.retry()
            runCurrent()
            assertEquals(listOf(SET), fake.sessionCalls.untimed())
        }

    /** The set first and then the finish, as at the root. */
    @Test
    fun thePagesTryAgainSendsTheFinishBehindItsSet() =
        runTest {
            val model = model()
            val viewModel = setFailedWithAFinishBehindIt(model, onItsPage = true)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2, saved = true))
            fake.finishAnswers += finished()
            fake.log.clear()
            viewModel.retry()
            advanceUntilIdle()
            assertEquals(listOf("session:log", "finish"), loggedAndFinished())
            assertEquals(Ended.Summary("session-1"), viewModel.state.value.ended)
        }

    /** What only reads is for the page, and nobody sees that any more. */
    @Test
    fun aPageThatsGoneAsksForNothing() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            val (page, viewModel) = paged(model())
            runCurrent()
            val gate = CompletableDeferred<Unit>().also { fake.sessionHold = it }
            viewModel.send(SessionRequest.of(SessionActions.LOG))
            viewModel.look("item-2")
            viewModel.retry()
            runCurrent()
            page.clear()
            gate.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf(SessionActions.SHOW, SessionActions.LOG), fake.sessionCalls.map { it.action })
        }

    @Test
    fun anAnswerThatMovesOnCancelsTheWait() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.restScreen(endsAtMillis = START + 90_000))
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            val viewModel = viewModel()
            runCurrent()
            viewModel.send(SessionRequest.of(SessionActions.REST_SKIP))
            runCurrent()
            val before = shows()
            advanceTimeBy(200_000)
            runCurrent()
            assertEquals(before, shows())
        }

    @Test
    fun itSkipsAPullForTheRevisionItsOwnAnswerCarried() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 5))
            val viewModel = viewModel()
            advanceUntilIdle()
            // The model's status moved to revision 5 through this ViewModel's own answer: no show is sent for it.
            assertEquals(1, fake.sessionCalls.size)
            assertEquals(
                5L,
                viewModel.state.value.screen
                    ?.status
                    ?.revision,
            )
        }

    @Test
    fun aStatusMovedByAnotherAsksAgain() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 1))
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 7))
            val model = model()
            val viewModel = viewModel(model)
            advanceUntilIdle()
            fake.statusAnswers += BridgeResult.Ok(LiveFixtures.status(revision = 7))
            model.refresh()
            advanceUntilIdle()
            assertEquals(2, fake.sessionCalls.size)
            assertEquals(
                7L,
                viewModel.state.value.screen
                    ?.status
                    ?.revision,
            )
        }

    @Test
    fun aRunOfRequestsPullsNothingForRevisionsItMade() =
        runTest {
            fake.yieldInSession = true
            fake.statusAnswers += readyStatus()
            for (revision in 1L..4L) {
                fake.sessionAnswers +=
                    LiveFixtures.ok(LiveFixtures.loggerScreen(revision = revision))
            }
            val viewModel = viewModel()
            runCurrent()
            // Each answer moves the model's status, and the collector runs between them: revision 2's Moved is queued before
            // revision 3 is answered, and must not pull when it is reached.
            viewModel.send(SessionRequest.of(SessionActions.LOAD, step = 1))
            viewModel.send(SessionRequest.of(SessionActions.LOAD, step = 1))
            viewModel.send(SessionRequest.of(SessionActions.REPS, step = 1))
            advanceUntilIdle()
            assertEquals(1, shows())
            assertEquals(4, fake.sessionCalls.size)
            assertEquals(
                4L,
                viewModel.state.value.screen
                    ?.status
                    ?.revision,
            )
        }

    @Test
    fun aRevisionItDidNotMakeStillPullsAmongItsOwn() =
        runTest {
            fake.yieldInSession = true
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 1))
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2))
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 9))
            val model = model()
            val viewModel = viewModel(model)
            runCurrent()
            viewModel.send(SessionRequest.of(SessionActions.LOAD, step = 1))
            advanceUntilIdle()
            assertEquals(1, shows())
            fake.statusAnswers += BridgeResult.Ok(LiveFixtures.status(revision = 9))
            model.refresh()
            advanceUntilIdle()
            assertEquals(2, shows())
            assertEquals(
                9L,
                viewModel.state.value.screen
                    ?.status
                    ?.revision,
            )
        }

    @Test
    fun swapOptionsAreAskedInTheirTurn() =
        runTest {
            fake.statusAnswers += readyStatus()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.swapAnswers += BridgeResult.Ok(SwapScreen(listOf(SwapOption("e1", "Row", null))))
            val viewModel = viewModel()
            runCurrent()
            var answer: BridgeResult<SwapScreen>? = null
            val job = launch { answer = viewModel.swapOptions("item-1", "row") }
            advanceUntilIdle()
            job.join()
            assertEquals(SwapRequest("item-1", "row"), fake.swapCalls.single())
            assertEquals(
                "Row",
                (answer as BridgeResult.Ok)
                    .value.options
                    .single()
                    .name,
            )
        }
}

private val DISCARD = SessionRequest.of(SessionActions.DISCARD, sessionID = "session-1")
private val SET = SessionRequest.of(SessionActions.LOG, itemID = "item-1", setID = "set-1", rating = "green")
private val NEXT_SET = SessionRequest.of(SessionActions.LOG, itemID = "item-1", setID = "set-2", rating = "green")

/** Without when each was tapped, for what's sent and not when. */
private fun List<SessionRequest>.untimed() = map { it.copy(tappedMillis = null) }
