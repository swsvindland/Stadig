package dev.svindland.stadig.design

import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.text.modifiers.TextAutoSizeLayoutScope
import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** An [InkButton]'s words. */
private val WORDS = 17.sp

/** Their line by their size, or a little more: Roboto's is 1.17. */
private const val LINE = 1.2f

/** As tall as an [InkButton] with one line at the phone's text size. Two at the usual size are 40 dp, and fit in it with [STEADY_EDGE]. */
@Composable
internal fun steadyHeight(): Dp = with(LocalDensity.current) { maxOf(52.dp, WORDS.toDp() * LINE + 28.dp) }

/** What's over and under a steady button's words, at least. */
internal val STEADY_EDGE = 6.dp

/**
 * The words of a steady [InkButton]: as large as they go on one line, down to what they are at the usual text size, where they get two. With
 * the phone's text smaller than that they're never more than it.
 */
internal object OneLineIfItCan : TextAutoSize {
    override fun TextAutoSizeLayoutScope.getFontSize(
        constraints: Constraints,
        text: AnnotatedString,
    ): TextUnit {
        // The last one laid out is the one that's shown when its size is the one that's answered, so none is without the width there is.
        val asked = performLayout(constraints, text, WORDS)
        if (asked.lineCount <= 1) return WORDS
        val most = WORDS.toPx()
        val usual = minOf(WORDS.value.dp.toPx(), most)
        var pixels = minOf(most, most * constraints.maxWidth / asked.multiParagraph.maxIntrinsicWidth)
        // Letters are placed on whole pixels, so a line's width isn't quite its size's.
        while (pixels > usual) {
            if (performLayout(constraints, text, pixels.toSp()).lineCount <= 1) return pixels.toSp()
            pixels -= 0.5f
        }
        performLayout(constraints, text, usual.toSp())
        return usual.toSp()
    }

    override fun equals(other: Any?) = other === this

    override fun hashCode() = 1
}
