package dev.svindland.stadig.lift

import android.os.SystemClock
import android.view.KeyEvent
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isFocused
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.MenuRow
import dev.svindland.stadig.design.MessageButton
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.PickerDialog
import dev.svindland.stadig.design.PickerWords
import dev.svindland.stadig.design.RootPage
import dev.svindland.stadig.design.SheetFrame
import dev.svindland.stadig.design.SheetProblem
import dev.svindland.stadig.design.SheetSave
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.StepperRow
import dev.svindland.stadig.design.SwitchRow
import dev.svindland.stadig.design.UndoMessage
import dev.svindland.stadig.design.UndoPlace
import dev.svindland.stadig.design.ValueRow
import dev.svindland.stadig.lift.session.DiscardSheet
import dev.svindland.stadig.lift.shared.ChoiceOption
import dev.svindland.stadig.lift.shared.RecoveryQuestionView
import dev.svindland.stadig.lift.today.RecoveryPrompt
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * A sheet with a keyboard, by the phone's own keys. What has the focus can go as it's pressed or be disabled, and Android gives the focus to
 * the first thing in the window. That was the sheet's handle, where the next Enter closed the sheet with what was entered in it.
 */
class SheetFocusTest {
    @get:Rule
    val keyboard = KeyboardRule()

    @get:Rule
    val rule = createEmptyComposeRule()

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private lateinit var scenario: ActivityScenario<ComponentActivity>
    private val told = mutableListOf<String>()
    private var isUp by mutableStateOf(true)

    @After
    fun close() = scenario.close()

    private fun host(
        tag: String = "sheet",
        sheet: @Composable () -> Unit,
    ) {
        scenario = ActivityScenario.launch(ComponentActivity::class.java)
        scenario.onActivity { it.setContent { StadigTheme(accent = Ink.macro) { if (isUp) sheet() } } }
        rule.waitUntil("The sheet is up", 10_000) { isThere(tag) }
        instrumentation.setInTouchMode(false)
        rule.waitForIdle()
    }

