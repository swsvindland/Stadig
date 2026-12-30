package dev.svindland.stadig.macro

import android.content.Context
import android.content.SharedPreferences
import androidx.activity.ComponentActivity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.core.content.edit
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.SavedStateHandle
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.macro.shared.MacroFoodsRequest
import dev.svindland.stadig.macro.shared.MacroLogRequest
import dev.svindland.stadig.macro.shared.MacroLogViewModel
import dev.svindland.stadig.macro.shared.deleteFoods
import dev.svindland.stadig.macro.shared.logDay
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import java.util.UUID

private fun preferences(name: String): SharedPreferences =
    InstrumentationRegistry.getInstrumentation().targetContext.getSharedPreferences(name, Context.MODE_PRIVATE)

/** The app's tabs, over the real Swift core with the sample person's log: where each is left, and where Back goes. */
class MainTabsTest {
    @get:Rule(order = 0)
    val app = ModelRule()

    @get:Rule(order = 1)
    val rule = createAndroidComposeRule<ComponentActivity>()

    /** The app's own preferences are the person's, on a phone that's also used. */
    private val preferences = preferences("main-tabs-test")
    private val left = LastTab(preferences)
    private val screen by lazy { StateRestorationTester(rule) }
    private val scenario get() = rule.activityRule.scenario

    /** The window's size, across and down in dp; without one it's the emulator's own. */
    private var window by mutableStateOf<Pair<Int, Int>?>(null)

    /** Before a test too: one that was killed forgot nothing. */
    @Before
    @After
    fun forgetTheTab() = preferences.edit(commit = true) { clear() }

    private fun open(
        vararg arguments: String,
        waitFor: String,
    ) {
        app.seed("-seedSampleData", "-seedPlan", "-seedToday")
        val parsed = LaunchArguments.parse(arguments.toList(), debug = true)
        screen.setContent {
            InAWindow(window) { MacroTheme { RootScreen(app.model, parsed, left, clock = { app.now }) } }
        }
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
        waitFor(PAGES.getValue(tab))
    }

