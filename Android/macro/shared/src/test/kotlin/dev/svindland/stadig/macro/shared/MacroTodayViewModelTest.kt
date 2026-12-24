package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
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

/** Today's ViewModel over a fake bridge: when it asks Swift for the screen, and what a failure leaves. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroTodayViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private var clock = 7L

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun status(
        revision: Long = 1,
        today: String = "2026-12-16",
        analysis: Long = 1,
    ) = BridgeResult.Ok(MacroAppStatus(onboarded = true, revision = revision, analysis = analysis, today = today))

    private fun screen(calories: Int) =
        BridgeResult.Ok(TodayFixtures.PLANNED.copy(hero = TodayFixtures.PLANNED.hero.copy(calories = calories)))

    private fun model() =
        MacroAppModel(fake, { clock }, MutableStateFlow("Europe/Oslo"), {}, CoroutineScope(dispatcher))

    /** The page is up: its state is collected, until the job is cancelled or the test ends. */
    private fun TestScope.show(viewModel: MacroTodayViewModel): Job =
        backgroundScope.launch(dispatcher) { viewModel.state.collect {} }

    private val MacroTodayViewModel.calories: Int?
        get() =
            state.value.screen
                ?.hero
                ?.calories

    @Test
    fun itAsksOnceItsShown() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += screen(336)
            val viewModel = MacroTodayViewModel(model())
            assertEquals(emptyList(), fake.todayCalls)
            show(viewModel)
            assertEquals(336, viewModel.calories)
            assertNull(viewModel.state.value.problem)
            assertEquals(listOf(CallMoment(7L, "Europe/Oslo")), fake.todayCalls)
        }

    @Test
    fun aNewRevisionPullsOnce() =
        runTest {
            fake.statusAnswers += listOf(status(revision = 1), status(revision = 2))
            fake.todayAnswers += listOf(screen(336), screen(100))
            val model = model()
            val viewModel = MacroTodayViewModel(model)
            show(viewModel)
            clock = 8L
            model.refresh()
            assertEquals(100, viewModel.calories)
            assertEquals(listOf(7L, 8L), fake.todayCalls.map { it.nowMillis })
        }

    @Test
    fun aNewDayPullsOnce() =
        runTest {
            fake.statusAnswers += listOf(status(today = "2026-12-16"), status(today = "2026-12-17"))
            fake.todayAnswers += listOf(screen(336), screen(2200))
            val model = model()
            val viewModel = MacroTodayViewModel(model)
            show(viewModel)
            model.refresh()
            assertEquals(2200, viewModel.calories)
            // The minutes after midnight read the new day again, and pull nothing.
            model.refresh()
            model.refresh()
            assertEquals(4, fake.statusCalls.size)
            assertEquals(2, fake.todayCalls.size)
        }

    /** Food logged for later comes due with nothing written and on the same day: only the analysis says so. */
    @Test
    fun aNewAnalysisPullsOnce() =
        runTest {
            fake.statusAnswers += listOf(status(analysis = 1), status(analysis = 2))
            fake.todayAnswers += listOf(screen(336), screen(960))
            val model = model()
            val viewModel = MacroTodayViewModel(model)
            show(viewModel)
            model.refresh()
            assertEquals(960, viewModel.calories)
            model.refresh()
            assertEquals(2, fake.todayCalls.size)
        }

    @Test
    fun theSameStatusPullsNothing() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += screen(336)
            val model = model()
            val viewModel = MacroTodayViewModel(model)
            show(viewModel)
            model.refresh()
            model.refresh()
            assertEquals(3, fake.statusCalls.size)
            assertEquals(1, fake.todayCalls.size)
            assertEquals(336, viewModel.calories)
        }

    /** Another tab is shown, and food is logged there. Each write is read once by what shows it, and not by this too. */
    @Test
    fun aPageThatIsntShownAsksNothingAndOnceWhenItsBack() =
        runTest {
            fake.statusAnswers += listOf(status(revision = 1), status(revision = 2), status(revision = 2, analysis = 2))
            fake.todayAnswers += listOf(screen(336), screen(100))
            val model = model()
            val viewModel = MacroTodayViewModel(model)
            show(viewModel).cancel()
            model.refresh()
            model.refresh()
            assertEquals(1, fake.todayCalls.size)
            assertEquals(336, viewModel.calories)

            show(viewModel)
            assertEquals(2, fake.todayCalls.size)
            assertEquals(100, viewModel.calories)
        }

    @Test
    fun aPageBackWithNothingNewAsksNothing() =
        runTest {
            fake.statusAnswers += status()
            fake.todayAnswers += screen(336)
            val model = model()
            val viewModel = MacroTodayViewModel(model)
            show(viewModel).cancel()
            model.refresh()
            show(viewModel)
            assertEquals(1, fake.todayCalls.size)
            assertEquals(336, viewModel.calories)
        }

    @Test
    fun aFailureKeepsTheLastScreenAndTriesAgain() =
        runTest {
            fake.statusAnswers += listOf(status(revision = 1), status(revision = 2))
            fake.todayAnswers += listOf(screen(336), BridgeResult.Failed(BridgeProblem.Unexpected), screen(100))
            val model = model()
            val viewModel = MacroTodayViewModel(model)
            show(viewModel)
            model.refresh()
            assertEquals(BridgeProblem.Unexpected, viewModel.state.value.problem)
            assertEquals(336, viewModel.calories)
            viewModel.retry()
            assertNull(viewModel.state.value.problem)
            assertEquals(100, viewModel.calories)
        }

    @Test
    fun aSlowAnswerNeverReplacesANewerOne() =
        runTest {
            val slow = CompletableDeferred<Unit>()
            fake.statusAnswers += listOf(status(revision = 1), status(revision = 2))
            fake.todayAnswers += listOf(screen(336), screen(100))
            fake.todayHold = slow
            val model = model()
            val viewModel = MacroTodayViewModel(model)
            show(viewModel)
            assertNull(viewModel.state.value.screen)
            model.refresh()
            assertEquals(100, viewModel.calories)
            slow.complete(Unit)
            assertEquals(100, viewModel.calories)
        }
}
