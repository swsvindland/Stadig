package dev.svindland.stadig.lift

import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.InputModeManager
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasAnyDescendant
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isDisplayed
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.swipe
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.dp
import androidx.navigation3.runtime.NavEntry
import androidx.navigation3.ui.NavDisplay
import androidx.test.core.app.ActivityScenario
import androidx.test.espresso.Espresso
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkTextField
import dev.svindland.stadig.design.MessageButton
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.RootPage
import dev.svindland.stadig.design.RootProblem
import dev.svindland.stadig.design.SheetFrame
import dev.svindland.stadig.design.SheetProblem
import dev.svindland.stadig.design.SheetSave
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.SwitchRow
import dev.svindland.stadig.design.UndoMessage
import dev.svindland.stadig.design.UndoPlace
import dev.svindland.stadig.design.ValueRow
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * A sheet with more pages than one, one whose page lays itself out, and one over another. It's shown as the apps show theirs: over a page
 * that's itself over another, whose own way back is there for the taking.
 */
@OptIn(ExperimentalTestApi::class)
class SheetFrameTest {
    /** How long motion takes: 0 is what "Remove animations" makes it. */
    private class Motion : MotionDurationScale {
        override var scaleFactor = 1f
    }

    private val motion = Motion()

    @get:Rule
    val hardware = KeyboardRule()

    @get:Rule
    val rule = createEmptyComposeRule(motion)

    private lateinit var scenario: ActivityScenario<ComponentActivity>
    private val stack = mutableStateListOf("tab", "page")

    /** Which pages the sheet is on, the last the one that's up; none when it's closed. */
    private val pages = mutableStateListOf(FIRST)
    private var upper by mutableStateOf(false)
    private var step by mutableIntStateOf(0)
    private var done by mutableStateOf(false)
    private val told = mutableListOf<String>()
    private var keyboard by mutableIntStateOf(0)

    @After
    fun close() = scenario.close()

    private fun host(sheet: @Composable () -> Unit) {
        val content: @Composable () -> Unit = {
            StadigTheme(accent = Ink.macro) {
                NavDisplay(stack, onBack = { told += "the page's back" }) { key ->
                    NavEntry(key) {
                        Box(Modifier.fillMaxSize().clickable { told += key }) { if (key == "page") sheet() }
                    }
                }
            }
        }
        scenario = ActivityScenario.launch(ComponentActivity::class.java)
        scenario.onActivity { it.setContent(content = content) }
        again = { scenario.recreate().onActivity { it.setContent(content = content) } }
        rule.waitForIdle()
    }

    private var again: () -> Unit = {}

    private fun goBack() {
        pages.removeAt(pages.lastIndex)
    }

    /** Its pages scroll: the first opens the amount, each time as a new page. */
    @Composable
    private fun Pages() {
        val page = pages.lastOrNull() ?: return
        PageSheet(
            tag = "sheet",
            barLabel = if (page == FIRST) "Done" else "Search",
            barTag = "sheet.bar",
            onBar = {
                told += "bar"
                pages.clear()
            },
            onDismiss = {
                told += "dismissed"
                pages.clear()
            },
            done = done,
            page = page,
            onBack = if (page == FIRST) null else ::goBack,
            foot = { close ->
                val save = {
                    told += "saved"
                    pages.clear()
                }
                BasicText(page, Modifier.testTag("foot").clickable { close(save) })
            },
        ) {
            var pressed by rememberSaveable { mutableIntStateOf(0) }
            BasicText(
                "$pressed",
                Modifier
                    .testTag("pressed")
                    .height(40.dp)
                    .fillMaxWidth()
                    .clickable { pressed++ },
            )
            for (row in 0 until 20) {
                val open = { pages += "$page/$row" }
                Box(
                    Modifier
                        .testTag("row $row")
                        .fillMaxWidth()
                        .height(80.dp)
                        .clickable(onClick = open),
                )
            }
        }
    }

    private fun isThere(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun scrolled(tag: String = "sheet"): Float =
        rule
            .onNode(hasScrollAction() and hasAnyAncestor(hasTestTag(tag)))
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.VerticalScrollAxisRange)
            ?.value
            ?.invoke() ?: error("$tag doesn't scroll")

