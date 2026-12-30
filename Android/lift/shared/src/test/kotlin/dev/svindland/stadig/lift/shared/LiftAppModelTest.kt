package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.AppProblem
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.dropWhile
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.withContext
import java.time.Instant
import java.time.ZoneId
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNotSame
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue

/**
 * The app model over a fake bridge, on a test dispatcher: what the state is while it reads, that a store that won't
 * open is a problem and never onboarding, that the clock and zone go in with every call, and which model a launch gets.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class LiftAppModelTest {
    private val fake = FakeLiftAppBridge()
    private val alarm = FakeRestAlarm(fake.log)
    private val zone = MutableStateFlow<String?>("Europe/Oslo")
    private var now = NOW

    /** What the model does before every call to have [zone] be the phone's. */
    private var checkZone: suspend () -> Unit = {}
    private var inFront = false

    private fun TestScope.model() =
        LiftAppModel(
            fake,
            { now },
            zone,
            { checkZone() },
            CoroutineScope(StandardTestDispatcher(testScheduler)),
            alarm,
            { inFront },
        )

    /** The model on a clock that virtual time moves, from [from]. */
    private fun TestScope.modelFrom(from: String): LiftAppModel {
        now = Instant.parse(from).toEpochMilli()
        return LiftAppModel(
            fake,
            { now + testScheduler.currentTime },
            zone,
            { checkZone() },
            CoroutineScope(StandardTestDispatcher(testScheduler)),
            alarm,
            { inFront },
        )
    }

    /** The day of the clock in the zone it was given, as Swift answers. */
    private fun answerTheDay() {
        fake.statusOf = { call ->
            val day = Instant.ofEpochMilli(call.nowMillis).atZone(ZoneId.of(call.zoneId)).toLocalDate()
            AppStatus(onboarded = true, revision = 0, summary = null, today = day.toString())
        }
    }

    private val LiftAppModel.today get() = (state.value as? AppState.Ready)?.status?.today

    private fun TestScope.follow(model: LiftAppModel): Job = launch { model.followTheClock() }

    private fun ok(
        onboarded: Boolean,
        revision: Long = 0,
        today: String = "2026-12-12",
    ) = BridgeResult.Ok(AppStatus(onboarded, revision, null, today))

    private fun TestScope.readyModel(): LiftAppModel {
        fake.statusAnswers += ok(onboarded = true)
        return model().also { advanceUntilIdle() }
    }

    @Test
    fun aRestSetsTheAlarm() =
        runTest {
            val model = readyModel()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.restScreen(endsAtMillis = NOW + 5_000))
            model.session(SessionRequest.of(SessionActions.LOG, rating = "green"))
            assertEquals(listOf(RestAlarmRequest("session-1", NOW + 5_000, "Set 2 of 3")), alarm.sets)
        }

    @Test
    fun aScreenWithNoRestCancelsIt() =
        runTest {
            val model = readyModel()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
            model.session(SessionRequest.of(SessionActions.REST_SKIP))
            assertEquals(1, alarm.cancels)
            assertTrue(alarm.sets.isEmpty())
        }

    private suspend fun LiftAppModel.restThatRunsOut() {
        fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.restScreen(endsAtMillis = now + 5_000))
        session(SessionRequest.of(SessionActions.LOG, rating = "green"))
    }

    private suspend fun LiftAppModel.answerWithNoRest(
        request: SessionRequest = SessionRequest.of(SessionActions.SHOW),
    ) {
        fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen())
        session(request)
    }

    @Test
    fun aRestThatRanOutInTheBackgroundLeavesItsAlarmToRingThroughLaterAnswers() =
        runTest {
            val model = readyModel()
            model.restThatRunsOut()
            // The screen asks again just after the rest's end and finds it over; an inexact alarm may not have rung yet.
            now += 5_050
            model.answerWithNoRest()
            // Mobility's minute re-ask, or a re-pull, answers with no rest again.
            now += 60_000
            model.answerWithNoRest()
            assertEquals(0, alarm.cancels)
        }

    @Test
    fun aRestThePersonWatchedRunOutTakesItsAlarmBack() =
        runTest {
            val model = readyModel()
            model.restThatRunsOut()
            now += 5_050
            inFront = true
            model.answerWithNoRest()
            assertEquals(1, alarm.cancels)
        }

    private fun bar(restEndsAtMillis: Long?) =
        BridgeResult.Ok(
            LiveBarScreen(golden<LiveBarScreen>("live-bar.json").live?.copy(restEndsAtMillis = restEndsAtMillis)),
        )

    /** On Plan, with the bar counting: its answers leave the alarm to the page of the session, which isn't there to take it back. */
    @Test
    fun aRestSeenToItsEndInTheBarHasNoAlarmLeftAsTheyLeave() =
        runTest {
            val model = readyModel()
            inFront = true
            model.restThatRunsOut()
            now += 5_050
            fake.liveBarAnswers += bar(restEndsAtMillis = null)
            model.liveBar()
            // With another window of the app's in front still, nothing would be posted, and that one takes it back as it goes.
            model.leavesTheFront()
            assertEquals(0, alarm.cancels)
            inFront = false
            model.leavesTheFront()
            assertEquals(1, alarm.cancels)
            // Left once more, and there's none to take back.
            model.leavesTheFront()
            assertEquals(1, alarm.cancels)
        }

    @Test
    fun aRestThatGoesOnKeepsItsAlarmAsTheyLeave() =
        runTest {
            val model = readyModel()
            inFront = true
            model.restThatRunsOut()
            now += 4_999
            inFront = false
            model.leavesTheFront()
            assertEquals(0, alarm.cancels)
        }

    /** The app was closed in a rest that has run out since: the model that comes up knows of no alarm, and there can be one. */
    @Test
    fun theBarsFirstAnswerWithNoRestTakesBackAnAlarmFromBefore() =
        runTest {
            val model = readyModel()
            fake.liveBarAnswers += List(4) { bar(restEndsAtMillis = null) }
            // Not on screen, where it's the alarm that tells them.
            model.liveBar()
            assertEquals(0, alarm.cancels)
            inFront = true
            model.liveBar()
            model.liveBar()
            assertEquals(1, alarm.cancels)
            // One set since is of a rest that goes on, whatever an answer from before it says.
            model.restThatRunsOut()
            model.liveBar()
            assertEquals(1, alarm.cancels)
        }

    /** Closed and opened again while it goes on: its alarm rings at its end if they're still here, and goes if they've left since. */
    @Test
    fun anAlarmFromBeforeIsLeftUntilItsRestWasSeenOut() =
        runTest {
            val model = readyModel()
            inFront = true
            fake.liveBarAnswers += bar(restEndsAtMillis = now + 5_000)
            fake.liveBarAnswers += bar(restEndsAtMillis = null)
            // The session that the bar finds is asked for too. Unread, it says nothing of the alarm.
            fake.sessionNow = { BridgeResult.Failed(BridgeProblem.Storage) }
            model.liveBar()
            inFront = false
            model.leavesTheFront()
            now += 5_050
            inFront = true
            model.liveBar()
            assertEquals(0, alarm.cancels)
            inFront = false
            model.leavesTheFront()
            assertEquals(1, alarm.cancels)
        }

    @Test
    fun comingBackToTheAppAfterARunOutTakesTheAlarmBack() =
        runTest {
            val model = readyModel()
            model.restThatRunsOut()
            now += 5_050
            model.answerWithNoRest()
            now += 20_000
            inFront = true
            model.answerWithNoRest()
            assertEquals(1, alarm.cancels)
        }

    @Test
    fun loggingTheNextSetAfterARunOutTakesTheAlarmBack() =
        runTest {
            val model = readyModel()
            model.restThatRunsOut()
            now += 5_050
            model.answerWithNoRest()
            now += 30_000
            inFront = true
            model.answerWithNoRest(SessionRequest.of(SessionActions.LOG, rating = "green"))
            assertEquals(1, alarm.cancels)
        }

    @Test
    fun aRestCutShortTakesItsAlarmBack() =
        runTest {
            val model = readyModel()
            model.restThatRunsOut()
            now += 2_000
            model.answerWithNoRest(SessionRequest.of(SessionActions.REST_SKIP))
            assertEquals(1, alarm.cancels)
        }

    @Test
    fun aRestTakenDownToZeroTakesItsAlarmBack() =
        runTest {
            val model = readyModel()
            model.restThatRunsOut()
            now += 2_000
            // Minus 15 seconds with less than that left ends the rest before its time.
            model.answerWithNoRest(SessionRequest.of(SessionActions.REST_LESS))
            assertEquals(1, alarm.cancels)
        }

    @Test
    fun aFinishedSessionForgetsTheRestThatRanOut() =
        runTest {
            val model = readyModel()
            model.restThatRunsOut()
            now += 5_050
            model.answerWithNoRest()
            fake.finishAnswers += BridgeResult.Ok(FinishResult(LiveFixtures.status(revision = 3), "session-1"))
            model.finish(FinishRequest("session-1", 3, 3, emptyList(), tappedMillis = 0))
            val cancels = alarm.cancels
            now += 60_000
            model.answerWithNoRest()
            assertEquals(cancels + 1, alarm.cancels)
        }

    @Test
    fun finishCancelsTheAlarmBeforeSwift() =
        runTest {
            val model = readyModel()
            fake.finishAnswers += BridgeResult.Ok(FinishResult(LiveFixtures.status(revision = 3), "session-1"))
            model.finish(FinishRequest("session-1", 3, 3, emptyList(), tappedMillis = 0))
            val finish = fake.log.indexOf("finish")
            assertTrue(finish > 0)
            assertEquals("alarm.cancel", fake.log[finish - 1])
        }

    /** A rest that ends while the zone is being checked mustn't ring for a session the person has ended. */
    @Test
    fun endingASessionCancelsTheAlarmBeforeItWaitsForTheZone() =
        runTest {
            val model = readyModel()
            fake.finishAnswers += BridgeResult.Ok(FinishResult(LiveFixtures.status(revision = 3), "session-1"))
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.noSession())
            val endings =
                listOf<Pair<String, suspend () -> Unit>>(
                    "finish" to { model.finish(FinishRequest("session-1", 3, 3, emptyList(), tappedMillis = 0)) },
                    "session:discard" to
                        { model.session(SessionRequest.of(SessionActions.DISCARD, sessionID = "session-1")) },
                )
            for ((call, end) in endings) {
                val check = CompletableDeferred<Unit>()
                checkZone = { check.await() }
                val before = fake.log.size
                launch { end() }
                runCurrent()
                assertEquals(listOf("alarm.cancel"), fake.log.drop(before), "$call, still waiting")
                // The moment is the one it goes at, not the one it was asked at.
                now += 2_000
                check.complete(Unit)
                runCurrent()
                assertEquals(listOf("alarm.cancel", call), fake.log.drop(before).take(2))
                assertEquals(StatusCall(now, "Europe/Oslo"), fake.moments.last())
            }
        }

    @Test
    fun aFailedFinishSetsTheAlarmAgain() =
        runTest {
            val model = readyModel()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.restScreen(endsAtMillis = NOW + 5_000))
            model.session(SessionRequest.of(SessionActions.LOG, rating = "green"))
            fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            model.finish(FinishRequest("session-1", 3, 3, emptyList(), tappedMillis = 0))
            val tail = fake.log.takeLast(3)
            assertEquals(listOf("alarm.cancel", "finish", "alarm.set"), tail)
        }

    /** Set again, the alarm of an end that's gone by would ring at once, and they'd be told of the same rest twice. */
    @Test
    fun aFinishThatFailsAfterTheRestSetsNoAlarm() =
        runTest {
            val model = readyModel()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.restScreen(endsAtMillis = NOW + 5_000))
            model.session(SessionRequest.of(SessionActions.LOG, rating = "green"))
            val finish = FinishRequest("session-1", 3, 3, emptyList(), tappedMillis = 0)
            fake.finishAnswers += List(2) { BridgeResult.Failed(BridgeProblem.Unexpected) }
            now = NOW + 4_999
            model.finish(finish)
            assertEquals(2, alarm.sets.size)
            now = NOW + 5_000
            model.finish(finish)
            assertEquals(2, alarm.sets.size)
        }

    /** The finish was saved, and what Swift read after it wasn't: its rest was set again, and mustn't ring for a session that's over. */
    @Test
    fun aSessionThatTheBarSaysIsOverTakesItsAlarmBack() =
        runTest {
            val model = readyModel()
            model.restThatRunsOut()
            fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            model.finish(FinishRequest("session-1", 3, 3, emptyList(), tappedMillis = 0))
            assertEquals(2, alarm.sets.size)
            assertEquals(1, alarm.cancels)
            fake.liveBarAnswers += BridgeResult.Ok(LiveBarScreen(null))
            model.liveBar()
            assertEquals(2, alarm.cancels)
        }

    @Test
    fun discardCancelsTheAlarm() =
        runTest {
            val model = readyModel()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.noSession())
            model.session(SessionRequest.of(SessionActions.DISCARD, sessionID = "session-1"))
            val discard = fake.log.indexOf("session:discard")
            assertEquals("alarm.cancel", fake.log[discard - 1])
        }

    /** What the model has had to say while it was ready, each time it changed; null is nothing any more. */
    private fun TestScope.said(model: LiftAppModel): List<AppProblem?> =
        mutableListOf<AppProblem?>().also { all ->
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) {
                model.problem.dropWhile { it == null }.collect { all += it }
            }
        }

    /** One that adds [what] to [sent] when it's tried again. */
    private fun unsaved(
        sent: MutableList<String>,
        what: String,
    ) = AppProblem(BridgeProblem.Storage, write = true) { sent += what }

    /** It was a read, so Try again reads. */
    @Test
    fun aFailedReadWhileReadyKeepsReady() =
        runTest {
            val model = readyModel()
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            model.refresh()
            advanceUntilIdle()
            assertTrue(model.state.value is AppState.Ready)
            val problem = checkNotNull(model.problem.value)
            assertEquals(BridgeProblem.Unexpected, problem.problem)
            assertFalse(problem.write)

            fake.statusAnswers += ok(onboarded = true, revision = 7)
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(7L, (model.state.value as AppState.Ready).status.revision)
            assertNull(model.problem.value)
        }

    /** The next minute's read, or coming back to the app, works: nobody has to press the button to have the words go. */
    @Test
    fun aFailedReadIsOverOnceOneWorks() =
        runTest {
            val model = readyModel()
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            model.refresh()
            advanceUntilIdle()
            assertNotNull(model.problem.value)
            fake.statusAnswers += ok(onboarded = true)
            model.refresh()
            advanceUntilIdle()
            assertNull(model.problem.value)
        }

    /** What a save answers with is the status as it is now, which is all a read would have had. */
    @Test
    fun aFailedReadIsOverOnceASaveBringsTheStatus() =
        runTest {
            val model = readyModel()
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            model.refresh()
            advanceUntilIdle()
            assertNotNull(model.problem.value)
            fake.tapAnswers += ok(onboarded = true, revision = 9)
            model.todayAnswer(PUT_AWAY)
            assertNull(model.problem.value)
        }

    /** Two things that weren't saved: one Try again sends both, as they failed, and the words stay until the last of them is in. */
    @Test
    fun whatWasntSavedIsSaidUntilAllOfItIs() =
        runTest {
            val model = readyModel()
            val sent = mutableListOf<String>()
            model.say("effort", unsaved(sent, "effort"))
            model.say("sauna", unsaved(sent, "sauna"))
            model.tryAgain()
            assertEquals(listOf("effort", "sauna"), sent)
            model.settle("sauna")
            assertEquals(true, model.problem.value?.write)
            model.tryAgain()
            assertEquals(listOf("effort", "sauna", "effort"), sent)
            model.settle("effort")
            assertNull(model.problem.value)
            // Nothing's left to send, and what was never said settles nothing.
            model.settle("effort")
            model.tryAgain()
            assertEquals(3, sent.size)
        }

    /** Answered again since, and that failed too: only the newer answer is to be sent, in its own turn. */
    @Test
    fun aNewerFailureOfTheSameThingReplacesTheOlder() =
        runTest {
            val model = readyModel()
            val sent = mutableListOf<String>()
            model.say("effort", unsaved(sent, "easy"))
            model.say("sauna", unsaved(sent, "sauna"))
            val before = model.problem.value
            model.say("effort", unsaved(sent, "hard"))
            assertNotSame(before, model.problem.value)
            model.tryAgain()
            assertEquals(listOf("sauna", "hard"), sent)
            model.settle("sauna")
            model.settle("effort")
            assertNull(model.problem.value)
        }

    /** The read is only said once everything is saved, and is still to be made then. */
    @Test
    fun aFailedReadDoesntTakeThePlaceOfWhatWasntSaved() =
        runTest {
            val model = readyModel()
            val sent = mutableListOf<String>()
            model.say("effort", unsaved(sent, "effort"))
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            model.refresh()
            advanceUntilIdle()
            assertEquals(true, model.problem.value?.write)
            model.settle("effort")
            assertEquals(false, model.problem.value?.write)
            model.say("effort", unsaved(sent, "effort"))
            assertEquals(true, model.problem.value?.write)

            // One press has all of it made again.
            fake.statusAnswers += ok(onboarded = true)
            model.tryAgain()
            advanceUntilIdle()
            assertEquals(listOf("effort"), sent)
            model.settle("effort")
            assertNull(model.problem.value)
        }

    /** Dismiss lets go of all that "That wasn't saved." stood for, and what fails after it is said and sent by itself. */
    @Test
    fun whatIsDismissedIsNeverSent() =
        runTest {
            val model = readyModel()
            val sent = mutableListOf<String>()
            val gone = mutableListOf<String>()
            for (what in listOf("effort", "sauna")) {
                val problem = AppProblem(BridgeProblem.Storage, write = true, letGo = { gone += what }) { sent += what }
                model.say(what, problem)
            }
            model.dismiss()
            assertNull(model.problem.value)
            assertEquals(listOf("effort", "sauna"), gone)
            model.tryAgain()
            assertEquals(emptyList(), sent)

            model.say("class", unsaved(sent, "class"))
            model.tryAgain()
            assertEquals(listOf("class"), sent)
            // Nothing to dismiss is nothing done.
            model.settle("class")
            model.dismiss()
            assertEquals(2, gone.size)
        }

    /** What Try again can do nothing for is said once the rest is over, and Try again leaves it alone. */
    @Test
    fun whatIsForTheSessionIsSaidAfterTheRest() =
        runTest {
            val model = readyModel()
            val sent = mutableListOf<String>()
            model.say("effort", unsaved(sent, "effort"))
            model.say("set", AppProblem(BridgeProblem.Storage, write = true, inTheSession = true) { sent += "set" })
            assertEquals(false, model.problem.value?.inTheSession)
            model.tryAgain()
            assertEquals(listOf("effort"), sent)
            model.settle("effort")
            assertEquals(true, model.problem.value?.inTheSession)
            model.dismiss()
            assertNull(model.problem.value)
        }

    /** An injury that has ended, a slot that has gone: Swift says no each time. Try again is for the rest, and then there's only Dismiss. */
    @Test
    fun whatSwiftRefusesIsLeftToBeDismissed() =
        runTest {
            val model = readyModel()
            val sent = mutableListOf<String>()
            val gone = mutableListOf<String>()
            model.say("effort", unsaved(sent, "effort"))
            val refused =
                AppProblem(BridgeProblem.InvalidInput, write = true, letGo = { gone += "swap" }) {
                    sent +=
                        "swap"
                }
            model.say("swap", refused)
            assertEquals(true, model.problem.value?.canTryAgain)
            model.tryAgain()
            assertEquals(listOf("effort"), sent)
            model.settle("effort")
            assertSame(refused, model.problem.value)
            assertFalse(refused.canTryAgain)
            model.dismiss()
            assertNull(model.problem.value)
            assertEquals(listOf("swap"), gone)
        }

    /** What's to be done in the session has the session's words, whatever it was that failed: letting go of it isn't letting go of a read. */
    @Test
    fun whatsLeftForTheSessionIsSaidByItself() =
        runTest {
            val model = readyModel()
            val read = AppProblem(BridgeProblem.NewerData, write = false) {}
            val inTheSession = AppProblem(BridgeProblem.NewerData, write = true, inTheSession = true) {}
            model.say("set", inTheSession)
            model.say("today", read)
            assertSame(inTheSession, model.problem.value)
            model.dismiss()
            assertSame(read, model.problem.value)
        }

    /** "Update the app" is one message, for what was read and what was to be saved. */
    @Test
    fun aNewerAppsDataIsSaidOnce() =
        runTest {
            val model = readyModel()
            model.say("effort", AppProblem(BridgeProblem.NewerData, write = true) {})
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.NewerData)
            model.refresh()
            advanceUntilIdle()
            assertEquals(false, model.problem.value?.canTryAgain)
            model.dismiss()
            assertNull(model.problem.value)
        }

    /** A sheet says one of them, and it's that one the person lets go of there. */
    @Test
    fun aSheetsDismissTakesOnlyItsOwn() =
        runTest {
            val model = readyModel()
            val sent = mutableListOf<String>()
            val gone = mutableListOf<String>()
            val refused = AppProblem(BridgeProblem.InvalidInput, write = true, letGo = { gone += "swap" }) {}
            model.say("swap", refused)
            model.say("effort", unsaved(sent, "effort"))
            model.dismiss(refused)
            assertEquals(listOf("swap"), gone)
            model.tryAgain()
            assertEquals(listOf("effort"), sent)
            model.settle("effort")
            assertNull(model.problem.value)
        }

    /** What's still to do in the session has words of its own, which nobody has seen yet. */
    @Test
    fun dismissingWhatWasntSavedLeavesWhatIsForTheSession() =
        runTest {
            val model = readyModel()
            model.say("set", AppProblem(BridgeProblem.Storage, write = true, inTheSession = true) {})
            model.say("effort", unsaved(mutableListOf(), "effort"))
            model.dismiss()
            assertEquals(true, model.problem.value?.inTheSession)
            model.dismiss()
            assertNull(model.problem.value)
        }

    /** They are two messages: the person has only seen the first, and the read is still to be made. */
    @Test
    fun dismissingWhatWasntSavedLeavesTheFailedRead() =
        runTest {
            val model = readyModel()
            model.say("effort", unsaved(mutableListOf(), "effort"))
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            model.refresh()
            advanceUntilIdle()
            model.dismiss()
            assertEquals(false, model.problem.value?.write)
            model.dismiss()
            assertNull(model.problem.value)
        }

    /**
     * An Undo that couldn't be made any more, say. What can be saved yet is said first, with its Try again, and dismissing that doesn't take
     * the other with it: it hasn't been seen.
     */
    @Test
    fun whatCantBeTriedAgainIsSaidAfterWhatCan() =
        runTest {
            val model = readyModel()
            val sent = mutableListOf<String>()
            model.say("effort", unsaved(sent, "effort"))
            model.say("undo", AppProblem(BridgeProblem.InvalidInput, write = true) {})
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            model.refresh()
            advanceUntilIdle()
            assertEquals(true, model.problem.value?.canTryAgain)
            model.dismiss()
            assertEquals(false, model.problem.value?.canTryAgain)
            assertEquals(true, model.problem.value?.write)
            model.dismiss()
            assertEquals(false, model.problem.value?.write)
            model.dismiss()
            assertNull(model.problem.value)
        }

    @Test
    fun aModelLetGoSaysNothing() =
        runTest {
            val model = readyModel()
            model.close()
            model.say("effort", AppProblem(BridgeProblem.Storage, write = true) {})
            assertNull(model.problem.value)
        }

    /** The revision and the day are what the screens read again for; a status that differs in neither is no news. */
    @Test
    fun theMarkMovesWithTheRevisionAndTheDay() =
        runTest {
            val model = readyModel()
            val marks = mutableListOf<StatusMark>()
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) { model.marks.collect { marks += it } }
            for (status in listOf(ok(true), ok(true, revision = 2), ok(true, revision = 2, today = "2026-12-13"))) {
                fake.statusAnswers += status
                model.refresh()
                advanceUntilIdle()
            }
            val expected =
                listOf(StatusMark(0, "2026-12-12"), StatusMark(2, "2026-12-12"), StatusMark(2, "2026-12-13"))
            assertEquals(expected, marks)
            assertEquals(expected.last(), model.mark)
        }

    @Test
    fun aFailedReadBeforeReadyIsFailed() =
        runTest {
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            val model = model()
            advanceUntilIdle()
            assertEquals(AppState.Failed(BridgeProblem.Unexpected), model.state.value)
        }

    @Test
    fun aTodayAnswerSetsTheStatus() =
        runTest {
            val model = readyModel()
            val status = AppStatus(onboarded = true, revision = 9, summary = null, today = "2026-12-12")
            fake.tapAnswers += BridgeResult.Ok(status)
            assertEquals(BridgeResult.Ok(status), model.todayAnswer(PUT_AWAY))
            assertEquals(AppState.Ready(status), model.state.value)
            assertEquals(listOf(PUT_AWAY), fake.tapCalls)
            assertEquals(StatusCall(NOW, "Europe/Oslo"), fake.moments.last())
        }

    /** Saying so is the caller's: only it knows how the same answer is sent again. */
    @Test
    fun aFailedTodayAnswerKeepsReady() =
        runTest {
            val model = readyModel()
            val before = model.state.value
            val said = said(model)
            fake.tapAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            assertEquals(BridgeResult.Failed(BridgeProblem.Storage), model.todayAnswer(PUT_AWAY))
            advanceUntilIdle()
            assertTrue(before is AppState.Ready)
            assertEquals(before, model.state.value)
            assertEquals(emptyList(), said)
        }

    /** Each of the sheets, answered from its golden file with [done] as its status, and the request that asked for it. */
    private fun sheets(
        model: LiftAppModel,
        done: AppStatus?,
    ): List<suspend () -> BridgeResult<*>> {
        fake.lifeModeAnswers += BridgeResult.Ok(golden<LifeModeScreen>("life-mode-screen.json").copy(done = done))
        fake.activityAnswers += BridgeResult.Ok(golden<ActivityScreen>("activity-screen.json").copy(done = done))
        fake.checkInAnswers += BridgeResult.Ok(golden<CheckInScreen>("check-in-screen.json").copy(done = done))
        val tape = golden<MeasurementScreen>("measurement-screen.json")
        fake.measurementAnswers += BridgeResult.Ok(tape.copy(done = done))
        return listOf(
            { model.lifeMode(NEW_VACATION) },
            { model.activity(LOG_ACTIVITY) },
            { model.checkIn(OPEN_CHECK_IN) },
            { model.measurement(NEW_MEASUREMENT) },
        )
    }

    /** The revision that comes with it is what has Today read itself again. */
    @Test
    fun aSaveThatWorksSetsTheStatus() =
        runTest {
            val model = readyModel()
            val before = model.state.value
            for (call in sheets(model, done = AppStatus(true, 9, null, "2026-12-12"))) {
                assertTrue(call() is BridgeResult.Ok)
                assertEquals(AppState.Ready(AppStatus(true, 9, null, "2026-12-12")), model.state.value)
                fake.statusAnswers += BridgeResult.Ok((before as AppState.Ready).status)
                model.refresh()
                advanceUntilIdle()
                assertEquals(before, model.state.value)
            }
            assertEquals(listOf(NEW_VACATION), fake.lifeModeCalls)
            assertEquals(listOf(LOG_ACTIVITY), fake.activityCalls)
            assertEquals(listOf(OPEN_CHECK_IN), fake.checkInCalls)
            assertEquals(listOf(NEW_MEASUREMENT), fake.measurementCalls)
        }

    @Test
    fun aShowSetsNothing() =
        runTest {
            val model = readyModel()
            val before = model.state.value
            for (call in sheets(model, done = null)) {
                assertTrue(call() is BridgeResult.Ok)
                assertEquals(before, model.state.value)
            }
        }

    /** As a tap on Today that fails: what was typed is still in the sheet, to be saved again, and the sheet's to say. */
    @Test
    fun aSheetThatFailsKeepsReady() =
        runTest {
            val model = readyModel()
            val before = model.state.value
            val said = said(model)
            val failed = BridgeResult.Failed(BridgeProblem.Storage)
            fake.lifeModeAnswers += failed
            fake.activityAnswers += failed
            fake.checkInAnswers += failed
            fake.measurementAnswers += failed
            assertEquals(failed, model.lifeMode(NEW_VACATION))
            assertEquals(failed, model.activity(LOG_ACTIVITY))
            assertEquals(failed, model.checkIn(OPEN_CHECK_IN))
            assertEquals(failed, model.measurement(NEW_MEASUREMENT))
            advanceUntilIdle()
            assertTrue(before is AppState.Ready)
            assertEquals(before, model.state.value)
            assertEquals(emptyList(), said)
        }

    @Test
    fun aSessionAnswerMovesTheStatus() =
        runTest {
            val model = readyModel()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.loggerScreen(revision = 9))
            model.session(SessionRequest.of(SessionActions.START))
            assertEquals(9L, (model.state.value as AppState.Ready).status.revision)
        }

    @Test
    fun readingASummaryReadsTheStatusAgain() =
        runTest {
            val model = readyModel()
            fake.summaryAnswers += BridgeResult.Ok(LiveFixtures.summary())
            fake.statusAnswers += ok(onboarded = true, revision = 4)
            model.summary("session-1")
            advanceUntilIdle()
            assertEquals(4L, (model.state.value as AppState.Ready).status.revision)
        }

    @Test
    fun startsOpeningThenReady() =
        runTest {
            fake.statusAnswers += ok(onboarded = false)
            val model = model()
            assertEquals(AppState.Opening, model.state.value)
            advanceUntilIdle()
            assertEquals(AppState.Ready(AppStatus(false, 0, null, "2026-12-12")), model.state.value)
        }

    @Test
    fun aStoreThatWontOpenIsAProblemNotOnboarding() =
        runTest {
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.NewerData)
            val model = model()
            advanceUntilIdle()
            assertEquals(AppState.Failed(BridgeProblem.NewerData), model.state.value)
        }

    @Test
    fun refreshAfterAFailureTriesAgain() =
        runTest {
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            fake.statusAnswers += ok(onboarded = true, revision = 5)
            val model = model()
            advanceUntilIdle()
            assertEquals(AppState.Failed(BridgeProblem.Storage), model.state.value)

            // Back to Opening while it reads, so the screen shows that it is trying.
            fake.hold = CompletableDeferred()
            model.refresh()
            advanceUntilIdle()
            assertEquals(AppState.Opening, model.state.value)
            fake.hold?.complete(Unit)
            advanceUntilIdle()
            assertEquals(AppState.Ready(AppStatus(true, 5, null, "2026-12-12")), model.state.value)
        }

    @Test
    fun aRefreshWhileOneIsUnderWayReadsOnceMoreAfterIt() =
        runTest {
            fake.statusAnswers += ok(onboarded = true)
            fake.hold = CompletableDeferred()
            val model = model()
            advanceUntilIdle()
            model.refresh()
            model.refresh()
            advanceUntilIdle()
            assertEquals(1, fake.statusCalls.size)
            fake.hold?.complete(Unit)
            advanceUntilIdle()
            assertEquals(2, fake.statusCalls.size)
        }

    @Test
    fun aZoneChangeReadsTheStatusAgain() =
        runTest {
            fake.statusAnswers += ok(onboarded = true)
            val model = model()
            advanceUntilIdle()
            assertEquals(1, fake.statusCalls.size)
            zone.value = "Asia/Tokyo"
            advanceUntilIdle()
            assertEquals(2, fake.statusCalls.size)
            assertEquals("Asia/Tokyo", fake.statusCalls.last().zoneId)
            assertTrue(model.state.value is AppState.Ready)
        }

    // The zone and the clock

    @Test
    fun theFirstCallWaitsForSwiftsZone() =
        runTest {
            answerTheDay()
            zone.value = null
            val model = model()
            advanceUntilIdle()
            assertEquals(0, fake.statusCalls.size)
            assertEquals(AppState.Opening, model.state.value)

            zone.value = "Europe/Oslo"
            advanceUntilIdle()
            assertEquals(listOf(StatusCall(NOW, "Europe/Oslo")), fake.statusCalls)
            assertTrue(model.state.value is AppState.Ready)
        }

    /**
     * A first answer that failed gives the phone's own zone (`DeviceZone.askFirst`), so the read that waited goes and has a
     * problem to say, rather than leaving the page blank. Try again checks the zone again before it reads.
     */
    @Test
    fun aZoneSwiftCouldNotGiveEndsInAProblemToTryAgain() =
        runTest {
            zone.value = null
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            val model = model()
            advanceUntilIdle()
            assertEquals(AppState.Opening, model.state.value)
            zone.value = "Europe/Oslo"
            advanceUntilIdle()
            assertEquals(AppState.Failed(BridgeProblem.Unexpected), model.state.value)

            answerTheDay()
            checkZone = { zone.value = "Etc/GMT" }
            model.refresh()
            advanceUntilIdle()
            assertTrue(model.state.value is AppState.Ready)
            assertEquals("Etc/GMT", fake.statusCalls.last().zoneId)
        }

    /** A call that had to wait is for the moment it goes, not the one it was asked at. */
    @Test
    fun aCallThatWaitedCarriesTheMomentItGoes() =
        runTest {
            answerTheDay()
            zone.value = null
            fake.todayAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            val model = modelFrom("2026-12-13T10:00:10Z")
            launch { model.today(null) }
            advanceTimeBy(5_000)
            assertTrue(fake.todayCalls.isEmpty())
            zone.value = "Europe/Oslo"
            advanceUntilIdle()
            assertEquals(listOf(StatusCall(now + 5_000, "Europe/Oslo")), fake.statusCalls)
            assertEquals(listOf(StatusCall(now + 5_000, "Europe/Oslo")), fake.todayCalls)
        }

    /** Nothing Plan asks saves anything, so the state stays, whatever the answer. */
    @Test
    fun planAsksWithTheDevicesZone() =
        runTest {
            answerTheDay()
            zone.value = "Pacific/Kiritimati"
            val model = model()
            advanceUntilIdle()
            val state = model.state.value
            val plan = BridgeResult.Ok(golden<PlanScreen>("plan-screen.json"))
            val day = BridgeResult.Ok(golden<PlanDayScreen>("plan-day-screen.json"))
            val swap = BridgeResult.Ok(golden<ProgramSwapScreen>("program-swap-screen.json"))
            fake.planAnswers += plan
            fake.planDayAnswers += day
            fake.programSwapAnswers += swap
            val lift = BridgeResult.Ok(golden<ExerciseScreen>("exercise-screen.json"))
            fake.exerciseAnswers += lift
            assertEquals(plan, model.plan())
            now = NOW + 1_000
            assertEquals(day, model.planDay("block-1", "day-1"))
            now = NOW + 2_000
            assertEquals(swap, model.programSwap(SWAP_A_LIFT))
            now = NOW + 3_000
            assertEquals(lift, model.exercise("barbell-bench-press"))
            assertEquals(listOf("barbell-bench-press"), fake.exerciseCalls)
            assertEquals(List(4) { StatusCall(NOW + it * 1_000, "Pacific/Kiritimati") }, fake.moments)
            assertEquals(listOf("block-1" to "day-1"), fake.planDayCalls)
            assertEquals(listOf(SWAP_A_LIFT), fake.programSwapCalls)

            val failed = BridgeResult.Failed(BridgeProblem.Storage)
            fake.planAnswers += failed
            assertEquals(failed, model.plan())
            assertEquals(1, fake.statusCalls.size)
            assertEquals(state, model.state.value)
        }

    /** As Plan's: for the moment and the zone of the call, the range as it was picked, and a failure is the page's to say. */
    @Test
    fun progressAndItsPagesAskForNowAndMoveNothing() =
        runTest {
            answerTheDay()
            zone.value = "Pacific/Kiritimati"
            val model = model()
            advanceUntilIdle()
            val state = model.state.value
            val progress = BridgeResult.Ok(golden<ProgressScreen>("progress-screen.json"))
            val shape = BridgeResult.Ok(golden<ShapeScreen>("shape-screen.json"))
            val score = BridgeResult.Ok(golden<ScoreScreen>("score-screen-agility.json"))
            fake.progressAnswers += progress
            fake.shapeAnswers += shape
            fake.scoreAnswers += score
            assertEquals(progress, model.progress("year"))
            now = NOW + 1_000
            assertEquals(shape, model.shape("month"))
            now = NOW + 2_000
            assertEquals(score, model.score("agility"))
            assertEquals(List(3) { StatusCall(NOW + it * 1_000, "Pacific/Kiritimati") }, fake.moments)
            assertEquals(listOf("year"), fake.progressCalls)
            assertEquals(listOf("month"), fake.shapeCalls)
            assertEquals(listOf("agility"), fake.scoreCalls)

            val failed = BridgeResult.Failed(BridgeProblem.Storage)
            fake.progressAnswers += failed
            assertEquals(failed, model.progress("year"))
            assertEquals(1, fake.statusCalls.size)
            assertEquals(state, model.state.value)
        }

    /** As Progress's. */
    @Test
    fun bodyAsksForNowAndMovesNothing() =
        runTest {
            answerTheDay()
            zone.value = "Pacific/Kiritimati"
            val model = model()
            advanceUntilIdle()
            val state = model.state.value
            val body = BridgeResult.Ok(golden<BodyScreen>("body-screen.json"))
            val failed = BridgeResult.Failed(BridgeProblem.Storage)
            fake.bodyAnswers += listOf(body, failed)
            assertEquals(body, model.body())
            assertEquals(failed, model.body())
            assertEquals(List(2) { StatusCall(NOW, "Pacific/Kiritimati") }, fake.moments)
            assertEquals(1, fake.statusCalls.size)
            assertEquals(state, model.state.value)
        }

    /** Reading moves nothing. One added sets the state with its status, so what counts photos asks again, and one that failed doesn't. */
    @Test
    fun aPhotoAddedMovesTheState() =
        runTest {
            answerTheDay()
            val model = model()
            advanceUntilIdle()
            val state = model.state.value
            val picture = byteArrayOf(1, -1, 0)
            val photos = BridgeResult.Ok(golden<PhotosScreen>("photos-screen.json"))
            val size = BridgeResult.Ok(golden<PhotoSize>("photo-size.json"))
            val failed = BridgeResult.Failed(BridgeProblem.Storage)
            fake.photosAnswers += photos
            fake.photoSizeAnswers += size
            fake.photoAnswers += BridgeResult.Ok(picture)
            assertEquals(photos, model.photos())
            assertEquals(size, model.photoSize(3024, 4032))
            assertEquals(BridgeResult.Ok(picture), model.photo("photo-1"))
            assertEquals(listOf("photo-1"), fake.photoCalls)

            fake.addPhotoAnswers += failed
            assertEquals(failed, model.addPhoto(PHOTO, picture))
            assertEquals(state, model.state.value)
            val added = AppStatus(onboarded = true, today = "2026-12-12", revision = 9, summary = null)
            fake.addPhotoAnswers += BridgeResult.Ok(added)
            assertEquals(BridgeResult.Ok(added), model.addPhoto(PHOTO, picture))
            assertEquals(AppState.Ready(added), model.state.value)
            assertEquals(List(2) { PHOTO to picture }, fake.addPhotoCalls)
        }

    /** As Progress's. */
    @Test
    fun historyAndASessionInItAskForNowAndMoveNothing() =
        runTest {
            answerTheDay()
            zone.value = "Pacific/Kiritimati"
            val model = model()
            advanceUntilIdle()
            val state = model.state.value
            val history = BridgeResult.Ok(golden<HistoryScreen>("history-screen.json"))
            val detail = BridgeResult.Ok(golden<SessionDetailScreen>("session-detail.json"))
            fake.historyAnswers += history
            fake.detailAnswers += detail
            assertEquals(history, model.history(60))
            now = NOW + 1_000
            assertEquals(detail, model.sessionDetail("session-1"))
            assertEquals(List(2) { StatusCall(NOW + it * 1_000, "Pacific/Kiritimati") }, fake.moments)
            assertEquals(listOf(60), fake.historyCalls)
            assertEquals(listOf("session-1"), fake.detailCalls)

            val failed = BridgeResult.Failed(BridgeProblem.Storage)
            fake.detailAnswers += failed
            assertEquals(failed, model.sessionDetail("session-1"))
            assertEquals(1, fake.statusCalls.size)
            assertEquals(state, model.state.value)
        }

    /** What a page that's left has saved, and a machine's own step: the screens there are, are from before it. */
    @Test
    fun aPagesSaveSaysWhereTheAppStands() =
        runTest {
            val model = readyModel()

            fun saved(revision: Long) = AppStatus(onboarded = true, revision, summary = null, today = "2026-12-12")
            fake.profileEditAnswers +=
                BridgeResult.Ok(golden<ProfileEditScreen>("profile-edit-screen.json").copy(done = saved(5)))
            model.profileEdit(ProfileEditRequest(save = true, null, null, ProfileTyping(null, null, null)))
            assertEquals(5L, model.mark?.revision)
            fake.gymEditAnswers += BridgeResult.Ok(golden<GymEditScreen>("gym-edit-screen.json").copy(done = saved(6)))
            model.gymEdit(GymEditRequest(save = true, null, null, tap = null))
            assertEquals(6L, model.mark?.revision)
            fake.weightStepAnswers +=
                BridgeResult.Ok(golden<WeightStepScreen>("weight-step-screen.json").copy(done = saved(7)))
            model.weightStep(WeightStepRequest("save", "leg-press", "20"))
            assertEquals(7L, model.mark?.revision)
        }

    /** The phase question's answer is a write with nothing done yet, so the screens hear of every answer (P218). */
    @Test
    fun everyNextBlockAnswerSaysWhereTheAppStands() =
        runTest {
            answerTheDay()
            val model = model()
            advanceUntilIdle()
            val asked = golden<NextBlockScreen>("next-block-question.json")
            val answered = asked.copy(status = asked.status.copy(revision = 8))
            fake.nextBlockAnswers += BridgeResult.Ok(asked)
            fake.nextBlockAnswers += BridgeResult.Ok(answered)
            val show = NextBlockRequest(action = "show", replan = false, phase = null, previewID = null)
            assertEquals(BridgeResult.Ok(asked), model.nextBlock(show))
            assertEquals(AppState.Ready(asked.status), model.state.value)
            val phase = show.copy(action = "phase", phase = "cutting")
            assertEquals(BridgeResult.Ok(answered), model.nextBlock(phase))
            assertEquals(AppState.Ready(answered.status), model.state.value)
            assertEquals(listOf(show, phase), fake.nextBlockCalls)

            val failed = BridgeResult.Failed(BridgeProblem.Storage)
            fake.nextBlockAnswers += failed
            assertEquals(failed, model.nextBlock(show))
            assertEquals(AppState.Ready(answered.status), model.state.value)
        }

    @Test
    fun aTapOnPlanSetsTheStateAndTheBarDoesnt() =
        runTest {
            answerTheDay()
            val model = model()
            advanceUntilIdle()
            val status = AppStatus(true, 9, null, "2026-12-12")
            fake.planTapAnswers += BridgeResult.Ok(status)
            assertEquals(BridgeResult.Ok(status), model.planAnswer(START_ASSESSMENT))
            assertEquals(AppState.Ready(status), model.state.value)
            assertEquals(listOf(START_ASSESSMENT), fake.planTapCalls)

            val bar = BridgeResult.Ok(golden<LiveBarScreen>("live-bar.json"))
            fake.liveBarAnswers += bar
            assertEquals(bar, model.liveBar())
            val failed = BridgeResult.Failed(BridgeProblem.Storage)
            fake.planTapAnswers += failed
            assertEquals(failed, model.planAnswer(START_ASSESSMENT))
            assertEquals(AppState.Ready(status), model.state.value)
            assertEquals(1, fake.statusCalls.size)
        }

    /** "Etc/GMT" is what Foundation answers for a zone it doesn't know: the phone's own name for it never goes to Swift. */
    @Test
    fun everyCallCarriesSwiftsZone() =
        runTest {
            answerTheDay()
            zone.value = null
            val model = model()
            val failed = BridgeResult.Failed(BridgeProblem.Unexpected)
            fake.onboardingAnswers += failed
            fake.completeAnswers += failed
            fake.todayAnswers += failed
            fake.tapAnswers += failed
            fake.lifeModeAnswers += failed
            fake.activityAnswers += failed
            fake.checkInAnswers += failed
            fake.planAnswers += failed
            fake.planDayAnswers += failed
            fake.programSwapAnswers += failed
            fake.nextBlockAnswers += failed
            fake.planTapAnswers += failed
            fake.exerciseAnswers += failed
            fake.liveBarAnswers += failed
            fake.bodyAnswers += failed
            fake.measurementAnswers += failed
            fake.photosAnswers += failed
            fake.addPhotoAnswers += failed
            fake.historyAnswers += failed
            fake.detailAnswers += failed
            fake.recordAnswers += failed
            fake.sessionAnswers += failed
            fake.finishAnswers += failed
            fake.summaryAnswers += failed
            fake.swapAnswers += failed
            fake.debugAnswers += BridgeResult.Ok(AppStatus(true, 0, null, "2026-12-12"))
            launch {
                model.onboarding(OnboardingRequest("welcome", 0, null, null, false, "en-US"))
                model.completeOnboarding(ANSWERS)
                model.today(null)
                model.todayAnswer(PUT_AWAY)
                model.lifeMode(NEW_VACATION)
                model.activity(LOG_ACTIVITY)
                model.checkIn(OPEN_CHECK_IN)
                model.plan()
                model.planDay("block-1", "day-1")
                model.programSwap(SWAP_A_LIFT)
                model.nextBlock(NextBlockRequest("show", false, null, null))
                model.planAnswer(START_ASSESSMENT)
                model.exercise("barbell-bench-press")
                model.liveBar()
                model.body()
                model.measurement(NEW_MEASUREMENT)
                model.photos()
                model.addPhoto(PHOTO, ByteArray(3))
                model.history(60)
                model.sessionDetail("session-1")
                model.recordAnswer(RecordRequest("delete", "session", "session-1"))
                model.session(SessionRequest.of(SessionActions.SHOW))
                model.finish(FinishRequest("session-1", 3, 3, emptyList(), tappedMillis = 0))
                model.summary("session-1")
                model.swapOptions(SwapRequest("item-1", ""))
                model.debugSession(NOTHING_ASKED)
            }
            advanceUntilIdle()
            assertTrue(fake.moments.isEmpty(), "Nothing goes before Swift has said its zone")

            zone.value = "Etc/GMT"
            advanceUntilIdle()
            assertEquals(List(26) { StatusCall(NOW, "Etc/GMT") }, fake.moments)
            assertEquals(listOf("Etc/GMT"), fake.statusCalls.map { it.zoneId })
        }

    /**
     * The app slept through a flight: the zone it knows is the old one until the check has run, so a read that didn't wait
     * would show, and act on, the old zone's day.
     */
    @Test
    fun aReadOnComingBackWaitsForTheZoneToBeChecked() =
        runTest {
            answerTheDay()
            now = Instant.parse("2026-12-13T12:00:00Z").toEpochMilli()
            val model = model()
            advanceUntilIdle()
            assertEquals("2026-12-13", model.today)

            val check = CompletableDeferred<Unit>()
            checkZone = {
                check.await()
                zone.value = "Pacific/Kiritimati"
            }
            model.refresh()
            advanceUntilIdle()
            assertEquals(listOf("Europe/Oslo"), fake.statusCalls.map { it.zoneId })

            check.complete(Unit)
            advanceUntilIdle()
            assertEquals(setOf("Pacific/Kiritimati"), fake.statusCalls.drop(1).mapTo(mutableSetOf()) { it.zoneId })
            assertEquals("2026-12-14", model.today)
        }

    /** What a call saves carries its zone (a session's own, setup's first day), so each goes in the zone its check found. */
    @Test
    fun everyCallWaitsForTheZoneToBeChecked() =
        runTest {
            answerTheDay()
            val model = model()
            advanceUntilIdle()
            val failed = BridgeResult.Failed(BridgeProblem.Unexpected)
            fake.onboardingAnswers += failed
            fake.completeAnswers += failed
            fake.todayAnswers += failed
            fake.tapAnswers += failed
            fake.lifeModeAnswers += failed
            fake.activityAnswers += failed
            fake.checkInAnswers += failed
            fake.planAnswers += failed
            fake.planDayAnswers += failed
            fake.programSwapAnswers += failed
            fake.nextBlockAnswers += failed
            fake.planTapAnswers += failed
            fake.exerciseAnswers += failed
            fake.liveBarAnswers += failed
            fake.bodyAnswers += failed
            fake.measurementAnswers += failed
            fake.photosAnswers += failed
            fake.addPhotoAnswers += failed
            fake.historyAnswers += failed
            fake.detailAnswers += failed
            fake.recordAnswers += failed
            fake.sessionAnswers += failed
            fake.finishAnswers += failed
            fake.summaryAnswers += failed
            fake.swapAnswers += failed
            fake.debugAnswers += BridgeResult.Ok(AppStatus(true, 0, null, "2026-12-12"))
            val calls =
                listOf<suspend () -> Unit>(
                    { model.onboarding(OnboardingRequest("welcome", 0, null, null, false, "en-US")) },
                    { model.completeOnboarding(ANSWERS) },
                    { model.today(null) },
                    { model.todayAnswer(PUT_AWAY) },
                    { model.lifeMode(NEW_VACATION) },
                    { model.activity(LOG_ACTIVITY) },
                    { model.checkIn(OPEN_CHECK_IN) },
                    { model.plan() },
                    { model.planDay("block-1", "day-1") },
                    { model.programSwap(SWAP_A_LIFT) },
                    { model.nextBlock(NextBlockRequest("show", false, null, null)) },
                    { model.planAnswer(START_ASSESSMENT) },
                    { model.exercise("barbell-bench-press") },
                    { model.liveBar() },
                    { model.body() },
                    { model.measurement(NEW_MEASUREMENT) },
                    { model.photos() },
                    { model.addPhoto(PHOTO, ByteArray(3)) },
                    { model.history(60) },
                    { model.sessionDetail("session-1") },
                    { model.recordAnswer(RecordRequest("delete", "session", "session-1")) },
                    { model.session(SessionRequest.of(SessionActions.SHOW)) },
                    { model.finish(FinishRequest("session-1", 3, 3, emptyList(), tappedMillis = 0)) },
                    { model.summary("session-1") },
                    { model.swapOptions(SwapRequest("item-1", "")) },
                    { model.debugSession(NOTHING_ASKED) },
                )
            // The phone is found in another zone before each.
            val found = calls.indices.map { if (it % 2 == 0) "Asia/Tokyo" else "Europe/Oslo" }
            calls.zip(found).forEach { (call, id) ->
                checkZone = {
                    delay(1_000)
                    zone.value = id
                }
                launch { call() }
                advanceUntilIdle()
            }
            assertEquals(found, fake.moments.map { it.zoneId })
        }

    /** The zone can change between the first read taking it and the model starting to follow it. */
    @Test
    fun aZoneThatChangedDuringTheFirstReadIsNotMissed() =
        runTest {
            answerTheDay()
            fake.hold = CompletableDeferred()
            val dispatcher = UnconfinedTestDispatcher(testScheduler)
            val model = LiftAppModel(fake, { now }, zone, {}, CoroutineScope(dispatcher), alarm, { inFront })
            zone.value = "Pacific/Kiritimati"
            fake.hold?.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf("Europe/Oslo", "Pacific/Kiritimati"), fake.statusCalls.map { it.zoneId })
            assertTrue(model.state.value is AppState.Ready)
        }

    @Test
    fun theDayMovesAtMidnightWithTheAppOpen() =
        runTest {
            answerTheDay()
            // 23:59:30 in Oslo.
            val model = modelFrom("2026-12-13T22:59:30Z")
            runCurrent()
            assertEquals("2026-12-13", model.today)
            val following = follow(model)
            advanceTimeBy(30_000)
            runCurrent()
            assertEquals("2026-12-14", model.today)
            following.cancelAndJoin()
        }

    @Test
    fun aClockSetBackMovesTheDayBackWithinAMinute() =
        runTest {
            answerTheDay()
            val model = modelFrom("2026-12-14T10:00:10Z")
            runCurrent()
            assertEquals("2026-12-14", model.today)
            val following = follow(model)
            runCurrent()
            now -= 24 * 60 * 60_000L
            advanceTimeBy(60_000)
            runCurrent()
            assertEquals("2026-12-13", model.today)
            following.cancelAndJoin()
        }

    @Test
    fun theClockReadsOnceAMinute() =
        runTest {
            answerTheDay()
            val model = modelFrom("2026-12-13T10:00:10Z")
            runCurrent()
            val following = follow(model)
            advanceTimeBy(5 * 60_000)
            runCurrent()
            // On the clock's minute, the first 50 seconds on.
            assertEquals((0 until 5).map { now + 50_000 + it * 60_000L }, fake.statusCalls.drop(1).map { it.nowMillis })
            following.cancelAndJoin()
        }

    /** The store fails for an hour: one snackbar, not sixty. */
    @Test
    fun aStoreThatGoesOnFailingSaysSoOnce() =
        runTest {
            answerTheDay()
            val model = modelFrom("2026-12-13T10:00:10Z")
            val said = said(model)
            runCurrent()
            val following = follow(model)
            repeat(3) { fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Storage) }
            advanceTimeBy(3 * 60_000)
            runCurrent()
            assertEquals(4, fake.statusCalls.size)
            assertEquals(listOf(BridgeProblem.Storage), said.map { it?.problem })

            // It works for a minute, then fails again: that is news.
            advanceTimeBy(60_000)
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            advanceTimeBy(60_000)
            runCurrent()
            assertEquals(6, fake.statusCalls.size)
            val storage = BridgeProblem.Storage
            assertEquals(listOf(storage, null, storage), said.map { it?.problem })

            // The person came back to the app, which reads whatever the minute is: they are told, however many failed before.
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            model.refresh()
            runCurrent()
            assertEquals(4, said.size)
            following.cancelAndJoin()
        }

    /** "Couldn't open your data" stays as it is, with its Try again: a read by the minute would blank it each time. */
    @Test
    fun theClockLeavesAFailedStateToThePerson() =
        runTest {
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.NewerData)
            val model = modelFrom("2026-12-13T10:00:10Z")
            runCurrent()
            val following = follow(model)
            advanceTimeBy(2 * 60_000)
            runCurrent()
            assertEquals(1, fake.statusCalls.size)
            assertEquals(AppState.Failed(BridgeProblem.NewerData), model.state.value)

            answerTheDay()
            model.refresh()
            advanceTimeBy(60_000)
            runCurrent()
            // Try again worked, and the clock is followed from there.
            assertEquals(3, fake.statusCalls.size)
            assertEquals("2026-12-13", model.today)
            following.cancelAndJoin()
        }

    @Test
    fun theClockStopsWhenItsScopeEnds() =
        runTest {
            answerTheDay()
            val model = modelFrom("2026-12-13T10:00:10Z")
            runCurrent()
            val following = follow(model)
            advanceTimeBy(60_000)
            val reads = fake.statusCalls.size
            assertEquals(2, reads)
            following.cancelAndJoin()
            advanceTimeBy(5 * 60_000)
            runCurrent()
            assertEquals(reads, fake.statusCalls.size)
        }

    @Test
    fun completingSetsReady() =
        runTest {
            fake.statusAnswers += ok(onboarded = false)
            fake.completeAnswers += ok(onboarded = true, revision = 5)
            val model = model()
            advanceUntilIdle()
            val result = model.completeOnboarding(ANSWERS)
            assertEquals(ok(onboarded = true, revision = 5), result)
            assertEquals(AppState.Ready(AppStatus(true, 5, null, "2026-12-12")), model.state.value)
            assertEquals(listOf(ANSWERS), fake.completeCalls)
        }

    @Test
    fun aFailedCompletionLeavesTheStateAsItWas() =
        runTest {
            fake.statusAnswers += ok(onboarded = false)
            fake.completeAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            val model = model()
            advanceUntilIdle()
            assertEquals(BridgeResult.Failed(BridgeProblem.Storage), model.completeOnboarding(ANSWERS))
            assertEquals(AppState.Ready(AppStatus(false, 0, null, "2026-12-12")), model.state.value)
        }

    @Test
    fun everyCallCarriesTheClockAndZone() =
        runTest {
            fake.statusAnswers += ok(onboarded = false)
            val model = model()
            advanceUntilIdle()
            assertEquals(StatusCall(NOW, "Europe/Oslo"), fake.statusCalls.single())

            now = NOW + 1000
            zone.value = "America/Los_Angeles"
            advanceUntilIdle()
            assertEquals(StatusCall(NOW + 1000, "America/Los_Angeles"), fake.statusCalls.last())
        }

    @Test
    fun skippingOnboardingFinishesWithTheStrongerGoal() =
        runTest {
            fake.statusAnswers += ok(onboarded = false)
            fake.onboardingAnswers += BridgeResult.Ok(screenFor(ANSWERS.copy(goals = emptyList())))
            fake.completeAnswers += ok(onboarded = true, revision = 5)
            val model = model()
            advanceUntilIdle()
            model.skipOnboarding()
            assertEquals("welcome", fake.onboardingCalls.single().step)
            assertEquals(null, fake.onboardingCalls.single().answers)
            assertEquals(listOf("stronger"), fake.completeCalls.single().goals)
            assertEquals(AppState.Ready(AppStatus(true, 5, null, "2026-12-12")), model.state.value)
        }

    @Test
    fun closingStopsFollowingTheZone() =
        runTest {
            fake.statusAnswers += ok(onboarded = true)
            val model = model()
            advanceUntilIdle()
            model.close()
            zone.value = "Asia/Tokyo"
            advanceUntilIdle()
            // No longer following the zone.
            assertEquals(1, fake.statusCalls.size)
        }

    // The store choice (P26).

    private class Built(
        val choice: LiftStoreChoice,
        val model: LiftAppModel,
        val bridge: FakeLiftAppBridge,
    )

    /** The close runs on SwiftThread, so wait for the work queued there before it. */
    private suspend fun swiftThreadIdle() = withContext(SwiftThread.dispatcher) {}

    private fun TestScope.models(built: MutableList<Built>) =
        LiftModels { choice, _, _, _, _ ->
            val bridge = FakeLiftAppBridge().also { it.statusAnswers += ok(onboarded = true) }
            LiftAppModel(
                bridge,
                { now },
                zone,
                {},
                CoroutineScope(StandardTestDispatcher(testScheduler)),
                FakeRestAlarm(),
                { true },
            ).also { built += Built(choice, it, bridge) }
        }

    @Test
    fun aRecreateKeepsTheModelItHas() =
        runTest {
            val built = mutableListOf<Built>()
            val models = models(built)
            val first = models.model(LiftStoreChoice.InMemory, freshLaunch = true)
            assertSame(first, models.model(LiftStoreChoice.InMemory, freshLaunch = false))
            assertSame(first, models.model(LiftStoreChoice.File, freshLaunch = false))
            assertEquals(1, built.size)
            swiftThreadIdle()
            assertEquals(0, built.single().bridge.closed)
        }

    @Test
    fun aFreshInMemoryLaunchGetsAFreshModel() =
        runTest {
            val built = mutableListOf<Built>()
            val models = models(built)
            val first = models.model(LiftStoreChoice.InMemory, freshLaunch = true)
            val second = models.model(LiftStoreChoice.InMemory, freshLaunch = true)
            assertNotSame(first, second)
            assertEquals(listOf(LiftStoreChoice.InMemory, LiftStoreChoice.InMemory), built.map { it.choice })
            swiftThreadIdle()
            assertEquals(listOf(1, 0), built.map { it.bridge.closed })
        }

    @Test
    fun aFreshFileLaunchKeepsTheFileModelButReopensOverAMemoryOne() =
        runTest {
            val built = mutableListOf<Built>()
            val models = models(built)
            val file = models.model(LiftStoreChoice.File, freshLaunch = true)
            assertSame(file, models.model(LiftStoreChoice.File, freshLaunch = true))

            val memory = models.model(LiftStoreChoice.InMemory, freshLaunch = true)
            assertNotSame(file, memory)
            val reopened = models.model(LiftStoreChoice.File, freshLaunch = true)
            assertNotSame(memory, reopened)
            assertEquals(
                listOf(LiftStoreChoice.File, LiftStoreChoice.InMemory, LiftStoreChoice.File),
                built.map { it.choice },
            )
            swiftThreadIdle()
            // The file model kept by the second call isn't closed; the memory one and the first file one are, once each.
            assertEquals(listOf(1, 1, 0), built.map { it.bridge.closed })
        }

    @Test
    fun aModelLetGoReadsNothingAndPublishesNothing() =
        runTest {
            fake.statusAnswers += ok(onboarded = false)
            fake.hold = CompletableDeferred()
            val model = model()
            advanceUntilIdle()
            assertEquals(AppState.Opening, model.state.value)
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            model.close()
            fake.hold?.complete(Unit)
            advanceUntilIdle()
            // The read that was under way finished after the close and published nothing.
            assertEquals(AppState.Opening, model.state.value)
            model.refresh()
            advanceUntilIdle()
            assertEquals(1, fake.statusCalls.size)
        }

    private fun screenFor(answers: OnboardingAnswers) =
        OnboardingScreen(
            step = "welcome",
            position = 0,
            count = 9,
            canContinue = true,
            isLast = false,
            reusedProfile = false,
            answers = answers,
            goals = emptyList(),
            pickedGoalLabels = emptyList(),
            focus = emptyList(),
            focusFull = false,
            dayOptions = emptyList(),
            minuteOptions = emptyList(),
            sessionLength = "",
            equipment = emptyList(),
            rooms = emptyList(),
            experience = emptyList(),
            phases = emptyList(),
            sexes = emptyList(),
            activities = emptyList(),
            timesOfDay = emptyList(),
            newActivity = RecurringAnswer("id", "bjj", listOf(2), 60, 8, "evening"),
            activityMinutes = Bounds(15, 240, 15),
            intensity = Bounds(1, 10, 1),
            birthYears = Bounds(1926, 2016, 1),
            heights = Bounds(50, 300, 1),
            typedInvalid = false,
            shown = ShownMeasures(null, null, null, null),
            assessmentWeeks = 4,
        )

    private companion object {
        const val NOW = 1_765_400_000_000L

        val NOTHING_ASKED =
            DebugSession(
                seedSampleData = false,
                outOfStep = false,
                strengthBlock = false,
                forgotClass = false,
                askRecovery = false,
                startSession = false,
                sessionAt = null,
                gymSauna = false,
                macro = null,
                sharedProfile = false,
            )

        val PUT_AWAY =
            TodayRequest(
                action = "putAway",
                rooms = null,
                week = "2026-12-07",
                sessionID = null,
                effort = null,
                recovered = null,
                recurringID = null,
                day = null,
                went = null,
                actionID = null,
            )

        val NEW_VACATION =
            LifeModeRequest(
                action = "show",
                periodID = null,
                choice = "vacation",
                draft = null,
                moved = null,
                change = null,
                query = null,
            )

        val LOG_ACTIVITY =
            ActivityRequest(save = false, declaredID = null, startMillis = null, week = null, draft = null)

        val PHOTO = PhotoRequest(id = "photo-1", pose = "front")

        val NEW_MEASUREMENT =
            MeasurementRequest(save = false, id = null, changed = null, text = null, draft = null)

        val SWAP_A_LIFT = ProgramSwapRequest(mesocycleID = "block-1", dayID = "day-1", slotID = "slot-1")

        val START_ASSESSMENT =
            PlanAnswer(
                action = "startAssessment",
                mesocycleID = null,
                dayID = null,
                slotID = null,
                exerciseID = null,
                periodID = null,
                on = null,
            )

        val OPEN_CHECK_IN =
            CheckInRequest(
                save = false,
                changed = null,
                test = null,
                text = null,
                benchmark = null,
                draft = null,
            )

        val ANSWERS =
            OnboardingAnswers(
                goals = listOf("stronger"),
                focus = emptyList(),
                daysPerWeek = 3,
                minutesPerSession = 45,
                preferredDays = listOf(1, 3, 5),
                equipment = "fullGym",
                weightUnit = "kg",
                lengthUnit = "cm",
                rooms = emptyList(),
                experience = "novice",
                recurring = emptyList(),
                sex = "male",
                birthYear = null,
                heightCm = null,
                bodyweightKg = null,
                waistCm = null,
                shouldersCm = null,
                phase = null,
            )
    }
}
