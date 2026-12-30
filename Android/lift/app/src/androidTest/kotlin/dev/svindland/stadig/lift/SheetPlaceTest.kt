package dev.svindland.stadig.lift

import android.view.View
import android.view.WindowInsets
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedDispatcher
import androidx.activity.compose.LocalOnBackPressedDispatcherOwner
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.findRootCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasAnyDescendant
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.dp
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.test.core.app.ActivityScenario
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.session.DiscardSheet
import dev.svindland.stadig.lift.session.MissedSheet
import dev.svindland.stadig.lift.shared.ChoiceOption
import dev.svindland.stadig.lift.shared.RecoveryQuestionView
import dev.svindland.stadig.lift.today.RecoveryPrompt
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.launch
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import kotlin.math.abs
import kotlin.math.roundToInt

/**
 * Where a sheet comes to rest when what's in it grows or shrinks as it moves, as it does when an answer comes while it opens: with its foot
 * at the foot of the window. A change in the last frame of the motion left it where it belonged before, for good.
 *
 * Each test makes its change in the middle of the motion and in every frame around its last.
 */
class SheetPlaceTest {
    /** How long motion takes: 0 is what "Remove animations" makes it. */
    private class Motion : MotionDurationScale {
        override var scaleFactor = 1f
    }

    private val motion = Motion()

    @get:Rule
    val rule = createEmptyComposeRule(motion)

    private lateinit var scenario: ActivityScenario<ComponentActivity>
    private var open by mutableStateOf(false)
    private var body by mutableIntStateOf(SHORT)
    private var foot by mutableIntStateOf(FOOT)
    private var typing by mutableStateOf(false)

    /** How often the sheet has said that it's gone, and whether any of it was seen after that. */
    private var closed by mutableIntStateOf(0)
    private var cameBack = false
    private var inSight = false

    /** The sheet's window's own. A key would wait for the window to have the focus, and that comes by the phone's clock. */
    private var back: OnBackPressedDispatcher? = null

    private var done by mutableStateOf(false)

    /** Another sheet in place of this one, and the [tag] it's found by. */
    private var other by mutableStateOf<(@Composable () -> Unit)?>(null)
    private var tag = "sheet"

    /** What's launched here gets the frames that the sheet moves by. */
    private lateinit var moving: CoroutineScope

    @Before
    fun host() {
        scenario = ActivityScenario.launch(ComponentActivity::class.java)
        scenario.onActivity {
            it.setContent {
                moving = rememberCoroutineScope()
                StadigTheme(accent = Ink.lift) { if (open) other?.invoke() ?: Sheet() }
            }
        }
    }

    @After
    fun close() = scenario.close()

    /** Material's own, which nothing mends. */
    @OptIn(ExperimentalMaterial3Api::class)
    @Composable
    private fun BareSheet() =
        ModalBottomSheet(
            onDismissRequest = { closed++ },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        ) {
            Column(Modifier.testTag("sheet")) {
                Box(Modifier.fillMaxWidth().height(body.dp))
                Box(Modifier.testTag("foot").fillMaxWidth().height(foot.dp))
            }
        }

    @Composable
    private fun Sheet() {
        val gone: () -> Unit = { closed++ }
        // Whose sheet it is may take a while to let go of it.
        LaunchedEffect(closed > 0) {
            if (closed == 0) return@LaunchedEffect
            // It's told in the frame that takes the sheet under the edge, before that's laid out.
            repeat(2) { withFrameNanos {} }
            if (inSight) cameBack = true
            repeat(A_WHILE) { withFrameNanos {} }
            open = false
        }
        PageSheet("sheet", "Cancel", "sheet.cancel", onBar = gone, onDismiss = gone, done = done, foot = {
            Box(Modifier.testTag("foot").fillMaxWidth().height(foot.dp))
        }) {
            back = LocalOnBackPressedDispatcherOwner.current?.onBackPressedDispatcher
            val seen =
                Modifier.onGloballyPositioned {
                    inSight = it.positionInRoot().y < it.findRootCoordinates().size.height
                    if (closed > 0 && inSight) cameBack = true
                }
            Box(seen.testTag("body").fillMaxWidth().height(body.dp))
            if (typing) {
                val focus = remember { FocusRequester() }
                LaunchedEffect(Unit) { focus.requestFocus() }
                BasicTextField(
                    "",
                    {},
                    Modifier
                        .testTag("field")
                        .focusRequester(focus)
                        .fillMaxWidth()
                        .height(48.dp),
                )
            }
        }
    }