    private fun tap(tag: String) {
        rule.letADoubleTapPass()
        rule.onNodeWithTag(tag).performScrollTo().performClick()
        rule.waitForIdle()
    }

    private fun tapTheBar() {
        rule.letADoubleTapPass()
        rule.onNodeWithTag("sheet.bar").performClick()
        rule.waitForIdle()
    }

    private fun assertUp(
        page: String,
        word: String,
    ) {
        rule.onNodeWithTag("foot").assertTextEquals(page)
        rule.onNodeWithTag("sheet.bar").assertTextEquals(word)
    }

    /** The sheet is a window with a way back of its own, over an activity with one. What's asked is the page that's up. */
    @Test
    fun backGoesToThePageBeforeAndClosesTheSheetOnTheFirst() {
        host { Pages() }
        tap("row 2")
        tap("row 1")
        assertUp("first/2/1", "Search")
        for (page in listOf("first/2" to "Search", FIRST to "Done")) {
            Espresso.pressBack()
            rule.waitForIdle()
            assertUp(page.first, page.second)
            assertEquals("Nobody else is asked", emptyList<String>(), told)
        }
        Espresso.pressBack()
        rule.waitForIdle()
        assertFalse(isThere("sheet"))
        assertEquals(listOf("dismissed"), told)
    }

    @Test
    fun theBarsWordGoesToThePageBeforeAndClosesTheSheetOnTheFirst() {
        host { Pages() }
        tap("row 2")
        assertUp("first/2", "Search")
        tapTheBar()
        assertUp(FIRST, "Done")
        assertEquals(emptyList<String>(), told)
        tapTheBar()
        assertFalse(isThere("sheet"))
        assertEquals(listOf("bar"), told)
    }

    @Test
    fun aSwipeDownClosesAllOfItFromAnyPage() {
        host { Pages() }
        tap("row 2")
        rule.onNodeWithTag("sheet").performTouchInput {
            swipe(topCenter.copy(y = 10f), bottomCenter, durationMillis = 150)
        }
        rule.waitForIdle()
        assertFalse(isThere("sheet"))
        assertEquals(listOf("dismissed"), told)
    }

    /** Save on a later page closes all of the sheet. As it goes down, neither way back changes the page that goes with it. */
    @Test
    fun onItsWayDownALaterPageStaysTheOneItIs() {
        host { Pages() }
        val ways =
            mapOf<String, () -> Unit>(
                "Back" to { Espresso.pressBack() },
                "The bar's word" to { rule.onNodeWithTag("sheet.bar").performClick() },
            )
        for ((name, way) in ways) {
            tap("row 2")
            rule.letADoubleTapPass()
            rule.mainClock.autoAdvance = false
            rule.onNodeWithTag("foot").performClick()
            repeat(4) { rule.mainClock.advanceTimeByFrame() }
            way()
            repeat(2) { rule.mainClock.advanceTimeByFrame() }
            assertEquals(name, listOf(FIRST, "first/2"), pages.toList())
            rule.mainClock.autoAdvance = true
            rule.waitForIdle()
            assertFalse("$name leaves it up", isThere("sheet"))
            assertEquals(name, listOf("saved"), told)
            told.clear()
            rule.runOnIdle { pages += FIRST }
            rule.waitForIdle()
        }
    }

    /** What the sheet was for can be done from any page of it. It goes down as it is, and says so once. */
    @Test
    fun doneOnALaterPageItGoesDownWithIt() {
        host { Pages() }
        tap("row 2")
        rule.mainClock.autoAdvance = false
        done = true
        repeat(6) { rule.mainClock.advanceTimeByFrame() }
        assertUp("first/2", "Search")
        assertEquals(emptyList<String>(), told)
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertFalse(isThere("sheet"))
        assertEquals(listOf("dismissed"), told)
    }

    /** The amount of a food: its field sends what was typed as it loses the focus. */
    @Composable
    private fun TypedPages() {
        val page = pages.last()
        PageSheet(
            tag = "sheet",
            barLabel = "Search",
            barTag = "sheet.bar",
            onBar = {},
            onDismiss = {},
            page = page,
            onBack = if (page == FIRST) null else ::goBack,
        ) {
            if (page == FIRST) return@PageSheet
            var typed by remember { mutableStateOf("") }
            InkTextField(
                typed,
                { typed = it },
                "Amount",
                invalid = false,
                KeyboardType.Decimal,
                "amount",
                onFocusChange = { if (!it && typed.isNotEmpty()) told += "$typed on $page" },
            )
        }
    }

