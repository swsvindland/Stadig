package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** What the app model tells of the running session outside the window: when it's shown, when it's taken down, and when it's put back. */
@OptIn(ExperimentalCoroutinesApi::class)
class RunningSessionTest {
    private val fake = FakeLiftAppBridge()
    private val running = FakeRunningSession(fake.log)
    private val cameToFront = MutableSharedFlow<Unit>()
    private var inFront = true
    private var now = NOW

    /** What it's told is in no order with the rest's here, but where a test asks. */
    private val alarm = FakeRestAlarm()
    private var checkZone: suspend () -> Unit = {}

    private fun TestScope.model(): LiftAppModel {
        fake.statusAnswers += BridgeResult.Ok(LiveFixtures.status())
        return LiftAppModel(
            fake,
            { now },
            MutableStateFlow("Europe/Oslo"),
            { checkZone() },
            CoroutineScope(StandardTestDispatcher(testScheduler)),
            alarm,
            { inFront },
            cameToFront,
            running,
        ).also {
            advanceUntilIdle()
            fake.log.clear()
        }
    }

    private suspend fun LiftAppModel.answers(
        screen: LiveSessionScreen,
        action: String = SessionActions.SHOW,
    ) {
        fake.sessionAnswers += LiveFixtures.ok(screen)
        session(SessionRequest.of(action, sessionID = "session-1"))
    }

    private suspend fun LiftAppModel.finishes(answer: BridgeResult<FinishResult>) {
        fake.finishAnswers += answer
        finish(FinishRequest("session-1", 3, 3, emptyList(), tappedMillis = 0))
    }

    private val finished = BridgeResult.Ok(FinishResult(LiveFixtures.status(revision = 3), "session-1"))

    private fun bar(runs: Boolean) =
        BridgeResult.Ok(LiveBarScreen(golden<LiveBarScreen>("live-bar.json").live.takeIf { runs }))

    @Test
    fun itFollowsEveryAnswer() =
        runTest {
            val model = model()
            model.answers(LiveFixtures.loggerScreen(), SessionActions.START)
            assertEquals(DockKind.Logger, running.shown?.dock?.kind)
            model.answers(LiveFixtures.restScreen(endsAtMillis = NOW + 60_000), SessionActions.LOG)
            assertEquals(
                NOW + 60_000,
                running.shown
                    ?.dock
                    ?.rest
                    ?.endsAtMillis,
            )
            // Swift has no answer: what's up is as it was, and that's still so.
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            model.session(SessionRequest.of(SessionActions.REST_SKIP))
            assertEquals(DockKind.Rest, running.shown?.dock?.kind)
        }

    @Test
    fun aFinishTakesItDownFirst() =
        runTest {
            val model = model()
            model.answers(LiveFixtures.loggerScreen())
            fake.log.clear()
            model.finishes(finished)
            assertEquals(listOf("notice.gone", "finish"), fake.log.take(2))
            assertNull(running.shown)
        }

    @Test
    fun aFailedFinishPutsItBack() =
        runTest {
            val model = model()
            model.answers(LiveFixtures.restScreen(endsAtMillis = NOW + 60_000))
            fake.log.clear()
            model.finishes(BridgeResult.Failed(BridgeProblem.Storage))
            assertEquals(listOf("notice.gone", "finish", "notice.show"), fake.log)
            assertEquals(DockKind.Rest, running.shown?.dock?.kind)
        }

    @Test
    fun aDiscardTakesItDownFirst() =
        runTest {
            val model = model()
            model.answers(LiveFixtures.loggerScreen())
            fake.log.clear()
            model.answers(LiveFixtures.noSession(), SessionActions.DISCARD)
            assertEquals(listOf("notice.gone", "session:discard"), fake.log.take(2))
            assertNull(running.shown)
        }

    @Test
    fun aFailedDiscardPutsItBack() =
        runTest {
            val model = model()
            model.answers(LiveFixtures.loggerScreen())
            fake.log.clear()
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            model.session(SessionRequest.of(SessionActions.DISCARD, sessionID = "session-1"))
            assertEquals(listOf("notice.gone", "session:discard", "notice.show"), fake.log)
        }

