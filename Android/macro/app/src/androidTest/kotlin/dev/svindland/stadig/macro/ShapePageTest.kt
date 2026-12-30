package dev.svindland.stadig.macro

import android.content.res.Configuration
import android.os.LocaleList
import android.view.KeyEvent
import androidx.activity.ComponentActivity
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PixelMap
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasAnyDescendant
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.macro.progress.ShapeContent
import dev.svindland.stadig.macro.progress.ShapeRow
import dev.svindland.stadig.macro.progress.ShapeTaps
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroPageState
import dev.svindland.stadig.macro.shared.MacroPeriods
import dev.svindland.stadig.macro.shared.MacroScoreChange
import dev.svindland.stadig.macro.shared.MacroShapeRow
import dev.svindland.stadig.macro.shared.MacroShapeScore
import dev.svindland.stadig.macro.shared.MacroShapeScreen
import dev.svindland.stadig.macro.shared.MacroSince
import dev.svindland.stadig.macro.shared.MacroStatApps
import dev.svindland.stadig.macro.shared.shape
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.Locale

/** The real Swift bridge, with Your shape not to be read while a test says so. */
private class Shapes(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    @Volatile
    var isUnread = false

    override suspend fun shape(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroShapeScreen> =
        if (isUnread) BridgeResult.Failed(BridgeProblem.Storage) else real.shape(nowMillis, zoneId)
}

/** Your shape on a device, from the row on Progress and the one on Today, with the sample person's scores from the real Swift. */
class ShapePageTest {
    private lateinit var bridge: Shapes

    @get:Rule(order = 0)
    val app = ModelRule { real -> Shapes(real).also { bridge = it } }

    @get:Rule(order = 1)
    val reader = ReaderRule()

    @get:Rule(order = 2)
    val rule = createAndroidComposeRule<ComponentActivity>()

    private val restoring by lazy { StateRestorationTester(rule) }

    /** The window's size, across and down in dp; without one it's the emulator's own. */
    private var window: Pair<Int, Int>? = null

    /** The app on [tab], with the sample person in a cut. */
    private fun open(
        tab: String = "progress",
        vararg arguments: String,
    ) {
        app.seed("-seedSampleData", "-seedPlan")
        launch(tab, *arguments)
    }

    private fun launch(
        tab: String,
        vararg arguments: String,
    ) {
        val parsed = LaunchArguments.parse(listOf("-tab", tab, *arguments), debug = true)
        restoring.setContent {
            American {
                InAWindow(window) { MacroTheme { RootScreen(app.model, parsed, clock = { app.now }) } }
            }
        }
        waitFor(if ("-showShape" in arguments) "progress.shapeScreen" else "$tab.shape")
        rule.letADoubleTapPass()
    }

    /** On to the page, from the row on [tab]. */
    private fun openFrom(tab: String) {
        rule.letADoubleTapPass()
        row(tab).performClick()
        waitForThePage()
    }

    private fun row(tab: String) =
        if (tab == "today") rule.reachOnToday("today.shape") else rule.reachOnProgress("progress.shape")

    private fun waitForThePage() {
        waitFor("shape.figure")
        waitUntil { !exists("tab.composer") }
        rule.letADoubleTapPass()
    }

    private fun waitForBack(tab: String) {
        waitUntil { !exists("progress.shapeScreen") && !exists("page.leaving") }
        waitFor("$tab.shape")
        rule.onNodeWithTag("tab.$tab").assertIsSelected()
        rule.letADoubleTapPass()
    }

    /** [content] on an American phone, at a font scale and [width] wide. */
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

    @Composable
    private fun Page(
        screen: MacroShapeScreen?,
        problem: BridgeProblem? = null,
    ) = ShapeContent(
        MacroPageState(screen, problem),
        from = "Progress",
        ShapeTaps(back = {}, retry = {}, sources = { error("Nobody asked") }),
    )

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitUntil(condition: () -> Boolean) = rule.waitUntil(timeoutMillis = READY_MILLIS, condition)

    private fun waitFor(tag: String) = waitUntil { exists(tag) }

    private fun node(tag: String): SemanticsNode = rule.onNodeWithTag(tag).fetchSemanticsNode()

    private fun heard(tag: String): String {
        val config = node(tag).config
        return config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString()
            ?: config.getOrNull(SemanticsProperties.Text).orEmpty().joinToString { it.text }
    }

    private fun top(tag: String) = node(tag).positionInRoot.y

    private fun sent(): MacroShapeScreen = runBlocking { (app.model.shape() as BridgeResult.Ok).value }

    private fun systemBack() = rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }

    private fun pixels(tag: String): PixelMap = rule.onNodeWithTag(tag).captureToImage().toPixelMap()

    // MARK: The ways there

    @Test
    fun theShapeOpensFromProgressAndFromToday() {
        // With food today, or there's nothing under the row there: a day without any isn't asked about.
        app.seed("-seedSampleData", "-seedPlan", "-seedToday")
        launch("progress")
        waitFor("progress.weightCard")
        val onProgress = listOf("progress.place", "progress.shape", "progress.weightCard")
        assertEquals("First on Progress", onProgress, onProgress.sortedBy(::top))
        openFrom("progress")
        assertEquals("Progress", heard("shape.place"))
        rule.onNodeWithTag("shape.back").performClick()
        waitForBack("progress")
        rule.onNodeWithTag("tab.today").performClick()
        waitFor("today.dayState.partial")
        val onToday = listOf("today.thisWeek", "today.shape", "today.dayState.partial")
        assertEquals("After the week", onToday, onToday.sortedBy(::top))
        openFrom("today")
        assertEquals("Today", heard("shape.place"))
    }

    /** The scores there are, once, and not the figure's as well. */
    @Test
    fun theRowSaysItsScores() {
        open()
        val known = sent().rows.filter { it.score != null }
        assertEquals("Both of Macro's", 2, known.size)
        assertEquals(
            "Your shape. " + known.joinToString(" · ") { "${it.label} ${it.score}" },
            heard("progress.shape"),
        )
        assertNull(node("progress.shape").config.getOrNull(SemanticsProperties.StateDescription))
        assertNotNull(node("progress.shape").config.getOrNull(SemanticsActions.OnClick))
    }

    @Test
    fun pressingTwiceOpensOnePage() {
        open()
        row("progress").performTouchInput {
            click()
            advanceEventTime(80)
            click()
        }
        waitForThePage()
        systemBack()
        waitForBack("progress")
        // A finger's second tap finds the page there already. A reader's or a key's can come before it is.
        val press = checkNotNull(node("progress.shape").config[SemanticsActions.OnClick].action)
        rule.runOnUiThread { repeat(2) { val _ = press() } }
        waitForThePage()
        systemBack()
        waitForBack("progress")
    }

    /** Down the page as they were, whichever way back they take. */
    @Test
    fun backFromTheShapeKeepsTheTab() {
        open("today")
        val _ = row("today")
        val place = top("today.shape")
        for (back in listOf<() -> Unit>({ rule.onNodeWithTag("shape.back").performClick() }, ::systemBack)) {
            openFrom("today")
            back()
            waitForBack("today")
            assertEquals(place, top("today.shape"), 1f)
        }
    }

    /** As after a turn of the phone, or once the system has ended the app behind it. */
    @Test
    fun thePageIsThereAgainOverItsOwnTab() {
        open("today")
        openFrom("today")
        restoring.emulateSavedInstanceStateRestore()
        waitForThePage()
        assertEquals("Today", heard("shape.place"))
        systemBack()
        waitForBack("today")
    }

    @Test
    fun aDebugLaunchOpensItOnce() {
        open("progress", "-showShape")
        waitForThePage()
        assertEquals("Progress", heard("shape.place"))
        systemBack()
        waitForBack("progress")
        restoring.emulateSavedInstanceStateRestore()
        waitFor("progress.weightCard")
        rule.waitForIdle()
        assertFalse(exists("progress.shapeScreen"))
    }

    // MARK: The reader's way

    /** The page has no window of its own to be named by. */
    @Test
    fun thePageSaysItsName() {
        open()
        openFrom("progress")
        val named =
            SemanticsMatcher.expectValue(SemanticsProperties.PaneTitle, "Your shape") and
                hasAnyDescendant(hasTestTag("progress.shapeScreen"))
        rule.onNode(named).assertExists()
    }

    @Test
    fun theReaderComesBackToTheRow() {
        open("today")
        reader.turn(on = true)
        val row = row("today")
        reader.goTo(row)
        row.performClick()
        waitForThePage()
        val back = rule.onNodeWithTag("shape.back")
        reader.goTo(back)
        back.performClick()
        waitForBack("today")
        rule.waitUntil("It's on the row", 5_000) { reader.isOn(rule.onNodeWithTag("today.shape")) }
    }

    // MARK: With keys

    private val phone = InstrumentationRegistry.getInstrumentation()

    /** A key takes the whole phone out of touch mode, and the next test's fingers would find it so. */
    @After
    fun afterTheKeys() = phone.setInTouchMode(true)

    /** The app with a keyboard's focus on the row, a key at a time. */
    private fun tabToTheRow() {
        useTheKeys()
        rule.tabTo("progress.shape")
    }

    /** The phone by itself has it on the first thing there is. */
    @Test
    fun aKeyboardComesBackToTheRow() {
        open()
        tabToTheRow()
        rule.press(KeyEvent.KEYCODE_TAB)
        val next = rule.focused()
        assertNotNull(next)
        tabToTheRow()
        rule.press(KeyEvent.KEYCODE_ENTER)
        waitForThePage()
        rule.press(KeyEvent.KEYCODE_BACK)
        waitForBack("progress")
        rule.waitForTheKeysOn("progress.shape")
        rule.press(KeyEvent.KEYCODE_TAB)
        assertEquals("On from the row", next, rule.focused())
    }

    /** Beside the tabs, one of which is the first thing there is: along to the page all the same, and back to the row. */
    @Test
    fun aKeyboardGoesWithThePageBesideTheTabsToo() {
        window = 900 to 700
        open()
        tabToTheRow()
        rule.press(KeyEvent.KEYCODE_ENTER)
        waitForThePage()
        rule.waitForTheKeysOn("shape.back")
        rule.press(KeyEvent.KEYCODE_BACK)
        waitForBack("progress")
        rule.waitForTheKeysOn("progress.shape")
    }

    /** Back has it on the row at once, and the page that Enter opens from there is the one that's still on its way out. */
    @Test
    fun aKeyboardGoesAlongToAPageThatsOpenedAgainAsItFades() {
        window = 900 to 700
        open()
        tabToTheRow()
        rule.press(KeyEvent.KEYCODE_ENTER)
        waitForThePage()
        rule.waitForTheKeysOn("shape.back")
        rule.mainClock.autoAdvance = false
        rule.press(KeyEvent.KEYCODE_BACK)
        waitUntil { (rule.focused() == "progress.shape").also { if (!it) rule.mainClock.advanceTimeByFrame() } }
        assertTrue("Your shape is still seen", exists("page.leaving"))
        rule.press(KeyEvent.KEYCODE_ENTER)
        rule.mainClock.autoAdvance = true
        waitForThePage()
        rule.waitForIdle()
        assertEquals("shape.back", rule.focused())
    }

    /** They're there while the page is open, and somebody who has gone to one is about to press it. */
    @Test
    fun aKeyboardOnATabStaysThereAsThePageCloses() {
        window = 900 to 700
        open()
        tabToTheRow()
        rule.press(KeyEvent.KEYCODE_ENTER)
        waitForThePage()
        rule.waitForTheKeysOn("shape.back")
        rule.tabTo("tab.plan")
        rule.press(KeyEvent.KEYCODE_BACK)
        waitForBack("progress")
        assertStaysOn("tab.plan")
        rule.press(KeyEvent.KEYCODE_ENTER)
        waitFor("plan.screen")
    }

    /** It's the tab that was pressed, not a row, and the next one is a key away. */
    @Test
    fun aKeyboardOnATabStaysThereAsItsPageIsBack() {
        window = 900 to 700
        open()
        tabToTheRow()
        rule.press(KeyEvent.KEYCODE_ENTER)
        waitForThePage()
        rule.waitForTheKeysOn("shape.back")
        for ((tab, page) in listOf("tab.today" to "today.screen", "tab.progress" to "shape.figure")) {
            rule.tabTo(tab)
            rule.press(KeyEvent.KEYCODE_ENTER)
            waitFor(page)
            assertStaysOn(tab)
        }
    }

    /** For longer than a row or a page would be waited for. */
    private fun assertStaysOn(place: String) =
        repeat(50) {
            rule.mainClock.advanceTimeBy(50)
            assertEquals(place, rule.focused())
        }

    /** A ring around the row would say nothing to somebody who tapped it. */
    @Test
    fun aFingerLeavesNoFocusOnTheRow() {
        open()
        openFrom("progress")
        rule.onNodeWithTag("shape.back").performClick()
        waitUntil { exists("progress.shape") }
        // For longer than a keyboard's would be waited for.
        repeat(30) {
            rule.mainClock.advanceTimeBy(50)
            assertNull(rule.focused())
        }
    }

    /** A keyboard's by the frame, and a reader's by what the phone tells of it, which is when it says what it's on. */
    @Test
    fun aReaderAndAKeyboardComeToTheRowOnce() {
        open()
        reader.turn(on = true)
        tabToTheRow()
        reader.goTo(rule.onNodeWithTag("progress.shape"))
        rule.press(KeyEvent.KEYCODE_ENTER)
        waitForThePage()
        reader.goTo(rule.onNodeWithTag("shape.back"))
        phone.uiAutomation.waitForIdle(500, 10_000)
        val keys = mutableListOf(rule.focused())
        val readers =
            reader.countsWhereItComes {
                rule.mainClock.autoAdvance = false
                phone.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
                // For longer than either is waited for.
                repeat(150) {
                    rule.mainClock.advanceTimeByFrame()
                    val now = rule.focused()
                    if (now != keys.last()) keys += now
                }
                rule.mainClock.autoAdvance = true
                waitForBack("progress")
            }
        assertEquals("$keys", 1, keys.count { it == "progress.shape" })
        assertEquals("And it's there still", "progress.shape", rule.focused())
        assertEquals("The reader's", 1, readers)
        assertTrue(reader.isOn(rule.onNodeWithTag("progress.shape")))
    }

    // MARK: The scores

    /** One thing, with all six in words: the colours and the shape say nothing by themselves. */
    @Test
    fun theFigureSaysAllSix() {
        open()
        openFrom("progress")
        val figure = node("shape.figure").config
        assertEquals("Your shape", figure.getOrNull(SemanticsProperties.ContentDescription)?.single())
        val axes = sent().axes
        assertEquals(6, axes.size)
        assertEquals(
            axes.joinToString { if (it.score == null) "${it.label} not measured yet" else "${it.label} ${it.score}" },
            figure.getOrNull(SemanticsProperties.StateDescription),
        )
    }

    /** Without that app here, whatever Swift says of them. They open nothing. */
    @Test
    fun fourScoresAreStadigLifts() {
        open()
        openFrom("progress")
        val rows = sent().rows
        val (macros, lifts) = rows.partition { it.app == MacroStatApps.MACRO }
        assertEquals(2 to 4, macros.size to lifts.size)
        assertEquals("Those with a score first", rows, macros + lifts)
        assertEquals("In that order", rows.map { it.stat }, rows.map { it.stat }.sortedBy { top("progress.shape.$it") })
        for (line in lifts) {
            val said = "${line.label} not measured yet, Measured by Stadig Lift. Also free."
            assertEquals(said, heard("progress.shape.${line.stat}"))
        }
        for (line in macros) {
            val said = heard("progress.shape.${line.stat}")
            val whole = "${line.score}, ${line.label}, Measured by Stadig Macro, ${line.says}"
            assertTrue(said, said.startsWith(whole))
        }
        for (line in rows) {
            val row = "progress.shape.${line.stat}"
            assertNull(row, node(row).config.getOrNull(SemanticsActions.OnClick))
            val app = if (line.app == MacroStatApps.MACRO) "Macro" else "Lift"
            val chip = hasText(app) and hasAnyAncestor(hasTestTag(row))
            assertEquals(row, 1, rule.onAllNodes(chip, useUnmergedTree = true).fetchSemanticsNodes().size)
        }
        assertEquals("2 scores from your food. Stadig Lift measures the rest.", heard("shape.summary"))
    }

    @Test
    fun aMonthOfDaysShowsTheOutlineAndItsMonth() {
        open()
        openFrom("progress")
        val since = checkNotNull(sent().earlier)
        assertEquals("The sample person's scores begin in November", "2026-11-01", since.month)
        assertEquals("The solid shape is now, the dashed one as it was when November began", heard("shape.legend"))
    }

    /** Nor a word of one, for somebody who has just begun. */
    @Test
    fun withoutAMonthThereIsNoOutline() {
        runBlocking { app.model.skipOnboarding() }
        launch("progress")
        openFrom("progress")
        assertFalse(exists("shape.legend"))
        val figure = checkNotNull(node("shape.figure").config.getOrNull(SemanticsProperties.StateDescription))
        assertEquals(figure, 6, figure.split(" not measured yet").size - 1)
    }

    // MARK: When it can't be read

    @Test
    fun aFailureIsSaidAndTriedAgain() {
        open()
        bridge.isUnread = true
        rule.letADoubleTapPass()
        row("progress").performClick()
        waitFor("shape.retry")
        assertEquals("Its name is there all the same", "Progress", heard("shape.place"))
        assertFalse(exists("shape.figure"))
        bridge.isUnread = false
        rule.letADoubleTapPass()
        rule.onNodeWithTag("shape.retry").performClick()
        waitForThePage()
        assertFalse(exists("shape.retry"))
    }

    // MARK: How it's drawn

    /** All six known with the widest there is to say of them, and an outline from a year back; or as the sample person has it. */
    private fun widest(whole: Boolean): MacroShapeScreen {
        app.seed("-seedSampleData", "-seedPlan")
        val screen = sent()
        val since = MacroSince("2025-09-01", withYear = true)
        val far = MacroScoreChange(-88, MacroPeriods.SINCE, since)
        return screen.copy(
            known = if (whole) null else screen.known,
            axes = screen.axes.map { it.copy(score = if (whole) 100 else it.score, earlier = 12) },
            rows =
                screen.rows.map {
                    if (whole || it.score != null) {
                        it.copy(score = 100, lifts = false, says = "Training 100%, nutrition 100%", change = far)
                    } else {
                        it
                    }
                },
            earlier = since,
        )
    }

    private fun assertItFits(
        fontScale: Float,
        whole: Boolean = true,
    ) {
        val screen = widest(whole)
        show(fontScale) { Page(screen, BridgeProblem.Storage) }
        waitFor("shape.figure")
        rule.assertNothingIsCut(atLeast = 30)
    }

    @Test
    fun nothingIsCutOnASmallPhone() = assertItFits(fontScale = 1f)

    @Test
    fun justBeforeItStacksNothingIsCut() = assertItFits(fontScale = 1.45f)

    @Test
    fun atTwiceTheFontNothingIsCut() = assertItFits(fontScale = 2f)

    @Test
    fun atTwiceTheFontLiftsAreWholeToo() = assertItFits(fontScale = 2f, whole = false)

    /** What a score is made of has the row's whole width with large text, and stands beside the number without it. */
    @Test
    fun atTwiceTheFontARowStacks() {
        val screen = widest(whole = true)
        var fontScale by mutableStateOf(1.45f)
        rule.setContent {
            American {
                CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale)) {
                    MacroTheme { Page(screen) }
                }
            }
        }
        waitFor("shape.figure")

        fun left(text: String) =
            rule
                .onNode(hasText(text) and hasAnyAncestor(hasTestTag("progress.shape.vitality")), useUnmergedTree = true)
                .fetchSemanticsNode()
                .positionInRoot.x
        val beside = left("Training 100%, nutrition 100%") - left("100")
        assertTrue("Beside it, $beside px on", beside > 20)
        fontScale = STACKED_FONT_SCALE
        rule.waitForIdle()
        assertEquals("Under it", left("100"), left("Training 100%, nutrition 100%"), 0f)
    }

    /** A 100 has no more room than two figures or a dash: it's smaller there with larger text, and pushes no name in. */
    @Test
    fun aHundredLeavesTheNamesInOneColumn() {
        app.seed("-seedSampleData", "-seedPlan")
        val sent = sent()
        val screen = sent.copy(rows = listOf(sent.rows.first().copy(score = 100)) + sent.rows.drop(1))
        show(fontScale = 1.3f) { Page(screen) }
        waitFor("shape.figure")
        val names =
            screen.rows.map { line ->
                val name = hasText(line.label) and hasAnyAncestor(hasTestTag("progress.shape.${line.stat}"))
                rule
                    .onNode(name, useUnmergedTree = true)
                    .fetchSemanticsNode()
                    .positionInRoot.x
            }
        assertEquals(List(6) { names.first() }, names)
    }

    /** Its 50 and 4 over and under them, which a name with a line under it doesn't fill. */
    @Test
    fun aRowIsAsHighAsTheIPhones() {
        app.seed("-seedSampleData", "-seedPlan")
        val screen = sent()
        show { Page(screen) }
        waitFor("shape.figure")
        val row = "progress.shape.${screen.rows.first { it.score == null }.stat}"
        assertEquals(with(rule.density) { 58.dp.roundToPx() }, node(row).size.height)
    }

    /** Its line wraps, where iOS's is cut. */
    @Test
    fun atTwiceTheFontTheRowsLineIsWhole() {
        app.seed("-seedSampleData", "-seedPlan")
        val scores = listOf("Discipline", "Endurance", "Strength").map { MacroShapeScore(it, 100) }
        val row = MacroShapeRow(sent().axes, scores)
        show(fontScale = 2f) { ShapeRow(row, "progress.shape", onOpen = {}) }
        waitFor("progress.shape")
        rule.assertNothingIsCut(atLeast = 2)
    }

    /** The outline is behind the shape, and is no more than the scores it has. */
    @Test
    fun theOutlineIsDrawnOfTheScoresThen() {
        app.seed("-seedSampleData", "-seedPlan")
        val screen = sent()
        val bare = screen.copy(axes = screen.axes.map { it.copy(score = 10, earlier = null) }, earlier = null)
        val lined = bare.copy(axes = bare.axes.map { it.copy(earlier = 90) })
        var shown by mutableStateOf(bare)
        show { Page(shown) }
        waitFor("shape.figure")

        fun drawn(): List<Color> {
            val map = pixels("shape.figure")
            return (0 until map.height).flatMap { y -> (0 until map.width).map { x -> map[x, y] } }
        }
        val without = drawn()
        assertEquals("The same twice", without, drawn())
        shown = lined
        rule.waitForIdle()
        assertTrue("A line of it", drawn().zip(without).count { it.first != it.second } > 100)
    }

    /** With no words around it the small one has the whole of its place: a score of 100 is at the top of it, in its app's colour. */
    @Test
    fun theSmallFigureFillsItsPlace() {
        app.seed("-seedSampleData", "-seedPlan")
        val axes = sent().axes.map { it.copy(score = 100, app = MacroStatApps.MACRO) }
        show { ShapeRow(MacroShapeRow(axes, emptyList()), "progress.shape", onOpen = {}) }
        waitFor("progress.shape")
        val drawn = pixels("progress.shape")
        // The card's own edges, and half of the figure's place.
        val across = with(rule.density) { (12 + 29).dp.roundToPx() }
        val dot = Ink.macro.at(dark = false, increased = false).toArgb()
        val first = (0 until drawn.height).first { drawn[across, it].toArgb() == dot }
        val figures = (drawn.height - with(rule.density) { 54.dp.roundToPx() }) / 2
        assertTrue("$first, and its place is from $figures", first - figures <= with(rule.density) { 6.dp.toPx() })
    }
}
