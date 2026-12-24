package dev.svindland.stadig.macro

import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.lifecycle.Lifecycle
import dev.svindland.stadig.macro.shared.MacroFoodsRequest
import dev.svindland.stadig.macro.shared.MacroLogRequest
import dev.svindland.stadig.macro.shared.deleteFoods
import dev.svindland.stadig.macro.shared.logDay
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.UUID

/** The app's tabs, over the real Swift core with the sample person's log: where each is left, and where Back goes. */
class MainTabsTest {
    @get:Rule(order = 0)
    val app = ModelRule()

    @get:Rule(order = 1)
    val rule = createAndroidComposeRule<ComponentActivity>()

    private val screen by lazy { StateRestorationTester(rule) }
    private val scenario get() = rule.activityRule.scenario

    private fun open(
        vararg arguments: String,
        waitFor: String,
    ) {
        app.seed("-seedSampleData", "-seedPlan", "-seedToday")
        val parsed = LaunchArguments.parse(arguments.toList(), debug = true)
        screen.setContent { MacroTheme { RootScreen(app.model, parsed, clock = { app.now }) } }
        waitFor(waitFor)
    }

    private fun openOnMonday() {
        open("-tab", "log", "-daysAgo", "2", waitFor = "log.date")
        waitForDay(MONDAY)
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(tag: String) = rule.waitUntil(timeoutMillis = READY_MILLIS) { exists(tag) }

    private fun waitForDay(day: String) =
        rule.waitUntil(timeoutMillis = READY_MILLIS) {
            rule.onAllNodesWithTag("log.date").fetchSemanticsNodes().any { node ->
                node.config
                    .getOrNull(SemanticsProperties.Text)
                    ?.single()
                    ?.text == day
            }
        }

    private fun choose(tab: String) {
        rule.onNodeWithTag(tab).performClick()
        waitFor(if (tab == "tab.today") "today.screen" else "log.date")
    }

    private fun back() = rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }

    @Test
    fun theBarHasTheTabsThereAre() {
        open(waitFor = "today.screen")
        rule.onAllNodes(SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Tab)).assertCountEquals(2)
        rule.onNodeWithTag("tab.today").assertIsSelected()
        rule.onNodeWithTag("tab.log").assertIsNotSelected()
        choose("tab.log")
        rule.onNodeWithTag("tab.log").assertIsSelected()
        assertFalse("Two pages at once", exists("today.screen"))
        waitForDay(TODAY)
    }

    @Test
    fun switchingTabsKeepsEachPlace() {
        open(waitFor = "today.thisWeek")

        fun scrolled() =
            rule
                .onNodeWithTag("today.screen")
                .fetchSemanticsNode()
                .config[SemanticsProperties.VerticalScrollAxisRange]
                .value()
        rule.onNodeWithTag("today.screen").performTouchInput { swipeUp() }
        rule.waitForIdle()
        val place = scrolled()
        assertTrue("Today doesn't scroll here", place > 0)
        choose("tab.log")
        choose("tab.today")
        assertEquals(place, scrolled(), 0f)
    }

    @Test
    fun backGoesFromLogToToday() {
        open(waitFor = "today.screen")
        assertFalse("Today keeps Back", rule.activity.onBackPressedDispatcher.hasEnabledCallbacks())
        choose("tab.log")
        back()
        waitFor("today.screen")
        rule.onNodeWithTag("tab.today").assertIsSelected()
        assertFalse("Today keeps Back", rule.activity.onBackPressedDispatcher.hasEnabledCallbacks())
    }

    @Test
    fun aRecreateKeepsTheTabAndTheDay() {
        openOnMonday()
        screen.emulateSavedInstanceStateRestore()
        waitForDay(MONDAY)
        rule.onNodeWithTag("tab.log").assertIsSelected()

        // The launch's day is for the launch: today, chosen since, is what the next one finds.
        choose("tab.today")
        choose("tab.log")
        waitForDay(TODAY)
        screen.emulateSavedInstanceStateRestore()
        rule.waitForIdle()
        waitForDay(TODAY)
    }

    @Test
    fun aTapOnTheTabShownKeepsItsDay() {
        openOnMonday()
        choose("tab.log")
        rule.waitForIdle()
        waitForDay(MONDAY)
    }

    @Test
    fun theLogTabIsBackOnTodayHoweverItsLeft() {
        openOnMonday()
        val visit = app.model.logVisit
        back()
        waitFor("today.screen")
        assertEquals("Leaving ends the visit", visit + 1, app.model.logVisit)
        choose("tab.log")
        waitForDay(TODAY)
    }

    @Test
    fun tenMinutesAwayIsAnotherVisit() {
        openOnMonday()
        away(9 * MINUTE)
        waitForDay(MONDAY)
        away(10 * MINUTE)
        waitForDay(TODAY)
        rule.onNodeWithTag("tab.log").assertIsSelected()
    }

    /** Leaves the app for [millis]. */
    private fun away(millis: Long) {
        scenario.moveToState(Lifecycle.State.CREATED)
        app.now += millis
        scenario.moveToState(Lifecycle.State.RESUMED)
        rule.waitForIdle()
    }

    /** A rotation stops the activity as leaving the app does, and the Now row's chips would be another hour's after it. */
    @Test
    fun aScreenMadeAgainIsNoTimeAway() {
        openOnMonday()
        val visit = app.model.logVisit
        scenario.recreate()
        assertEquals(visit, app.model.logVisit)
    }

    /** The tabs are still there to press while what was done can be taken back. */
    @Test
    fun whatWasDoneIsSaidOverTheBar() {
        open(waitFor = "today.screen")
        val food =
            runBlocking {
                val day = app.model.logDay(MacroLogRequest(day = null, visit = app.model.logVisit)) as BridgeResult.Ok
                day.value.items
                    .firstNotNullOf { it.meal }
                    .foods
                    .first()
            }
        val delete = MacroFoodsRequest(UUID.randomUUID().toString(), listOf(food.id))
        rule.runOnUiThread { app.scope.launch { app.model.deleteFoods(delete, food.fullName) } }
        waitFor("toast.undo")
        val said = rule.onNodeWithTag("toast").fetchSemanticsNode().boundsInRoot
        val tab = rule.onNodeWithTag("tab.log").fetchSemanticsNode().boundsInRoot
        assertTrue("$said over $tab", said.bottom <= tab.top)
        choose("tab.log")
        assertTrue("It's said on whichever tab is shown", exists("toast.undo"))
    }

    private companion object {
        const val MINUTE = 60_000L
        const val TODAY = "Wed, Dec 16"
        const val MONDAY = "Mon, Dec 14"
    }
}
