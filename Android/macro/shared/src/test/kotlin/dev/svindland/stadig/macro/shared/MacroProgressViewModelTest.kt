package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/**
 * Progress's and Your shape's ViewModels over a fake bridge: over which range they ask, and what is on the page meanwhile. When a page asks by
 * being shown is their reader's, which Plan's test holds (MacroPlanViewModelTest).
 */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroProgressViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private val scope = CoroutineScope(dispatcher)
    private val moment = CallMoment(7L, "Europe/Oslo")

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
        fake.statusAnswers +=
            BridgeResult.Ok(MacroAppStatus(true, revision = 1, analysis = 1, today = "2026-12-16", supplements = false))
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun model() = MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, scope)

    private fun MacroProgressViewModel.shown(): Job = scope.launch { state.collect {} }

    private fun answers(vararg screens: MacroProgressScreen) {
        screens.forEach { fake.progressAnswers += BridgeResult.Ok(it) }
    }

    private fun asked() = fake.progressCalls.map { it.first.range }

    @Test
    fun itBeginsAtTwoMonths() =
        runTest {
            answers(ProgressFixtures.CUT)
            val progress = MacroProgressViewModel(model(), SavedStateHandle())
            assertEquals(0, fake.progressCalls.size, "It isn't shown")
            progress.shown()
            assertEquals(MacroRange.TWO_MONTHS, progress.range.value)
            assertEquals(listOf(MacroProgressRequest(60) to moment), fake.progressCalls)
            assertEquals(MacroPageState(ProgressFixtures.CUT, null), progress.state.value)
        }

    @Test
    fun anotherRangeIsAskedForAtOnce() =
        runTest {
            answers(ProgressFixtures.CUT, ProgressFixtures.OWN)
            val progress = MacroProgressViewModel(model(), SavedStateHandle())
            progress.shown()
            val hold = CompletableDeferred<Unit>()
            fake.progressHold = hold
            progress.show(MacroRange.YEAR)
            assertEquals(listOf(60, 365), asked())
            assertEquals(MacroRange.YEAR, progress.range.value, "The picker has moved")
            assertEquals(
                60,
                progress.state.value.screen
                    ?.range,
                "What's on the page says what it's over",
            )
            hold.complete(Unit)
            assertEquals(MacroPageState(ProgressFixtures.OWN, null), progress.state.value)
            progress.show(MacroRange.YEAR)
            assertEquals(2, fake.progressCalls.size, "It's that one already")
        }

    /** The last one tapped is the one that's shown, whichever is answered last. */
    @Test
    fun anAnswerForTheRangeBeforeIsDropped() =
        runTest {
            answers(ProgressFixtures.CUT, ProgressFixtures.ASSESSMENT, ProgressFixtures.OWN)
            val progress = MacroProgressViewModel(model(), SavedStateHandle())
            progress.shown()
            val hold = CompletableDeferred<Unit>()
            fake.progressHold = hold
            progress.show(MacroRange.MONTH)
            progress.show(MacroRange.YEAR)
            hold.complete(Unit)
            assertEquals(listOf(60, 30, 365), asked())
            assertEquals(
                365,
                progress.state.value.screen
                    ?.range,
            )
        }

    /** The page has the old range's weight and the problem, and trying again is for the new one. */
    @Test
    fun aRangeThatCantBeReadLeavesTheOneBefore() =
        runTest {
            answers(ProgressFixtures.CUT)
            val progress = MacroProgressViewModel(model(), SavedStateHandle())
            progress.shown()
            fake.progressAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            progress.show(MacroRange.YEAR)
            assertEquals(MacroPageState(ProgressFixtures.CUT, BridgeProblem.Storage), progress.state.value)
            answers(ProgressFixtures.OWN)
            progress.retry()
            assertEquals(listOf(60, 365, 365), asked())
            assertEquals(MacroPageState(ProgressFixtures.OWN, null), progress.state.value)
        }

    /** The app is closed for room and comes back to the range it had; a new launch has no such thing saved. */
    @Test
    fun theRangeIsKept() =
        runTest {
            answers(ProgressFixtures.CUT, ProgressFixtures.OWN, ProgressFixtures.OWN)
            val saved = SavedStateHandle()
            val model = model()
            val before = MacroProgressViewModel(model, saved)
            before.shown()
            before.show(MacroRange.YEAR)
            val after = MacroProgressViewModel(model, saved)
            assertEquals(MacroRange.YEAR, after.range.value)
            after.shown()
            assertEquals(listOf(60, 365, 365), asked())
        }

    @Test
    fun yourShapeIsAskedForWhileItsShown() =
        runTest {
            val shape = MacroShapeViewModel(model())
            assertEquals(0, fake.shapeCalls.size)
            fake.shapeAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            scope.launch { shape.state.collect {} }
            assertEquals(listOf(moment), fake.shapeCalls)
            assertNull(shape.state.value.screen)
            fake.shapeAnswers += BridgeResult.Ok(ProgressFixtures.SHAPE)
            shape.retry()
            assertEquals(MacroPageState(ProgressFixtures.SHAPE, null), shape.state.value)
        }

    @Test
    fun aPagesSourcesAreAskedForByItsName() =
        runTest {
            fake.sourcesAnswers += BridgeResult.Ok(ProgressFixtures.SOURCES)
            assertEquals(BridgeResult.Ok(ProgressFixtures.SOURCES), model().sources("progress.weight"))
            assertEquals(listOf("progress.weight" to moment), fake.sourcesCalls)
        }
}
