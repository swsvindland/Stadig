package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.Measure
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.dayPatterns
import dev.svindland.stadig.macro.paceColor
import dev.svindland.stadig.macro.shared.MacroKinds
import dev.svindland.stadig.macro.shared.MacroNextWeek
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.macro.shared.MacroOwnLine
import dev.svindland.stadig.macro.shared.MacroTargetsCard
import dev.svindland.stadig.macro.shared.MacroTodayText
import dev.svindland.stadig.macro.shared.MacroTrend
import dev.svindland.stadig.macro.shared.PlanText
import dev.svindland.stadig.macro.shared.TargetsText

private val MACRO_GAP = 14.dp
private const val MACROS_ACROSS = 3

/** What "180 g" takes at the default text size. */
private val MACRO_WIDTH = 64.dp

/**
 * Today's targets: calories as the hero with Adjust beside them, the macros in their colours, next week's once they're known, whose they
 * are and the way back from the person's own, then the trend against the phase in a line, with the plan's reasons behind Why?.
 */
@Composable
internal fun TargetsCard(
    targets: MacroTargetsCard,
    goingBack: Boolean,
    onAdjust: () -> Unit,
    onGoBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    PlanCard(spacing = 14.dp, modifier.testTag("plan.targets")) {
        // Adjust is beside the calories, or under them where the two don't fit on a line.
        LineOrStack(gap = 8.dp) {
            targets.kcal?.let {
                Measure(
                    MacroNumbers.whole(it, numberLocale()),
                    stringResource(R.string.plan_kcal_a_day),
                    base = 48f,
                    modifier = Modifier.testTag("plan.kcal"),
                    stacked = LocalDensity.current.fontScale >= STACKED_FONT_SCALE,
                )
            }
            Adjust(onAdjust)
        }
        Macros(targets)
        targets.nextWeek?.let { NextWeek(it) }
        targets.own?.let { Own(it, goingBack, onGoBack) }
        targets.note?.let { BasicText(it, style = captionStyle().copy(color = Ink.text2.resolve())) }
        TrendAndWhy(targets)
    }
}