    /** The view of the sheet's window, which hears of the keyboard. */
    private fun view(): View {
        val root: Any? = rule.onNodeWithTag(tag).fetchSemanticsNode().root
        return (root as ViewRootForTest).view
    }

    /**
     * The keyboard, [height] pixels of it, told to the sheet in the next frame as a phone tells it: after what moves the sheet has had that
     * frame, and before the frame is laid out. Between two frames it would be laid out by itself, which Material gets right. The phone's own
     * keyboard would move by the phone's clock.
     */
    private fun keyboard(height: Int) {
        val view = view()

        fun tell() {
            val now = WindowInsetsCompat.toWindowInsetsCompat(view.rootWindowInsets, view)
            val ime = WindowInsetsCompat.Type.ime()
            val insets =
                WindowInsetsCompat
                    .Builder(now)
                    .setInsets(ime, Insets.of(0, 0, 0, height))
                    .setVisible(ime, height > 0)
                    .build()
            ViewCompat.dispatchApplyWindowInsets(view, insets)
        }
        rule.runOnUiThread { moving.launch(start = CoroutineStart.UNDISPATCHED) { withFrameNanos { tell() } } }
    }

    /** Opens the sheet, and has a keyboard come up in so many [steps], the first of them after this [frame] of its opening. */
    private fun openUnderAKeyboardThatComes(
        frame: Int,
        steps: Int,
    ) {
        openFor(frame)
        val tall = tall()
        for (step in 1..steps) {
            keyboard(tall * step / steps)
            frames(1)
        }
    }

    /** The same over a keyboard that's up, and goes. */
    private fun openOverAKeyboardThatGoes(
        frame: Int,
        steps: Int,
    ) {
        openFor(1)
        val tall = tall()
        keyboard(tall)
        frames(frame)
        for (step in 1..steps) {
            keyboard(tall * (steps - step) / steps)
            frames(1)
        }
    }

    private fun ofItsOpeningOverAKeyboard(): List<Int> {
        openFor(1)
        keyboard(tall())
        return ofThisMotion()
    }

    /** How tall it is once it's up, in pixels. */
    private fun tall() = (KEYBOARD * view().resources.displayMetrics.density).toInt()

    /** How far up it holds the sheet's foot: it covers the bars, which the foot is over without it. */
    private fun lifted(): Int {
        val bars = WindowInsetsCompat.Type.navigationBars()
        val view = view()
        return tall() - WindowInsetsCompat.toWindowInsetsCompat(view.rootWindowInsets, view).getInsets(bars).bottom
    }

    private fun goBack() = rule.runOnUiThread { checkNotNull(back).onBackPressed() }

    private fun isThere() = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun top() =
        rule
            .onNodeWithTag(tag)
            .fetchSemanticsNode()
            .positionInRoot.y

    /** How far the sheet's foot ends over the window's: less than nothing for one that's under the edge. */
    private fun under(): Float {
        val window = rule.onNode(isRoot() and hasAnyDescendant(hasTestTag("sheet"))).fetchSemanticsNode()
        val foot = rule.onNodeWithTag("foot").fetchSemanticsNode()
        return window.size.height - foot.positionInRoot.y - foot.size.height
    }

    private fun frames(count: Int) = repeat(count) { rule.mainClock.advanceTimeByFrame() }