    /** The keyboard takes the first Back for itself, and the field has the focus still. */
    @Test
    fun whatsTypedOnALaterPageIsSentAsThePageGoes() {
        host { TypedPages() }
        val ways =
            mapOf<String, () -> Unit>(
                "Back" to {
                    Espresso.closeSoftKeyboard()
                    rule.waitForIdle()
                    rule.onNodeWithTag("amount").assertIsFocused()
                    Espresso.pressBack()
                },
                "The bar's word" to { rule.onNodeWithTag("sheet.bar").performClick() },
            )
        for ((name, way) in ways) {
            rule.runOnIdle { pages += "amount" }
            rule.letADoubleTapPass()
            rule.onNodeWithTag("amount").performClick()
            rule.waitForTheKeyboard(scenario, "amount")
            rule.onNodeWithTag("amount").performTextInput("250")
            rule.letADoubleTapPass()
            way()
            rule.waitForIdle()
            assertEquals(name, listOf(FIRST), pages.toList())
            assertEquals(name, listOf("250 on amount"), told)
            told.clear()
        }
    }

    /** Where it was scrolled to and what was done on it, with the page over it at its own top. One that was gone back from is a new one. */
    @Test
    fun eachPageKeepsWhatsItsOwn() {
        host { Pages() }
        repeat(2) { tap("pressed") }
        tap("row 15")
        val first = pages.removeAt(1).let { rule.waitForIdle().run { scrolled() } }
        assertTrue("The first is scrolled: $first", first > 500f)
        tap("row 15")
        assertEquals("The next begins at its top", 0f, scrolled())
        tap("pressed")
        tap("row 12")
        val second = scrolled()
        assertEquals("And so does the one over that", 0f, second)
        tapTheBar()
        assertTrue("The second is where it was: ${scrolled()}", scrolled() > 300f)
        rule.onNodeWithTag("pressed").assertTextEquals("1")
        tapTheBar()
        assertEquals("The first is where it was", first, scrolled())
        rule.onNodeWithTag("pressed").assertTextEquals("2")
        tap("row 15")
        assertEquals("Opened again, it's a new page", 0f, scrolled())
        rule.onNodeWithTag("pressed").assertTextEquals("0")
    }

    @Test
    fun aRotationLeavesEachPageAsItWas() {
        host { Pages() }
        tap("pressed")
        tap("row 15")
        tap("row 12")
        rule.runOnIdle(::goBack)
        val second = scrolled()
        assertTrue("$second", second > 300f)
        again()
        rule.waitForIdle()
        assertUp("first/15", "Search")
        assertEquals("The one that's up", second, scrolled())
        rule.runOnIdle(::goBack)
        rule.waitForIdle()
        assertTrue("The one under it: ${scrolled()}", scrolled() > 500f)
        rule.onNodeWithTag("pressed").assertTextEquals("1")
    }

    /** The page that comes up has something of its own under the finger. */
    @Test
    fun theSecondTapOfTheOneThatOpenedAPagePressesNothingOnIt() {
        host { Pages() }
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("row 2").performClick()
        repeat(3) { rule.mainClock.advanceTimeByFrame() }
        assertEquals(listOf(FIRST, "first/2"), pages.toList())
        rule.onNodeWithTag("row 2").performClick()
        repeat(3) { rule.mainClock.advanceTimeByFrame() }
        assertEquals("The second tap", listOf(FIRST, "first/2"), pages.toList())
        rule.letADoubleTapPass()
        rule.onNodeWithTag("row 2").performClick()
        repeat(3) { rule.mainClock.advanceTimeByFrame() }
        assertEquals("One in good time", 3, pages.size)
    }

    /** What the logger is: a field at the foot, and the best of what it finds nearest to it. */
    @Composable
    private fun Logger() {
        SheetFrame("sheet", "Done", "sheet.bar", onBar = {}, onDismiss = {}, foot = {
            BasicTextField("", {}, Modifier.testTag("field").fillMaxWidth().height(48.dp))
        }) {
            keyboard = WindowInsets.ime.getBottom(LocalDensity.current)
            LazyColumn(Modifier.testTag("list").fillMaxSize(), reverseLayout = true) {
                items((0 until 40).toList()) { Box(Modifier.testTag("row $it").fillMaxWidth().height(56.dp)) }
            }
        }
    }

