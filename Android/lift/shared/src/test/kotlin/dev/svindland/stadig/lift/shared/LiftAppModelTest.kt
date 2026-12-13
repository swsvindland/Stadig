package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.withContext
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotSame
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
    private val zone = MutableStateFlow("Europe/Oslo")
    private var now = NOW
    private var inFront = false

    private fun TestScope.model() =
        LiftAppModel(fake, { now }, zone, CoroutineScope(StandardTestDispatcher(testScheduler)), alarm, { inFront })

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
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.restScreen(endsAtMillis = 5_000))
            model.session(SessionRequest.of(SessionActions.LOG, rating = "green"))
            assertEquals(listOf(RestAlarmRequest("session-1", 5_000, "Set 2 of 3")), alarm.sets)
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
            model.finish(FinishRequest("session-1", 3, 3, emptyList()))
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
            model.finish(FinishRequest("session-1", 3, 3, emptyList()))
            val finish = fake.log.indexOf("finish")
            assertTrue(finish > 0)
            assertEquals("alarm.cancel", fake.log[finish - 1])
        }

    @Test
    fun aFailedFinishSetsTheAlarmAgain() =
        runTest {
            val model = readyModel()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.restScreen(endsAtMillis = 5_000))
            model.session(SessionRequest.of(SessionActions.LOG, rating = "green"))
            fake.finishAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            model.finish(FinishRequest("session-1", 3, 3, emptyList()))
            val tail = fake.log.takeLast(3)
            assertEquals(listOf("alarm.cancel", "finish", "alarm.set"), tail)
        }

    @Test
    fun discardCancelsTheAlarm() =
        runTest {
            val model = readyModel()
            fake.sessionAnswers += LiveFixtures.ok(LiveFixtures.noSession())
            model.session(SessionRequest.of(SessionActions.DISCARD))
            val discard = fake.log.indexOf("session:discard")
            assertEquals("alarm.cancel", fake.log[discard - 1])
        }

    @Test
    fun aFailedReadWhileReadyKeepsReady() =
        runTest {
            val model = readyModel()
            val problems = mutableListOf<BridgeProblem>()
            backgroundScope.launch(
                UnconfinedTestDispatcher(testScheduler),
            ) { model.problems.collect { problems += it } }
            advanceUntilIdle()
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Unexpected)
            model.refresh()
            advanceUntilIdle()
            assertTrue(model.state.value is AppState.Ready)
            assertEquals(listOf<BridgeProblem>(BridgeProblem.Unexpected), problems)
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
        LiftModels { choice, _ ->
            val bridge = FakeLiftAppBridge().also { it.statusAnswers += ok(onboarded = true) }
            LiftAppModel(bridge, { now }, zone, CoroutineScope(StandardTestDispatcher(testScheduler)), FakeRestAlarm())
                .also { built += Built(choice, it, bridge) }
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
            typedInvalid = false,
            shown = ShownMeasures(null, null, null, null),
            assessmentWeeks = 4,
        )

    private companion object {
        const val NOW = 1_765_400_000_000L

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