    /** Opens the sheet with [height] in it, and stops the clock [after] so many frames of its motion. */
    private fun openFor(
        after: Int,
        height: Int = SHORT,
    ) {
        rule.mainClock.autoAdvance = true
        rule.runOnIdle {
            open = false
            foot = FOOT
            closed = 0
            cameBack = false
            done = false
        }
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread {
            body = height
            open = true
        }
        frames(after)
    }

    private fun comeToRest() {
        rule.mainClock.advanceTimeBy(LONG_ENOUGH)
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
    }

    /** Where the sheet's foot belongs. */
    private fun rests(): Float {
        openFor(0)
        comeToRest()
        return under()
    }

    /**
     * The middle of a motion, and each frame around its last, which comes a while after the one that moves anything to be seen. That's by the
     * whole pixel: over a navigation bar the parts of one are told too, to the very end.
     */
    private fun ofThisMotion(): List<Int> {
        var last = top().roundToInt()
        var end = 0
        for (frame in 1..MOST_FRAMES) {
            frames(1)
            val now = if (isThere()) top().roundToInt() else last
            if (now != last) end = frame
            last = now
        }
        assertTrue("It never stands still", end < MOST_FRAMES)
        return listOf(end / 2) + SETTLING.map { end + it }
    }

    private fun ofItsOpening(height: Int = SHORT): List<Int> {
        openFor(1, height)
        return ofThisMotion()
    }

    private fun assertRests(
        belongs: Float,
        said: String,
    ) {
        comeToRest()
        assertTrue("Gone, $said", isThere())
        assertEquals(said, belongs, under(), 1f)
        assertEquals("Told, $said", 0, closed)
    }

    private fun assertStaysClosed(said: String) {
        comeToRest()
        assertFalse("It's there, $said", isThere())
        assertFalse("It came back, $said", cameBack)
        assertEquals("Told, $said", 1, closed)
    }

    @Test
    fun aSheetThatGrowsStandsOnTheWindowsFoot() {
        val belongs = rests()
        for (frame in ofItsOpening()) {
            openFor(frame)
            rule.runOnUiThread { body = TALL }
            assertRests(belongs, "grown in frame $frame")
        }
    }

    @Test
    fun aSheetThatShrinksStandsOnTheWindowsFoot() {
        val belongs = rests()
        for (frame in ofItsOpening(TALL)) {
            openFor(frame, TALL)
            rule.runOnUiThread { body = SHORT }
            assertRests(belongs, "shrunk in frame $frame")
        }
    }

    /** A little more in each frame, as rows that come one by one do. A keyboard isn't this: the sheet hears of it outside of what's in it. */
    @Test
    fun aSheetThatGrowsBitByBitStandsOnTheWindowsFoot() {
        val belongs = rests()
        for (frame in ofItsOpening()) {
            for (steps in listOf(1, STEPS)) {
                openFor(maxOf(0, frame - steps + 1))
                repeat(steps) {
                    rule.runOnUiThread { foot += KEYBOARD / steps }
                    frames(1)
                }
                assertRests(belongs, "$steps steps, the last in frame $frame")
            }
        }
    }

    @Test
    fun aSheetThatShrinksBitByBitStandsOnTheWindowsFoot() {
        val belongs = rests()
        for (frame in ofItsOpening(TALL)) {
            openFor(frame, TALL)
            repeat(STEPS) {
                rule.runOnUiThread { body -= (TALL - SHORT) / STEPS }
                frames(1)
            }
            assertRests(belongs, "$STEPS steps, begun after frame $frame")
        }
    }

    /** In one jump and in steps, which begin in each of the opening's last frames. */
    @Test
    fun aKeyboardThatComesUpAsTheSheetOpensHoldsItUp() {
        val held = rests() + lifted()
        for (frame in ofItsOpening()) {
            for (steps in listOf(1, STEPS)) {
                openUnderAKeyboardThatComes(frame, steps)
                assertRests(held, "$steps steps up, begun after frame $frame")
            }
        }
    }

