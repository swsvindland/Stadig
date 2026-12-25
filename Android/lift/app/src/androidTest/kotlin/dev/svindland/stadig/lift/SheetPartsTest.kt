package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.MessageButton
import dev.svindland.stadig.design.MomentRow
import dev.svindland.stadig.design.PickerWords
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.design.SheetProblem
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.resolve
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.time.Instant
import java.time.ZoneId
import java.util.Locale

/** What `:design`'s sheet pieces can do that none of Stadig Lift's sheets ask of them. */
class SheetPartsTest {
    @get:Rule
    val rule = createComposeRule()

    private val told = mutableListOf<String>()

    private fun host(content: @Composable () -> Unit) =
        rule.setContent { StadigTheme(accent = Ink.macro) { Column { content() } } }

    private fun button(name: String) = MessageButton(name, "sheet.$name") { told += name }

    private fun top(name: String) =
        rule
            .onNodeWithTag("sheet.$name")
            .fetchSemanticsNode()
            .boundsInRoot.top

    /** iOS's `SheetHeading`: a grey line close over the title, which is bold, tracked by its size and in the text's own colour. */
    @Test
    fun aHeadingIsSetAsIOSSetsIt() {
        var text = Color.Unspecified
        var grey = Color.Unspecified
        host {
            text = Ink.text.resolve()
            grey = Ink.text3.resolve()
            SheetHeading(eyebrow = "Swap", title = "Barbell Row", detail = "For this session")
        }

        fun style(words: String) = rule.layoutOf(words).layoutInput.style

        fun bounds(words: String) = rule.onNodeWithText(words).fetchSemanticsNode().boundsInRoot
        val title = style("Barbell Row")
        assertEquals(FontWeight.Bold, title.fontWeight)
        assertEquals((-0.035).em, title.letterSpacing)
        assertEquals(text, title.color)
        assertEquals(grey, style("SWAP").color)
        with(rule.density) {
            assertEquals(2.dp.toPx(), bounds("Barbell Row").top - bounds("SWAP").bottom, 1f)
            assertEquals(6.dp.toPx(), bounds("For this session").top - bounds("Barbell Row").bottom, 1f)
        }
    }

    /** What can't be tried again has Dismiss alone, and Dismiss is the last of two. While one is under way neither can be pressed. */
    @Test
    fun whatFailedIsTriedAgainOrPutAway() {
        var again by mutableStateOf(true)
        var trying by mutableStateOf(false)
        host {
            SheetProblem(
                "it",
                "It wasn't saved.",
                "sheet.problem",
                trying,
                button("again").takeIf { again },
                button("dismiss"),
            )
        }
        rule.onNodeWithTag("sheet.problem").assertTextEquals("It wasn't saved.")
        assertTrue("Dismiss is last", top("again") < top("dismiss"))
        for (name in listOf("again", "dismiss")) rule.onNodeWithTag("sheet.$name").assertIsEnabled().performClick()
        assertEquals(listOf("again", "dismiss"), told)
        trying = true
        rule.waitForIdle()
        for (name in listOf("again", "dismiss")) rule.onNodeWithTag("sheet.$name").assertIsNotEnabled()
        trying = false
        again = false
        rule.waitForIdle()
        assertTrue(rule.onAllNodesWithTag("sheet.again").fetchSemanticsNodes().isEmpty())
        rule.onNodeWithTag("sheet.dismiss").assertIsEnabled()
    }

    /** A field sends what was typed as it loses the focus, and that goes ahead of what is tried again. */
    @Test
    fun whatsBeingTypedGoesFirst() {
        var typing = false
        host {
            BasicTextField(
                "",
                {},
                Modifier.testTag("field").onFocusChanged {
                    if (typing && !it.isFocused) told += "typed"
                    typing = it.isFocused
                },
            )
            SheetProblem("it", "It wasn't saved.", "sheet.problem", trying = false, button("again"))
        }
        rule.onNodeWithTag("field").performClick()
        rule.runOnIdle { assertTrue(typing) }
        rule.onNodeWithTag("sheet.again").performClick()
        rule.runOnIdle { assertFalse(typing) }
        assertEquals(listOf("typed", "again"), told)
    }

    /** Dinner can be logged at noon. The row says what it's given, and the two buttons the app's own words. */
    @Test
    fun aMomentWithNoEndCanBeStillToCome() {
        val oslo = ZoneId.of("Europe/Oslo")
        val noon = Instant.parse("2026-12-16T11:00:00Z")
        var at by mutableLongStateOf(noon.toEpochMilli())
        host {
            MomentRow(
                "Eaten",
                at,
                written = "as it's written",
                zone = oslo,
                tag = "eaten",
                words = PickerWords(cancel = "Avbryt", ok = "Ferdig"),
                locale = Locale.US,
            ) { at = it }
        }

        fun tap(node: SemanticsNodeInteraction) {
            rule.letADoubleTapPass()
            node.performClick()
            rule.waitForIdle()
        }
        tap(rule.onNodeWithTag("eaten").assert(hasText("as it's written", substring = true)))
        rule.onNodeWithTag("eaten.cancel").assert(hasText("Avbryt"))
        tap(rule.onNode(hasText("December 31, 2026", substring = true)).assertIsEnabled())
        tap(rule.onNodeWithTag("eaten.ok").assert(hasText("Ferdig")))
        rule.onNodeWithTag("eaten.clock").assertExists()
        tap(rule.onNodeWithTag("eaten.ok"))
        assertEquals(Instant.parse("2026-12-31T11:00:00Z"), Instant.ofEpochMilli(at))
    }
}
