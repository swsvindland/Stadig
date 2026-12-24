package dev.svindland.stadig.lift

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.TouchInjectionScope
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.session.DiscardSheet
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Rule
import org.junit.Test

/**
 * A sheet on its way down, with a finger on it. A sheet that's moving takes any touch for a drag at once, and that stops the motion it
 * was in: let go in the upper half, it settled back up, with what it was closed for undone.
 */
class SheetClosingTest {
    @get:Rule
    val rule = createComposeRule()

    private var open by mutableStateOf(true)
    private var done by mutableStateOf(false)
    private var dismissed by mutableIntStateOf(0)
    private var discarded by mutableIntStateOf(0)
    private var behind by mutableIntStateOf(0)

    private fun showPage() =
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                Box(Modifier.fillMaxSize().clickable { behind++ })
                if (open) {
                    PageSheet(
                        tag = "sheet",
                        barLabel = "Cancel",
                        barTag = "sheet.cancel",
                        onBar = {},
                        onDismiss = {
                            dismissed++
                            open = false
                        },
                        done = done,
                        foot = { InkButton("Save", enabled = true, testTag = "sheet.save", onClick = { done = true }) },
                    ) { Box(Modifier.height(300.dp).testTag("sheet.body")) }
                }
            }
        }

    private fun showDiscard() =
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                if (open) {
                    DiscardSheet(
                        onDiscard = {
                            discarded++
                            open = false
                        },
                        onCancel = {
                            dismissed++
                            open = false
                        },
                    )
                }
            }
        }

    private fun isThere(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    /** A double tap on [tag], the second coming down [between] after the first and staying as long as a tap does. */
    private fun doubleTap(
        tag: String,
        between: Long,
    ) {
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag(tag).performClick()
        rule.mainClock.advanceTimeBy(between)
        if (isThere(tag)) {
            rule.onNodeWithTag(tag).performTouchInput { down(center) }
            rule.mainClock.advanceTimeBy(TAP)
            if (isThere(tag)) rule.onNodeWithTag(tag).performTouchInput { up() }
        }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
    }

    /** A finger that takes the sheet a little down and holds it there. */
    private fun TouchInjectionScope.drag() {
        down(topCenter)
        moveBy(Offset(0f, DRAGGED))
        moveBy(Offset(0f, DRAGGED))
    }

    private fun TouchInjectionScope.letGoWhereItWas() {
        moveBy(Offset(0f, -DRAGGED))
        moveBy(Offset(0f, -DRAGGED))
        up()
    }

    private fun swipeAway(tag: String) =
        rule
            .onNodeWithTag(
                tag,
            ).performTouchInput { swipe(topCenter, bottomCenter.copy(y = bottom * 2), durationMillis = 150) }

    @Test
    fun aSheetThatIsDoneGoesDownUnderASecondTap() {
        showPage()
        for (between in SOON) {
            rule.runOnIdle {
                open = true
                done = false
                dismissed = 0
            }
            rule.waitForIdle()
            doubleTap("sheet.save", between)
            assertFalse("The sheet stays up, $between ms after it was done", isThere("sheet"))
            assertEquals("It said it was dismissed, $between ms after", 1, dismissed)
            assertEquals("The page behind was tapped, $between ms after", 0, behind)
        }
    }

    @Test
    fun aSheetThatIsDoneUnderAFingerGoesDown() {
        showPage()
        rule.onNodeWithTag("sheet").performTouchInput { drag() }
        rule.runOnIdle { done = true }
        rule.waitForIdle()
        if (isThere("sheet")) rule.onNodeWithTag("sheet").performTouchInput { letGoWhereItWas() }
        rule.waitForIdle()
        assertFalse("The sheet stays up", isThere("sheet"))
        assertEquals(1, dismissed)
    }

    @Test
    fun discardIsDoneUnderASecondTap() {
        showDiscard()
        for (between in SOON) {
            rule.runOnIdle {
                open = true
                discarded = 0
            }
            rule.waitForIdle()
            doubleTap("session.confirmDiscard", between)
            assertFalse("The question stays up, $between ms after its answer", isThere("session.discardSheet"))
            assertEquals("Discarded, $between ms after", 1, discarded)
        }
        assertEquals("Cancelled", 0, dismissed)
    }

    @Test
    fun aDiscardStoppedOnItsWayIsForgotten() {
        showDiscard()
        val sheet = rule.onNodeWithTag("session.discardSheet")
        // A finger that has the sheet already, as Discard is tapped with another.
        sheet.performTouchInput { drag() }
        rule.onNodeWithTag("session.confirmDiscard").performTouchInput {
            down(1, center)
            up(1)
        }
        rule.waitForIdle()
        if (isThere("session.discardSheet")) {
            sheet.performTouchInput { letGoWhereItWas() }
            rule.waitForIdle()
            assertEquals("Discarded with the question still up", 0, discarded)
            swipeAway("session.discardSheet")
            rule.waitForIdle()
            assertEquals("Swiping the question away discarded the session", 0, discarded)
            assertEquals("Swiping the question away keeps the session", 1, dismissed)
        } else {
            assertEquals("The question went without its answer", 1, discarded)
        }
        assertFalse(isThere("session.discardSheet"))
    }

    private companion object {
        /** A double tap's second tap, from the frame after the first and on. */
        val SOON = listOf(16L, 32L, 48L, 64L, 80L, 100L)

        /** How long a finger's tap is down. */
        const val TAP = 48L

        /** Enough for the system to call it a drag, and not enough to dismiss a sheet by. */
        const val DRAGGED = 30f
    }
}
