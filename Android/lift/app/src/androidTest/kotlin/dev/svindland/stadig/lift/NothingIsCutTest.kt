package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.font.createFontFamilyResolver
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Rule
import org.junit.Test

/** The check the 200% tests rest on: it has to know a text that lost some of itself from one that's whole. */
class NothingIsCutTest {
    @get:Rule
    val rule = createComposeRule()

    @Test
    fun aTextWithTooLittleRoomIsCutAndOneWithEnoughIsnt() {
        val words = "Two to three minutes"
        val styled = AnnotatedString(words, SpanStyle(fontWeight = FontWeight.Bold))
        val layouts = mutableMapOf<String, TextLayoutResult>()
        rule.setContent {
            Column {
                val narrow = Modifier.width(60.dp)
                BasicText(
                    styled,
                    narrow,
                    onTextLayout = { layouts["a styled line that doesn't wrap"] = it },
                    softWrap = false,
                )
                BasicText(
                    words,
                    narrow,
                    onTextLayout = { layouts["a plain line that doesn't wrap"] = it },
                    softWrap = false,
                )
                BasicText(words, narrow, onTextLayout = { layouts["one line of what takes more"] = it }, maxLines = 1)
                BasicText(styled, narrow, onTextLayout = { layouts["whole, styled, wrapped"] = it })
                BasicText(words, narrow, onTextLayout = { layouts["whole, plain, wrapped"] = it })
                BasicText(
                    styled,
                    Modifier.width(300.dp),
                    style = TextStyle(textAlign = TextAlign.Center),
                    onTextLayout = { layouts["whole, styled, centred on its line"] = it },
                    softWrap = false,
                )
            }
        }
        rule.waitForIdle()
        assertEquals(6, layouts.size)
        for ((name, layout) in layouts) assertEquals(name, !name.startsWith("whole"), isCut(layout))
    }

    /** [text] in the room its first [letters] take, which is where a line ends when there's no better place for it. */
    private fun inRoomFor(
        letters: Int,
        text: String,
    ): TextLayoutResult {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val measurer = TextMeasurer(createFontFamilyResolver(context), Density(2f), LayoutDirection.Ltr)
        val room = measurer.measure(text.take(letters)).size.width
        return measurer.measure(text, constraints = Constraints(maxWidth = room))
    }

    @Test
    fun aLineThatStartsInsideAWordIsABrokenOne() {
        assertEquals("Bodywei|ght", brokenWords(inRoomFor(7, "Bodyweight")).first())
        assertEquals(emptyList<String>(), brokenWords(inRoomFor(9, "Two to three minutes")))
        assertEquals(emptyList<String>(), brokenWords(inRoomFor(8, "warm-up warm-up")))
    }

    /** A line can still end at a space that holds what's on both sides of it together, where neither fits with the other. */
    @Test
    fun aLineThatStartsAfterASpaceThatHoldsIsABrokenOne() {
        for (space in listOf('\u00A0', '\u202F', '\u2007')) {
            val layout = inRoomFor(4, "102${space}500")
            val name = "U+%04X".format(space.code)
            assertEquals(name, 4, layout.getLineStart(1))
            assertEquals(name, listOf("102$space|500"), brokenWords(layout))
        }
    }

    /** A text that sizes itself to fit gives back the style it was asked for in, not the size it's drawn at. */
    @Test
    fun aTextMadeSmallerIsKnownByItsLetters() {
        var layout: TextLayoutResult? = null
        rule.setContent {
            BasicText(
                "Bodyweight × 12",
                Modifier.width(80.dp),
                style = TextStyle(fontSize = 20.sp),
                onTextLayout = { layout = it },
                maxLines = 1,
                autoSize = TextAutoSize.StepBased(minFontSize = 4.sp, maxFontSize = 20.sp),
            )
        }
        rule.waitForIdle()
        val drawn = checkNotNull(layout)
        assertFalse(isCut(drawn))
        // 80 dp is a little over half of what the words take at 20 sp.
        assertEquals(listOf(true, false), listOf(isAtLeast(drawn, 8.sp), isAtLeast(drawn, 14.sp)))
    }
}
