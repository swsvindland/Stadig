package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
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

/** An exercise's page and what its buttons change, over a fake that keeps what it was told as Swift does. */
@OptIn(ExperimentalCoroutinesApi::class)
class ExerciseViewModelTest {
    private val dispatcher = UnconfinedTestDispatcher()
    private val world = PlanWorld(dispatcher)
    private val fake = world.fake
    private val golden = golden<ExerciseScreen>("exercise-screen.json")
    private var aside = false

    /** The injuries that rule it out, by period. */
    private val out = mutableSetOf(KNEE, WRIST)

    private fun page() = golden.copy(action = if (aside) "allowBack" else "setAside")

    @BeforeTest
    fun setUp() {
        Dispatchers.setMain(dispatcher)
        fake.exerciseNow = { BridgeResult.Ok(page()) }
        fake.planTapNow = { answer ->
            when (answer.action) {
                "setAside" -> aside = true
                "allowBack" -> aside = false
                "allow" -> out -= checkNotNull(answer.periodID)
                "ruleOut" -> out += checkNotNull(answer.periodID)
            }
            world.saved()
        }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun viewModel() = ExerciseViewModel(world.model, BENCH)

    @Test
    fun setAsideShowsAllowBack() =
        runTest {
            val exercise = viewModel()
            world.show(this, exercise.state)
            assertEquals(listOf(BENCH), fake.exerciseCalls)
            assertEquals(
                "setAside",
                exercise.state.value.screen
                    ?.action,
            )
            exercise.setAside(true)
            assertEquals(
                "allowBack",
                exercise.state.value.screen
                    ?.action,
            )
            exercise.setAside(false)
            assertEquals(
                "setAside",
                exercise.state.value.screen
                    ?.action,
            )
            assertEquals(
                listOf("setAside", "allowBack").map { NO_ANSWER.copy(action = it, exerciseID = BENCH) },
                fake.planTapCalls,
            )
        }

    @Test
    fun aFailedReadCanBeTriedAgain() =
        runTest {
            fake.exerciseAnswers += STORAGE
            val exercise = viewModel()
            world.show(this, exercise.state)
            assertEquals(PageState(null, BridgeProblem.Storage), exercise.state.value)
            exercise.retry()
            assertEquals(PageState(page(), null), exercise.state.value)
        }

    @Test
    fun aDoubleTapSetsItAsideOnce() =
        runTest {
            val exercise = viewModel()
            val hold = CompletableDeferred<Unit>()
            fake.planTapHold = hold
            exercise.setAside(true)
            exercise.setAside(true)
            hold.complete(Unit)
            assertEquals(1, fake.planTapCalls.size)
        }

    /** Each injury has a say of its own: a tap on one doesn't stand in for the other's, and one that fails is said. */
    @Test
    fun eachInjuryIsAnsweredByItself() =
        runTest {
            val exercise = viewModel()
            val hold = CompletableDeferred<Unit>()
            fake.planTapHold = hold
            fake.planTapAnswers += STORAGE
            exercise.ruleOut(KNEE, false)
            exercise.ruleOut(WRIST, false)
            hold.complete(Unit)
            assertEquals(setOf(KNEE), out)
            world.model.tryAgain()
            assertEquals(emptySet(), out)
            exercise.ruleOut(KNEE, true)
            assertEquals(
                listOf("allow" to KNEE, "allow" to WRIST, "allow" to KNEE, "ruleOut" to KNEE).map { (action, period) ->
                    NO_ANSWER.copy(action = action, exerciseID = BENCH, periodID = period)
                },
                fake.planTapCalls,
            )
        }

    /** An injury's sheet whose Save failed and was left has the older answer in it: tried again, it would take this one back. */
    @Test
    fun anInjurysAnswerSettlesItsUnsavedSheet() =
        runTest {
            var savedAgain = 0
            val unsaved = AppProblem(BridgeProblem.Storage, write = true, again = { savedAgain += 1 })
            world.model.say(TodaySheet.LifeMode(periodID = KNEE, choice = null), unsaved)
            val exercise = viewModel()
            // Another injury's is its own.
            exercise.ruleOut(WRIST, false)
            assertEquals(unsaved, world.model.problem.value)
            // Not while this one isn't saved.
            fake.planTapAnswers += STORAGE
            exercise.ruleOut(KNEE, false)
            assertNotNull(world.model.problem.value)
            world.model.tryAgain()
            assertEquals(1, savedAgain)
            // Now it is, and the older one is out of date.
            assertNull(world.model.problem.value)
        }
}

private const val BENCH = "barbell-bench-press"
private const val KNEE = "2C8B4F63-1D7E-4A9F-8B32-6E4D9C8A7F21"
private const val WRIST = "7D1A5E94-3B60-4F28-9C75-8E2F0B6D4A13"