    /** Begun in the last frame and down in more steps than one, it took the sheet out of the window, with nobody told. [place] is where it stands. */
    private fun assertAKeyboardThatGoesLeavesItInItsPlace(
        steps: Int,
        place: () -> Float,
    ) {
        openFor(0)
        comeToRest()
        val belongs = place()
        for (frame in ofItsOpeningOverAKeyboard()) {
            openOverAKeyboardThatGoes(frame, steps)
            comeToRest()
            val said = "$tag, $steps steps down, begun after frame $frame"
            assertTrue("Gone, $said", isThere())
            assertEquals(said, belongs, place(), 1f)
            assertEquals("Told, $said", 0, closed)
        }
    }

    @Test
    fun aKeyboardThatGoesAsTheSheetOpensLeavesItOnTheWindowsFoot() {
        assertAKeyboardThatGoesLeavesItInItsPlace(1, ::under)
        assertAKeyboardThatGoesLeavesItInItsPlace(STEPS, ::under)
    }

    /** Those with no bar, which aren't a [PageSheet]. How many of a missed set opens from the dock, where its reps are typed. */
    @Test
    fun aKeyboardThatGoesLeavesASheetOfAFewRowsInItsPlace() {
        val gone: () -> Unit = { closed++ }
        val rooms = RecoveryQuestionView(listOf(ChoiceOption("sauna", "Sauna", detail = null)), popUp = true)
        val sheets =
            mapOf<String, @Composable () -> Unit>(
                "logger.missedSheet" to { MissedSheet(listOf(3, 2, 1), onDismiss = gone, onPick = {}) },
                "session.discardSheet" to { DiscardSheet(onDiscard = {}, onCancel = gone) },
                "today.recoveryPrompt" to { RecoveryPrompt(rooms, onAnswer = {}, onPutAway = gone) },
            )
        for ((name, sheet) in sheets) {
            rule.runOnIdle { open = false }
            rule.waitForIdle()
            tag = name
            other = sheet
            assertAKeyboardThatGoesLeavesItInItsPlace(STEPS, ::top)
        }
    }

    /** One of the frames of each of these has to be the one where Material leaves its sheet in the wrong place: without that, they'd show nothing. */
    @Test
    fun materialsOwnSheetGoesWrongInOneOfTheseFrames() {
        other = { BareSheet() }
        val belongs = rests()

        fun assertGoesWrong(
            what: String,
            frames: List<Int>,
            place: Float,
            open: (Int) -> Unit,
        ) {
            val wrong =
                frames.filter { frame ->
                    open(frame)
                    comeToRest()
                    abs(under() - place) > 1
                }
            assertTrue("In none of $frames: $what", wrong.isNotEmpty())
        }
        assertGoesWrong("grown", ofItsOpening(), belongs) { frame ->
            openFor(frame)
            rule.runOnUiThread { body = TALL }
        }
        assertGoesWrong(
            "a keyboard up",
            ofItsOpening(),
            belongs + lifted(),
        ) { openUnderAKeyboardThatComes(it, steps = 1) }
        assertGoesWrong(
            "a keyboard down",
            ofItsOpeningOverAKeyboard(),
            belongs,
        ) { openOverAKeyboardThatGoes(it, STEPS) }
    }

    /** The keyboard itself, which comes up by the phone's clock as the sheet opens. */
    @Test
    fun aSheetThatOpensWithItsFieldFocusedStandsOnTheKeyboard() {
        val belongs = rests()
        rule.runOnIdle { open = false }
        rule.waitForIdle()
        typing = true
        rule.runOnIdle { open = true }
        rule.waitForTheKeyboard(scenario, "foot")
        rule.waitForIdle()
        var keyboard = 0
        var bars = 0
        scenario.onActivity {
            val insets = it.window.decorView.rootWindowInsets
            keyboard = insets.getInsets(WindowInsets.Type.ime()).bottom
            bars = insets.getInsets(WindowInsets.Type.navigationBars()).bottom
        }
        assertEquals("The keyboard is $keyboard high", belongs + maxOf(0, keyboard - bars), under(), 1f)
    }