    /** Today shows, and only its bar has asked about the session: that has less than there's to show, so the session is asked for. */
    @Test
    fun launchingWithASessionShowsIt() =
        runTest {
            val model = model()
            fake.liveBarNow = { bar(runs = true) }
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            model.liveBar()
            model.liveBar()
            advanceUntilIdle()
            assertEquals("session-1", running.shown?.id)
            assertEquals(listOf(SessionActions.SHOW), fake.sessionCalls.map { it.action })
            // It's been had: the bar's next answers ask nothing more.
            model.liveBar()
            advanceUntilIdle()
            assertEquals(1, fake.sessionCalls.size)
        }

    /** An answer that comes with nobody there would take the rest's alarm back, as one that has gone by. */
    @Test
    fun aLaunchThatWasLeftAtOnceAsksWhenTheyAreBack() =
        runTest {
            inFront = false
            val model = model()
            fake.liveBarNow = { bar(runs = true) }
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            model.liveBar()
            advanceUntilIdle()
            assertTrue(fake.sessionCalls.isEmpty())
            inFront = true
            cameToFront.emit(Unit)
            advanceUntilIdle()
            assertEquals("session-1", running.shown?.id)
        }

    /** One that couldn't be read is asked for again with the bar's next answer. */
    @Test
    fun aSessionThatWasNotReadIsAskedForAgain() =
        runTest {
            val model = model()
            fake.liveBarNow = { bar(runs = true) }
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            model.liveBar()
            advanceUntilIdle()
            assertNull(running.shown)
            model.liveBar()
            advanceUntilIdle()
            assertEquals("session-1", running.shown?.id)
        }

    /** The process went with the session's notification up, and the session was left for good meanwhile: the bar is the first to say so. */
    @Test
    fun launchingWithNoSessionTakesDownWhatWasUp() =
        runTest {
            val model = model()
            fake.liveBarNow = { bar(runs = false) }
            model.liveBar()
            advanceUntilIdle()
            assertEquals(listOf("liveBar", "notice.gone"), fake.log)
            assertTrue(fake.sessionCalls.isEmpty())
        }

    /** The process lived through the night. Next day the bar over the tabs is the first to ask, or the session's own page. */
    @Test
    fun aSessionThatRanOutTakesItDown() =
        runTest {
            val ask =
                listOf<suspend (LiftAppModel) -> Unit>(
                    { it.liveBar() },
                    { it.answers(LiveFixtures.noSession(ended = "session-1")) },
                )
            for (first in ask) {
                val model = model()
                model.answers(LiveFixtures.restScreen(endsAtMillis = NOW + 60_000), SessionActions.LOG)
                assertEquals("session-1", running.shown?.id)
                fake.liveBarNow = { bar(runs = false) }
                first(model)
                advanceUntilIdle()
                assertNull(running.shown)
                val sets = alarm.sets.size
                cameToFront.emit(Unit)
                advanceUntilIdle()
                assertNull(running.shown, "It came back")
                assertEquals(sets, alarm.sets.size)
            }
        }

    /** At the first Start it can't be shown before they've said yes, and that answer brings the app back to the front. */
    @Test
    fun comingBackShowsItAgain() =
        runTest {
            val model = model()
            model.answers(LiveFixtures.loggerScreen(), SessionActions.START)
            fake.log.clear()
            cameToFront.emit(Unit)
            advanceUntilIdle()
            assertEquals(listOf("notice.show"), fake.log)
            model.finishes(finished)
            fake.log.clear()
            cameToFront.emit(Unit)
            advanceUntilIdle()
            assertTrue("notice.show" !in fake.log)
        }

    /**
     * The set's answer came as the phone was being locked: no service, so Android dropped the alarm that's on the second. The service is there
     * again once they're back, and they lock the phone again.
     */
    @Test
    fun comingBackInARestSetsItsAlarmAgain() =
        runTest {
            val model = model()
            inFront = false
            model.answers(LiveFixtures.restScreen(endsAtMillis = NOW + 60_000), SessionActions.LOG)
            val rest = alarm.sets.single()
            inFront = true
            now = NOW + 20_000
            cameToFront.emit(Unit)
            advanceUntilIdle()
            assertEquals(listOf(rest, rest), alarm.sets)
            // Over by the next time, and whatever is left of it is the answer's to take back.
            now = NOW + 60_000
            cameToFront.emit(Unit)
            advanceUntilIdle()
            assertEquals(2, alarm.sets.size)
            assertEquals(0, alarm.cancels)
        }

