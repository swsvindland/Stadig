package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.sheets.SheetCard
import dev.svindland.stadig.lift.sheets.SwitchRow
import dev.svindland.stadig.lift.sheets.ValueRow
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

/** The rows the sheets are made of, in a card of their own. */
class SheetRowsTest {
    @get:Rule
    val rule = createComposeRule()

    private fun bounds(tag: String): Rect = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot

    /** No part of a card of rows is there to miss: the first and the last take what's over and under them, and each what's beside it. */
    @Test
    fun aCardOfRowsIsAllToBeTapped() {
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                Box(Modifier.width(300.dp).testTag("card")) {
                    SheetCard(ofRows = true) {
                        ValueRow("From", "Dec 31", "value") {}
                        SwitchRow("It hurt", on = false, tag = "switch") {}
                    }
                }
            }
        }
        val card = bounds("card")
        val (value, switch) = listOf("value", "switch").map(::bounds)
        assertEquals(card, Rect(value.left, value.top, value.right, switch.bottom))
        assertEquals("One ends where the next begins", value.bottom, switch.top)
        assertEquals(card.left to card.right, switch.left to switch.right)
    }
}