    private fun back() = rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }

    /** Your shape, over Progress. */
    private fun openTheShape() {
        rule.letADoubleTapPass()
        rule.reachOnProgress("progress.shape").performClick()
        waitFor("shape.figure")
        rule.waitUntil(timeoutMillis = READY_MILLIS) { !exists("progress.screen") }
        rule.letADoubleTapPass()
    }

    private fun bounds(tag: String): Rect = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot

    /** [page] begins where the tabs at the side end, and they're one under the other. */
    private fun assertBesideTheTabs(vararg page: String) {
        val tabs = PAGES.keys.map(::bounds)
        assertEquals("One under the other: $tabs", 1, tabs.map { it.left }.distinct().size)
        for (tag in page) assertTrue("$tag at ${bounds(tag)}, $tabs", bounds(tag).left >= tabs.maxOf { it.right })
    }

    @Test
    fun theBarHasTheTabsThereAre() {
        open(waitFor = "today.screen")
        rule.onAllNodes(SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Tab)).assertCountEquals(4)
        rule.onNodeWithTag("tab.today").assertIsSelected()
        rule.onNodeWithTag("tab.log").assertIsNotSelected()
        choose("tab.log")
        rule.onNodeWithTag("tab.log").assertIsSelected()
        assertFalse("Two pages at once", exists("today.screen"))
        waitForDay(TODAY)
        choose("tab.plan")
        rule.onNodeWithTag("tab.plan").assertIsSelected()
        assertFalse("Two pages at once", exists("log.date"))
        choose("tab.progress")
        rule.onNodeWithTag("tab.progress").assertIsSelected()
        assertFalse("Two pages at once", exists("plan.place"))
    }

    /** The page doesn't move by itself in an app that has come back, whoever tapped the Weight tile before. */
    @Test
    fun aRecreateEndsTheWayToTheWeight() {
        val log = MacroLogViewModel(app.model, SavedStateHandle())
        lateinit var tabs: MainTabs
        screen.setContent { tabs = rememberMainTabs(asked = MacroTab.TODAY, log, LastTab.NONE) }
        rule.runOnIdle { tabs.showWeight() }
        assertTrue(rule.runOnIdle { tabs.goesToWeight })
        screen.emulateSavedInstanceStateRestore()
        rule.runOnIdle {
            assertEquals(MacroTab.PROGRESS, tabs.shown)
            assertFalse(tabs.goesToWeight)
        }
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
        // From its middle: the composer is over its foot.
        rule.onNodeWithTag("today.screen").performTouchInput { swipeUp(startY = centerY) }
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

    /** Left and chosen again before a frame is drawn, the page has never gone: nothing but being chosen has it ask for today. */
    @Test
    fun aTabLeftAndChosenAtOnceIsOnToday() {
        openOnMonday()
        waitFor("log.left")
        val choose =
            checkNotNull(
                rule
                    .onNodeWithTag("tab.log")
                    .fetchSemanticsNode()
                    .config[SemanticsActions.OnClick]
                    .action,
            )
        rule.runOnUiThread {
            rule.activity.onBackPressedDispatcher.onBackPressed()
            choose()
        }
        waitForDay(TODAY)
        waitFor("log.left")
        rule.onNodeWithTag("tab.log").assertIsSelected()
    }

    // MARK: The tab it was left on

    @Test
    fun theTabItsLeftOnIsKept() {
        open(waitFor = "today.screen")
        assertNull("It opened there by itself", left.read())
        choose("tab.log")
        assertEquals(MacroTab.LOG, left.read())
        back()
        waitFor("today.screen")
        assertEquals(MacroTab.TODAY, left.read())
    }

    @Test
    fun aLaunchOpensOnTheTabItWasLeftOn() {
        left.keep(MacroTab.LOG)
        open(waitFor = "log.date")
        rule.onNodeWithTag("tab.log").assertIsSelected()
        waitForDay(TODAY)
        back()
        waitFor("today.screen")
    }

    @Test
    fun aLaunchThatNamesATabOpensOnThatOne() {
        left.keep(MacroTab.LOG)
        open("-tab", "today", waitFor = "today.screen")
        rule.onNodeWithTag("tab.today").assertIsSelected()
    }

    /** A tab of a newer version, or one that has gone since. */
    @Test
    fun aTabThatIsntThereIsToday() {
        preferences.edit(commit = true) { putString(LastTab.KEY, "SUPPLEMENTS") }
        assertNull(left.read())
        open(waitFor = "today.screen")
        rule.onNodeWithTag("tab.today").assertIsSelected()
    }

    @Test
    fun setupEndsOnToday() {
        left.keep(MacroTab.LOG)
        screen.setContent { MacroTheme { RootScreen(app.model, LaunchArguments.NONE, left, clock = { app.now }) } }
        waitFor("onboarding.getStarted")
        rule.runOnUiThread { app.scope.launch { app.model.skipOnboarding() } }
        waitFor("today.screen")
        rule.onNodeWithTag("tab.today").assertIsSelected()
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

    /** The page under a sheet or a menu holds back the second tap of the one that sent it away, wherever that lands. */
    private fun assertHeldAsItGoes(
        choice: String,
        gone: String,
    ) {
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag(choice).performClick()
        var frames = 0
        while (exists(gone)) {
            assertTrue("$gone stays", frames++ < 100)
            rule.mainClock.advanceTimeByFrame()
        }
        rule.onNodeWithTag("tab.plan").performClick()
        rule.mainClock.advanceTimeBy(80)
        rule.onNodeWithTag("tab.plan").assertIsNotSelected()
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = true
        choose("tab.plan")
    }

    @Test
    fun aDoubleTapOnASheetsWordPressesNothingBehindIt() {
        open("-tab", "log", waitFor = "log.date")
        rule.onNodeWithTag("log.title").performClick()
        waitFor("dayChooser.cancel")
        assertHeldAsItGoes("dayChooser.cancel", gone = "log.dayChooser")
    }

    @Test
    fun aDoubleTapInAMenuPressesNothingBehindIt() {
        open("-tab", "log", waitFor = "log.list")
        val menu = hasTestTag("log.mealMenu")
        rule.waitUntil(timeoutMillis = READY_MILLIS) {
            runCatching { rule.onNodeWithTag("log.list").performScrollToNode(menu) }.isSuccess
        }
        rule.onAllNodes(menu)[0].performClick()
        waitFor("log.hourMenu.repeat")
        assertHeldAsItGoes("log.hourMenu.repeat", gone = "log.hourMenu.repeat")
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

    @Test
    fun aWideWindowHasItsTabsBesideEachPage() {
        window = 900 to 700
        open("-tab", "progress", waitFor = "progress.shape")
        assertBesideTheTabs("progress.screen", "tab.composer")
        openTheShape()
        rule.onNodeWithTag("tab.progress").assertIsSelected()
        assertBesideTheTabs("progress.shapeScreen")
        rule.onNodeWithTag("nav.sidebar").performClick()
        assertBesideTheTabs("progress.shapeScreen")
        rule.letADoubleTapPass()
        choose("tab.plan")
        assertBesideTheTabs("plan.screen", "tab.composer")
        rule.letADoubleTapPass()
        rule.reachOnPlan("plan.checkIn").performClick()
        waitFor("checkIns.list")
        rule.waitUntil(timeoutMillis = READY_MILLIS) { !exists("plan.screen") }
        assertBesideTheTabs("checkIns.screen")
    }

    /** What's open on a tab and what's typed there stay, whatever the window turns into. */
    @Test
    fun aFoldKeepsThePagesAndTheWords() {
        window = 900 to 700
        open("-tab", "progress", waitFor = "progress.shape")
        rule.onNodeWithTag("tab.composer").performTextInput("two eggs")
        back()
        openTheShape()
        for (size in listOf(411 to 800, 800 to 360)) {
            window = size
            rule.waitForIdle()
            assertTrue("Your shape at $size", exists("shape.figure"))
            assertFalse("The tabs at $size", exists("tab.progress"))
            val whole = rule.onRoot().fetchSemanticsNode().boundsInRoot
            assertEquals("In the middle at $size", whole.center.x, bounds("progress.shapeScreen").center.x, 1f)
        }
        back()
        waitFor("tab.composer")
        assertBesideTheTabs("tab.composer")
        rule.onNodeWithTag("tab.composer").assertTextContains("two eggs")
        window = 900 to 700
        rule.waitForIdle()
        assertBesideTheTabs("progress.screen", "tab.composer")
        rule.onNodeWithTag("tab.composer").assertTextContains("two eggs")
    }

    /** Neither tab is further in than the other, whichever of its pages it was left on. */
    @Test
    fun theTabsChangePlacesAtOnceFromAPageOverOneToo() {
        window = 900 to 700
        open("-tab", "progress", waitFor = "progress.shape")
        openTheShape()
        // One that's over another has no tag of its own any more while it fades, but StackPage's mark.
        for ((tab, page, before) in listOf(
            Triple("tab.today", "today.screen", "page.leaving"),
            Triple("tab.progress", "progress.shapeScreen", "today.screen"),
            Triple("tab.log", "log.date", "page.leaving"),
        )) {
            rule.letADoubleTapPass()
            rule.mainClock.autoAdvance = false
            rule.onNodeWithTag(tab).performClick()
            rule.waitUntil("$page is there", READY_MILLIS) {
                exists(page).also { if (!it) rule.mainClock.advanceTimeByFrame() }
            }
            repeat(2) { rule.mainClock.advanceTimeByFrame() }
            assertFalse("$before has gone for $tab", exists(before))
            rule.mainClock.autoAdvance = true
            rule.waitForIdle()
        }
    }

    /** It's the tabs that change at once, and not the pages: one that opens over another still comes as Navigation has it. */
    @Test
    fun aPageOverOneFadesInBesideTheTabs() {
        window = 900 to 700
        open("-tab", "progress", waitFor = "progress.shape")
        rule.letADoubleTapPass()
        val row = rule.reachOnProgress("progress.shape")
        rule.mainClock.autoAdvance = false
        row.performClick()
        rule.waitUntil("Your shape is there", READY_MILLIS) {
            exists("progress.shapeScreen").also { if (!it) rule.mainClock.advanceTimeByFrame() }
        }
        repeat(2) { rule.mainClock.advanceTimeByFrame() }
        assertTrue("Progress is still seen", exists("progress.screen"))
        rule.mainClock.autoAdvance = true
        rule.waitUntil(timeoutMillis = READY_MILLIS) { !exists("progress.screen") }
    }

    private companion object {
        const val MINUTE = 60_000L
        const val TODAY = "Wed, Dec 16"

        /** What each tab's page has as soon as it's there. */
        val PAGES =
            mapOf(
                "tab.today" to "today.screen",
                "tab.log" to "log.date",
                "tab.plan" to "plan.place",
                "tab.progress" to "progress.place",
            )
        const val MONDAY = "Mon, Dec 14"
    }
}