    private fun bounds(tag: String) = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot

    private fun px(dp: Int) = with(rule.density) { dp.dp.toPx() }

    /** The list ends at the field, which ends at [foot], and the bar's word is over them. */
    private fun assertStacked(foot: Float) {
        assertEquals("The field is over what's under it", foot - px(12), bounds("field").bottom, 1f)
        assertEquals("The list ends at the field", bounds("field").top - px(4), bounds("list").bottom, 1f)
        assertEquals("Its first row is its last thing", bounds("list").bottom, bounds("row 0").bottom, 1f)
        assertEquals("It begins at the bar", bounds("sheet.bar").bottom, bounds("list").top, 1f)
        assertTrue("There's room for a few rows", bounds("list").height > px(100))
        assertTrue("The bar's word is in sight", rule.onNodeWithTag("sheet.bar").isDisplayed())
    }

    @Test
    fun aListThatGrowsFromTheFootStandsOnItWithTheKeyboardUp() {
        host { Logger() }
        val foot = bounds("field").bottom + px(12)
        assertStacked(foot)
        rule.onNodeWithTag("field").performClick()
        rule.waitUntil("The keyboard is up", 30_000) { keyboard > 0 }
        rule.waitForTheKeyboard(scenario, "field")
        val window = rule.onNode(isRoot() and hasAnyDescendant(hasTestTag("sheet")))
        assertStacked(window.fetchSemanticsNode().size.height - keyboard.toFloat())
        rule.onNodeWithTag("list").performScrollToIndex(39)
        assertEquals("The last of them can be reached", bounds("list").top, bounds("row 39").top, 1f)
        rule.onNodeWithTag("field").assertIsFocused()
    }

    /** Where it hurts, and over that the exercises it sets aside: both as tall as the window, with their words in the same place. */
    @Composable
    private fun TwoSheets() {
        if (pages.isEmpty()) return
        PageSheet("lower", "Cancel", "lower.bar", onBar = pages::clear, onDismiss = pages::clear) {
            for (row in 0 until 20) {
                Box(
                    Modifier
                        .testTag("lower $row")
                        .fillMaxWidth()
                        .height(80.dp)
                        .clickable { upper = true },
                )
            }
            if (upper) {
                PageSheet("upper", "Done", "upper.bar", onBar = { upper = false }, onDismiss = { upper = false }) {
                    Column { repeat(20) { Box(Modifier.testTag("upper $it").height(80.dp)) } }
                }
            }
        }
    }

    @Test
    fun aSheetOverASheetClosesAloneAndLeavesTheOtherAsItWas() {
        host { TwoSheets() }
        val ways =
            mapOf<String, () -> Unit>(
                "Back" to { Espresso.pressBack() },
                "Its word" to { rule.onNodeWithTag("upper.bar").performClick() },
                "A swipe" to {
                    rule.onNodeWithTag("upper").performTouchInput {
                        swipe(topCenter.copy(y = 10f), bottomCenter, durationMillis = 150)
                    }
                },
            )
        for ((name, way) in ways) {
            tap("lower 15")
            val place = scrolled("lower")
            assertTrue("$place", place > 500f)
            assertTrue(isThere("upper"))
            way()
            rule.waitForIdle()
            assertFalse("$name closes it", isThere("upper"))
            assertTrue("$name leaves the other", isThere("lower"))
            assertEquals("$name: where it was", place, scrolled("lower"))
        }
        Espresso.pressBack()
        rule.waitForIdle()
        assertFalse(isThere("lower"))
        assertEquals("Nobody else is asked", emptyList<String>(), told)
    }

