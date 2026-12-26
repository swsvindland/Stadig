package dev.svindland.stadig.macro

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.InkButton
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** `:design`'s one action, whose own module has no tests on a device: how tall it is, and how large its words are. */
class InkButtonTest {
    @get:Rule
    val rule = createComposeRule()

    private var scale by mutableFloatStateOf(1f)

    /** A button for each of [WORDS], as wide as on a phone of 320 dp. */
    private fun show(steady: Boolean) =
        rule.setContent {
            val density = LocalDensity.current.density
            CompositionLocalProvider(LocalDensity provides Density(density, scale)) {
                MacroTheme {
                    Column(Modifier.width(288.dp)) {
                        for ((at, words) in WORDS.withIndex()) {
                            if (steady) {
                                InkButton(words, enabled = true, "button.$at", onClick = {}, steady = true)
                            } else {
                                InkButton(words, enabled = true, "button.$at", onClick = {})
                            }
                        }
                    }
                }
            }
        }

    private fun at(text: Float) {
        scale = text
        rule.waitForIdle()
    }

    private fun button(at: Int): SemanticsNode = rule.onNodeWithTag("button.$at").fetchSemanticsNode()

    /** In whole dp. */
    private fun heights(): List<Int> =
        WORDS.indices.map { at ->
            val node = button(at)
            with(node.layoutInfo.density) { node.size.height.toDp() }.value.toInt()
        }

    private fun words(at: Int): TextLayoutResult {
        val words = rule.onNode(hasText(WORDS[at]) and hasAnyAncestor(hasTestTag("button.$at")), useUnmergedTree = true)
        val read = mutableListOf<TextLayoutResult>()
        val action = words.fetchSemanticsNode().config[SemanticsActions.GetTextLayoutResult].action
        assertTrue("Its words can be read", action?.invoke(read) == true)
        return read.single()
    }

    /** How high the first of their lines is, in dp, which goes with their size as it's drawn. The layout only says which they were asked in. */
    private fun line(at: Int): Float {
        val words = words(at)
        return with(words.layoutInput.density) { (words.getLineBottom(0) - words.getLineTop(0)).toDp().value }
    }

    /** What a button's words are by the text size alone, which Android doesn't make large text of twice. */
    private fun usual(): Float = with(Density(1f, scale)) { 17.sp.toDp().value }

    /** Every other button: its words are the phone's text size, whatever they are, and it's as tall as they need. */
    @Test
    fun aButtonGrowsWithItsWords() {
        show(steady = false)
        assertEquals(listOf(52, 52), heights().take(2))
        assertEquals("The longest is on two lines", 2, words(2).lineCount)
        assertTrue("${heights()}", heights()[2] > 52)
        at(2f)
        for (words in WORDS.indices) assertEquals(usual() * LINE, line(words), 1f)
        assertTrue("${heights()}", heights()[0] < heights()[2])
    }

    /**
     * One that keys stand over is as tall for all of them, at any size of text. Nothing it says is cut, smaller than usual or larger than
     * the phone's own, and what has to shrink for its line does no more than it has to.
     */
    @Test
    fun aSteadyOneIsAsTallWhateverItSays() {
        show(steady = true)
        for (text in listOf(0.85f, 1f, 1.5f, 2f)) {
            at(text)
            assertEquals("At $text: ${heights()}", 1, heights().distinct().size)
            assertTrue("At $text: ${heights()}, with room for a line", heights()[0] >= usual() + 28)
            assertEquals("At $text, on its line", usual() * LINE, line(0), 1f)
            assertEquals("At $text", listOf(1, 1, 2), WORDS.indices.map { words(it).lineCount })
            val lines = WORDS.indices.map(::line)
            assertTrue("At $text: $lines", lines.all { it >= minOf(17f, usual()) * LINE - 1 && it <= line(0) })
            // At 17 dp the middle one is 207 dp wide, of the 248 there are.
            if (text > 1f) assertEquals("At $text, all along its line", 17f * 248 / 207 * LINE, line(1), 1.5f)
            rule.assertNothingIsCut(atLeast = WORDS.size)
        }
    }

    private companion object {
        /** Roboto's line by its size. */
        const val LINE = 1.17f

        val WORDS =
            listOf("Add · 1 kcal", "Add at 12:30 PM · 130 kcal", "Add at 12:30 PM · 888,888,888,888,888 kcal")
    }
}
