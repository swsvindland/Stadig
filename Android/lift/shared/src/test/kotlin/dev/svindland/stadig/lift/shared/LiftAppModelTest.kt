package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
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
    private val zone = MutableStateFlow("Europe/Oslo")
    private var now = NOW

    private fun TestScope.model() =
        LiftAppModel(fake, { now }, zone, CoroutineScope(StandardTestDispatcher(testScheduler)))

    private fun ok(
        onboarded: Boolean,
        revision: Long = 0,
        today: String = "2026-12-12",
    ) = BridgeResult.Ok(AppStatus(onboarded, revision, null, today))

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
        LiftModels { choice ->
            val bridge = FakeLiftAppBridge().also { it.statusAnswers += ok(onboarded = true) }
            LiftAppModel(bridge, { now }, zone, CoroutineScope(StandardTestDispatcher(testScheduler)))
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