    private fun isThere(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun dismiss() {
        told += "dismissed"
        isUp = false
    }

    private fun focus(tag: String) = rule.onNodeWithTag(tag).performSemanticsAction(SemanticsActions.RequestFocus)

    /** Each a while after the last: nothing here is the second of a double tap. */
    private fun press(vararg keys: Int) {
        for (key in keys) {
            Thread.sleep(400)
            instrumentation.sendKeyDownUpSync(key)
            rule.waitForIdle()
        }
    }

    /** What has the focus in the sheet, or null for the place a lost one lands, which says nothing of itself. */
    private fun focused(): String? =
        rule
            .onAllNodes(isFocused() and hasAnyAncestor(hasTestTag("sheet")))
            .fetchSemanticsNodes()
            .singleOrNull()
            ?.config
            ?.getOrNull(SemanticsProperties.TestTag)

    private fun assertEnterDoesNothingNow() {
        val before = told.toList()
        press(KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_DPAD_CENTER)
        assertEquals("Nothing is pressed", before, told)
        assertTrue("It stays", isThere("sheet"))
        assertEquals("Nothing has it", null, focused())
        press(KeyEvent.KEYCODE_TAB)
        assertEquals("Tab goes on from the top", "sheet.bar", focused())
    }

    @Composable
    private fun Sheet(
        enabled: Boolean = true,
        rows: @Composable ColumnScope.() -> Unit,
    ) = PageSheet("sheet", "Cancel", "sheet.bar", onBar = { told += "bar" }, onDismiss = ::dismiss, foot = {
        SheetSave("Save", "save", enabled) { told += "save" }
    }) { rows() }

    /** Disabled while it saves, and then it isn't saved: the next Enter tries again. */
    @Test
    fun aSaveThatFailedIsPressedAgain() {
        var saving by mutableStateOf(false)
        host { Sheet(enabled = !saving) {} }
        focus("save")
        press(KeyEvent.KEYCODE_ENTER)
        saving = true
        rule.waitForIdle()
        rule.onNodeWithTag("save").assertIsNotEnabled().assertIsFocused()
        press(KeyEvent.KEYCODE_ENTER)
        assertEquals("It's under way", listOf("save"), told)
        saving = false
        rule.waitForIdle()
        press(KeyEvent.KEYCODE_ENTER)
        assertEquals(listOf("save", "save"), told)
        assertTrue(isThere("sheet"))
    }

    /** The other kind of button: what's tried again is under way, and then it isn't done. */
    @Test
    fun aTryAgainThatFailedIsPressedAgain() {
        var trying by mutableStateOf(false)
        host {
            val again = MessageButton("Try again", "tryAgain") { told += "again" }
            Sheet { SheetProblem("it", "That wasn't saved.", "problem", trying, tryAgain = again) }
        }
        focus("tryAgain")
        press(KeyEvent.KEYCODE_ENTER)
        trying = true
        rule.waitForIdle()
        rule.onNodeWithTag("tryAgain").assertIsNotEnabled().assertIsFocused()
        press(KeyEvent.KEYCODE_ENTER)
        assertEquals("It's under way", listOf("again"), told)
        trying = false
        rule.waitForIdle()
        press(KeyEvent.KEYCODE_ENTER)
        assertEquals(listOf("again", "again"), told)
        assertTrue(isThere("sheet"))
    }

    /** It keeps the focus it has, and takes none that it hasn't. */
    @Test
    fun tabPassesAButtonThatCantBePressed() {
        host { Sheet(enabled = false) { ValueRow("Kind", "One", "value") {} } }
        focus("value")
        press(KeyEvent.KEYCODE_TAB)
        rule.onNodeWithTag("save").assertIsNotEnabled()
        assertNotEquals("save", focused())
        press(KeyEvent.KEYCODE_ENTER)
        assertEquals(emptyList<String>(), told.filter { it == "save" })
    }

    @Test
    fun aStepperAtItsEndLeavesTheSheetOpen() {
        var times by mutableIntStateOf(1)
        host { Sheet { StepperRow("$times", 1..3, 1, times, "times", "Fewer", "More") { times = it } } }
        focus("times.up")
        press(KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_ENTER)
        assertEquals(3, times)
        rule.onNodeWithTag("times.up").assertIsNotEnabled()
        assertEnterDoesNothingNow()
    }

    @Test
    fun undoLeavesTheSheetOpen() {
        var undone by mutableStateOf(false)
        host {
            val logged =
                UndoMessage("it", "Logged", "Undo", "Dismiss", onUndo = { told += "undo" }, onGone = { undone = true })
            RootPage(problem = null, undo = logged.takeUnless { undone }) {
                SheetFrame("sheet", "Done", "sheet.bar", onBar = { told += "bar" }, onDismiss = ::dismiss) {
                    UndoPlace(Modifier.fillMaxSize()) {}
                }
            }
        }
        val undo = hasTestTag("toast.undo") and hasAnyAncestor(hasTestTag("sheet"))
        rule.waitUntil("Undo is up in the sheet", 10_000) { rule.onAllNodes(undo).fetchSemanticsNodes().isNotEmpty() }
        focus("toast.undo")
        press(KeyEvent.KEYCODE_ENTER)
        assertEquals(listOf("undo"), told)
        assertEnterDoesNothingNow()
    }

    @Test
    fun aRowThatOpensAPageLeavesTheSheetOpen() {
        var page by mutableStateOf("first")
        host {
            val isFirst = page == "first"
            val onBack = { page = "first" }.takeUnless { isFirst }
            val row = Modifier.testTag("row").fillMaxWidth().height(48.dp)
            SheetFrame("sheet", "Done", "sheet.bar", onBar = {}, ::dismiss, page = page, onBack = onBack) {
                if (isFirst) Box(row.clickable { page = "later" })
            }
        }
        focus("row")
        press(KeyEvent.KEYCODE_ENTER)
        assertEquals("later", page)
        assertEnterDoesNothingNow()
    }

    /** A field is all a press lets go of. The button that's pressed with a key has the focus itself: the next Enter is for it too. */
    @Test
    fun whatsPressedKeepsTheFocus() {
        var on by mutableStateOf(false)
        host {
            Sheet {
                SwitchRow("Record it", on, "switch") {
                    told += "switch"
                    on = it
                }
                ValueRow("Kind", "One", "value") { told += "value" }
            }
        }
        for (tag in listOf("save", "switch", "value")) {
            told.clear()
            focus(tag)
            press(KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_ENTER)
            assertEquals(listOf(tag, tag), told)
            rule.onNodeWithTag(tag).assertIsFocused()
        }
    }

    private fun assertItGoesThroughInOrder(key: Int) {
        host {
            Sheet {
                SwitchRow("Record it", true, "switch") {}
                ValueRow("Kind", "One", "value") {}
            }
        }
        val order = listOf("sheet.bar", "switch", "value", "save")
        assertEquals("It opens with nothing to press", null, focused())
        val down =
            order.map {
                press(key)
                focused()
            }
        assertEquals(order, down)
        val up =
            order.dropLast(1).map {
                press(KeyEvent.KEYCODE_DPAD_UP)
                focused()
            }
        assertEquals("And back", order.dropLast(1).reversed(), up)
    }

    @Test
    fun tabGoesThroughItInOrder() = assertItGoesThroughInOrder(KeyEvent.KEYCODE_TAB)

    @Test
    fun theArrowsGoThroughItInOrder() = assertItGoesThroughInOrder(KeyEvent.KEYCODE_DPAD_DOWN)

    /** From a later page to the first, and from there out of the sheet. */
    private fun assertItGoesBackAndCloses(key: Int) {
        var page by mutableStateOf("later")
        host {
            val onBack = if (page == "first") null else ({ page = "first" })
            SheetFrame("sheet", "Done", "sheet.bar", onBar = {}, ::dismiss, page = page, onBack = onBack) {
                Box(
                    Modifier
                        .testTag(page)
                        .fillMaxWidth()
                        .height(48.dp)
                        .clickable {},
                )
            }
        }
        // With the focus on something in it, which Back mustn't only take that from.
        focus("later")
        press(key)
        assertEquals("first", page)
        assertTrue(isThere("sheet"))
        focus("first")
        press(key)
        rule.waitUntil("It closes", 10_000) { told == listOf("dismissed") }
    }

    @Test
    fun backGoesToThePageBeforeAndClosesTheFirst() = assertItGoesBackAndCloses(KeyEvent.KEYCODE_BACK)

    @Test
    fun soDoesEscape() = assertItGoesBackAndCloses(KeyEvent.KEYCODE_ESCAPE)

    /** One that Android takes back isn't pressed: it's let go of all the same, and says so. */
    @Test
    fun anEscapeThatsCancelledClosesNothing() {
        host { Sheet {} }
        focus("save")
        val at = SystemClock.uptimeMillis()
        instrumentation.sendKeySync(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_ESCAPE))
        val up = KeyEvent(at, at, KeyEvent.ACTION_UP, KeyEvent.KEYCODE_ESCAPE, 0)
        instrumentation.sendKeySync(KeyEvent.changeFlags(up, KeyEvent.FLAG_CANCELED))
        rule.waitForIdle()
        assertEquals(emptyList<String>(), told)
        press(KeyEvent.KEYCODE_ESCAPE)
        rule.waitUntil("The next does", 10_000) { told == listOf("dismissed") }
    }

