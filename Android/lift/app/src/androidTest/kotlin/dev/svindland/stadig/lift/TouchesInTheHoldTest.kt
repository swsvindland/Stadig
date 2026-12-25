package dev.svindland.stadig.lift

import android.view.KeyEvent
import android.view.View
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.ScrollableState
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Slider
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.material3.rememberSwipeToDismissBoxState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.InputModeManager
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performMouseInput
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.repeatingClickable
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * What `ignoringSecondTap` takes and what it lets through, a frame at a time. The things on the page change as an answer comes in, with a
 * finger on them or right before one: a tap then was for what was there, and a drag or a long press can't be a double tap's second half.
 */
@OptIn(ExperimentalTestApi::class)
class TouchesInTheHoldTest {
    @get:Rule
    val keyboard = KeyboardRule()

    @get:Rule
    val rule = createComposeRule()

    private var step by mutableIntStateOf(0)
    private val told = mutableListOf<String>()
    private lateinit var modes: InputModeManager

    /** [held] on a page that takes no second tap, from the first change on. */
    private lateinit var view: View

    private fun host(held: @Composable () -> Unit) {
        rule.setContent {
            modes = LocalInputModeManager.current
            view = LocalView.current
            Box(Modifier.testTag("page").fillMaxSize().ignoringSecondTap(step, fromTheFirst = false)) { held() }
        }
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
    }

    private fun frames(count: Int) = repeat(count) { rule.mainClock.advanceTimeByFrame() }

    /** An answer comes in, and is on the page. */
    private fun arrive() {
        rule.runOnUiThread { step++ }
        frames(2)
    }

    private fun page() = rule.onNodeWithTag("page")

    /** Rows of 80 dp, far more than fit. */
    @Composable
    private fun Rows(list: LazyListState) {
        LazyColumn(Modifier.testTag("list").fillMaxSize(), list) {
            items(200) { Box(Modifier.fillMaxWidth().height(80.dp).clickable { told += "row $it" }) }
        }
    }

    private fun LazyListState.at() =
        firstVisibleItemIndex * with(rule.density) { 80.dp.roundToPx() } + firstVisibleItemScrollOffset

    /** The page goes with the finger in each frame, before the change and after it, and flings as it's let go. */
    @Test
    fun aScrollGoesOnThroughAChange() {
        val list = LazyListState()
        host { Rows(list) }
        page().performTouchInput { down(center) }
        frames(1)
        val moves = mutableListOf<Int>()
        repeat(20) { frame ->
            if (frame == 10) rule.runOnUiThread { step++ }
            val before = list.at()
            page().performTouchInput { moveBy(Offset(0f, -20f)) }
            frames(1)
            moves += list.at() - before
        }
        assertEquals("After the slop, each frame's 20 px: $moves", List(18) { 20 }, moves.drop(2))
        val before = list.at()
        page().performTouchInput { up() }
        frames(30)
        assertTrue("It flings on: ${list.at() - before}", list.at() - before > 60)
        assertEquals(emptyList<String>(), told)
    }

    @Test
    fun aScrollBegunRightAfterAChangeScrolls() {
        val list = LazyListState()
        host { Rows(list) }
        arrive()
        page().performTouchInput {
            advanceEventTime(50)
            down(center)
            repeat(10) { moveBy(Offset(0f, -20f)) }
        }
        frames(2)
        assertTrue("${list.at()}", list.at() >= 160)
        page().performTouchInput { up() }
        frames(30)
        assertTrue("It flings on: ${list.at()}", list.at() > 260)
        assertEquals(emptyList<String>(), told)
    }

    /** Several foods cleared one after another: the rows move up as each goes, and the next swipe is made at once. */
    @Test
    fun aRowsSwipeBegunFiftyMillisecondsAfterAChangeClearsIt() {
        host {
            val swipe = rememberSwipeToDismissBoxState()
            SwipeToDismissBox(
                swipe,
                backgroundContent = {},
                onDismiss = { if (it == SwipeToDismissBoxValue.EndToStart) told += "cleared" },
            ) {
                Box(
                    Modifier
                        .testTag("row")
                        .fillMaxWidth()
                        .height(80.dp)
                        .clickable { told += "row" },
                )
            }
        }
        arrive()
        rule.onNodeWithTag("row").performTouchInput {
            advanceEventTime(50)
            down(centerRight - Offset(10f, 0f))
            repeat(12) { moveBy(Offset(-width / 14f, 0f)) }
            up()
        }
        frames(60)
        assertEquals(listOf("cleared"), told)
    }