    /** As the page's own answers do there. One that's about to come is left to come by the alarm itself (OnTimeAlarmTest). */
    @Test
    fun comingBackInARestsLastSecondsAsksForTheSameAlarm() =
        runTest {
            val model = model()
            inFront = false
            model.answers(LiveFixtures.restScreen(endsAtMillis = NOW + 60_000), SessionActions.LOG)
            inFront = true
            now = NOW + 57_000
            cameToFront.emit(Unit)
            advanceUntilIdle()
            assertEquals(List(2) { alarm.sets.first() }, alarm.sets)
            assertEquals(0, alarm.cancels)
        }

    /** What shows it starts a service with it, and one for a session that's ending would stand there if the app were closed just then. */
    @Test
    fun comingBackWhileItIsBeingEndedPutsNothingUp() =
        runTest {
            val model = model()
            val endings =
                listOf<suspend () -> Unit>(
                    { model.finishes(finished) },
                    { model.answers(LiveFixtures.noSession(), SessionActions.DISCARD) },
                )
            for (end in endings) {
                checkZone = {}
                model.answers(LiveFixtures.loggerScreen())
                fake.log.clear()
                val check = CompletableDeferred<Unit>()
                checkZone = { check.await() }
                launch { end() }
                advanceUntilIdle()
                cameToFront.emit(Unit)
                advanceUntilIdle()
                check.complete(Unit)
                advanceUntilIdle()
                assertTrue("notice.show" !in fake.log, "${fake.log}")
                assertNull(running.shown)
            }
        }

    @Test
    fun aFailedEndingLetsItBeShownAgain() =
        runTest {
            val model = model()
            model.answers(LiveFixtures.loggerScreen())
            model.finishes(BridgeResult.Failed(BridgeProblem.Storage))
            fake.log.clear()
            cameToFront.emit(Unit)
            advanceUntilIdle()
            assertEquals(listOf("notice.show"), fake.log)
            fake.sessionAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            model.session(SessionRequest.of(SessionActions.DISCARD, sessionID = "session-1"))
            fake.log.clear()
            cameToFront.emit(Unit)
            advanceUntilIdle()
            assertEquals(listOf("notice.show"), fake.log)
        }

    /** Swift had saved it and couldn't read what came after: it's over, though the finish came back as one that failed. */
    @Test
    fun aFinishThatIsInThoughItFailedStaysDown() =
        runTest {
            val model = model()
            model.answers(LiveFixtures.loggerScreen())
            model.finishes(BridgeResult.Failed(BridgeProblem.Storage))
            fake.liveBarNow = { bar(runs = false) }
            model.liveBar()
            assertNull(running.shown)
            fake.log.clear()
            repeat(2) {
                cameToFront.emit(Unit)
                advanceUntilIdle()
            }
            assertTrue("notice.show" !in fake.log, "${fake.log}")
        }

    /** Today's page was gone before Swift had answered its Start, and the last the model heard was that a discard left no session. */
    @Test
    fun aStartThatNobodyHeardOfAfterADiscardIsShown() =
        runTest {
            val model = model()
            model.answers(LiveFixtures.loggerScreen())
            model.answers(LiveFixtures.noSession(), SessionActions.DISCARD)
            fake.sessionCalls.clear()
            fake.liveBarNow = { bar(runs = true) }
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            model.liveBar()
            model.liveBar()
            advanceUntilIdle()
            assertEquals("session-1", running.shown?.id)
            assertEquals(listOf(SessionActions.SHOW), fake.sessionCalls.map { it.action })
        }

    @Test
    fun erasingEverythingTakesItDown() =
        runTest {
            val model = model()
            model.answers(LiveFixtures.loggerScreen())
            fake.eraseAnswers += BridgeResult.Ok(LiveFixtures.status(revision = 9))
            model.debugErase()
            assertNull(running.shown)
        }

    private companion object {
        const val NOW = 1_792_400_000_000L
    }
}