    /** Compose looks from the left there too, where the bar's word then ends and doesn't begin. */
    @Test
    fun readFromTheRightItsTheSame() {
        host { CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) { Sheet {} } }
        assertEnterDoesNothingNow()
    }

    /** Each is a window of its own over the sheet's, and hears its keys. */
    @Test
    fun escapeClosesAMenuOrAPickerOverItAndNotTheSheet() {
        var picking by mutableStateOf(false)
        host {
            Sheet {
                MenuRow("Kind", listOf("one" to "One", "two" to "Two"), "one", "menu", { "menu.$it" }) {}
                ValueRow("Day", "Today", "day") { picking = true }
                val words = PickerWords("Cancel", "OK")
                if (picking) PickerDialog("Day", "picker", "pick", words, onClose = { picking = false }, onOk = {}) {}
            }
        }
        for ((row, over) in listOf("menu" to "menu.two", "day" to "picker")) {
            focus(row)
            press(KeyEvent.KEYCODE_ENTER)
            rule.waitUntil("$over is up", 10_000) { isThere(over) }
            press(KeyEvent.KEYCODE_ESCAPE)
            rule.waitUntil("$over goes", 10_000) { !isThere(over) }
            assertTrue("The sheet stays under $over", isThere("sheet"))
            assertEquals(emptyList<String>(), told)
        }
        press(KeyEvent.KEYCODE_ESCAPE)
        rule.waitUntil("The next is the sheet's", 10_000) { told == listOf("dismissed") }
    }

    /** As a page would that asks before what's typed on it is dropped. */
    @Test
    fun whatTakesBackInItTakesEscapeToo() {
        host {
            Sheet {
                BackHandler { told += "asks" }
                ValueRow("Kind", "One", "value") {}
            }
        }
        focus("value")
        press(KeyEvent.KEYCODE_BACK, KeyEvent.KEYCODE_ESCAPE)
        assertEquals(listOf("asks", "asks"), told)
        assertTrue(isThere("sheet"))
    }

    /** A question's few rows, in a sheet of its own (`SheetContent`). Opened with a keyboard, it has the focus at its first thing. */
    private fun assertAQuestionWaitsForItsAnswer(
        tag: String,
        sheet: @Composable () -> Unit,
    ) {
        host(tag, sheet)
        press(KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_DPAD_CENTER)
        assertEquals("Nothing is answered", emptyList<String>(), told)
        assertTrue("It stays", isThere(tag))
        press(KeyEvent.KEYCODE_TAB, KeyEvent.KEYCODE_ESCAPE)
        rule.waitUntil("Escape closes it, as Back does", 10_000) { told == listOf("dismissed") }
    }

    @Test
    fun discardsQuestionWaitsForItsAnswer() =
        assertAQuestionWaitsForItsAnswer("session.discardSheet") {
            DiscardSheet(onDiscard = { told += "discarded" }, onCancel = ::dismiss)
        }

    @Test
    fun soDoesTheOneInFrontOfToday() =
        assertAQuestionWaitsForItsAnswer("today.recoveryPrompt") {
            RecoveryPrompt(
                RecoveryQuestionView(rooms = listOf(ChoiceOption("sauna", "Sauna", detail = null)), popUp = true),
                onAnswer = { told += "answered" },
                onPutAway = ::dismiss,
            )
        }

    /** The handle is there for one, and the place a lost focus lands isn't: it would be one more stop, with nothing to say. */
    @Test
    fun aScreenReaderHasTheHandlesActionAndNoOtherStop() {
        host { Sheet {} }
        val sheet = rule.onNodeWithTag("sheet").fetchSemanticsNode().config
        assertFalse(SemanticsProperties.Focused in sheet)
        val stops = rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.Focused)).fetchSemanticsNodes()
        val saysNothing = stops.filter { stop -> WORDS.none { it in stop.config } }
        assertTrue("There are stops", stops.isNotEmpty())
        assertEquals("Each has something to say", emptyList<String>(), saysNothing.map { it.config.toString() })
        rule
            .onNode(
                SemanticsMatcher.keyIsDefined(SemanticsActions.Dismiss),
            ).performSemanticsAction(SemanticsActions.Dismiss)
        rule.waitUntil("It closes", 10_000) { told == listOf("dismissed") }
    }

    private companion object {
        /** What a screen reader has to say of a stop. */
        val WORDS =
            listOf(SemanticsProperties.Text, SemanticsProperties.ContentDescription, SemanticsProperties.TestTag)
    }
}