    /** Each thing is what the first tap put where it was made, and changes again if it's pressed. */
    private fun assertTakesNoSecondTap(
        tap: () -> Unit,
        thing: @Composable (press: () -> Unit) -> Unit,
    ) {
        host {
            thing {
                told += "$step"
                step++
            }
        }
        tap()
        frames(3)
        assertEquals("The first", listOf("0"), told)
        rule.mainClock.advanceTimeBy(60)
        tap()
        frames(10)
        assertEquals("The second, on what came of it", listOf("0"), told)
        rule.letADoubleTapPass()
        tap()
        frames(10)
        assertEquals("One in good time", listOf("0", "1"), told)
    }

    private fun tap() = rule.onNodeWithTag("thing").performTouchInput { click() }

    @Test
    fun aDoubleTapPressesAButtonOnce() =
        assertTakesNoSecondTap(::tap) { press ->
            Box(
                Modifier.testTag("thing").fillMaxWidth().height(60.dp).clickable {
                    press()
                },
            )
        }

    @Test
    fun aDoubleTapPressesAMenusRowOnce() =
        assertTakesNoSecondTap(
            ::tap,
        ) { press -> DropdownMenuItem({ BasicText("Edit") }, press, Modifier.testTag("thing")) }

    @Test
    fun aDoubleTapPressesATextButtonOnce() =
        assertTakesNoSecondTap(::tap) { press -> TextButton(press, Modifier.testTag("thing")) { BasicText("Undo") } }

    @Test
    fun aDoubleClickPressesAButtonOnce() =
        assertTakesNoSecondTap({ rule.onNodeWithTag("thing").performMouseInput { click() } }) { press ->
            Box(
                Modifier
                    .testTag("thing")
                    .fillMaxWidth()
                    .height(60.dp)
                    .clickable { press() },
            )
        }

    /** A finger rarely comes down quite still, and no button minds how far it slides as long as it stays on it. */
    @Test
    fun aSecondTapThatSlidesIsStillATap() {
        host {
            Box(
                Modifier
                    .testTag("thing")
                    .fillMaxWidth()
                    .height(200.dp)
                    .clickable { told += "press" },
            )
        }
        arrive()
        rule.onNodeWithTag("thing").performTouchInput {
            down(center)
            repeat(4) { moveBy(Offset(0f, viewConfiguration.touchSlop / 2)) }
            up()
        }
        frames(10)
        assertEquals(emptyList<String>(), told)
    }

    /** Its finger was down before the change, on what was there then. */
    @Test
    fun aPressUnderWayPressesNothing() {
        host {
            Box(
                Modifier
                    .testTag("thing")
                    .fillMaxWidth()
                    .height(60.dp)
                    .clickable { told += "press" },
            )
        }
        rule.onNodeWithTag("thing").performTouchInput { down(center) }
        frames(2)
        arrive()
        rule.letADoubleTapPass()
        rule.onNodeWithTag("thing").performTouchInput { up() }
        frames(2)
        assertEquals(emptyList<String>(), told)
    }

    @Composable
    private fun WithAMenu() {
        Box(
            Modifier
                .testTag("thing")
                .fillMaxWidth()
                .height(60.dp)
                .combinedClickable(onLongClick = { told += "menu" }) { told += "press" },
        )
    }

    /** It takes longer than a double tap's second half has, so it's meant for what's there. Its release isn't a press either. */
    @Test
    fun aLongPressBegunWithinTheHoldOpensItsMenu() {
        host { WithAMenu() }
        arrive()
        rule.onNodeWithTag("thing").performTouchInput {
            advanceEventTime(50)
            down(center)
        }
        rule.mainClock.advanceTimeBy(1_000)
        assertEquals(listOf("menu"), told)
        rule.onNodeWithTag("thing").performTouchInput { up() }
        frames(10)
        assertEquals(listOf("menu"), told)
    }

    /** A stepper's button repeats while it's held, and that isn't a tap. */
    @Test
    fun aSteppersButtonHeldFromWithinTheHoldRepeats() {
        host {
            Box(
                Modifier
                    .testTag("thing")
                    .fillMaxWidth()
                    .height(60.dp)
                    .repeatingClickable { told += "one more" },
            )
        }
        arrive()
        rule.onNodeWithTag("thing").performTouchInput { down(center) }
        rule.mainClock.advanceTimeBy(1_200)
        val steps = told.size
        assertEquals(2, steps)
        rule.onNodeWithTag("thing").performTouchInput { up() }
        rule.mainClock.advanceTimeBy(1_200)
        assertEquals("Let go, it stops", steps, told.size)
    }

