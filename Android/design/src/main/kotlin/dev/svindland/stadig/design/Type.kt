package dev.svindland.stadig.design

import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp

/** The body text's size at the default font scale; a small numeral keeps up with it (Stadig.swift's 17). */
private const val BODY_SIZE = 17f

/**
 * A numeral's size now, the iOS rule: it grows with the font scale to half again its base, or to the
 * body text's size where that's more (a score in a row is never smaller than the words beside it).
 * A hero's half again is already larger than any body text.
 */
fun numeralSize(
    base: Float,
    scaled: Float,
    bodySize: Float,
): Float = minOf(scaled, maxOf(base * 1.5f, bodySize))

/**
 * A numeral's size on screen, in dp, at a font scale: iOS's `NumeralStyle` gives `min(scaled, max(base * 1.5, body))`
 * where `scaled` is the base grown by Dynamic Type and `body` is the body text grown the same way.
 */
fun numeralPoints(
    base: Float,
    fontScale: Float,
    bodyBase: Float = BODY_SIZE,
): Float = numeralSize(base = base, scaled = base * fontScale, bodySize = bodyBase * fontScale)

/**
 * A hero number's style: heavy, tabular, tightly tracked. `base` is its size at the default font scale.
 * Set it on a one-line `Text`, or use [NumeralText], which also shrinks it to half to fit.
 */
@Composable
fun numeralStyle(
    base: TextUnit,
    weight: FontWeight = FontWeight.Bold,
): TextStyle {
    val density = LocalDensity.current
    val points = numeralPoints(base.value, density.fontScale)
    return TextStyle(
        // Back to sp so the number lands at exactly `points` on screen whatever the font scale curve is.
        fontSize = with(density) { points.dp.toSp() },
        fontWeight = weight,
        fontFeatureSettings = "tnum",
        letterSpacing = (-0.035).em,
    )
}

/** What a page's or a sheet's title is set in at the default font scale. */
private const val TITLE_SIZE = 32f

/** What setup's titles are set in, a step's and the welcome's. */
const val SETUP_TITLE_SIZE = 36f

/** A title's size on screen, in dp, where [scaled] is what the font scale makes of [size]: iOS's `PageTitle` stops at half again, and wraps. */
internal fun titlePoints(
    scaled: Float,
    size: Float = TITLE_SIZE,
): Float = minOf(scaled, size * 1.5f)

/** iOS's `PageTitle`: bold and tightly tracked, on as many lines as it takes. [size] is at the default font scale. */
@Composable
fun titleStyle(size: Float = TITLE_SIZE): TextStyle {
    val density = LocalDensity.current
    return TextStyle(
        fontSize = with(density) { titlePoints(size.sp.toDp().value, size).dp.toSp() },
        lineHeight = 1.125.em,
        fontWeight = FontWeight.Bold,
        letterSpacing = (-0.035).em,
        color = Ink.text.resolve(),
    )
}

/** A number set as a numeral: one line, shrinking to half its size rather than wrapping. */
@Composable
fun NumeralText(
    text: String,
    base: TextUnit,
    modifier: Modifier = Modifier,
    color: Color = Ink.text.resolve(),
    weight: FontWeight = FontWeight.Bold,
) {
    val style = numeralStyle(base, weight).copy(color = color)
    BasicText(
        text = text,
        modifier = modifier,
        style = style,
        maxLines = 1,
        overflow = TextOverflow.Clip,
        autoSize = TextAutoSize.StepBased(minFontSize = style.fontSize / 2, maxFontSize = style.fontSize),
    )
}

/**
 * The small uppercase label over a number or a group: the caption's size, semibold, tracked 0.9sp.
 * A `TextStyle` can't change case, so [Eyebrow] upper-cases its text.
 */
@Composable
fun eyebrowStyle(): TextStyle =
    MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.SemiBold, letterSpacing = 0.9.sp)

@Composable
fun Eyebrow(
    text: String,
    modifier: Modifier = Modifier,
    color: Color = Ink.text3.resolve(),
) {
    BasicText(text = text.uppercase(), modifier = modifier, style = eyebrowStyle().copy(color = color))
}
