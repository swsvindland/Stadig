package dev.svindland.stadig.design

import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.text.modifiers.TextAutoSizeLayoutScope
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.TextUnit

/**
 * The size of [words] that stand in a row, each on one line in a share of its width: they grow with the text size until the longest is as wide
 * as its share, and all stop there, so that they stay whole and of one size. They're measured in [style], which has the size they have while
 * there's room.
 */
@Composable
fun rememberFitTogether(
    words: List<String>,
    style: TextStyle,
): TextAutoSize {
    val measurer = rememberTextMeasurer()
    return remember(words, style, measurer) { FitTogether(words, style, measurer) }
}

/** The words are measured here, since a text's own `performLayout` lays out that text whichever it's given. */
private class FitTogether(
    private val words: List<String>,
    private val style: TextStyle,
    private val measurer: TextMeasurer,
) : TextAutoSize {
    override fun TextAutoSizeLayoutScope.getFontSize(
        constraints: Constraints,
        text: AnnotatedString,
    ): TextUnit {
        val widest = widest(style.fontSize, this)
        if (widest <= constraints.maxWidth) return style.fontSize
        var pixels = style.fontSize.toPx() * constraints.maxWidth / widest
        // Letters are placed on whole pixels, so a word's width isn't quite its size's.
        while (pixels > 1 && widest(pixels.toSp(), this) > constraints.maxWidth) pixels -= 0.5f
        return pixels.toSp()
    }

    private fun widest(
        size: TextUnit,
        density: Density,
    ): Int {
        val sized = style.copy(fontSize = size)
        return words.maxOf { measurer.measure(it, sized, maxLines = 1, density = density).size.width }
    }

    override fun equals(other: Any?) =
        other is FitTogether && other.words == words && other.style == style && other.measurer == measurer

    override fun hashCode() = 31 * (31 * words.hashCode() + style.hashCode()) + measurer.hashCode()
}