    @OptIn(ExperimentalMaterial3Api::class)
    @Test
    fun aSlidersThumbIsDraggedAndATapOnItsTrackIsnt() {
        var value by mutableFloatStateOf(0f)
        host { Slider(value, { value = it }, Modifier.testTag("thing").fillMaxWidth()) }
        arrive()
        rule.onNodeWithTag("thing").performTouchInput { click(center) }
        frames(5)
        assertEquals("A tap", 0f, value)
        rule.onNodeWithTag("thing").performTouchInput {
            down(centerLeft + Offset(12f, 0f))
            repeat(10) { moveBy(Offset(width / 20f, 0f)) }
        }
        frames(2)
        val dragged = value
        assertTrue("A drag: $dragged", dragged > 0.3f)
        rule.onNodeWithTag("thing").performTouchInput { up() }
        frames(5)
        assertEquals("Let go, it stays", dragged, value)
    }

    /** By a finger a field takes the caret as it's lifted, by a mouse as its button goes down. */
    @Test
    fun aSecondTapPutsNoCaretInAField() {
        var focused = false
        host {
            Column {
                BasicTextField(
                    "Oats",
                    {},
                    Modifier.testTag("thing").fillMaxWidth().height(60.dp).onFocusChanged {
                        focused =
                            it.isFocused
                    },
                )
                Box(Modifier.height(1.dp).focusable())
            }
        }
        for (mouse in listOf(false, true)) {
            arrive()
            if (mouse) rule.onNodeWithTag("thing").performMouseInput { click() } else tap()
            frames(5)
            assertFalse("With a mouse: $mouse", focused)
        }
        rule.letADoubleTapPass()
        tap()
        frames(5)
        assertTrue("One in good time", focused)
    }

    /** A page that flings is stopped by a finger, and that's all the finger does, changed or not. */
    @Test
    fun aFlingCaughtWithinTheHoldStopsAndPressesNothing() {
        val list = LazyListState()
        host { Rows(list) }
        page().performTouchInput {
            down(center)
            repeat(8) { moveBy(Offset(0f, -30f)) }
            up()
        }
        frames(3)
        arrive()
        assertTrue("It's flinging", (list as ScrollableState).isScrollInProgress)
        page().performTouchInput { down(center) }
        frames(2)
        val caught = list.at()
        frames(5)
        assertEquals("Under the finger", caught, list.at())
        page().performTouchInput { up() }
        frames(20)
        assertEquals("Let go", caught, list.at())
        assertFalse(list.isScrollInProgress)
        assertEquals(emptyList<String>(), told)
    }

    /** The rows' own scroll comes to its top, and what's left of the drag is the sheet's. */
    @OptIn(ExperimentalMaterial3Api::class)
    @Test
    fun aSheetIsDrawnDownByWhatsInIt() {
        val list = LazyListState()
        rule.setContent {
            ModalBottomSheet(
                { told += "closed" },
                sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            ) {
                Box(
                    Modifier.testTag("page").background(Color.White).ignoringSecondTap(step, fromTheFirst = false),
                ) { Rows(list) }
            }
        }
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        arrive()
        page().performTouchInput {
            advanceEventTime(50)
            down(topCenter + Offset(0f, 60f))
            repeat(12) { moveBy(Offset(0f, 40f)) }
            up()
        }
        rule.mainClock.advanceTimeBy(2_000)
        assertEquals(listOf("closed"), told)
    }

    /** A hand that rests on the page isn't part of the other's taps. */
    @Test
    fun aFingerThatRestsHoldsBackNoOther() {
        host {
            Box(
                Modifier
                    .testTag("thing")
                    .fillMaxWidth()
                    .height(200.dp)
                    .clickable { told += "press" },
            )
        }
        page().performTouchInput { down(1, bottomCenter - Offset(0f, 20f)) }
        frames(2)
        arrive()
        rule.letADoubleTapPass()
        rule.onNodeWithTag("thing").performTouchInput {
            down(2, center)
            up(2)
        }
        frames(5)
        assertEquals(listOf("press"), told)
        page().performTouchInput { up(1) }
    }

