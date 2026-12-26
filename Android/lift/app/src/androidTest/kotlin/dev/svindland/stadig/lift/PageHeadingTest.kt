package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.RoundButton
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.today.PageHeading
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import dev.svindland.stadig.design.R as DesignR

/** The order a reader goes through the top of a page in. */
class PageHeadingTest {
    @get:Rule
    val reader = ReaderRule()

    @get:Rule
    val rule = createComposeRule()

    /** What stands beside the title reaches higher than it, and would be read between the line over the title and the title. */
    @Test
    fun theTitleIsReadBeforeWhatStandsBesideIt() {
        reader.turn(on = true)
        rule.setContent {
            reader.Listens()
            StadigTheme(accent = Ink.lift) {
                Column {
                    RoundButton(DesignR.drawable.ic_chevron_left, "Back", "back", {})
                    PageHeading("Week 3 of 4", "Progress") {
                        Row {
                            RoundButton(DesignR.drawable.ic_plus, "Add", "add", {})
                            RoundButton(DesignR.drawable.ic_plus, "Settings", "settings", {})
                        }
                    }
                }
            }
        }
        assertEquals(
            listOf("Back", "WEEK 3 OF 4", "Progress", "Add", "Settings"),
            reader.wordsFrom(rule.onNodeWithTag("back")),
        )
    }
}
