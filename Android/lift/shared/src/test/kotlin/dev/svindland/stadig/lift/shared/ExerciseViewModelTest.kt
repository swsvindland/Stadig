package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModelStore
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
import kotlin.test.assertTrue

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

    /** The two buttons are two answers to one thing: when the second works, the first has nothing left to say. */
    @Test
    fun theOtherAnswerSettlesOneThatFailed() =
        runTest {
            val exercise = viewModel()
            val pairs =
                listOf<(Boolean) -> Unit>(
                    { exercise.setAside(it) },
                    { exercise.ruleOut(KNEE, it) },
                )
            for (tap in pairs) {
                fake.planTapAnswers += STORAGE
                tap(false)
                assertNotNull(world.model.problem.value)
                tap(true)
                assertNull(world.model.problem.value)
            }
        }

    /** "Set aside", and back before the answer: a save that failed is said on the page under it. */
    @Test
    fun whatFailedIsSaidThoughItsPageHasGone() =
        runTest {
            val screens = ViewModelStore()
            val exercise = viewModel().also { screens.put("exercise", it) }
            fake.planTapAnswers += STORAGE
            val hold = CompletableDeferred<Unit>()
            fake.planTapHold = hold
            exercise.setAside(true)
            screens.clear()
            hold.complete(Unit)
            assertNotNull(world.model.problem.value)
            world.model.tryAgain()
            assertTrue(aside)
            assertNull(world.model.problem.value)
        }

    /** An injury's sheet whose Save failed has dates, joints and a note in it as well: it can still be tried again. */
    @Test
    fun anInjurysAnswerLeavesItsUnsavedSheet() =
        runTest {
            val sheet = golden<LifeModeScreen>("life-mode-screen.json").copy(done = null)
            val sheets = TodaySheetsViewModel(world.model, SavedStateHandle())
            fake.lifeModeAnswers += BridgeResult.Ok(sheet)
            sheets.open(TodaySheet.LifeMode(periodID = KNEE, choice = null))
            fake.lifeModeAnswers += STORAGE
            sheets.saveLifeMode()
            sheets.close()
            val unsaved = checkNotNull(world.model.problem.value)
            assertTrue(unsaved.write)
            viewModel().ruleOut(KNEE, false)
            assertEquals(setOf(WRIST), out)
            assertEquals(unsaved, world.model.problem.value)
        }
}

private const val BENCH = "barbell-bench-press"
private const val KNEE = "2C8B4F63-1D7E-4A9F-8B32-6E4D9C8A7F21"
private const val WRIST = "7D1A5E94-3B60-4F28-9C75-8E2F0B6D4A13"