    /** TalkBack's double tap, a switch and a voice press by an action, which is one press however it was made. */
    @Test
    fun aScreenReadersPressIsAlwaysTaken() {
        host { WithAMenu() }
        arrive()
        val thing = rule.onNodeWithTag("thing")
        thing.performSemanticsAction(SemanticsActions.OnClick)
        thing.performSemanticsAction(SemanticsActions.OnLongClick)
        frames(2)
        assertEquals(listOf("press", "menu"), told)
    }

    private val focus = FocusRequester()

    /** How the thing with the focus looks: pressed, or not. */
    private val look = MutableInteractionSource()
    private var pressed = false

    /** The way on through a flow, which stays where it is as the step changes, with the keyboard's focus on it. */
    private fun hostWithTheKeyboard(onPress: () -> Unit = { step++ }) {
        host {
            pressed = look.collectIsPressedAsState().value
            Box(
                Modifier.testTag("thing").focusRequester(focus).fillMaxWidth().height(60.dp).clickable(look, null) {
                    told += "$step"
                    onPress()
                },
            )
        }
        focusByKeyboard()
    }

    private fun focusByKeyboard() {
        rule.runOnUiThread {
            modes.requestInputMode(InputMode.Keyboard)
            focus.requestFocus()
        }
        frames(2)
    }

    private fun enter(key: Key = Key.Enter) {
        rule.onNodeWithTag("thing").performKeyInput { pressKey(key) }
        frames(2)
    }

    @Test
    fun aSecondEnterPressesNothing() {
        hostWithTheKeyboard()
        for ((index, key) in listOf(Key.Enter, Key.NumPadEnter, Key.DirectionCenter).withIndex()) {
            told.clear()
            enter(key)
            enter(key)
            assertEquals("$key", listOf("$index"), told)
            rule.letADoubleTapPass()
        }
        told.clear()
        enter()
        rule.letADoubleTapPass()
        enter()
        assertEquals("Two in good time", listOf("3", "4"), told)
    }

    /** A press that's slow for a quick one: a button is pressed as the key is let go of, and the next has a double tap's time from there. */
    @Test
    fun aSecondEnterIsTimedFromTheFirstsRelease() {
        hostWithTheKeyboard()
        rule.onNodeWithTag("thing").performKeyInput {
            keyDown(Key.Enter)
            advanceEventTime(250)
            keyUp(Key.Enter)
        }
        frames(2)
        assertEquals("The first", listOf("0"), told)
        rule.mainClock.advanceTimeBy(100)
        enter()
        assertEquals("The second", listOf("0"), told)
    }

    private fun enterGoes(down: Boolean) {
        rule.onNodeWithTag("thing").performKeyInput { if (down) keyDown(Key.Enter) else keyUp(Key.Enter) }
        frames(2)
    }

    /** The first is answered while the second is down, and a button is pressed as a key is let go of. It doesn't go on looking pressed. */
    @Test
    fun aSecondEnterThatsDownAsThePageChangesPressesNothing() {
        hostWithTheKeyboard(onPress = {})
        enter()
        assertEquals("The first", listOf("0"), told)
        enterGoes(down = true)
        arrive()
        enterGoes(down = false)
        assertEquals("The second, on what came of the first", listOf("0"), told)
        rule.letADoubleTapPass()
        assertFalse("It still looks pressed", pressed)
        enter()
        assertEquals("One in good time", listOf("0", "1"), told)
        assertFalse("And it's let go of", pressed)
    }

    /** Held into its first repeat it has gone to the button, and the first is answered only then. */
    @Test
    fun aSecondEnterThatRepeatsAsThePageChangesPressesNothing() {
        hostWithTheKeyboard(onPress = {})
        enter()
        rule.onNodeWithTag("thing").performKeyInput {
            keyDown(Key.Enter)
            advanceEventTime(600)
        }
        frames(2)
        assertTrue("The button has it", pressed)
        arrive()
        enterGoes(down = false)
        assertEquals("The second, on what came of the first", listOf("0"), told)
        rule.letADoubleTapPass()
        enter()
        assertEquals("One in good time", listOf("0", "1"), told)
    }

