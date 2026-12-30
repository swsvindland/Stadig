package dev.svindland.stadig.lift

import android.content.res.Configuration
import android.view.View
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.PixelMap
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.node.RootForTest
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.test.core.app.ActivityScenario
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.InkTab
import dev.svindland.stadig.design.InkTabBar
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.TabPage
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import dev.svindland.stadig.design.R as DesignR

/** The tab bar both apps have, with made-up tabs: what a reader is told of it, how it looks, and the room it takes and gives back. */
class InkTabBarTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private var scenario: ActivityScenario<ComponentActivity>? = null
    private var selected by mutableIntStateOf(0)
    private var atRoot by mutableStateOf(true)
    private val taps = mutableListOf<Int>()

    /** Where the page's foot has ended, in the window's pixels, each time it moved. */
    private val feet = mutableListOf<Float>()
    private var pagesMade = 0

    @After
    fun close() {
        scenario?.close()
    }

    /**
     * The bar in a window that goes under a system bar [BAR] pixels tall: the emulator has none at the bottom, so the window is given
     * one. Its page keeps clear of what it's told of, as the apps' do, and has a foot at the end of that.
     */
    private fun host(
        fontScale: Float? = null,
        width: Int? = null,
        dark: Boolean = false,
        tabs: List<InkTab> = TABS,
        page: @Composable () -> Unit = { Page() },
        under: @Composable () -> Unit = {},
    ) {
        val launched = ActivityScenario.launch(ComponentActivity::class.java).also { scenario = it }
        launched.onActivity { activity ->
            activity.enableEdgeToEdge()
            val content = activity.findViewById<View>(android.R.id.content)
            ViewCompat.setOnApplyWindowInsetsListener(content) { _, insets ->
                val bar = Insets.of(0, 0, 0, BAR)
                WindowInsetsCompat.Builder(insets).setInsets(WindowInsetsCompat.Type.navigationBars(), bar).build()
            }
            activity.setContent {
                val base = LocalDensity.current
                val night = if (dark) Configuration.UI_MODE_NIGHT_YES else Configuration.UI_MODE_NIGHT_NO
                val shown =
                    Configuration(LocalConfiguration.current).apply {
                        uiMode = (uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or night
                    }
                CompositionLocalProvider(
                    LocalDensity provides Density(base.density, fontScale ?: base.fontScale),
                    LocalConfiguration provides shown,
                ) {
                    StadigTheme(accent = Ink.lift) {
                        Column(if (width == null) Modifier else Modifier.requiredWidth(width.dp)) {
                            InkTabBar(tabs, selected, { taps += it }, atRoot, Modifier.weight(1f).testTag("bar"), page)
                            under()
                        }
                    }
                }
            }
            ViewCompat.requestApplyInsets(content)
        }
        rule.waitForIdle()
    }

    @Composable
    private fun Page() {
        remember { pagesMade++ }
        Box(Modifier.fillMaxSize().safeDrawingPadding(), contentAlignment = Alignment.BottomCenter) {
            Box(
                Modifier
                    .testTag("foot")
                    .fillMaxWidth()
                    .height(40.dp)
                    .onGloballyPositioned { at ->
                        val bottom = at.boundsInWindow().bottom
                        if (feet.lastOrNull() != bottom) feet += bottom
                    },
            )
        }
    }

    private fun node(tag: String): SemanticsNode = rule.onNodeWithTag(tag).fetchSemanticsNode()

    private fun shows(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun windowHeight(): Float {
        var height = 0
        scenario?.onActivity { height = it.window.decorView.height }
        return height.toFloat()
    }

    @Test
    fun eachTabIsReadOnceWithWhetherItsTheOneShown() {
        host()
        for ((index, tab) in TABS.withIndex()) {
            assertEquals(RowWords(listOf(tab.label), Role.Tab, selected = index == 0), rule.rowWords(tab.testTag))
        }
        rule.runOnUiThread { selected = 2 }
        assertEquals(RowWords(listOf("Today"), Role.Tab, selected = false), rule.rowWords("tab.today"))
        assertEquals(RowWords(listOf("Progress"), Role.Tab, selected = true), rule.rowWords("tab.progress"))
    }

    /** What Android's own tree has, which is where TalkBack gets "2 of 4" from. */
    @Test
    fun aTabsPlaceAmongThemIsTold() {
        host()
        for ((index, tab) in TABS.withIndex()) {
            val at = node(tab.testTag)
            val item = checkNotNull(info(at).collectionItemInfo) { "${tab.label} has no place" }
            assertEquals(tab.label, index, item.columnIndex)
            val list = generateSequence(at.parent) { it.parent }.firstNotNullOf { info(it).collectionInfo }
            assertEquals(TABS.size, list.columnCount)
            assertEquals(1, list.rowCount)
        }
    }

    private fun info(node: SemanticsNode) =
        rule.runOnUiThread {
            val view = ((node.root as RootForTest) as ViewRootForTest).view
            checkNotNull(view.accessibilityNodeProvider.createAccessibilityNodeInfo(node.id))
        }

    @Test
    fun aTapOnTheTabShownArrivesToo() {
        host()
        rule.onNodeWithTag("tab.plan").performClick()
        rule.onNodeWithTag("tab.today").performClick()
        rule.runOnIdle { assertEquals(listOf(1, 0), taps) }
    }

    @Test
    fun theTabShownIsToldByMoreThanItsColour() {
        host()
        assertEquals(FontWeight.Bold, weight("Today"))
        assertEquals(FontWeight.Medium, weight("Plan"))
        // The mark behind its icon, a shape the others don't have.
        assertTrue("Today has the mark", pixels("tab.today").holds(Ink.track))
        assertFalse("Plan hasn't", pixels("tab.plan").holds(Ink.track))
    }

    @Test
    fun itIsDrawnInInk() = drawnInInk(dark = false)

    @Test
    fun itIsDrawnInInkInTheDark() = drawnInInk(dark = true)

    private fun drawnInInk(dark: Boolean) {
        host(dark = dark)
        val shown = pixels("tab.today")
        val other = pixels("tab.plan")
        assertEquals("The ground", Ink.surface.at(dark, false).toArgb(), other[0, other.height / 2].toArgb())
        assertTrue("The mark", shown.holds(Ink.track, dark))
        assertTrue("The one shown is the accent", shown.holds(Ink.lift, dark))
        assertFalse("And isn't the words' colour", shown.holds(Ink.text, dark))
        assertTrue("Another is the words' colour", other.holds(Ink.text, dark))
        assertFalse("And isn't the accent", other.holds(Ink.lift, dark))
    }

    private fun pixels(tag: String): PixelMap = rule.onNodeWithTag(tag).captureToImage().toPixelMap()

    private fun PixelMap.holds(
        ink: InkColor,
        dark: Boolean = false,
    ): Boolean {
        val colour = ink.at(dark, increased = false).toArgb()
        return (0 until width).any { x -> (0 until height).any { y -> this[x, y].toArgb() == colour } }
    }

    private fun weight(label: String) =
        rule
            .layoutOf(label)
            .layoutInput.style.fontWeight

    /** How tall a label's line is as it's drawn. Its style says the size that was asked for, whatever became of it. */
    private fun height(label: String): Float = rule.layoutOf(label).run { getLineBottom(0) - getLineTop(0) }

    /** The bar's own height is all there is under the page, and the system's bar is under the tabs. */
    @Test
    fun theBarAndOnlyTheBarKeepsClearOfTheSystems() {
        host()
        val tab = node("tab.today").boundsInWindow
        assertEquals("The tabs end over the system's bar", windowHeight() - BAR, tab.bottom, 1f)
        assertEquals("The page ends where the tabs start", tab.top, node("foot").boundsInWindow.bottom, 1f)
        rule.runOnUiThread { atRoot = false }
        rule.waitForIdle()
        assertFalse(shows("tab.today"))
        val foot = node("foot").boundsInWindow.bottom
        assertEquals("With no bar the page keeps clear by itself", windowHeight() - BAR, foot, 1f)
    }

    /** An app goes from one call to the other, and on its way a page can be in a [TabPage] already. */
    @Test
    fun aTabPageHereTakesTheBarsRoomOnce() {
        host(page = { TabPage { Page() } })
        assertEquals(node("tab.today").boundsInWindow.top, node("foot").boundsInWindow.bottom, 1f)
    }

    @Test
    fun hidingItGivesItsHeightBackInOneMove() {
        host()
        val with = node("tab.today").boundsInWindow.top
        val without = windowHeight() - BAR
        rule.runOnUiThread { feet.clear() }
        rule.runOnUiThread { atRoot = false }
        rule.mainClock.advanceTimeBy(1_000)
        rule.runOnIdle { assertEquals("Hidden", listOf(without), feet) }
        rule.runOnUiThread { feet.clear() }
        rule.runOnUiThread { atRoot = true }
        rule.mainClock.advanceTimeBy(1_000)
        rule.runOnIdle { assertEquals("Shown again", listOf(with), feet) }
        assertEquals("The page is the one it was", 1, pagesMade)
    }

    /** Drawings come in sizes of their own (Body's is made for a page), and the words stay on one line across the bar. */
    @Test
    fun aLargerDrawingDoesntMoveItsLabel() {
        host()
        val places =
            TABS.map { tab ->
                rule
                    .onNodeWithText(tab.label, useUnmergedTree = true)
                    .fetchSemanticsNode()
                    .boundsInRoot.top
            }
        assertEquals("$places", 1, places.distinct().size)
    }

    /** Four labels at the largest text on the narrowest phone. The longest doesn't fit at that size, so all four are as large as it can be. */
    @Test
    fun fourLabelsFitAtTwiceTheTextOnTheNarrowestPhone() {
        host(fontScale = 1f, width = 320)
        val normal = TABS.map { height(it.label) }
        scenario?.close()
        host(fontScale = 2f, width = 320)
        for (tab in TABS) {
            rule.assertUncut(tab.testTag)
            assertEquals(tab.label, 1, rule.layoutOf(tab.label).lineCount)
            val label = rule.onNodeWithText(tab.label, useUnmergedTree = true).fetchSemanticsNode()
            assertInside(tab.label, unclipped(label), node(tab.testTag).boundsInRoot)
        }
        val large = TABS.map { height(it.label) }
        assertEquals("One size: $large", large.min(), large.max(), 0.5f)
        assertTrue("$large is larger than $normal", large.min() > normal.max() * 1.25f)
    }

    /** The longest word is as wide as its tab there. In Stadig Lift it's the third, and with a fourth tab Stadig Macro has it last. */
    @Test
    fun aWordAtTheBarsEndKeepsClearOfTheScreensEdge() {
        val long = TABS.first { it.label == "Progress" }
        for (tabs in listOf(TABS - long + long, listOf(long) + (TABS - long))) {
            scenario?.close()
            host(fontScale = 2f, width = 320, tabs = tabs)
            val bar = node("bar").boundsInRoot
            val word = unclipped(rule.onNodeWithText(long.label, useUnmergedTree = true).fetchSemanticsNode())
            val clear = minOf(word.left - bar.left, bar.right - word.right)
            val asked = with(rule.density) { 8.dp.toPx() }
            assertTrue("$clear px beside ${tabs.map { it.label }}", clear >= asked - 1)
        }
    }

    private companion object {
        /** The bar's height in pixels: what the three buttons' takes on this emulator's screen. */
        const val BAR = 48

        val TABS =
            listOf(
                InkTab("Today", DesignR.drawable.ic_book, "tab.today"),
                InkTab("Plan", DesignR.drawable.ic_pencil, "tab.plan"),
                InkTab("Progress", DesignR.drawable.ic_to_front, "tab.progress"),
                InkTab("Body", R.drawable.ic_welcome_lifter, "tab.body"),
            )
    }
}
