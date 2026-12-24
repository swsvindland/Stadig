package dev.svindland.stadig.lift

import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.TouchInjectionScope
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.SwipeAction
import dev.svindland.stadig.design.SwipedRow
import dev.svindland.stadig.design.resolve
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import kotlin.math.abs
import kotlin.math.sign
import dev.svindland.stadig.design.R as DesignR

/** A swiped row by itself: which swipes do something, and where the row is afterwards. */
class SwipedRowTest {
    @get:Rule
    val rule = createAndroidComposeRule<ComponentActivity>()

    private val done = mutableListOf<String>()
    private var away by mutableStateOf(false)

    /** Whether a swipe towards the start takes the row away, as a delete does. */
    private var goes = false

    /** Every drawing of the row has actions of its own, as when what's shown has come again. */
    private var drawing by mutableIntStateOf(0)

    private fun show(
        direction: LayoutDirection = LayoutDirection.Ltr,
        start: Boolean = true,
        end: Boolean = true,
    ) = rule.setContent {
        CompositionLocalProvider(LocalLayoutDirection provides direction) {
            StadigTheme(accent = Ink.lift) {
                LazyColumn(Modifier.testTag("list")) {
                    items(listOf(0)) {
                        val now = drawing
                        val toStart =
                            SwipeAction("Delete", DesignR.drawable.ic_delete, Ink.bad, "delete") {
                                done += "start $now"
                                if (goes) away = true
                            }
                        val toEnd =
                            SwipeAction("Again", DesignR.drawable.ic_turn_forward, Ink.ok, "again") {
                                done += "end $now"
                            }
                        SwipedRow(toStart.takeIf { start }, toEnd.takeIf { end }, away) {
                            Box(Modifier.fillMaxWidth().height(48.dp).testTag("row"))
                        }
                    }
                    items(30) { Spacer(Modifier.height(48.dp)) }
                }
            }
        }
    }

    private val place get() =
        rule
            .onNodeWithTag("row")
            .fetchSemanticsNode()
            .positionInRoot.x
    private val width get() =
        rule
            .onNodeWithTag("row")
            .fetchSemanticsNode()
            .size.width

    /**
     * Moves the row by [part] of its width in [millis], right when that's above nothing, and holds it there for [stop]. The finger
     * comes down [at] that part of the width.
     */
    private fun drag(
        part: Float,
        millis: Long,
        stop: Long = 0,
        at: Float = if (part < 0) 0.85f else 0.15f,
        end: TouchInjectionScope.() -> Unit = { up() },
    ) = rule.onNodeWithTag("list").performTouchInput {
        val way = if (part < 0) -1f else 1f
        val steps = (millis / 10).toInt()
        // The first of it only tells the finger from one that taps.
        down(Offset(width * at, 24f))
        moveBy(Offset(way * viewConfiguration.touchSlop, 0f), 0)
        repeat(steps) { moveBy(Offset(part * width / steps, 0f), 10) }
        if (stop > 0) advanceEventTime(stop)
        end()
    }

    /** The same there and back again, let go where the finger came down. */
    private fun dragThereAndBack(part: Float) =
        drag(part, millis = 100) {
            repeat(10) { moveBy(Offset(-part * this@SwipedRowTest.width / 10, 0f), 10) }
            up()
        }

    private class Swipe(
        val part: Float,
        val millis: Long,
        val stop: Long,
        val acts: Boolean,
    )

    /** A fast short flick, a fast long one, and two that are held still before they're let go. */
    private val swipes =
        listOf(
            Swipe(0.15f, millis = 40, stop = 0, acts = false),
            Swipe(0.45f, millis = 60, stop = 0, acts = true),
            Swipe(0.45f, millis = 600, stop = 500, acts = true),
            Swipe(0.35f, millis = 600, stop = 500, acts = false),
            Swipe(0.35f, millis = 40, stop = 0, acts = false),
        )

    private fun assertDistanceDecides(
        left: String,
        right: String,
    ) {
        for ((way, does) in listOf(-1 to left, 1 to right)) {
            for (swipe in swipes) {
                done.clear()
                drag(way * swipe.part, swipe.millis, swipe.stop)
                rule.waitForIdle()
                val said = "${way * swipe.part} in ${swipe.millis} ms, held for ${swipe.stop}"
                assertEquals(said, if (swipe.acts) listOf(does) else emptyList(), done)
                assertEquals("$said: back in its place", 0f, place)
            }
        }
    }