    /**
     * A finger takes the open sheet a little down and holds it there while it grows. Material takes a drag only once the sheet has come up,
     * and repeats the last bit of one as what's in the sheet changes its height, so that's a pixel here.
     */
    private fun hold() {
        openFor(0)
        comeToRest()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("sheet").performTouchInput {
            down(topCenter)
            moveBy(Offset(0f, viewConfiguration.touchSlop + 1))
            moveBy(Offset(0f, 30f))
            moveBy(Offset(0f, 1f))
        }
        frames(2)
        val held = top()
        for (more in 1..3) {
            rule.runOnUiThread { body += 1 }
            frames(4)
            assertEquals("Grown $more times under the finger, it moves", held + more, top(), 1f)
        }
    }

    private fun letGo() =
        rule.onNodeWithTag("sheet").performTouchInput {
            // Long enough at rest to be no fling.
            advanceEventTime(500)
            moveBy(Offset(0f, 0f))
            up()
        }

    private fun ofItsWayBack(): List<Int> {
        hold()
        letGo()
        return ofThisMotion()
    }

    private fun swipeAway() =
        rule.onNodeWithTag("sheet").performTouchInput {
            down(topCenter)
            repeat(4) { moveBy(Offset(0f, height / 4f)) }
            up()
        }

    /** A finger scrolls what's in the sheet up, further than a tap moves, and lets go of it. */
    private fun scrollAndLetGo(of: String) =
        rule.onNodeWithTag(of).performTouchInput {
            down(Offset(centerX, height / 2f))
            moveBy(Offset(0f, -viewConfiguration.touchSlop - 1))
            moveBy(Offset(0f, -20f))
            up()
        }

    /**
     * As it opens, somebody who knows what they're after scrolls to it at once. Let go of in most frames of the opening, that closed it. The
     * sheet that's short at first has its answer just after.
     */
    @Test
    fun aSheetScrolledAsItOpensStays() {
        val belongs = rests()
        for (frame in OPENING) {
            for (first in listOf(TALL, SHORT)) {
                openFor(frame, first)
                scrollAndLetGo("body")
                rule.runOnUiThread { body = TALL }
                assertRests(belongs, "$first dp tall, scrolled after frame $frame")
            }
        }
    }

    @Test
    fun aSheetOfAFewRowsScrolledAsItOpensStays() {
        val gone: () -> Unit = { closed++ }
        val rooms = RecoveryQuestionView(listOf(ChoiceOption("sauna", "Sauna", detail = null)), popUp = true)
        val sheets =
            mapOf<String, @Composable () -> Unit>(
                "logger.missedSheet" to { MissedSheet(listOf(3, 2, 1), onDismiss = gone, onPick = {}) },
                "today.recoveryPrompt" to { RecoveryPrompt(rooms, onAnswer = {}, onPutAway = gone) },
            )
        for ((name, sheet) in sheets) {
            rule.runOnIdle { open = false }
            rule.waitForIdle()
            tag = name
            other = sheet
            for (frame in OPENING) {
                openFor(frame)
                scrollAndLetGo(name)
                comeToRest()
                assertTrue("$name is gone, scrolled after frame $frame", isThere())
                assertEquals("$name, scrolled after frame $frame", 0, closed)
            }
        }
    }

    /** Once it's up it can be dragged, by its handle too, which is over what the tag is on. */
    @Test
    fun aSheetThatsUpIsPutAwayByItsHandle() {
        openFor(0)
        comeToRest()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("sheet").performTouchInput {
            down(topCenter - Offset(0f, 20.dp.toPx()))
            repeat(4) { moveBy(Offset(0f, height / 4f)) }
            up()
        }
        assertStaysClosed("dragged by its handle")
    }

