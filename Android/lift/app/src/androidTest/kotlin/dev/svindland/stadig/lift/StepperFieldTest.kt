package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Column
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkStepper
import dev.svindland.stadig.design.InkStepperRow
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.resolve
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** A stepper's number and the field it opens into stand in one place: the figure doesn't move from under the finger that tapped it. */
class StepperFieldTest {
    @get:Rule
    val rule = createComposeRule()

    private var ink = Color.Unspecified

    /** How far down the page the figure in [tag] is, by the middle of the rows its ink is in. */
    private fun middle(tag: String): Float {
        val node = rule.onNodeWithTag(tag)
        val pixels = node.captureToImage().toPixelMap()
        val rows =
            (0 until pixels.height).filter { y ->
                (0 until pixels.width).any {
                    pixels[it, y].toArgb() ==
                        ink.toArgb()
                }
            }
        assertTrue("$tag draws no figure", rows.isNotEmpty())
        return node.fetchSemanticsNode().boundsInRoot.top + (rows.first() + rows.last()) / 2f
    }

    @Test
    fun aNumberTappedStaysWhereItWas() {
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                ink = Ink.text.resolve()
                Column {
                    InkStepper("60", "Floors", onMinus = {}, onPlus = {}, onEntry = {}, tag = "s")
                    InkStepperRow("12", "Time", onMinus = {}, onPlus = {}, onEntry = {}, tag = "r")
                }
            }
        }
        val allowed = with(rule.density) { 2.dp.toPx() }
        for (tag in listOf("s.entry", "r.entry")) {
            val before = middle(tag)
            rule.onNodeWithTag(tag).performClick().assertIsFocused()
            assertEquals(tag, before, middle(tag), allowed)
        }
    }
}