    @Test
    fun howFarItWentDecides() {
        show()
        assertDistanceDecides(left = "start 0", right = "end 0")
    }

    @Test
    fun rightToLeftTheWaysAreTurned() {
        show(LayoutDirection.Rtl)
        assertDistanceDecides(left = "end 0", right = "start 0")
    }

    /** What's under the row is what letting go would do, on the side the row leaves. */
    @Test
    fun whatItWillDoIsUnderIt() {
        show()
        rule.onAllNodesWithTag("delete").assertCountEquals(0)
        for ((part, tag) in listOf(-0.2f to "delete", 0.2f to "again")) {
            drag(part, millis = 200) { }
            rule.waitForIdle()
            assertEquals(width * part, place, 2f)
            val under = rule.onNodeWithTag(tag).fetchSemanticsNode()
            assertEquals("It's where the row was", 0f, under.positionInRoot.x)
            assertEquals(width, under.size.width)
            assertEquals(48.dp, with(rule.density) { under.size.height.toDp() })
            rule.onNodeWithTag("list").performTouchInput { up() }
            rule.waitForIdle()
            rule.onAllNodesWithTag(tag).assertCountEquals(0)
        }
    }

    /** The row is drawn again with other actions in every frame of its way back, and the one swipe stays one. */
    @Test
    fun oneSwipeActsOnce() {
        show()
        for (part in listOf(-0.6f, 0.6f)) {
            done.clear()
            rule.mainClock.autoAdvance = false
            drag(part, millis = 100)
            repeat(60) {
                drawing++
                rule.mainClock.advanceTimeByFrame()
            }
            rule.mainClock.autoAdvance = true
            rule.waitForIdle()
            assertEquals("$done", 1, done.size)
            assertEquals(0f, place)
        }
    }

    /** What's swiped is what's there when it's let go. */
    @Test
    fun itDoesWhatTheRowHasNow() {
        show()
        drag(0.5f, millis = 100) { }
        drawing = 7
        rule.waitForIdle()
        rule.onNodeWithTag("list").performTouchInput { up() }
        rule.waitForIdle()
        assertEquals(listOf("end 7"), done)
    }

    @Test
    fun itsAwayForAsLongAsItsSaidToBe() {
        show()
        goes = true
        drag(-0.45f, millis = 100)
        rule.waitForIdle()
        assertEquals("All of it is aside", -width.toFloat(), place)
        // There's nothing to swipe where it was.
        drag(0.5f, millis = 100)
        rule.waitForIdle()
        assertEquals(listOf("start 0"), done)
        assertEquals(-width.toFloat(), place)

        away = false
        rule.waitForIdle()
        assertEquals(0f, place)
        goes = false
        drag(-0.45f, millis = 100)
        rule.waitForIdle()
        assertEquals("It can be swiped again", 2, done.size)
    }

    /** The list drops a row that's scrolled away, and makes it anew when it comes back. */
    @Test
    fun aRowMadeAnewWhileItsAwayIsStillAway() {
        away = true
        show()
        assertEquals(-width.toFloat(), place)
        away = false
        rule.waitForIdle()
        assertEquals(0f, place)
        // Said to be away without a swipe, it has no side to go to.
        away = true
        rule.waitForIdle()
        assertEquals(0f, place)
    }

    /** Swipes by [part] and stops the clock with the row on its way from there, still most of the way over. */
    private fun dragAndStopOnTheWay(part: Float) {
        rule.mainClock.autoAdvance = false
        drag(part, millis = 100)
        repeat(3) { rule.mainClock.advanceTimeByFrame() }
        assertTrue("$place", abs(place) > width * abs(part) * 0.7f)
    }

    private fun letItSettle() {
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
    }

