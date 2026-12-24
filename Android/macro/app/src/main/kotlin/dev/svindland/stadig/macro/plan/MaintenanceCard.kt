package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.Measure
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.MacroMaintenance
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.macro.shared.MacroRangeBar
import dev.svindland.stadig.macro.shared.MacroSureness
import dev.svindland.stadig.macro.shared.PlanText

private val BAR_HEIGHT = 14.dp
private val BAR_RADIUS = 4.dp
private const val TICKS = 10
private val TICK = 1.5.dp
private val MARK = 2.dp

/** How far the estimate's mark stands out of the bar, over it and under. */
private val MARK_OVERHANG = 3.dp

/** The least of a range that's drawn. */
private val SLIVER = 8.dp

/** Maintenance with its honest range: wide early, narrowing as days are logged. All of it is one thing to a screen reader. */
@Composable
internal fun MaintenanceCard(
    maintenance: MacroMaintenance,
    modifier: Modifier = Modifier,
) {
    val locale = numberLocale()
    PlanCard(
        spacing = 10.dp,
        modifier.testTag("plan.maintenance").semantics(mergeDescendants = true) {},
    ) {
        LineOrStack(lineGap = 6.dp) {
            CardTitle(stringResource(R.string.plan_maintenance))
            Pill(maintenance.label, color(maintenance.sureness))
        }
        Measure(
            MacroNumbers.whole(maintenance.kcal, locale),
            stringResource(R.string.plan_kcal_a_day),
            base = 30f,
            weight = FontWeight.Bold,
        )
        Range(
            maintenance.bar,
            MacroNumbers.whole(maintenance.low, locale),
            MacroNumbers.whole(maintenance.high, locale),
        )
        BasicText(
            PlanText.basis(maintenance, strings(), locale),
            style = captionStyle().copy(color = Ink.text3.resolve()),
        )
    }
}

private fun color(sureness: String): InkColor =
    when (sureness) {
        MacroSureness.GOOD -> Ink.good
        MacroSureness.FAIR -> Ink.text2
        else -> Ink.ok
    }

/**
 * The likely range on a ruler: the range filled on the ticked track, the estimate a mark across it, and the formula's guess a quieter
 * one, with the range's ends under it. A screen reader has them from the sentence under it.
 */
@Composable
private fun Range(
    bar: MacroRangeBar,
    low: String,
    high: String,
) {
    val track = Ink.track.resolve()
    val tick = Ink.tick.resolve()
    val accent = LocalAccent.current.resolve()
    val formula = Ink.text3.resolve()
    val value = Ink.text.resolve()
    Column(Modifier.clearAndSetSemantics {}, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Canvas(Modifier.fillMaxWidth().height(BAR_HEIGHT)) {
            // Its ends are written under it, so it runs the way the text does.
            scale(if (layoutDirection == LayoutDirection.Rtl) -1f else 1f, 1f) {
                val radius = CornerRadius(BAR_RADIUS.toPx())

                fun mark(
                    at: Double,
                    color: Color,
                    width: Float,
                    overhang: Float = 0f,
                ) = drawRect(
                    color,
                    Offset(size.width * at.toFloat() - width / 2, -overhang),
                    Size(width, size.height + overhang * 2),
                )
                drawRoundRect(track, cornerRadius = radius)
                drawRoundRect(
                    accent,
                    Offset(size.width * bar.low.toFloat(), 0f),
                    Size(maxOf(SLIVER.toPx(), size.width * (bar.high - bar.low).toFloat()), size.height),
                    radius,
                )
                for (index in 1 until TICKS) mark(index.toDouble() / TICKS, tick, TICK.toPx())
                mark(bar.formula, formula, MARK.toPx())
                mark(bar.value, value, MARK.toPx(), MARK_OVERHANG.toPx())
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            for (label in listOf(low, stringResource(R.string.plan_likely_range).uppercase(), high)) {
                BasicText(label, style = scaleStyle(), maxLines = 1)
            }
        }
    }
}
