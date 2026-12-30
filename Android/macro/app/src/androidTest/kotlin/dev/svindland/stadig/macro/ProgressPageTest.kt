package dev.svindland.stadig.macro

import android.content.res.Configuration
import android.os.LocaleList
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.PixelMap
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeDown
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import androidx.lifecycle.compose.LocalLifecycleOwner
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.macro.progress.ProgressContent
import dev.svindland.stadig.macro.progress.ProgressTaps
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroCalorieDay
import dev.svindland.stadig.macro.shared.MacroPageState
import dev.svindland.stadig.macro.shared.MacroProgressRequest
import dev.svindland.stadig.macro.shared.MacroProgressScreen
import dev.svindland.stadig.macro.shared.MacroRange
import dev.svindland.stadig.macro.shared.MacroVerdicts
import dev.svindland.stadig.macro.shared.MacroWeight
import dev.svindland.stadig.macro.shared.MacroWeightPoint
import dev.svindland.stadig.macro.shared.progress
import dev.svindland.stadig.macro.shared.sources
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.Locale
import java.util.concurrent.CopyOnWriteArrayList
import kotlin.math.abs

/** The real Swift bridge, noting which range is asked for, and with none to be read while a test says so. */
private class Ranges(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val asked = CopyOnWriteArrayList<Int>()

    @Volatile
    var isUnread = false

    override suspend fun progress(
        request: MacroProgressRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroProgressScreen> {
        asked += request.range
        return if (isUnread) BridgeResult.Failed(BridgeProblem.Storage) else real.progress(request, nowMillis, zoneId)
    }
}

private val TAPS =
    ProgressTaps(retry = {}, range = {}, weighIn = {}, shape = {}, sources = { error("Nobody asked") })

/** An app that's in front until a test says otherwise. */
private class App : LifecycleOwner {
    override val lifecycle = LifecycleRegistry.createUnsafe(this).apply { currentState = Lifecycle.State.RESUMED }
}

/** Progress on a device, over the real Swift core with the sample person, or on somebody's first day. */
class ProgressPageTest {
    private lateinit var bridge: Ranges

    @get:Rule(order = 0)
    val app = ModelRule { real -> Ranges(real).also { bridge = it } }

    @get:Rule(order = 1)
    val reader = ReaderRule()

    @get:Rule(order = 2)
    val rule = createComposeRule()

    private val restoring by lazy { StateRestorationTester(rule) }

    /** The app on Progress, or on [tab], with the sample person in a cut and [seeds] besides. */
    private fun open(
        vararg seeds: String,
        tab: String = "progress",
    ) {
        app.seed("-seedSampleData", "-seedPlan", *seeds)
        launch(tab)
    }

    private fun launch(tab: String) {
        val parsed = LaunchArguments.parse(listOf("-tab", tab), debug = true)
        restoring.setContent { American { MacroTheme { RootScreen(app.model, parsed, clock = { app.now }) } } }
        waitFor(if (tab == "progress") "progress.place" else "$tab.screen")
        rule.letADoubleTapPass()
    }

    /** [content] on an American phone, at a font scale and, for a small one, no wider than [width]. */
    private fun show(
        fontScale: Float = 1f,
        width: Int = 320,
        content: @Composable () -> Unit,
    ) = rule.setContent {
        American {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale)) {
                MacroTheme { Box(Modifier.requiredWidth(width.dp).fillMaxHeight()) { content() } }
            }
        }
    }

    @Composable
    private fun American(content: @Composable () -> Unit) {
        val base = LocalConfiguration.current
        val phones = remember(base) { Configuration(base).apply { setLocales(LocaleList(Locale.US)) } }
        CompositionLocalProvider(LocalConfiguration provides phones, content = content)
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitUntil(condition: () -> Boolean) = rule.waitUntil(timeoutMillis = READY_MILLIS, condition)

    private fun waitFor(tag: String) = waitUntil { exists(tag) }

    private fun waitUntilGone(tag: String) = waitUntil { !exists(tag) }

    private fun heard(tag: String): String {
        val config = rule.onNodeWithTag(tag).fetchSemanticsNode().config
        return config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString()
            ?: config.getOrNull(SemanticsProperties.Text).orEmpty().joinToString { it.text }
    }

    private fun top(tag: String) =
        rule
            .onNodeWithTag(tag)
            .fetchSemanticsNode()
            .positionInRoot.y

    private fun sent(range: MacroRange = MacroRange.FIRST): MacroProgressScreen =
        runBlocking { (app.model.progress(range) as BridgeResult.Ok).value }

    private fun press(tag: String) {
        rule.letADoubleTapPass()
        rule.onNodeWithTag(tag).performClick()
    }

    private fun pick(range: MacroRange) {
        rule.letADoubleTapPass()
        rule.reachOnProgress("progress.range${range.days}").performClick()
    }

    private fun waitForTheChartOver(words: String) =
        waitUntil { exists("progress.chart") && heard("progress.chart").startsWith("Weight over the last $words,") }

    // MARK: What's there

    @Test
    fun progressShowsWhereThePlanIs() {
        open()
        waitFor("progress.discipline")
        val place = heard("progress.place")
        assertTrue(place, Regex("Cut, week \\d+ of \\d+").matches(place))
        val cards = listOf("progress.place", "progress.weightCard", "progress.calories", "progress.discipline")
        assertEquals("In iOS's order", cards, cards.sortedBy(::top))
        val screen = sent()
        assertEquals("${screen.weight?.latest?.text} kg", heard("progress.trendWeight"))
        assertTrue(heard("progress.weeklyChange").endsWith(" kg a week"))
        rule.onNodeWithTag("tab.progress").assertIsSelected()
    }

    /** All of it but the legend's words, which the reader has no use for, in one sentence. */
    @Test
    fun theChartIsReadAsASentence() {
        open()
        waitFor("progress.chart")
        val chart = checkNotNull(sent().weight?.chart)
        assertEquals(
            "Weight over the last 2 months, from ${chart.from.text} to ${chart.to.text} kg",
            heard("progress.chart"),
        )
        val node = rule.onNodeWithTag("progress.chart").fetchSemanticsNode()
        assertEquals("And nothing of what's in it", null, node.config.getOrNull(SemanticsProperties.Text))
        rule.onNodeWithTag("progress.legend").assertExists()
        for (word in listOf("Scale", "Trend")) rule.onAllNodesWithText(word).assertCountEquals(0)
        assertTrue(heard("progress.calories.chart").startsWith("Daily calories, last 4 weeks: "))
    }

    // MARK: The range

    /** Of somebody who has weighed in for longer: the sample person has only a month of it. */
    @Test
    fun aYearShowsMoreThanAMonth() {
        app.seed("-seedLongHistory")
        launch("progress")
        waitForTheChartOver("2 months")
        pick(MacroRange.MONTH)
        waitForTheChartOver("month")
        val month = heard("progress.chart")
        pick(MacroRange.YEAR)
        waitForTheChartOver("year")
        assertNotEquals(month.substringAfter("from "), heard("progress.chart").substringAfter("from "))
        assertEquals(listOf(60, 30, 365), bridge.asked.distinct())
        rule.onNodeWithTag("progress.range365").assertIsSelected()
        rule.onNodeWithTag("progress.range30").assertIsNotSelected()
    }

    @Test
    fun theRangeOutlivesARecreate() {
        open()
        waitForTheChartOver("2 months")
        pick(MacroRange.HALF)
        waitForTheChartOver("6 months")
        restoring.emulateSavedInstanceStateRestore()
        waitForTheChartOver("6 months")
        rule.onNodeWithTag("progress.range182").assertIsSelected()
    }

    /** "2M" would be spelled. */
    @Test
    fun theRangesAreRadioButtonsWithTheirNames() {
        open()
        waitFor("progress.chart")
        assertEquals("Range", heard("progress.range"))
        assertEquals(
            listOf("1 month", "2 months", "6 months", "1 year"),
            MacroRange.entries.map { heard("progress.range${it.days}") },
        )
        for (range in MacroRange.entries) {
            val config = rule.onNodeWithTag("progress.range${range.days}").fetchSemanticsNode().config
            assertEquals(Role.RadioButton, config.getOrNull(SemanticsProperties.Role))
            assertEquals("Its letters aren't read too", null, config.getOrNull(SemanticsProperties.Text))
        }
    }

    /** The chart and its numbers change under the picker, which stays the one the focus is on. */
    @Test
    fun theReaderStaysOnTheRangeThatsPicked() {
        open()
        waitFor("progress.chart")
        reader.turn(on = true)
        reader.goTo(rule.reachOnProgress("progress.range365"))
        assertTrue("It's on the year", theReaderIsOn("progress.range365"))
        press("progress.range365")
        waitForTheChartOver("year")
        rule.waitForIdle()
        assertTrue("It's on the year still", theReaderIsOn("progress.range365"))
    }

    /** Asked of the page and not by where the focus is: a range is lower than a finger needs, and the phone tells of it as high as that. */
    private fun theReaderIsOn(tag: String): Boolean {
        val there = rule.onNodeWithTag(tag).fetchSemanticsNode()
        val view = (there.root as ViewRootForTest).view
        return rule.runOnIdle {
            view.accessibilityNodeProvider.createAccessibilityNodeInfo(there.id)?.isAccessibilityFocused == true
        }
    }

    @Test
    fun theRangeIsBesideTheLegendWhereItFits() {
        app.seed("-seedSampleData", "-seedPlan")
        val screen = sent()
        var width by mutableStateOf(360)
        rule.setContent {
            American {
                MacroTheme { Box(Modifier.requiredWidth(width.dp).fillMaxHeight()) { Page(screen) } }
            }
        }

        fun bounds(tag: String) =
            rule
                .onNodeWithTag(tag, useUnmergedTree = true)
                .fetchSemanticsNode()
                .boundsInRoot
        rule.waitForIdle()
        assertTrue("Beside it at 360", bounds("progress.range").left > bounds("progress.legend").right)
        width = 320
        rule.waitForIdle()
        assertTrue("Under it at 320", bounds("progress.range").top >= bounds("progress.legend").bottom)
        assertEquals("As wide as the chart", bounds("progress.chart").width, bounds("progress.range").width, 1f)
    }

    // MARK: The weigh-in

    private fun weighIn(
        weight: String,
        beforeSave: (SemanticsNodeInteraction) -> Unit = {},
    ) {
        waitFor("weighIn.value")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("weighIn.value").performTextReplacement(weight)
        waitUntil { runCatching { rule.onNodeWithTag("weighIn.save").assertIsEnabled() }.isSuccess }
        val save = rule.onNodeWithTag("weighIn.save")
        beforeSave(save)
        save.performClick()
        waitUntilGone("weighIn.sheet")
    }

    @Test
    fun weighInOpensTheSheetAndTheTrendFollows() {
        open()
        waitFor("progress.trendWeight")
        val before = heard("progress.trendWeight")
        assertEquals("Weigh in", heard("progress.weighIn"))
        press("progress.weighIn")
        weighIn("79")
        waitUntil { heard("progress.trendWeight") != before }
        assertEquals("${sent().weight?.latest?.text} kg", heard("progress.trendWeight"))
    }

    @Test
    fun theReaderComesBackToTheWeighIn() {
        open()
        waitFor("progress.trendWeight")
        reader.turn(on = true)
        val button = rule.onNodeWithTag("progress.weighIn")
        reader.goTo(button)
        press("progress.weighIn")
        // It's in the sheet by then, and leaves the button for that.
        weighIn("79", beforeSave = reader::goTo)
        rule.waitUntil("It's on the button", 5_000) { reader.isOn(button) }
    }

    /** From a tab that has never been open. */
    @Test
    fun theWeightTileOpensTheTrendOnceWeighed() {
        open(tab = "today")
        waitFor("today.glance.weight")
        assertTrue(heard("today.glance.weight").endsWith("Opens the weigh-in"))
        rule.letADoubleTapPass()
        rule.reachOnToday("today.glance.weight").performClick()
        weighIn("81.5")
        waitUntil { heard("today.glance.weight").endsWith("Opens the trend on Progress") }
        rule.letADoubleTapPass()
        rule.reachOnToday("today.glance.weight").performClick()
        waitForTheCardAtTheTop()
        rule.onNodeWithTag("tab.progress").assertIsSelected()
        // It was for that once: the page is theirs to move from there on.
        rule.onNodeWithTag("progress.screen").performTouchInput { swipeDown(endY = centerY) }
        rule.waitForIdle()
        val place = top("progress.weightCard")
        assertTrue("It stays where it's swiped to", place > cardsPlace())
        press("tab.today")
        waitFor("today.screen")
        press("tab.progress")
        waitFor("progress.weightCard")
        rule.waitForIdle()
        assertEquals(place, top("progress.weightCard"), 1f)
    }

    /** From wherever Progress was left. */
    @Test
    fun theWeightTileFindsTheCardFromThePagesEnd() {
        open()
        waitFor("progress.weighIn")
        press("progress.weighIn")
        weighIn("81.5")
        rule.letADoubleTapPass()
        repeat(4) {
            rule.onNodeWithTag("progress.screen").performTouchInput { swipeUp(startY = centerY, endY = top) }
            rule.waitForIdle()
        }
        assertTrue("The card is gone past", top("progress.weightCard") < cardsPlace() - 40)
        press("tab.today")
        waitFor("today.glance.weight")
        rule.letADoubleTapPass()
        rule.reachOnToday("today.glance.weight").performClick()
        waitForTheCardAtTheTop()
    }

    /** Where the weight's card is once it has been gone to: at the page's top. */
    private fun cardsPlace() = top("progress.screen")

    private fun waitForTheCardAtTheTop() {
        waitFor("progress.weightCard")
        waitUntil { abs(top("progress.weightCard") - cardsPlace()) <= 1f }
    }

    /** Progress as the Weight tile opens it, with nothing read yet: the page [goes] to the card once that's there, unless that's over by then. */
    private inner class Wish(
        private val owner: LifecycleOwner? = null,
    ) {
        private val screen = app.seed("-seedSampleData", "-seedPlan").let { sent() }
        private var state by mutableStateOf(MacroPageState<MacroProgressScreen>(null, null))
        var goes by mutableStateOf(true)

        fun open() {
            show {
                CompositionLocalProvider(LocalLifecycleOwner provides (owner ?: LocalLifecycleOwner.current)) {
                    ProgressContent(
                        state,
                        MacroRange.FIRST,
                        TAPS,
                        goesToWeight = goes,
                        onWentToWeight = { goes = false },
                    )
                }
            }
            rule.waitForIdle()
            assertTrue("There's nothing to go to yet", goes)
        }

        fun fails() {
            state = MacroPageState(null, BridgeProblem.Storage)
            waitFor("progress.retry")
        }

        /** How far down the page is, once it's there. */
        fun isRead(): Float {
            state = MacroPageState(screen, null)
            waitFor("progress.weightCard")
            rule.waitForIdle()
            return rule
                .onNodeWithTag("progress.screen")
                .fetchSemanticsNode()
                .config[SemanticsProperties.VerticalScrollAxisRange]
                .value()
        }
    }

    @Test
    fun thePageGoesToTheWeightOnceItsRead() {
        val wish = Wish().also { it.open() }
        assertTrue("It goes to the card", wish.isRead() > 0f)
        assertFalse(wish.goes)
    }

    /** Whoever has read that and tries again is at the page's top, and isn't moved from there. */
    @Test
    fun aFirstReadThatFailsEndsTheWayToTheWeight() {
        val wish = Wish().also { it.open() }
        wish.fails()
        assertFalse(wish.goes)
        assertEquals(0f, wish.isRead())
    }

    @Test
    fun leavingTheAppEndsTheWayToTheWeight() {
        val owner = App()
        val wish = Wish(owner).also { it.open() }
        rule.runOnUiThread { owner.lifecycle.currentState = Lifecycle.State.CREATED }
        rule.waitForIdle()
        assertFalse(wish.goes)
        rule.runOnUiThread { owner.lifecycle.currentState = Lifecycle.State.RESUMED }
        assertEquals("Back in it, the page is where it was", 0f, wish.isRead())
    }

    /** Who weighed in once knows what to do next, and has nothing to choose. */
    @Test
    fun withOneReadingTheCardSaysWhatToDo() {
        runBlocking { app.model.skipOnboarding() }
        launch("progress")
        waitFor("progress.weightCard")
        press("progress.weighIn")
        weighIn("180")
        waitFor("progress.trendWeight")
        // In the unit of the phone's own region.
        assertEquals("180 ${sent().weight?.latest?.unit}", heard("progress.trendWeight"))
        assertFalse(exists("progress.chart"))
        assertFalse(exists("progress.range"))
        val said =
            rule
                .onNodeWithTag("progress.weightCard")
                .fetchSemanticsNode()
                .children
                .flatMap { it.config.getOrNull(SemanticsProperties.Text).orEmpty() }
                .map { it.text }
        assertTrue("$said", "Weigh in each morning and the trend appears after a few days." in said)
    }

    // MARK: When it can't be read, and when it isn't there

    @Test
    fun aFailureKeepsWhatWasShown() {
        open()
        waitForTheChartOver("2 months")
        bridge.isUnread = true
        pick(MacroRange.YEAR)
        waitFor("progress.retry")
        assertTrue(heard("progress.chart").startsWith("Weight over the last 2 months,"))
        rule.onNodeWithTag("progress.range365").assertIsSelected()
        assertEquals("Still showing the last 2 months.", heard("progress.stillShows"))
        bridge.isUnread = false
        press("progress.retry")
        waitForTheChartOver("year")
        assertFalse(exists("progress.stillShows"))
        assertFalse(exists("progress.retry"))
    }

    @Test
    fun aFirstReadThatFailsCanBeTriedAgain() {
        app.seed("-seedSampleData", "-seedPlan")
        bridge.isUnread = true
        launch("progress")
        waitFor("progress.retry")
        assertEquals("Your trend", heard("progress.place"))
        assertFalse(exists("progress.weightCard"))
        bridge.isUnread = false
        press("progress.retry")
        waitForTheChartOver("2 months")
    }

    @Test
    fun anotherTabAsksNothingOfProgress() {
        open(tab = "today")
        waitFor("today.glance.weight")
        rule.letADoubleTapPass()
        rule.reachOnToday("today.glance.weight").performClick()
        weighIn("81.5")
        rule.waitForIdle()
        assertEquals(emptyList<Int>(), bridge.asked)
        press("tab.progress")
        waitFor("progress.chart")
        assertEquals(listOf(60), bridge.asked)
        press("tab.today")
        waitFor("today.screen")
        press("tab.progress")
        waitFor("progress.chart")
        rule.waitForIdle()
        assertEquals("Nothing has moved", listOf(60), bridge.asked)
    }

    // MARK: The studies

    @Test
    fun everyClaimHasItsSources() {
        open()
        waitFor("progress.chart")
        val expected = runBlocking { (app.model.sources("progress.weight") as BridgeResult.Ok).value }
        rule.letADoubleTapPass()
        rule.reachOnProgress("progress.weight.sources").performClick()
        waitFor("sources.sheet")
        val topics =
            rule.onAllNodesWithTag("sources.topic").fetchSemanticsNodes().map {
                it.config[SemanticsProperties.Text].single().text
            }
        assertEquals(expected.topics.map { it.title.uppercase() }, topics)
        rule.onNodeWithTag("sources.done").performClick()
        waitUntilGone("sources.sheet")
    }

    // MARK: How it's drawn

    @Composable
    private fun Page(
        screen: MacroProgressScreen,
        range: MacroRange = MacroRange.FIRST,
        problem: BridgeProblem? = null,
    ) = ProgressContent(
        MacroPageState(screen, problem),
        range,
        TAPS,
    )

    /** The sample person's page with the widest numbers there are, and all there can be on it. */
    private fun widest(unit: String): MacroProgressScreen {
        app.seed("-seedSampleData", "-seedPlan")
        val screen = sent()
        val weight = checkNotNull(screen.weight)
        val latest = if (unit == "lb") "220.5" else "100.4"
        return screen.copy(
            weight =
                weight.copy(
                    latest = MacroWeight(latest, unit),
                    weekly = MacroWeight("-1.25", unit),
                    verdict = MacroVerdicts.SLOWER,
                    misreads = 12,
                ),
        )
    }

    private fun assertItFits(
        unit: String,
        fontScale: Float,
        width: Int,
    ) {
        val screen = widest(unit)
        show(fontScale, width) { Page(screen, MacroRange.YEAR, BridgeProblem.Storage) }
        waitFor("progress.discipline")
        rule.assertNothingIsCut(atLeast = 14)
    }

    @Test
    fun nothingIsCutOnASmallPhone() = assertItFits("lb", fontScale = 1f, width = 320)

    @Test
    fun justBeforeItStacksNothingIsCut() = assertItFits("lb", fontScale = 1.45f, width = 320)

    @Test
    fun atTwiceTheFontNothingIsCut() = assertItFits("lb", fontScale = 2f, width = 320)

    private fun pixels(tag: String): PixelMap = rule.onNodeWithTag(tag).captureToImage().toPixelMap()

    /** Every other test draws in light too. */
    private fun InkColor.drawn() = at(dark = false, increased = false).toArgb()

    /** A day in full is the accent's, one in part the track's, and one with nothing logged is left blank. */
    @Test
    fun theBarsSayWhatWasLoggedInFull() {
        app.seed("-seedSampleData", "-seedPlan")
        val screen = sent()
        val days =
            listOf(
                MacroCalorieDay(1.0, full = true),
                MacroCalorieDay(1.0, full = false),
                MacroCalorieDay(null, full = false),
                MacroCalorieDay(0.5, full = true),
            )
        // The two lines along the foot, out of the way.
        val card = checkNotNull(screen.calories).copy(days = days, maintenanceY = 0.0, targetY = 0.0)
        show { Page(screen.copy(calories = card)) }
        waitFor("progress.calories.chart")
        rule.onNodeWithTag("progress.calories.chart").performScrollTo()
        val drawn = pixels("progress.calories.chart")
        val (quarter, half) = drawn.width / 4 to drawn.height / 2

        fun day(
            index: Int,
            y: Int,
        ) = drawn[quarter * index + quarter / 2, y].toArgb()
        val blank = Ink.surface.drawn()
        assertEquals(Ink.macro.drawn(), day(0, half))
        assertEquals(Ink.track.drawn(), day(1, half))
        assertEquals(blank, day(2, half))
        assertEquals("Half as high", blank, day(3, half - 4))
        assertEquals(Ink.macro.drawn(), day(3, half + 4))
    }

    /** The readings are under the line, and the days with none have no dot. */
    @Test
    fun theScalesDotsAreBesideTheTrend() {
        app.seed("-seedSampleData", "-seedPlan")
        val screen = sent()
        val weight = checkNotNull(screen.weight)
        val chart =
            checkNotNull(weight.chart).copy(
                points =
                    listOf(
                        MacroWeightPoint(x = 0.0, trend = 0.5, scale = null),
                        MacroWeightPoint(x = 0.5, trend = 0.5, scale = 0.8),
                        MacroWeightPoint(x = 1.0, trend = 0.5, scale = null),
                    ),
                marks = emptyList(),
            )
        show { Page(screen.copy(weight = weight.copy(chart = chart))) }
        waitFor("progress.chart")
        val drawn = pixels("progress.chart")
        val plot = with(rule.density) { 110.dp.toPx() }

        fun at(
            x: Float,
            up: Float,
        ) = drawn[(drawn.width * x).toInt(), (plot * (1 - up)).toInt()].toArgb()
        assertEquals("A reading", Ink.text3.drawn(), at(0.5f, up = 0.8f))
        assertEquals("The trend", Ink.macro.drawn(), at(0.25f, up = 0.5f))
        assertEquals("No reading", Ink.surface.drawn(), at(0.25f, up = 0.8f))
    }
}