    @Test
    fun aSheetUnderAFingerIsLeftToItAndThenGoesToItsPlace() {
        val belongs = rests()
        for (frame in ofItsWayBack()) {
            hold()
            letGo()
            frames(frame)
            rule.runOnUiThread { body = TALL }
            assertRests(belongs, "let go of, and grown $frame frames later")
        }
    }

    @Test
    fun aSheetThatHasGrownIsStillSwipedAway() {
        for (frame in ofItsWayBack()) {
            for (later in 0..1) {
                hold()
                letGo()
                frames(frame)
                rule.runOnUiThread { body = TALL }
                frames(later)
                swipeAway()
                assertStaysClosed("swiped away $later frames after it grew, $frame frames after it was let go of")
            }
        }
    }

    /** What closes it comes a frame after it has grown, or in the same one. */
    private fun assertCloses(
        said: String,
        close: () -> Unit,
    ) {
        for (frame in ofItsOpening()) {
            for (later in 0..1) {
                openFor(frame)
                rule.runOnUiThread { body = TALL }
                frames(later)
                close()
                assertStaysClosed("$said $later frames after it grew in frame $frame")
            }
        }
    }

    @Test
    fun aSheetThatHasGrownIsStillClosedByItsWord() =
        assertCloses("cancelled") {
            rule.onNodeWithTag("sheet.cancel").performClick()
        }

    @Test
    fun aSheetThatHasGrownIsStillClosedByBack() = assertCloses("backed out of") { goBack() }

    @Test
    fun aSheetThatHasGrownIsStillPutAwayByATapBesideIt() =
        assertCloses("tapped beside") {
            rule
                .onNode(
                    isRoot() and hasAnyDescendant(hasTestTag("sheet")),
                ).performTouchInput { click(Offset(centerX, 5f)) }
        }

    /** That nothing shows it again. That it goes whatever holds it up is [SheetClosingTest]'s. */
    @Test
    fun aSheetThatHasGrownStillGoesOnceItIsDone() = assertCloses("done") { rule.runOnUiThread { done = true } }

    @Test
    fun aSheetThatGrowsOnItsWayDownStaysClosed() {
        openFor(0)
        comeToRest()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("sheet.cancel").performClick()
        val frames = ofThisMotion()
        for (frame in frames) {
            openFor(0)
            comeToRest()
            rule.mainClock.autoAdvance = false
            rule.onNodeWithTag("sheet.cancel").performClick()
            frames(frame)
            rule.runOnUiThread { body = TALL }
            assertStaysClosed("grown $frame frames into its way down")
        }
    }

    /** All of it over again with animations off, where a motion is a frame long. */
    @Test
    fun withoutMotionItStandsOnTheWindowsFootToo() {
        motion.scaleFactor = 0f
        val belongs = rests()
        for (frame in 0..6) {
            openFor(frame)
            rule.runOnUiThread { body = TALL }
            assertRests(belongs, "grown in frame $frame")
            openFor(frame, TALL)
            rule.runOnUiThread { body = SHORT }
            assertRests(belongs, "shrunk in frame $frame")
        }
        for (frame in 2..6) {
            openFor(frame)
            rule.runOnUiThread { body = TALL }
            frames(1)
            goBack()
            assertStaysClosed("backed out of after frame $frame")
        }
    }

    private companion object {
        /** Heights, in dp: what's in the sheet as it opens and once the answer is there, its foot, and a keyboard. */
        const val SHORT = 40
        const val TALL = 300
        const val FOOT = 40
        const val KEYBOARD = 240

        /** How many frames the keyboard takes to come up or go, and rows that come or go one by one. */
        const val STEPS = 8

        /** For about how many frames a motion goes on by less than a pixel: 11 for a tall sheet, 15 for a short one. */
        val SETTLING = 10..16

        /** Every frame of an opening, to past its end. */
        val OPENING = 1..35

        const val A_WHILE = 20
        const val MOST_FRAMES = 90
        const val LONG_ENOUGH = 1_200L
    }
}
