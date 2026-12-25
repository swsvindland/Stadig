package dev.svindland.stadig.lift

import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.history.HistoryContent
import dev.svindland.stadig.lift.history.OnHistory
import dev.svindland.stadig.lift.history.SessionDetailContent
import dev.svindland.stadig.lift.history.historyPatterns
import dev.svindland.stadig.lift.plan.OnPlan
import dev.svindland.stadig.lift.plan.PlanContent
import dev.svindland.stadig.lift.progress.OnProgress
import dev.svindland.stadig.lift.progress.ProgressContent
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.shared.ProgressRange
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import java.time.Instant
import java.time.ZoneId

/**
 * A page made again after the system has stopped the app: Swift has yet to be asked for what's on it, and once that's here the page is where
 * it was scrolled to. What's on it is the sample lifter's, from the real Swift.
 */
class RestoredPageTest {
    @get:Rule
    val rule = createComposeRule()

    private val restoring = StateRestorationTester(rule)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val model =
        LiftAppModel(
            RealLiftAppBridge("", inMemory = true),
            { NOON },
            MutableStateFlow("Europe/Oslo"),
            {},
            scope,
            RestAlarm.None,
            { true },
        )

    @Before
    fun seed() {
        val arguments = LaunchArguments.parse(listOf("-seedSampleData"), debug = true)
        runBlocking { model.debugSession(checkNotNull(arguments.debugSession)) }
    }

    @After
    fun letGo() {
        model.close()
        scope.cancel()
    }

    private fun <Screen> read(ask: suspend LiftAppModel.() -> BridgeResult<Screen>): Screen =
        (runBlocking { model.ask() } as BridgeResult.Ok).value

    /** [content] over [screen], swiped up in [page], is where it was once it's made again and has its answer. */
    private fun <Screen> assertKeepsItsPlace(
        screen: Screen,
        page: String,
        content: @Composable (PageState<Screen>) -> Unit,
    ) {
        val answered = PageState(screen, null)
        val again = mutableStateOf(PageState<Screen>(null, null))
        var restored = false
        restoring.setContent {
            StadigTheme(accent = Ink.lift) { content(if (restored) again.value else answered) }
        }

        // For a list it's by the row that's first and how far that has gone, for a column in pixels.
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
        rule.runOnIdle { again.value = answered }
        rule.waitForIdle()
        assertEquals(left, place())
    }

    @Test
    fun historyKeepsItsPlace() =
        assertKeepsItsPlace(read { history(60) }, "history.screen") {
            HistoryContent(it, emptySet(), historyPatterns(ZoneId.of("Europe/Oslo")), OnHistory())
        }

    @Test
    fun progressKeepsItsPlace() =
        assertKeepsItsPlace(read { progress(ProgressRange.MONTH.token) }, "progress.screen") {
            ProgressContent(it, ProgressRange.MONTH, OnProgress())
        }

    @Test
    fun planKeepsItsPlace() = assertKeepsItsPlace(read { plan() }, "plan.screen") { PlanContent(it, OnPlan()) }

    @Test
    fun aSessionKeepsItsPlace() {
        val rows = read { history(60) }.months.flatMap { it.rows }
        val session = rows.first { it.kind == "session" }.id
        assertKeepsItsPlace(read { sessionDetail(session) }, "sessionDetail.screen") {
            SessionDetailContent(it, DetailFrom.HISTORY, {}, {})
        }
    }

    private companion object {
        /** Noon in Oslo. */
        val NOON = Instant.parse("2026-12-16T11:00:00Z").toEpochMilli()
    }
}