    /** Its word is where the lower one's is. Without motion it's gone before the second tap comes. */
    @Test
    fun aDoubleTapOnTheUpperSheetsWordLeavesTheLower() {
        host { TwoSheets() }
        for (scale in listOf(1f, 0f)) {
            motion.scaleFactor = 1f
            tap("lower 0")
            motion.scaleFactor = scale
            rule.letADoubleTapPass()
            rule.mainClock.autoAdvance = false
            rule.onNodeWithTag("upper.bar").performClick()
            rule.mainClock.advanceTimeBy(80)
            assertEquals("Motion $scale", scale == 0f, !isThere("upper"))
            rule.onNodeWithTag(if (isThere("upper")) "upper.bar" else "lower.bar").performClick()
            rule.mainClock.autoAdvance = true
            rule.waitForIdle()
            assertFalse(isThere("upper"))
            assertTrue("The lower one stays, motion $scale", isThere("lower"))
        }
    }

    private lateinit var modes: InputModeManager

    private fun useTheKeys() = rule.runOnUiThread { modes.requestInputMode(InputMode.Keyboard) }

    private fun enter(tag: String) {
        rule.onNodeWithTag(tag).performSemanticsAction(SemanticsActions.RequestFocus)
        rule.onNodeWithTag(tag).performKeyInput { pressKey(Key.Enter) }
    }

    /** The logger: a food was just logged from it, and it stays open for the next. */
    @Composable
    private fun LoggerWithUndo() {
        val logged =
            UndoMessage(
                "it",
                "Logged Greek yogurt",
                "Undo",
                "Dismiss",
                onUndo = { told += "undo" },
                onGone = { undone = true },
            )
        RootPage(problem = null, undo = logged.takeUnless { undone }) {
            modes = LocalInputModeManager.current
            if (pages.isEmpty()) return@RootPage
            SheetFrame("sheet", "Done", "sheet.bar", onBar = { told += "bar" }, onDismiss = ::dismiss) {
                UndoPlace { Box(Modifier.testTag("rows").fillMaxSize().clickable { told += "row" }) }
            }
        }
    }

    private var undone by mutableStateOf(false)

    /** In the sheet: until its window is in front, the page behind has it. */
    private fun waitForUndo() {
        val there = hasTestTag("toast.undo") and hasAnyAncestor(hasTestTag("sheet"))
        rule.waitUntil("Undo is up in the sheet", 10_000) { rule.onAllNodes(there).fetchSemanticsNodes().isNotEmpty() }
    }

    /** The sheet tells of each Enter before the place in it hears that one, which isn't the second of itself. */
    @Test
    fun enterPressesUndoInASheetAndThenWhatsUnderIt() {
        host { LoggerWithUndo() }
        waitForUndo()
        useTheKeys()
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        enter("toast.undo")
        rule.mainClock.advanceTimeBy(80)
        assertEquals(listOf("undo"), told)
        enter("rows")
        rule.mainClock.advanceTimeBy(80)
        assertEquals("The second of the two", listOf("undo"), told)
        rule.mainClock.autoAdvance = true
        for (time in 1..2) {
            rule.letADoubleTapPass()
            enter("rows")
            rule.waitForIdle()
            assertEquals("One in good time", listOf("undo") + List(time) { "row" }, told)
        }
    }

    private fun dismiss() {
        told += "dismissed"
        pages.clear()
    }

    /**
     * As what had the focus goes, or can't have it any more, Android gives it to the first thing in the window. In a sheet that's Material's handle,
     * over the bar, and a press on that closes the sheet. This presses Enter on [tag] and, within a double tap's time, on whatever has the
     * focus by then. The last, in good time, shows that it was the handle.
     */
    private fun assertASecondEnterLeavesTheSheetOpen(
        tag: String,
        told: List<String>,
    ) {
        useTheKeys()
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        enter(tag)
        // Undo fades out first.
        rule.mainClock.advanceTimeBy(160)
        rule.onNodeWithTag("sheet").performKeyInput { pressKey(Key.Enter) }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertEquals("The second", told, this.told)
        assertTrue("It stays", isThere("sheet"))
        rule.letADoubleTapPass()
        rule.onNodeWithTag("sheet").performKeyInput { pressKey(Key.Enter) }
        rule.waitForIdle()
        assertEquals("One in good time is the handle's", told + "dismissed", this.told)
    }

    @Test
    fun aSecondEnterOnUndoLeavesTheSheetOpen() {
        host { LoggerWithUndo() }
        waitForUndo()
        assertASecondEnterLeavesTheSheetOpen("toast.undo", listOf("undo"))
    }

