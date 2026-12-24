package dev.svindland.stadig.macro

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.numeralPoints
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.shared.R as SharedR

/** The smallest a unit is beside its number, and how much smaller than the number it is (iOS's `Measure`). */
private const val SMALLEST_UNIT = 12f
private const val UNIT_SHARE = 0.36f

/**
 * A number and its unit on one baseline, read as one phrase: "2,670 kcal a day". The number gives way first, shrinking to leave the
 * unit its room; [stacked] puts the unit under it. [unitSize] and [gap] are for a unit that isn't sized by its number.
 */
@Composable
internal fun Measure(
    value: String,
    unit: String,
    base: Float,
    modifier: Modifier = Modifier,
    weight: FontWeight = FontWeight.ExtraBold,
    unitSize: TextUnit = unitSize(base),
    gap: Dp = (base * 0.08f).dp,
    stacked: Boolean = false,
) {
    val spoken = stringResource(SharedR.string.number_with_unit, value, unit)
    val unitText: @Composable (Modifier) -> Unit = {
        BasicText(
            unit,
            modifier = it,
            style = TextStyle(fontSize = unitSize, fontWeight = FontWeight.SemiBold, color = Ink.text2.resolve()),
        )
    }
    val phrase = modifier.clearAndSetSemantics { text = AnnotatedString(spoken) }
    if (stacked) {
        Column(phrase) {
            NumeralText(value, base.sp, weight = weight)
            unitText(Modifier)
        }
    } else {
        Row(phrase, horizontalArrangement = Arrangement.spacedBy(gap)) {
            NumeralText(
                value,
                base.sp,
                Modifier.weight(1f, fill = false).alignByBaseline(),
                weight = weight,
            )
            unitText(Modifier.alignByBaseline())
        }
    }
}

/** A unit's size beside a number of [base], growing with the text as the number does. */
@Composable
private fun unitSize(base: Float): TextUnit {
    val density = LocalDensity.current
    val points = numeralPoints(maxOf(SMALLEST_UNIT, base * UNIT_SHARE), density.fontScale, SMALLEST_UNIT)
    return with(density) { points.dp.toSp() }
}