/** Protein, and carbs and fat for who has them shown, each a third of the width; one over the other where that's too narrow. */
@Composable
private fun Macros(targets: MacroTargetsCard) {
    val macros =
        listOf(
            Triple(MacroKinds.PROTEIN, targets.protein, Ink.protein),
            Triple(MacroKinds.CARBS, targets.carbs, Ink.carbs),
            Triple(MacroKinds.FAT, targets.fat, Ink.fat),
        ).take(if (targets.allMacros) MACROS_ACROSS else 1)
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val fontScale = LocalDensity.current.fontScale
        val third = (maxWidth - MACRO_GAP * (MACROS_ACROSS - 1)) / MACROS_ACROSS
        if (fontScale >= STACKED_FONT_SCALE || third < MACRO_WIDTH * fontScale) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                for ((kind, grams, color) in macros) Macro(kind, grams, color, Modifier.fillMaxWidth())
            }
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(MACRO_GAP)) {
                for ((kind, grams, color) in macros) Macro(kind, grams, color, Modifier.weight(1f))
                // Protein alone keeps its third of the width.
                repeat(MACROS_ACROSS - macros.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

/** A macro's grams over its name, read as one. */
@Composable
private fun Macro(
    kind: String,
    grams: Int?,
    color: InkColor,
    modifier: Modifier = Modifier,
) = Column(
    modifier.testTag("plan.macro.$kind").semantics(mergeDescendants = true) {},
    verticalArrangement = Arrangement.spacedBy(5.dp),
) {
    Measure(
        grams?.let { MacroNumbers.whole(it, numberLocale()) } ?: stringResource(R.string.plan_no_grams),
        stringResource(R.string.plan_grams),
        base = 30f,
        weight = FontWeight.Bold,
    )
    BasicText(MacroTodayText.macro(kind, strings()), style = captionStyle().copy(color = Ink.words(color).resolve()))
}

/** Next week's numbers under today's, which hold until then: the day they're from in grey, and the numbers. */
@Composable
private fun NextWeek(next: MacroNextWeek) {
    val words = PlanText.nextWeek(next, strings(), textLocale(), numberLocale())
    val line = stringResource(R.string.plan_from_and_numbers, words.from, words.numbers)
    val from =
        line.indexOf(words.from).let {
            AnnotatedString.Range(
                SpanStyle(Ink.text2.resolve()),
                it,
                it + words.from.length,
            )
        }
    BasicText(
        AnnotatedString(line, listOf(from)),
        modifier = Modifier.testTag("plan.nextWeek").clearAndSetSemantics { text = AnnotatedString(words.spoken) },
        style =
            bodyStyle().copy(
                fontWeight = FontWeight.SemiBold,
                fontFeatureSettings = "tnum",
                color = Ink.text.resolve(),
            ),
    )
}

@Composable
private fun Adjust(onAdjust: () -> Unit) {
    val spoken = stringResource(R.string.targets_adjust_spoken)
    Box(
        Modifier
            .testTag("plan.adjust")
            .clickable(role = Role.Button, onClick = onAdjust)
            .spokenAs(spoken)
            .sizeIn(minWidth = TOUCH_TARGET, minHeight = TOUCH_TARGET),
        contentAlignment = Alignment.CenterEnd,
    ) {
        BasicText(stringResource(R.string.targets_adjust), style = bodyStyle().copy(color = Ink.text2.resolve()))
    }
}

/** "Your own", since when, and what the plan would set in their place, read as one; and the way back to it. */
@Composable
private fun Own(
    line: MacroOwnLine,
    goingBack: Boolean,
    onGoBack: () -> Unit,
) = Column {
    OwnSince(line)
    WordButton(TargetsText.back(line.source, strings()), "plan.usePlans", onGoBack, enabled = !goingBack)
}

@Composable
private fun OwnSince(line: MacroOwnLine) {
    val words = PlanText.own(line, strings(), dayPatterns(), textLocale(), numberLocale())
    val pill: @Composable (Modifier) -> Unit = {
        Pill(stringResource(R.string.plan_your_own), LocalAccent.current, it)
    }
    val since: @Composable (Modifier) -> Unit = {
        BasicText(words, it, style = captionStyle().copy(color = Ink.text2.resolve()))
    }
    val phrase = Modifier.testTag("plan.ownTargets").semantics(mergeDescendants = true) {}
    if (LocalDensity.current.fontScale >= STACKED_FONT_SCALE) {
        Column(phrase, verticalArrangement = Arrangement.spacedBy(4.dp)) {
            pill(Modifier)
            since(Modifier)
        }
    } else {
        Row(phrase, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            pill(Modifier.alignByBaseline())
            since(Modifier.weight(1f).alignByBaseline())
        }
    }
}

/** The trend under a line, with Why? beside it once there's a plan to ask it of, and its reasons when it's open. */
@Composable
private fun TrendAndWhy(targets: MacroTargetsCard) {
    var open by rememberSaveable { mutableStateOf(false) }
    Column {
        Box(Modifier.fillMaxWidth().height(1.dp).background(Ink.hairline.resolve()))
        if (!targets.hasPlan) return@Column Trend(targets.trend, Modifier.padding(top = 14.dp))
        val why: @Composable (Modifier, Dp) -> Unit = { modifier, before ->
            WhyButton(open, testTag = "plan.why", onToggle = { open = !open }, modifier, before)
        }
        if (LocalDensity.current.fontScale >= STACKED_FONT_SCALE) {
            Trend(targets.trend, Modifier.padding(top = 14.dp))
            why(Modifier, 0.dp)
        } else {
            Row {
                // The button's own height is the space over the reasons, unless the trend's second line reaches down as far.
                val over = if (open) 14.dp else 0.dp
                Trend(targets.trend, Modifier.weight(1f).alignByBaseline().padding(bottom = over))
                why(Modifier.alignByBaseline(), 12.dp)
            }
        }
        if (open) Reasons(targets.reasons, targets.confidence)
    }
}

/** "Trend −0.40 kg a week. On pace.", the verdict in its colour and what isn't one in grey. */
@Composable
private fun Trend(
    trend: MacroTrend,
    modifier: Modifier = Modifier,
) {
    val words = PlanText.trend(trend, strings(), numberLocale())
    val quiet = Ink.text2.resolve()
    val verdict = trend.verdict?.let { Ink.words(paceColor(it)).resolve() } ?: quiet
    val line =
        buildAnnotatedString {
            words.lead?.let {
                withStyle(SpanStyle(quiet)) { append(it) }
                append(" ")
            }
            words.change?.let(::append)
            words.rest?.let {
                if (length > 0) append(" ")
                withStyle(SpanStyle(verdict)) { append(it) }
            }
        }
    BasicText(line, modifier.testTag("plan.trend"), style = bodyStyle().copy(color = Ink.text.resolve()))
}