    @Test
    fun aSecondEnterOnARowThatOpensAPageLeavesTheSheetOpen() {
        host {
            modes = LocalInputModeManager.current
            val page = pages.lastOrNull() ?: return@host
            val onBack = if (page == FIRST) null else ::goBack
            SheetFrame("sheet", "Done", "sheet.bar", onBar = {}, onDismiss = ::dismiss, page = page, onBack = onBack) {
                val open = {
                    told += "from $page"
                    pages += "$page/0"
                }
                Box(Modifier.testTag("$page's row").fillMaxSize().clickable(onClick = open))
            }
        }
        assertASecondEnterLeavesTheSheetOpen("$FIRST's row", listOf("from $FIRST"))
    }

    /** What lets go of a field as it's pressed, with the sheet still up after. What Save holds was refused, or can't be saved. */
    @Composable
    private fun Correction() {
        modes = LocalInputModeManager.current
        if (pages.isEmpty()) return
        var trying by remember { mutableStateOf(false) }
        var on by remember { mutableStateOf(false) }
        PageSheet("sheet", "Cancel", "sheet.bar", onBar = { told += "bar" }, onDismiss = ::dismiss, foot = {
            SheetSave("Save", "save", enabled = true) { told += "save" }
        }) {
            val again =
                MessageButton("Try again", "again") {
                    told += "again"
                    trying = true
                }
            SheetProblem("it", "It wasn't saved.", "problem", trying, again)
            SwitchRow("Record it", on, "switch") {
                told += "switch"
                on = it
            }
            ValueRow("Kind", "One", "value") { told += "value" }
        }
    }

    /** A field is all a press lets go of. The button that's pressed with a key has the focus itself: the next Enter is for it too. */
    private fun assertItKeepsTheFocus(tag: String) {
        host { Correction() }
        useTheKeys()
        rule.letADoubleTapPass()
        enter(tag)
        rule.waitForIdle()
        rule.onNodeWithTag(tag).assertIsFocused()
        rule.letADoubleTapPass()
        rule.onNodeWithTag("sheet").performKeyInput { pressKey(Key.Enter) }
        rule.waitForIdle()
        assertEquals(listOf(tag, tag), told)
        rule.onNodeWithTag(tag).assertIsFocused()
    }

    @Test
    fun saveKeepsTheFocus() = assertItKeepsTheFocus("save")

    @Test
    fun aSwitchKeepsTheFocus() = assertItKeepsTheFocus("switch")

    @Test
    fun aRowWithAValueKeepsTheFocus() = assertItKeepsTheFocus("value")

    /** It can't be pressed while it's under way, and so it can't have the focus. */
    @Test
    fun aSecondEnterOnTryAgainLeavesTheSheetOpen() {
        host { Correction() }
        assertASecondEnterLeavesTheSheetOpen("again", listOf("again"))
    }

    /** It has the focus all along, but in another place each time. */
    @Test
    fun aButtonThatItsOwnPressPushesDownIsPressedAgain() {
        var rows by mutableIntStateOf(0)
        host {
            modes = LocalInputModeManager.current
            PageSheet("sheet", "Done", "sheet.bar", onBar = {}, onDismiss = ::dismiss) {
                repeat(rows) { Box(Modifier.fillMaxWidth().height(60.dp)) }
                Box(
                    Modifier
                        .testTag("add")
                        .fillMaxWidth()
                        .height(48.dp)
                        .clickable { rows += 1 },
                )
                // As tall as the window already: a short sheet grows upwards, and the button would stay in its place.
                Box(Modifier.fillMaxWidth().height(900.dp))
            }
        }
        useTheKeys()
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        enter("add")
        val before = bounds("add")
        repeat(2) { rule.mainClock.advanceTimeByFrame() }
        assertTrue("It's clear of where it was", bounds("add").top > before.bottom)
        rule.onNodeWithTag("sheet").performKeyInput { pressKey(Key.Enter) }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertEquals(2, rows)
    }

    /** It's Tab that took the focus to the bar's word. */
    @Test
    fun anotherKeyBetweenTheTwoLetsTheSecondPress() {
        host { Correction() }
        useTheKeys()
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        enter("again")
        rule.mainClock.advanceTimeBy(50)
        for (key in listOf(Key.Tab, Key.Enter)) rule.onNodeWithTag("sheet").performKeyInput { pressKey(key) }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertEquals(listOf("again", "bar"), told)
    }

