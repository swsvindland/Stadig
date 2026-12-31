package dev.svindland.stadig.lift

import android.content.Intent
import android.view.View
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.isHeading
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkDestination
import dev.svindland.stadig.design.InkNavigation
import dev.svindland.stadig.design.LocalPaneWidth
import dev.svindland.stadig.design.ProvideWindow
import dev.svindland.stadig.design.RootPage
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.SubPage
import dev.svindland.stadig.design.TabPage
import dev.svindland.stadig.design.UndoMessage
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import dev.svindland.stadig.design.R as DesignR

/**
 * Where an app's tabs are in a window of each size, with made-up ones: the seven that Stadig Lift has in a wide window. What a bar at the foot
 * does is [InkTabBarTest]'s, and what a page over the tabs does to them [TabPagesTest]'s.
 */
class InkNavigationTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    @get:Rule
    val sizes = WindowSizes()

    @get:Rule
    val reader = ReaderRule()

    private var scenario: ActivityScenario<MainActivity>? = null
    private var selected by mutableIntStateOf(0)

    /** Whether a page is open over the tab's first one, and one over the tabs themselves. */
    private var sub by mutableStateOf(false)
    private var covered by mutableStateOf(false)
    private var row by mutableStateOf<String?>(null)
    private var done by mutableStateOf<UndoMessage?>(null)
    private var fontScale = 1f
    private var direction = LayoutDirection.Ltr

    /** What the system has at the edges, in pixels: a camera at the sides, and the keyboard. */
    private var camera = Insets.NONE
    private var keyboard = 0

    /** What this page has been told there is of the two, and nothing yet. */
    private var told: Pair<Insets, Int>? = null

    /** How sharp it is. The rule's own is what the phone had before the first window of a test. */
    private var sharpness = Density(1f)
    private val taps = mutableListOf<String>()
    private var pagesMade = 0
    private var pane = 0.dp

    @After
    fun close() {
        scenario?.close()
    }

    private fun host(
        size: WindowSize,
        tabs: List<InkDestination> = SEVEN,
    ) = host(size.across, size.down, tabs)

    /** In the app's own activity, which takes another size without being made again: up to twice the phone's, or any if it's [isWide]. */
    private fun host(
        across: Int,
        down: Int,
        tabs: List<InkDestination> = SEVEN,
        isWide: Boolean = across > 640,
    ) {
        scenario?.close()
        told = null
        sizes.resize(across, down, dpi = if (isWide) WindowSizes.HALF_AS_SHARP else sizes.own)
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val intent = Intent(context, MainActivity::class.java).putExtra("args", arrayOf("-inMemoryStore"))
        val launched = ActivityScenario.launch<MainActivity>(intent).also { scenario = it }
        launched.onActivity { activity ->
            val content = activity.findViewById<View>(android.R.id.content)
            ViewCompat.setOnApplyWindowInsetsListener(content) { _, insets ->
                WindowInsetsCompat
                    .Builder(insets)
                    .setInsets(WindowInsetsCompat.Type.displayCutout(), camera)
                    .setInsets(WindowInsetsCompat.Type.ime(), Insets.of(0, 0, 0, keyboard))
                    .build()
            }
            activity.setContent { App(tabs) }
        }
        untilItsTold()
    }

    /** Compose can be idle before it is: at Android 12 the page still had the system's own edges by then. */
    private fun untilItsTold() {
        checkNotNull(scenario).onActivity { ViewCompat.requestApplyInsets(it.findViewById(android.R.id.content)) }
        rule.waitForIdle()
        val end = System.nanoTime() + 15_000_000_000
        while (told != camera to keyboard) {
            assertTrue("Told of $told, not of $camera and $keyboard, within 15 seconds", System.nanoTime() < end)
            Thread.sleep(50)
            rule.waitForIdle()
        }
    }

    @Composable
    private fun App(tabs: List<InkDestination>) {
        val density = LocalDensity.current
        val edges = WindowInsets.displayCutout
        val left = edges.getLeft(density, LayoutDirection.Ltr)
        val right = edges.getRight(density, LayoutDirection.Ltr)
        val atTheSides = Insets.of(left, edges.getTop(density), right, edges.getBottom(density))
        val foot = WindowInsets.ime.getBottom(density)
        SideEffect {
            told = atTheSides to foot
            sharpness = density
        }
        CompositionLocalProvider(
            LocalDensity provides Density(LocalDensity.current.density, fontScale),
            LocalLayoutDirection provides direction,
        ) {
            reader.Listens()
            ProvideWindow {
                StadigTheme(accent = Ink.lift) {
                    RootPage(problem = null, undo = done) { Tabs(tabs) }
                }
            }
        }
    }

    @Composable
    private fun Tabs(tabs: List<InkDestination>) =
        InkNavigation(
            tabs,
            selected,
            onSelect = {
                taps += tabs[it].label
                selected = it
            },
            atRoot = !sub && !covered,
            covered = covered,
            modifier = Modifier.testTag("window"),
            foot = SETTINGS,
            onFoot = { taps += SETTINGS.label },
            row = { row?.let { Running(it) } },
        ) {
            TabPage { Page("first") }
            if (sub) SubPage { Page("over") }
            if (covered) Page("cover")
        }

    @Composable
    private fun Running(words: String) =
        Box(Modifier.testTag("row").fillMaxWidth()) {
            val sides = WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal)
            Box(Modifier.windowInsetsPadding(sides)) {
                BasicText(words, Modifier.testTag("row.words").fillMaxWidth().height(52.dp))
            }
        }

    /** A page's own ground, and what's on it, clear of what it's told to be clear of. */
    @Composable
    private fun Page(name: String) {
        if (name == "first") remember { pagesMade++ }
        Box(Modifier.fillMaxSize().testTag(name)) {
            if (name == "first") Pane()
            Column(
                Modifier.fillMaxSize().safeDrawingPadding().testTag("$name.words"),
                verticalArrangement = Arrangement.SpaceEvenly,
            ) {
                if (name != "first") return@Column
                // One is further in, which is no reason to read it later.
                for (line in LINES) BasicText(line, Modifier.padding(start = if (line == "Row") 40.dp else 0.dp))
            }
        }
    }

    @Composable
    private fun Pane() {
        val across = LocalPaneWidth.current
        SideEffect { pane = across }
    }

    private fun shows(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun bounds(tag: String): Rect = unclipped(rule.onNodeWithTag(tag).fetchSemanticsNode())

    private fun px(dp: Dp) = with(sharpness) { dp.toPx() }

    private val whole get() = bounds("window")

    private fun say(change: () -> Unit) {
        rule.runOnUiThread(change)
        rule.waitForIdle()
    }

    /** They stand one beside the other, or one under the other. */
    private fun assertInARow(tabs: List<InkDestination>) =
        assertEquals("One height", 1, tabs.map { bounds(it.tag).top }.distinct().size)

    private fun assertOneUnderTheOther(tabs: List<InkDestination>) {
        val places = tabs.map { bounds(it.tag) }
        assertTrue("$places", places.zipWithNext().all { (one, next) -> one.bottom <= next.top })
    }

    /** The tabs take [side] of the window's leading edge, and the page has the rest, told of how much that is. */
    private fun assertBesideThePage(
        side: Dp,
        page: String = "first",
    ) {
        assertEquals("Where the page begins", px(side), bounds(page).left - whole.left, 1f)
        assertEquals("Where it ends", whole.right, bounds(page).right, 1f)
        assertTrue("The tabs are beside it", bounds("tab.today").right <= bounds(page).left)
    }

    @Test
    fun theBarIsAtTheFootOfAPhone() {
        row = "Rest"
        host(320, 640, FOUR)
        assertInARow(FOUR)
        assertEquals("The row stands on them", bounds("tab.today").top, bounds("row").bottom, 1f)
        assertEquals("The page ends at the row", bounds("row").top, bounds("first").bottom, 1f)
        assertEquals("It's as wide as the window", whole.width, bounds("first").width, 1f)
        assertEquals(320f, pane.value, 1f)
        assertFalse("Settings are Today's and Plan's to open", shows("nav.settings"))
        assertFalse(shows("nav.sidebar"))
        say { sub = true }
        assertFalse("A page hides them", shows("tab.today") || shows("row"))
        assertEquals("It's as tall as the window", whole, bounds("over"))
    }

    @Test
    fun aPhoneOnItsSideHasItsTabsDownTheSide() {
        row = "Rest"
        host(WindowSize.SideSmall, FOUR)
        assertOneUnderTheOther(FOUR)
        assertBesideThePage(80.dp)
        assertEquals("The page is told", 560f, pane.value, 1f)
        assertEquals("The page ends at the row", bounds("row").top, bounds("first").bottom, 1f)
        assertEquals("The row is beside the tabs", px(80.dp), bounds("row").left - whole.left, 1f)
        assertFalse("There's no room for more than the tabs", shows("nav.settings") || shows("nav.sidebar"))
        val first = bounds("first")
        say { sub = true }
        assertFalse("A page hides them, as it does the bar", shows("tab.today") || shows("row"))
        assertEquals("It has the whole window", whole, bounds("over"))
        assertEquals("The one under it is where it was", first, bounds("first"))
    }

    @Test
    fun aTabletUprightHasARail() {
        row = "Rest"
        host(WindowSize.TabletUpright)
        assertOneUnderTheOther(SEVEN + SETTINGS)
        assertBesideThePage(80.dp)
        assertEquals(720f, pane.value, 1f)
        assertEquals("The row is at the page's foot", px(80.dp), bounds("row").left - whole.left, 1f)
        assertEquals("The page ends there", bounds("row").top, bounds("first").bottom, 1f)
        val system = checkNotNull(scenario).bars().bottom
        assertEquals("It's clear of the system's bar", whole.bottom - system, bounds("row").bottom, 1f)
        assertFalse("No headings", shows("heading") || headings().isNotEmpty())
        assertFalse("A sidebar would leave too little", shows("nav.sidebar"))
        assertEquals("It's no tab", RowWords(listOf("Settings"), Role.Button), rule.rowWords("nav.settings"))
        rule.onNodeWithTag("nav.settings").performClick()
        assertEquals(listOf("Settings"), taps)
        val first = bounds("first")
        say { sub = true }
        assertBesideThePage(80.dp, "over")
        assertEquals("The row stays too", bounds("row").top, bounds("over").bottom, 1f)
        say { covered = true }
        assertFalse("It goes under what covers the window", shows("tab.today") || shows("nav.settings") || shows("row"))
        assertEquals("Which has all of it", whole, bounds("cover"))
        assertEquals("The first page is where it was", first, bounds("first"))
        assertEquals("And the one over it", first, bounds("over"))
    }

    @Test
    fun aTabletOnItsSideHasASidebar() {
        row = "Rest"
        host(WindowSize.Tablet)
        assertOneUnderTheOther(SEVEN + SETTINGS)
        assertBesideThePage(240.dp)
        assertEquals(1040f, pane.value, 1f)
        assertEquals("iOS's headings, once each", listOf("TRAINING", "RECORDS"), headings())
        assertTrue("The first tab has none", bounds("tab.today").bottom <= bounds("tab.plan").top - px(20.dp))
        assertTrue("The row is the sidebar's last thing", bounds("row").top >= bounds("nav.settings").bottom)
        assertTrue("Inside it", bounds("row").right <= bounds("first").left)
        val bars = checkNotNull(scenario).bars()
        assertEquals("And clear of the system's bar", whole.bottom - bars.bottom, bounds("row").bottom, 1f)
        assertEquals("The page has the whole height", whole.height, bounds("first").height, 1f)
        say { sub = true }
        assertBesideThePage(240.dp, "over")
        assertTrue(shows("row"))
        say { covered = true }
        assertFalse(shows("tab.today") || shows("row"))
        assertEquals(whole, bounds("cover"))
    }

    private fun headings(): List<String> =
        rule.onAllNodes(isHeading()).fetchSemanticsNodes().map {
            it.config[SemanticsProperties.Text].single().text
        }

    private fun ActivityScenario<MainActivity>.bars(): Insets {
        var bars = Insets.NONE
        onActivity {
            val insets = checkNotNull(ViewCompat.getRootWindowInsets(it.window.decorView))
            bars = insets.getInsets(WindowInsetsCompat.Type.systemBars())
        }
        return bars
    }

    private fun assertOffers(words: String) =
        assertTrue(words, hasContentDescription(words).matches(rule.onNodeWithTag("nav.sidebar").fetchSemanticsNode()))

    /** From 840 dp both fit, and what the person chose goes before what the window would have by itself. */
    @Test
    fun theRailBecomesASidebarAndBack() {
        host(1024, 768)
        assertBesideThePage(80.dp)
        assertOffers("Show sidebar")
        rule.onNodeWithTag("nav.sidebar").performClick()
        rule.waitForIdle()
        assertBesideThePage(240.dp)
        assertOffers("Hide sidebar")
        sizes.resize(WindowSize.TabletUpright)
        rule.waitForIdle()
        assertBesideThePage(80.dp)
        sizes.resize(1024, 768)
        rule.waitForIdle()
        assertBesideThePage(240.dp)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("nav.sidebar").performClick()
        rule.waitForIdle()
        assertBesideThePage(80.dp)
        sizes.resize(WindowSize.Tablet)
        rule.waitForIdle()
        assertBesideThePage(80.dp)
    }

    /** The button is where it was. */
    @Test
    fun aDoubleTapOnTheSidebarsButtonOpensIt() {
        host(1024, 768)
        rule.letADoubleTapPass()
        val button = bounds("nav.sidebar")
        rule.doubleTap("nav.sidebar", under = "nav.sidebar") { bounds("first").left > px(200.dp) }
        rule.waitForIdle()
        assertBesideThePage(240.dp)
        assertEquals("It hasn't moved", button, bounds("nav.sidebar"))
    }

    @Test
    fun theRailScrollsToTheTabShown() {
        fontScale = 2f
        host(600, 480, NINE)
        assertFalse("The last isn't in sight", isInSight("tab.ninth"))
        say { selected = NINE.lastIndex }
        assertTrue("It's brought there", isInSight("tab.ninth"))
        say { selected = 0 }
        assertTrue("And the first", isInSight("tab.today"))
        rule.onNodeWithTag("nav.settings").performScrollTo().performClick()
        assertEquals("What's under them all can be scrolled to", listOf("Settings"), taps)
    }

    private fun isInSight(tag: String): Boolean {
        rule.waitForIdle()
        return !isClippedByAncestor(rule.onNodeWithTag(tag).fetchSemanticsNode())
    }

    /** Each look at twice the text, in the least window it's for and in one with more room. */
    @Test
    fun nothingIsCut() {
        fontScale = 2f
        for ((across, down) in listOf(320 to 640, 640 to 360, 600 to 500, 800 to 1280, 840 to 500, 1280 to 800)) {
            val isPhone = across == 320 || down == 360
            host(across, down, if (isPhone) FOUR else SEVEN)
            assertUncut(if (isPhone) FOUR else SEVEN + SETTINGS)
            if (!shows("nav.sidebar")) continue
            rule.letADoubleTapPass()
            rule.onNodeWithTag("nav.sidebar").performScrollTo().performClick()
            rule.waitForIdle()
            assertUncut(SEVEN + SETTINGS)
        }
    }

    /** However short they are: a word beside the page that's twice as large takes nothing more to say. */
    @Test
    fun atTheSideTheWordsGrowByAThirdAndASidebarByAQuarter() {
        val short = listOf("Day", "Log", "Plan").map { InkDestination(it, DesignR.drawable.ic_book, "tab.$it") }

        fun wordHeight() = rule.layoutOf("Log").size.height
        host(WindowSize.SideSmall, short)
        val usual = wordHeight()
        fontScale = 2f
        host(WindowSize.SideSmall, short)
        assertEquals("The word's height", usual * 1.3f, wordHeight().toFloat(), 2f)
        host(WindowSize.Tablet)
        assertBesideThePage(300.dp)
    }

    private fun assertUncut(places: List<InkDestination>) {
        for (place in places) {
            rule.assertUncut(place.tag)
            assertEquals(listOf(place.label), rule.rowWords(place.tag).words)
        }
    }

    /** Half a phone's height, as in a split screen: at large text there's room for the drawings alone. A reader has the words. */
    @Test
    fun aLowBarAtLargeTextHasNoWords() {
        for ((scale, words) in listOf(1f to true, 2f to false)) {
            fontScale = scale
            host(400, 400, FOUR)
            assertInARow(FOUR)
            val drawn = rule.onAllNodesWithTag("tab.today").fetchSemanticsNodes().single()
            assertEquals("Drawn at $scale", words, SemanticsProperties.Text in drawn.config)
            assertEquals(RowWords(listOf("Today"), Role.Tab, selected = true), rule.rowWords("tab.today"))
        }
    }

    /** From a phone's bar to a rail and a sidebar and back, with what's on the page as it was: it's never made again. */
    @Test
    fun thePageIsComposedOnceAcrossAFold() {
        host(412, 824, isWide = true)
        for ((across, down) in listOf(640 to 640, 1280 to 800, 640 to 400)) {
            sizes.resize(across, down)
            rule.waitForIdle()
            assertTrue("$across by $down has them at the side", bounds("first").left >= px(80.dp) - 1)
        }
        sizes.resize(412, 824)
        rule.waitForIdle()
        assertEquals("The page is the one it was", 1, pagesMade)
        assertEquals(whole.left, bounds("first").left, 1f)
    }

    @Test
    fun onTheRightRightToLeft() {
        direction = LayoutDirection.Rtl
        row = "Rest"
        for ((size, side) in listOf(
            WindowSize.SideSmall to 80.dp,
            WindowSize.TabletUpright to 80.dp,
            WindowSize.Tablet to 240.dp,
        )) {
            host(size)
            assertEquals("$size: the page begins at the left", whole.left, bounds("first").left, 1f)
            val ends = whole.right - px(side) - checkNotNull(scenario).bars().right
            assertEquals("and ends where the tabs begin", ends, bounds("first").right, 1f)
            assertTrue("They're on the right", bounds("tab.today").left >= bounds("first").right)
            say { covered = true }
            assertEquals("What covers the window has all of it", whole, bounds("cover"))
            assertEquals("The page is where it was", ends, bounds("first").right, 1f)
            say { covered = false }
        }
    }

    /** The camera's side, whichever that is: the tabs' ground goes under it and they don't, and the page isn't told of it twice. */
    @Test
    fun clearOfTheCutoutAndTheSideButtons() {
        row = "Rest"
        for ((left, right) in listOf(60 to 0, 0 to 60)) {
            for ((size, side) in listOf(WindowSize.SideSmall to 80.dp, WindowSize.Tablet to 240.dp)) {
                camera = Insets.of(left, 0, right, 0)
                host(size)
                // A phone with three buttons has those at its right as it's on its side.
                val clear = maxOf(right, checkNotNull(scenario).bars().right)
                val tabs = bounds("tab.today")
                assertTrue("$size: $tabs is clear of $left", tabs.left >= whole.left + left)
                assertEquals("The page is beside them", px(side) + left, bounds("first").left - whole.left, 1f)
                assertEquals("With nothing left to clear there", bounds("first").left, bounds("first.words").left, 1f)
                assertEquals("But at its end", whole.right - clear, bounds("first.words").right, 1f)
                val isInTheSidebar = size == WindowSize.Tablet
                val end = if (isInTheSidebar) bounds("first").left else whole.right - clear
                assertEquals("The row's words have all of its width", end, bounds("row.words").right, 1f)
                val start = if (isInTheSidebar) whole.left + left else bounds("first").left
                assertEquals("From where it begins", start, bounds("row.words").left, 1f)
            }
        }
    }

    /** It's in the middle of what's clear of the camera across, as the page's words are, and tabs at the side are clear of it already. */
    @Test
    fun theSnackbarIsClearOfTheCameraOnce() {
        for ((left, right) in listOf(60 to 0, 0 to 60)) {
            for ((across, down) in listOf(320 to 640, 640 to 360, 1280 to 800)) {
                camera = Insets.of(left, 0, right, 0)
                done = null
                host(across, down)
                say { done = UndoMessage(1, "Deleted Bench press", "Undo", "Dismiss", onUndo = {}, onGone = {}) }
                rule.waitUntil("It's up", 10_000) { shows("toast") }
                assertEquals("$across dp with $camera", bounds("first.words").center.x, bounds("toast").center.x, 1.5f)
            }
        }
    }

    /** It comes over the foot of what's at the side, and what's there stays. The row goes under it, and the page ends on top of it. */
    @Test
    fun theKeyboardMovesNothingAtTheSide() {
        row = "Rest"
        for (size in listOf(WindowSize.SideSmall, WindowSize.TabletUpright, WindowSize.Tablet)) {
            keyboard = 0
            host(size)
            val before = SEVEN.map { bounds(it.tag) }
            val hadTheRowAtItsFoot = bounds("row").left >= bounds("first").left
            keyboard = 240
            untilItsTold()
            assertEquals("$size", before, SEVEN.map { bounds(it.tag) })
            assertEquals("The page ends on it", whole.bottom - keyboard, bounds("first.words").bottom, 1f)
            assertEquals("The row at the foot is away", !hadTheRowAtItsFoot, shows("row"))
        }
    }

    /** By its place alone, a session at a sidebar's end would be read after the lines of the page that are higher up. */
    @Test
    fun aReaderHasAllOfTheTabsAndThenThePage() {
        fun readFrom(first: String) = reader.wordsFrom(rule.onNodeWithTag(first))
        row = "Rest"
        host(WindowSize.TabletUpright)
        assertEquals("A rail", (SEVEN + SETTINGS).map { it.label } + LINES, readFrom("tab.today"))
        assertEquals("And what's at the page's foot", listOf("Body", "Settings") + LINES + "Rest", readFrom("tab.body"))
        host(WindowSize.Tablet)
        val training = listOf("TRAINING", "Plan", "Program", "Library")
        val records = listOf("RECORDS", "History", "Progress", "Body")
        assertEquals("A sidebar", listOf("Today") + training + records + "Settings", readFrom("tab.today").take(10))
        assertEquals("All of it, and then the page", listOf("Body", "Settings", "Rest") + LINES, readFrom("tab.body"))
    }

    private companion object {
        /** Down the whole of the page. */
        val LINES = listOf("Bench press", "Row", "Squat", "Curl")

        val FOUR =
            listOf(
                InkDestination("Today", DesignR.drawable.ic_book, "tab.today"),
                InkDestination("Plan", DesignR.drawable.ic_pencil, "tab.plan"),
                InkDestination("Progress", DesignR.drawable.ic_tab_progress, "tab.progress"),
                InkDestination("Body", DesignR.drawable.ic_tab_body, "tab.body"),
            )

        val SEVEN =
            listOf(
                InkDestination("Today", DesignR.drawable.ic_book, "tab.today"),
                InkDestination("Plan", DesignR.drawable.ic_pencil, "tab.plan", "Training"),
                InkDestination("Program", DesignR.drawable.ic_to_front, "tab.program", "Training"),
                InkDestination("Library", DesignR.drawable.ic_search, "tab.library", "Training"),
                InkDestination("History", DesignR.drawable.ic_counterclockwise, "tab.history", "Records"),
                InkDestination("Progress", DesignR.drawable.ic_tab_progress, "tab.progress", "Records"),
                InkDestination("Body", DesignR.drawable.ic_tab_body, "tab.body", "Records"),
            )

        val NINE =
            SEVEN +
                InkDestination("Eighth", DesignR.drawable.ic_book, "tab.eighth", "Records") +
                InkDestination("Ninth", DesignR.drawable.ic_book, "tab.ninth", "Records")

        val SETTINGS = InkDestination("Settings", DesignR.drawable.ic_gear, "nav.settings")
    }
}
