package dev.svindland.stadig.macro

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.macro.plan.CheckInsContent
import dev.svindland.stadig.macro.plan.PlanContent
import dev.svindland.stadig.macro.progress.ProgressContent
import dev.svindland.stadig.macro.progress.ProgressTaps
import dev.svindland.stadig.macro.progress.ShapeContent
import dev.svindland.stadig.macro.progress.ShapeTaps
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroPageState
import dev.svindland.stadig.macro.shared.MacroPlanState
import dev.svindland.stadig.macro.shared.MacroRange
import dev.svindland.stadig.macro.shared.MacroTodayState
import dev.svindland.stadig.macro.shared.checkIns
import dev.svindland.stadig.macro.shared.plan
import dev.svindland.stadig.macro.shared.progress
import dev.svindland.stadig.macro.shared.shape
import dev.svindland.stadig.macro.today.TodayContent
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test

/**
 * A page made again after the system has stopped the app: Swift has yet to be asked for what's on it, and once that's here the page is where
 * it was scrolled to. What's on it is the sample person's, from the real Swift. The Log opens at the hour instead.
 */
class RestoredPageTest {
    @get:Rule(order = 0)
    val app = ModelRule()

    @get:Rule(order = 1)
    val rule = createComposeRule()

    private val restoring = StateRestorationTester(rule)

    @Before
    fun seed() = app.seed("-seedSampleData", "-seedManagedCut")

    private fun <Screen> read(ask: suspend MacroAppModel.() -> BridgeResult<Screen>): Screen =
        (runBlocking { app.model.ask() } as BridgeResult.Ok).value

    /** [content] over [screen], swiped up in [page], is where it was once it's made again and has its answer. */
    private fun <Screen> assertKeepsItsPlace(
        screen: Screen,
        page: String,
        content: @Composable (Screen?) -> Unit,
    ) {
        val again = mutableStateOf<Screen?>(null)
        var restored = false
        restoring.setContent {
            // Low enough for each of them to scroll on any device.
            MacroTheme { Box(Modifier.size(320.dp, 360.dp)) { content(if (restored) again.value else screen) } }
        }

        fun place() =
            rule
                .onNodeWithTag(page)
                .fetchSemanticsNode()
                .config
                .getOrNull(SemanticsProperties.VerticalScrollAxisRange)
                ?.value
                ?.invoke()
        assertEquals(0f, place())
        rule.onNodeWithTag(page).performTouchInput { swipeUp() }
        rule.waitForIdle()
        val left = checkNotNull(place())
        assertTrue("It scrolls, to $left", left > 0f)
        restored = true
        restoring.emulateSavedInstanceStateRestore()
        rule.waitForIdle()
        rule.runOnIdle { again.value = screen }
        rule.waitForIdle()
        assertEquals(left, place())
    }

    @Test
    fun todayKeepsItsPlace() =
        assertKeepsItsPlace(read { today() }, "today.screen") {
            TodayContent(MacroTodayState(it, null), emptySet(), emptyMap(), todayTaps())
        }

    @Test
    fun planKeepsItsPlace() =
        assertKeepsItsPlace(read { plan() }, "plan.screen") {
            PlanContent(MacroPlanState(it, null), sent = null, held = emptySet(), taps())
        }

    @Test
    fun progressKeepsItsPlace() =
        assertKeepsItsPlace(read { progress(MacroRange.FIRST) }, "progress.screen") {
            ProgressContent(
                MacroPageState(it, null),
                MacroRange.FIRST,
                ProgressTaps(retry = {}, range = {}, weighIn = {}, shape = {}, sources = { error("Nobody asked") }),
            )
        }

    @Test
    fun yourShapeKeepsItsPlace() =
        assertKeepsItsPlace(read { shape() }, "shape.list") {
            ShapeContent(
                MacroPageState(it, null),
                from = "Today",
                ShapeTaps(back = {}, retry = {}, sources = { error("Nobody asked") }),
            )
        }

    @Test
    fun theCheckInsKeepTheirPlace() =
        assertKeepsItsPlace(read { checkIns() }, "checkIns.list") {
            CheckInsContent(
                MacroPageState(it, null),
                given = emptyMap(),
                onBack = {},
                onRetry = {},
                onAnswer = { _, _, _ -> },
            )
        }
}
