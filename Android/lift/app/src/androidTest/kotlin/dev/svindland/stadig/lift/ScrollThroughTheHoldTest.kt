package dev.svindland.stadig.lift

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.ignoringSecondTap
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** `ignoringSecondTap` on a page that scrolls: the answer that takes a row away can come while the finger is on it. */
class ScrollThroughTheHoldTest {
    @get:Rule
    val rule = createComposeRule()

    private val step = mutableIntStateOf(0)
    private val scroll = ScrollState(initial = 0)
    private var presses = 0

    /** A page of one button, much taller than the screen. */
    private fun host() =
        rule.setContent {
            Column(Modifier.testTag("page").verticalScroll(scroll)) {
                Column(Modifier.ignoringSecondTap(step.intValue, fromTheFirst = false)) {
                    Box(Modifier.fillMaxWidth().height(4_000.dp).clickable { presses++ })
                }
            }
        }

    /** The next step, on the page. */
    private fun arrive() {
        step.intValue++
        rule.waitForIdle()
    }

    /** Only a tap can be the second half of a double tap: a swipe made as soon as a row has gone scrolls. */
    @Test
    fun aSwipeRightAfterTheStepScrolls() {
        host()
        arrive()
        rule.onNodeWithTag("page").performTouchInput { swipeUp() }
        rule.waitForIdle()
        assertTrue("It scrolls", scroll.value > 0)
        assertEquals(0, presses)
    }

    /** Let go, it flings, so the release is the scroll's too. */
    @Test
    fun aDragUnderWayGoesOnAndFlings() {
        host()
        val page = rule.onNodeWithTag("page")
        page.performTouchInput {
            down(center)
            repeat(4) { moveBy(Offset(0f, -30f)) }
        }
        rule.waitForIdle()
        val before = scroll.value
        assertTrue("It scrolls", before > 0)
        arrive()
        page.performTouchInput {
            repeat(4) { moveBy(Offset(0f, -30f)) }
            up()
        }
        rule.waitForIdle()
        assertTrue("From $before to ${scroll.value}, with 120 of it the finger's", scroll.value > before + 180)
        assertEquals(0, presses)
    }

    /** A finger that's down as the step comes, and never moves, was for the step before. */
    @Test
    fun aPressUnderWayIsStillDropped() {
        host()
        val page = rule.onNodeWithTag("page")
        page.performTouchInput { down(center) }
        arrive()
        page.performTouchInput { up() }
        rule.waitForIdle()
        assertEquals(0, presses)
        rule.letADoubleTapPass()
        page.performTouchInput {
            down(center)
            up()
        }
        rule.waitForIdle()
        assertEquals("The button is only passing over that one", 1, presses)
    }
}