    /** The keyboard comes up as they're typed and lifts the sheet: the field is in another place, with the focus it had. */
    @Test
    fun twoNewLinesAreBothTyped() {
        var typed by mutableStateOf(TextFieldValue())
        host {
            modes = LocalInputModeManager.current
            SheetFrame("sheet", "Done", "sheet.bar", onBar = {}, onDismiss = ::dismiss) {
                BasicTextField(
                    typed,
                    { typed = it },
                    Modifier.testTag("field").align(Alignment.BottomStart).fillMaxWidth(),
                )
            }
        }
        useTheKeys()
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        repeat(3) {
            enter("field")
            repeat(2) { rule.mainClock.advanceTimeByFrame() }
        }
        assertEquals("\n\n\n", typed.text)
    }

    /** As a correction is, or a question. Its foot is a button that's another at each [step]. */
    @Composable
    private fun ShortSheet() {
        if (pages.isEmpty()) return
        val press = {
            told += "$step"
            step += 1
        }
        SheetFrame("sheet", "Cancel", "sheet.bar", onBar = {}, onDismiss = ::dismiss, step = step, foot = {
            Box(
                Modifier
                    .testTag("foot")
                    .fillMaxWidth()
                    .height(48.dp)
                    .clickable(onClick = press),
            )
        }) { Box(Modifier.fillMaxWidth().height(200.dp)) }
    }

    /** What's over it is the page behind, which a tap closes the sheet by. */
    @Test
    fun aTapOverAShortSheetClosesIt() {
        host { ShortSheet() }
        assertTrue("There's room over it: ${bounds("sheet").top}", bounds("sheet").top > px(150))
        rule.letADoubleTapPass()
        rule.onNode(isRoot() and hasAnyDescendant(hasTestTag("sheet"))).performTouchInput {
            click(topCenter + Offset(0f, 60.dp.toPx()))
        }
        rule.waitForIdle()
        assertEquals(listOf("dismissed"), told)
    }

    @Test
    fun theSecondTapAtTheFootOfAShortSheetPressesNothing() {
        host { ShortSheet() }
        for (tap in 0..1) {
            rule.letADoubleTapPass()
            rule.mainClock.autoAdvance = false
            repeat(2) {
                rule.onNodeWithTag("foot").performClick()
                repeat(3) { rule.mainClock.advanceTimeByFrame() }
            }
            assertEquals((0..tap).map { "$it" }, told)
        }
    }

    @Test
    fun enterPressesAMessagesButtonInASheet() {
        val again = MessageButton("Try again", "problem.again") { told += "again" }
        val dismiss = MessageButton("Dismiss", "problem.dismiss") { told += "dismiss" }
        host {
            modes = LocalInputModeManager.current
            SheetFrame("sheet", "Done", "sheet.bar", onBar = {}, onDismiss = {}) {
                RootPage(RootProblem("it", "It wasn't saved.", "problem", dismiss, again), undo = null) {}
            }
        }
        useTheKeys()
        for (button in listOf("again", "dismiss")) {
            rule.letADoubleTapPass()
            enter("problem.$button")
            rule.waitForIdle()
        }
        assertEquals(listOf("again", "dismiss"), told)
    }

    /** The lower one hears nothing of a key that's pressed in the upper: they're two windows. */
    @Test
    fun aDoubleEnterOnTheUpperSheetsWordLeavesTheLower() {
        host {
            modes = LocalInputModeManager.current
            TwoSheets()
        }
        tap("lower 0")
        motion.scaleFactor = 0f
        useTheKeys()
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        enter("upper.bar")
        rule.mainClock.advanceTimeBy(80)
        assertFalse(isThere("upper"))
        enter("lower.bar")
        rule.mainClock.advanceTimeBy(80)
        assertTrue("The second", isThere("lower"))
        rule.letADoubleTapPass()
        enter("lower.bar")
        rule.mainClock.advanceTimeBy(80)
        assertFalse("One in good time", isThere("lower"))
    }

    private companion object {
        const val FIRST = "first"
    }
}