    /** On its way back it's as far over as when it was let go, which the next swipe has no part in. */
    @Test
    fun caughtOnItsWayBackItCountsFromNothing() {
        show()
        dragAndStopOnTheWay(0.6f)
        drag(0.05f, millis = 50)
        letItSettle()
        assertEquals(listOf("end 0"), done)
        assertEquals(0f, place)

        // It goes with the finger, and not on back from under it.
        dragAndStopOnTheWay(0.6f)
        drag(-0.2f, millis = 100) { }
        letItSettle()
        assertEquals(-0.2f * width, place, 2f)
        rule.onNodeWithTag("list").performTouchInput { up() }
        rule.waitForIdle()
        assertEquals(listOf("end 0", "end 0"), done)
        assertEquals(0f, place)
    }

    /** A swipe that fell short, and the same again at once, further. */
    @Test
    fun aSwipeCanBeMadeAgainAtOnce() {
        show()
        for (part in listOf(-0.6f, 0.6f)) {
            done.clear()
            dragAndStopOnTheWay(sign(part) * 0.35f)
            assertEquals(emptyList<String>(), done)
            drag(part, millis = 100)
            letItSettle()
            assertEquals(1, done.size)
            assertEquals(0f, place)
        }
    }

    @Test
    fun aRowOnItsWayOutCantBeCaught() {
        show()
        goes = true
        dragAndStopOnTheWay(-0.45f)
        // On what's left of it, and where it was.
        drag(-0.45f, millis = 100, at = 0.5f)
        drag(-0.45f, millis = 100)
        letItSettle()
        assertEquals(listOf("start 0"), done)
        assertEquals(-width.toFloat(), place)
    }

    /** How far the finger is from where it began is what counts: not where the row stopped following it, nor how far it once was. */
    @Test
    fun aFingerBackWhereItBeganDoesNothing() {
        show(end = false)
        for (part in listOf(-0.45f, 0.45f, -0.6f)) {
            dragThereAndBack(part)
            rule.waitForIdle()
            assertEquals("$part and back", emptyList<String>(), done)
            assertEquals(0f, place)
        }
    }

    /** The row has the width it's given, whatever is in it, and keeps to that: a page has margins, and other things beside a row. */
    @Test
    fun itKeepsToItsOwnRoom() {
        var ground = Color.Unspecified
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                ground = Ink.ground.resolve()
                Box(Modifier.testTag("page").background(ground).padding(horizontal = 40.dp)) {
                    val delete = SwipeAction("Delete", DesignR.drawable.ic_delete, Ink.bad, "delete") { }
                    SwipedRow(delete, null, away = false, Modifier.testTag("list").width(200.dp)) {
                        Box(Modifier.size(48.dp).background(Color.Magenta).testTag("row"))
                    }
                }
            }
        }
        assertEquals(200.dp, with(rule.density) { width.toDp() })
        drag(-0.3f, millis = 100) { }
        rule.waitForIdle()
        val page = rule.onNodeWithTag("page").captureToImage().toPixelMap()
        val margin = with(rule.density) { 40.dp.roundToPx() }
        assertEquals("It's aside", Color.Magenta, page[margin + 4, page.height / 2])
        assertEquals("And not over the margin", ground, page[margin - 4, page.height / 2])
    }

    /** The system takes the finger for itself, for its own back swipe: nobody let go of the row. */
    @Test
    fun aSwipeTakenAwayDoesNothing() {
        show()
        drag(0.6f, millis = 100) { cancel() }
        rule.waitForIdle()
        assertEquals(emptyList<String>(), done)
        assertEquals(0f, place)
    }

    @Test
    fun aWayWithNothingToDoDoesntMove() {
        show(end = false)
        drag(0.6f, millis = 100) { }
        rule.waitForIdle()
        assertEquals(0f, place)
        rule.onNodeWithTag("list").performTouchInput { up() }
        drag(-0.6f, millis = 100)
        rule.waitForIdle()
        assertEquals(listOf("start 0"), done)
    }

    /** A finger that goes down the page scrolls it, however far it drifts after. */
    @Test
    fun aScrollIsNoSwipe() {
        show()
        rule.onNodeWithTag("list").performTouchInput {
            down(Offset(width * 0.8f, 40f))
            repeat(5) { moveBy(Offset(0f, -viewConfiguration.touchSlop / 2), 10) }
            repeat(10) { moveBy(Offset(-width * 0.06f, 0f), 10) }
            up()
        }
        rule.waitForIdle()
        assertEquals(emptyList<String>(), done)
    }
}
