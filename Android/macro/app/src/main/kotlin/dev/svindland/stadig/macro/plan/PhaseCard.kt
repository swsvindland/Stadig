package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.Ruler
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.macro.shared.MacroPhaseCard
import dev.svindland.stadig.macro.shared.PlanText

private val WEEK_GAP = 4.dp

/** The phase in force: its name, big, which week and its pace; a ruler a week, the one it's filling; and the phase Monday starts. */
@Composable
internal fun PhaseCard(
    phase: MacroPhaseCard,
    modifier: Modifier = Modifier,
) {
    val strings = strings()
    PlanCard(spacing = 12.dp, modifier) {
        // The pace alone goes to the far end. A phase that holds weight has none.
        LineOrStack(endsTheLine = phase.percent != null) {
            NumeralText(
                phase.label,
                48.sp,
                Modifier.testTag("plan.currentPhase").semantics { heading() },
                weight = FontWeight.ExtraBold,
            )
            BasicText(
                PlanText.week(phase, strings),
                modifier = Modifier.testTag("plan.week"),
                style =
                    TextStyle(
                        fontSize = 20.sp,
                        lineHeight = 26.sp,
                        fontWeight = FontWeight.SemiBold,
                        fontFeatureSettings = "tnum",
                        color = Ink.text2.resolve(),
                    ),
            )
            phase.percent?.let {
                BasicText(
                    PlanText.pace(it, strings, numberLocale()),
                    modifier = Modifier.testTag("plan.pace"),
                    style = captionStyle().copy(fontFeatureSettings = "tnum", color = Ink.text3.resolve()),
                )
            }
        }
        Weeks(phase)
        phase.next?.let {
            BasicText(
                PlanText.nextPhase(it, strings, textLocale()),
                modifier = Modifier.testTag("plan.nextPhase"),
                style = bodyStyle().copy(fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
            )
        }
        phase.progress?.let {
            BasicText(
                it,
                modifier = Modifier.testTag("plan.finishLineProgress"),
                style = bodyStyle().copy(color = Ink.text2.resolve()),
            )
        }
    }
}

/** The phase's weeks, a ruler and a label each, which a screen reader hears as one: "Week 2 of 8". */
@Composable
private fun Weeks(phase: MacroPhaseCard) {
    val spoken = PlanText.rulers(phase, strings())
    Column(
        Modifier.fillMaxWidth().clearAndSetSemantics { text = AnnotatedString(spoken) },
        verticalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(WEEK_GAP)) {
            for (filled in phase.filled) {
                Ruler(filled.toFloat(), LocalAccent.current.resolve(), Modifier.weight(1f), divisions = 0)
            }
        }
        Labels(phase)
    }
}

/**
 * The weeks' labels, each at its ruler's start. "Week 1" is too wide for one of many: in a long phase it runs on over those beside it,
 * which have none. It's "1" where it would run into the next that has one, or doesn't fit its own week when they all do.
 */
@Composable
private fun Labels(phase: MacroPhaseCard) {
    val locale = numberLocale()
    val first = stringResource(R.string.plan_week_one).uppercase()
    val style = scaleStyle()
    val measurer = rememberTextMeasurer()
    BoxWithConstraints {
        val column = (maxWidth - WEEK_GAP * (phase.weeks - 1)) / phase.weeks
        // Up to the next label, or to the end of the line without one.
        val free = (phase.labels.firstOrNull { it > 1 } ?: (phase.weeks + 1)) - 1
        val room = with(LocalDensity.current) { (column * free + WEEK_GAP * (free - 1)).toPx() }
        val fits = measurer.measure(first, style, maxLines = 1).size.width <= room
        Row(horizontalArrangement = Arrangement.spacedBy(WEEK_GAP)) {
            for (week in 1..phase.weeks) {
                val label =
                    when {
                        week !in phase.labels -> ""
                        week == 1 && fits -> first
                        else -> MacroNumbers.whole(week, locale)
                    }
                val runsOn = phase.sparse && week == 1
                BasicText(
                    label,
                    modifier =
                        Modifier
                            .weight(1f)
                            .then(
                                if (runsOn) Modifier.wrapContentWidth(Alignment.Start, unbounded = true) else Modifier,
                            ),
                    style = if (week == phase.week) scaleStyle(Ink.text) else style,
                    maxLines = 1,
                    softWrap = false,
                    autoSize =
                        if (runsOn) {
                            null
                        } else {
                            TextAutoSize.StepBased(
                                minFontSize = style.fontSize * 0.6f,
                                maxFontSize = style.fontSize,
                            )
                        },
                )
            }
        }
    }
}
