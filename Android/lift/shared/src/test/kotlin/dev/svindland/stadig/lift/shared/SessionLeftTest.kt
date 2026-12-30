package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModelStore
import dev.svindland.stadig.lift.shared.LiveFixtures.START
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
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
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * What waits for Try again when the session it's of has been left for six hours, which is when Swift closes it: overnight with the app kept
 * by Android, or as the phone's clock is set forward. By when it was tapped it's from inside those hours, so it goes in ahead of whatever
 * call would close the session, and where it can't, they're told.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class SessionLeftTest {
    private val fake = FakeLiftAppBridge()
    private val dispatcher = StandardTestDispatcher()

    /** How far the phone's clock is past [START]. The time the coroutines go by stands still. */
    private var passed = 0L

    /** When what waits was tapped. */
    private var tapped = 0L

    /** What the status says. */
    private var revision = 1L

    @BeforeTest
    fun setMain() = Dispatchers.setMain(dispatcher)

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun TestScope.now() = START + testScheduler.currentTime + passed

    private fun TestScope.model() =
        LiftAppModel(
            fake,
            { now() },
            MutableStateFlow("Europe/Oslo"),
            {},
            CoroutineScope(dispatcher),
            FakeRestAlarm(),
            { true },
        )

    /** A session on its page with [sent] waiting for Try again, and then [hours] without a tap. The page has gone when it [leaves]. */
    private fun TestScope.waits(
        sent: SessionRequest? = SET,
        hours: Int = 7,
        leaves: Boolean = false,
    ): Pair<LiftAppModel, LiveSessionViewModel> {
        fake.log.clear()
        fake.sessionCalls.clear()
        fake.finishCalls.clear()
        passed = 0
        revision = 1
        fake.statusOf = {
            fake.log += "status"
            LiveFixtures.status(revision)
        }
        fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
        val model = model()
        model.sessionShows(true)
        val page = ViewModelStore()
        val viewModel = LiveSessionViewModel(model, SavedStateHandle(), { now() }, { testScheduler.currentTime })
        page.put("session", viewModel)
        runCurrent()
        tapped = now()
        if (sent == null) {
            fake.finishAnswers += failed
            viewModel.finish(energy = 3, soreness = 3, joints = emptyList())
        } else {
            fake.sessionAnswers += failed
            viewModel.send(sent)
        }
        runCurrent()
        assertEquals(true, viewModel.state.value.canTryAgain)
        model.sessionShows(false)
        if (leaves) page.clear()
        fake.log.clear()
        passed = hours * HOUR
        return model to viewModel
    }

    private val failed = BridgeResult.Failed(BridgeProblem.Storage)

    private fun saved() = LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 2, saved = true))

    /** The set is in front still, and Swift has something to ask of it first. */
    private val asked =
        LiveFixtures.screen(
            LiveFixtures.live(LiveFixtures.dock(DockKind.Logger, logger = LiveFixtures.logger("set-1", "item-1"))),
            saved = false,
        )

    /** Swift has closed the session, and what was sent isn't in it. */
    private fun over(live: LiveView? = null) =
        LiveFixtures.ok(
            LiveFixtures.screen(live, LiveFixtures.status(revision = 3), ended = "session-1", saved = false),
        )

    /** The app comes back, or the clock goes on with it open, and [first] is what's asked of Swift then. */
    private fun TestScope.goesOn(
        model: LiftAppModel,
        first: String,
    ) {
        when (first) {
            "today" -> {
                launch { model.today(null) }
            }

            "liveBar" -> {
                launch { model.liveBar() }
            }

            "clock" -> {
                val clock = launch { model.followTheClock() }
                testScheduler.advanceTimeBy(60_000)
                runCurrent()
                clock.cancel()
            }

            else -> {
                model.refresh()
            }
        }
        runCurrent()
    }

    @Test
    fun whatWaitsGoesInAheadOfWhateverWouldCloseItsSession() =
        runTest {
            for (leaves in listOf(false, true)) {
                for (first in listOf("status", "clock", "today", "liveBar")) {
                    val (model, _) = waits(leaves = leaves)
                    fake.todayAnswers += failed
                    fake.liveBarAnswers += failed
                    fake.sessionAnswers += saved()
                    goesOn(model, first)
                    val asked = if (first == "clock") "status" else first
                    assertEquals(listOf("session:log", asked), fake.log.take(2), "$first, the page left: $leaves")
                    assertEquals(
                        List(2) { tapped },
                        fake.sessionCalls.filter { it.action == SessionActions.LOG }.map { it.tappedMillis },
                    )
                    assertNull(model.problem.value?.takeIf { it.write }, "$first, the page left: $leaves")
                    fake.todayAnswers.clear()
                    fake.liveBarAnswers.clear()
                }
            }
        }

    /** Nothing closes the session yet, and Try again is there to be tapped. */
    @Test
    fun insideTheSixHoursNothingIsSentByItself() =
        runTest {
            val (model, _) = waits(hours = 5)
            model.refresh()
            runCurrent()
            assertEquals(listOf("status"), fake.log)
            assertEquals(true, model.problem.value?.canTryAgain)
        }

    /** The session they threw away isn't to be kept after all, nor written to Health Connect. */
    @Test
    fun aDiscardThatWaitsGoesByItsOwnTapToo() =
        runTest {
            val (model, viewModel) = waits(DISCARD)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.noSession(revision = 2))
            revision = 2
            model.refresh()
            runCurrent()
            assertEquals(listOf("session:discard", "status"), fake.log)
            assertEquals(
                List(2) {
                    tapped
                },
                fake.sessionCalls.filter { it.action == SessionActions.DISCARD }.map { it.tappedMillis },
            )
            assertEquals(Ended.Gone, viewModel.state.value.ended)
            assertNull(model.problem.value)
        }

    /** Tapped again in place of Try again: they'd thrown it away the first time. */
    @Test
    fun aDiscardTappedAgainIsOfTheFirstTap() =
        runTest {
            val (_, viewModel) = waits(DISCARD, hours = 1)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.noSession())
            viewModel.send(DISCARD)
            runCurrent()
            assertEquals(
                List(2) {
                    tapped
                },
                fake.sessionCalls.filter { it.action == SessionActions.DISCARD }.map { it.tappedMillis },
            )
        }

    @Test
    fun aFinishThatWaitsGoesAheadOfTheRest() =
        runTest {
            val (model, viewModel) = waits(sent = null)
            fake.finishAnswers += BridgeResult.Ok(FinishResult(LiveFixtures.status(revision = 2), "session-1"))
            revision = 2
            model.refresh()
            runCurrent()
            assertEquals(listOf("finish", "status"), fake.log)
            assertEquals(List(2) { tapped }, fake.finishCalls.map { it.tappedMillis })
            assertEquals(Ended.Summary("session-1"), viewModel.state.value.ended)
            assertNull(model.problem.value)
        }

    /** It's sent once more ahead of anything else, and by its own tap too: Swift would close the session on the set behind it. */
    @Test
    fun aCancelThatFailedDoesntCloseTheSession() =
        runTest {
            val (model, viewModel) = waits(hours = 0)
            passed = 60_000
            val cancelled = now()
            fake.sessionAnswers += failed
            viewModel.send(SessionRequest.of(SessionActions.EDIT_CANCEL, itemID = "item-1", setID = "set-0"))
            runCurrent()
            passed = 7 * HOUR
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            fake.sessionAnswers += saved()
            revision = 2
            model.refresh()
            runCurrent()
            assertEquals(listOf("session:editCancel", "session:editCancel", "session:log", "status"), fake.log)
            assertEquals(
                listOf(cancelled, cancelled, tapped),
                fake.sessionCalls.takeLast(3).map { it.tappedMillis },
            )
            assertNull(model.problem.value)
        }

    /**
     * Swift asked how many reps they got, or wouldn't have a number. That one is said too for as long as it's open, and not once they've
     * closed the question or skipped the exercise.
     */
    @Test
    fun aTapTheyCalledOffIsNoNews() =
        runTest {
            val close = SessionRequest.of(SessionActions.MISSED_CLOSE, itemID = "item-1", setID = "set-1")
            val skip = SessionRequest.of(SessionActions.SKIP_ITEM, itemID = "item-1")
            for ((request, isCalledOff) in listOf(
                close to true,
                skip to true,
                close.copy(setID = "set-2") to false,
                skip.copy(itemID = "item-2") to false,
                SessionRequest.of(SessionActions.SHOW) to false,
            )) {
                val (model, viewModel) = waits(hours = 0)
                model.sessionShows(true)
                fake.sessionAnswers += LiveFixtures.ok(asked)
                viewModel.retry()
                runCurrent()
                assertNull(model.problem.value)
                assertNull(viewModel.state.value.problem)
                fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
                viewModel.send(request)
                runCurrent()
                model.sessionShows(false)
                passed = 7 * HOUR
                fake.sessionAnswers += over()
                viewModel.send(SessionRequest.of(SessionActions.SHOW))
                runCurrent()
                if (isCalledOff) {
                    assertNull(model.problem.value, "${request.action} ${request.itemID} ${request.setID}")
                } else {
                    assertIsSaidToBeLost(model)
                }
            }
        }

    /** A set that isn't in and waits for Try again is theirs still, whatever they do about the question that was asked on the way to it. */
    @Test
    fun aSetThatFailedIsntCalledOff() =
        runTest {
            for (action in listOf(SessionActions.MISSED_CLOSE, SessionActions.SKIP_ITEM)) {
                val (model, viewModel) = waits(hours = 0)
                fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
                viewModel.send(SessionRequest.of(action, itemID = "item-1", setID = "set-1"))
                runCurrent()
                assertEquals(true, model.problem.value?.canTryAgain, action)
            }
        }

    /** It couldn't be saved this time either, and Swift closed the session without it. */
    @Test
    fun aSetThatItsSessionWasClosedWithoutIsSaid() =
        runTest {
            val (model, viewModel) = waits()
            fake.sessionAnswers += failed
            model.refresh()
            runCurrent()
            assertEquals(true, model.problem.value?.canTryAgain)
            fake.sessionAnswers += over()
            viewModel.send(SessionRequest.of(SessionActions.SHOW))
            runCurrent()
            assertIsSaidToBeLost(model)
        }

    /** The clock is set forward by hand, and the first call after it is the tap itself. */
    @Test
    fun aSetTappedOnceItsSessionIsOverIsSaid() =
        runTest {
            for (request in listOf(
                SET,
                SET.copy(action = SessionActions.EDIT_SAVE),
                SET.copy(action = SessionActions.CARDIO_LOG),
            )) {
                val (model, viewModel) = waits(hours = 0)
                fake.sessionAnswers += saved()
                viewModel.retry()
                runCurrent()
                assertNull(model.problem.value)
                passed = 7 * HOUR
                fake.sessionAnswers += over()
                viewModel.send(request.copy(setID = "set-2"))
                runCurrent()
                assertEquals(Ended.Summary("session-1"), viewModel.state.value.ended)
                assertIsSaidToBeLost(model)
            }
        }

    /** The status that closed the session was read by the clock, with nobody tapping anything, and another session has begun since. */
    @Test
    fun aSetOfASessionBeforeThisOneIsSaid() =
        runTest {
            val (model, viewModel) = waits(hours = 1)
            fake.sessionAnswers += over(LiveFixtures.live(LiveFixtures.dock(DockKind.Logger), id = "session-2"))
            viewModel.retry()
            runCurrent()
            assertIsSaidToBeLost(model)
        }

    /** It's news until they've dismissed it, whatever they go on to. */
    @Test
    fun whatIsLostIsSaidThroughTheNextSession() =
        runTest {
            val (model, viewModel) = waits(hours = 1)
            fake.sessionAnswers += over()
            viewModel.retry()
            runCurrent()
            fake.sessionAnswers +=
                LiveFixtures.ok(
                    LiveFixtures.screen(LiveFixtures.live(LiveFixtures.dock(DockKind.Logger), id = "session-2")),
                )
            assertTrue(model.session(SessionRequest.of(SessionActions.START)) is BridgeResult.Ok)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.noSession(revision = 4))
            assertTrue(model.session(DISCARD.copy(sessionID = "session-2")) is BridgeResult.Ok)
            runCurrent()
            assertIsSaidToBeLost(model)
        }

    /** What they threw away themselves is no news. */
    @Test
    fun aDiscardSaysNothingOfWhatItThrowsAway() =
        runTest {
            val (model, viewModel) = waits(hours = 1)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.noSession())
            viewModel.send(DISCARD)
            runCurrent()
            assertEquals(Ended.Gone, viewModel.state.value.ended)
            assertNull(model.problem.value)
        }

    /** A swap's list is asked in the session's turn, which mustn't wait for itself. */
    @Test
    fun whatHasTheTurnWaitsForNothing() =
        runTest {
            val (_, viewModel) = waits()
            fake.sessionAnswers += failed
            fake.swapAnswers += BridgeResult.Ok(SwapScreen(emptyList()))
            val answer = async { viewModel.swapOptions("item-1", "") }
            runCurrent()
            assertTrue(answer.isCompleted, "${fake.log}")
            assertEquals(listOf("session:log"), fake.log.filter { it.startsWith("session") })
        }

    /** It's said to have not been saved, with no Try again. Once dismissed it's over, and nothing more is sent. */
    private fun TestScope.assertIsSaidToBeLost(model: LiftAppModel) {
        val said = assertNotNull(model.problem.value)
        assertEquals(Triple(true, false, false), said.run { Triple(write, canTryAgain, inTheSession) })
        val sent = fake.sessionCalls.size
        model.tryAgain()
        runCurrent()
        assertEquals(sent, fake.sessionCalls.size)
        model.dismiss()
        runCurrent()
        assertNull(model.problem.value)
    }

    private companion object {
        const val HOUR = 3_600_000L
        val DISCARD = SessionRequest.of(SessionActions.DISCARD, sessionID = "session-1")
        val SET = SessionRequest.of(SessionActions.LOG, itemID = "item-1", setID = "set-1", rating = "green")
    }
}