    /** Tab goes on before the second is up. That one was for the button it came down on, and nobody has pressed the next. */
    @Test
    fun aQuickSecondEnterIsntTheNextButtonsAfterTab() {
        host {
            Column {
                for (name in listOf("thing", "next")) {
                    val first = if (name == "thing") Modifier.focusRequester(focus) else Modifier
                    Box(
                        Modifier
                            .testTag(name)
                            .then(first)
                            .fillMaxWidth()
                            .height(60.dp)
                            .clickable { told += name },
                    )
                }
            }
        }
        focusByKeyboard()
        enter()
        rule.onNodeWithTag("thing").performKeyInput {
            keyDown(Key.Enter)
            keyDown(Key.Tab)
            keyUp(Key.Enter)
            keyUp(Key.Tab)
        }
        frames(2)
        rule.onNodeWithTag("next").assertIsFocused()
        assertEquals(listOf("thing"), told)
    }

    /** It's let go of in another window. Whatever key is next here, one that was still down would have repeated before it. */
    @Test
    fun aSecondEnterThatsNeverLetGoOfIsForgotten() {
        hostWithTheKeyboard(onPress = {})
        enter()
        enterGoes(down = true)
        val later = rule.mainClock.currentTime + 1_000
        rule.runOnUiThread {
            view.dispatchKeyEvent(
                KeyEvent(later, later, KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_A, 0),
            )
        }
        frames(2)
        assertFalse("The button has it", pressed)
        assertEquals(listOf("0"), told)
    }

    /** Nothing says that it's a second: the one before it was long ago. */
    @Test
    fun aFirstEnterThatsDownAsThePageChangesIsTaken() {
        hostWithTheKeyboard(onPress = {})
        enterGoes(down = true)
        arrive()
        enterGoes(down = false)
        assertEquals(listOf("1"), told)
    }

    /** Nothing has changed between them: a stepper's button takes one more for each. */
    @Test
    fun twoQuickEntersOnTheSamePageAreTwo() {
        hostWithTheKeyboard(onPress = {})
        enter()
        enter()
        assertEquals(listOf("0", "0"), told)
    }

    /** An app's pages are in one hold and a page's own rows in another. What presses is told by both, and either can hold it back. */
    @Test
    fun aSecondEnterGoesThroughOneHoldInAnother() {
        var inner by mutableIntStateOf(0)
        host {
            Box(Modifier.ignoringSecondTap(inner, fromTheFirst = false)) {
                Box(
                    Modifier
                        .testTag("thing")
                        .focusRequester(focus)
                        .fillMaxWidth()
                        .height(60.dp)
                        .clickable { told += "press" },
                )
            }
        }
        focusByKeyboard()
        repeat(4) { enter() }
        assertEquals("Four, with no change", List(4) { "press" }, told)
        for ((name, change) in listOf<Pair<String, () -> Unit>>(
            "The inner's" to { inner++ },
            "The outer's" to { step++ },
        )) {
            rule.letADoubleTapPass()
            told.clear()
            enter()
            enterGoes(down = true)
            rule.runOnUiThread(change)
            frames(2)
            enterGoes(down = false)
            assertEquals("$name change", listOf("press"), told)
        }
    }

    /** Held down, a key long-presses as a finger does. */
    @Test
    fun aQuickSecondEnterThatsHeldOpensAMenu() {
        host { Box(Modifier.focusRequester(focus)) { WithAMenu() } }
        focusByKeyboard()
        enter()
        rule.onNodeWithTag("thing").performKeyInput {
            keyDown(Key.Enter)
            advanceEventTime(2_000)
            keyUp(Key.Enter)
        }
        frames(2)
        assertEquals(listOf("press", "menu"), told)
    }

    /** Whoever types fast has the next key down before the last is up, and the page may change under them as they do. */
    @Test
    fun twoQuickEntersInAFieldAreTwoLines() {
        var typed by mutableStateOf(TextFieldValue(""))
        host { BasicTextField(typed, { typed = it }, Modifier.testTag("thing").focusRequester(focus).fillMaxWidth()) }
        focusByKeyboard()
        enter()
        rule.onNodeWithTag("thing").performKeyInput {
            keyDown(Key.Enter)
            keyDown(Key.A)
            keyUp(Key.Enter)
            keyUp(Key.A)
        }
        frames(2)
        assertEquals("\n\na", typed.text)
    }

    /** A page can change under someone at a keyboard with nothing pressed. The one Enter they press isn't a second. */
    @Test
    fun aFirstEnterRightAfterAChangeIsTaken() {
        hostWithTheKeyboard()
        arrive()
        enter()
        assertEquals(listOf("1"), told)
    }
}
