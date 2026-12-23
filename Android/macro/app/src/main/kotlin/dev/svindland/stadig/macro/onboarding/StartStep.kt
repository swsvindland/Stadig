package dev.svindland.stadig.macro.onboarding

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.LARGE_FONT_SCALE
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.StepHeading
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.numeralPoints
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.MacroOnboardingText
import dev.svindland.stadig.macro.shared.MacroShare
import dev.svindland.stadig.macro.shared.MacroStart

/** One macro of the starting point: its word, its colour and its share. */
private class Part(
    val label: String,
    val color: InkColor,
    val share: MacroShare,
)

/** The starting point: the formula's maintenance for the answers given, and how it splits. */
@Composable
fun StartStep(start: MacroStart) {
    val locale = LocalConfiguration.current.locales[0]
    val strings = strings()
    val parts =
        listOf(
            Part(stringResource(R.string.macro_protein), Ink.protein, start.protein),
            Part(stringResource(R.string.macro_carbs), Ink.carbs, start.carbs),
            Part(stringResource(R.string.macro_fat), Ink.fat, start.fat),
        )
    Column {
        StepHeading(
            stringResource(R.string.onboarding_start_title),
            stringResource(R.string.onboarding_start_detail),
            modifier = Modifier.padding(horizontal = 4.dp),
        )
        Column(
            Modifier
                .padding(top = 16.dp)
                .fillMaxWidth()
                .inkCard()
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp),
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Measure(
                    MacroOnboardingText.whole(start.kcal, locale),
                    stringResource(R.string.onboarding_kcal_a_day),
                    base = 76f,
                    modifier = Modifier.testTag("onboarding.kcal"),
                    // Three words as large as these leave the number no room beside them at large text.
                    stacked = LocalDensity.current.fontScale >= LARGE_FONT_SCALE,
                )
                SplitBar(parts, MacroOnboardingText.split(start, strings, locale))
            }
            val grams: @Composable (Part, Modifier) -> Unit = { part, modifier ->
                Grams(
                    part,
                    MacroOnboardingText.whole(part.share.grams, locale),
                    MacroOnboardingText.percent(part.share.percent, locale),
                    modifier,
                )
            }
            // At large text the three no longer fit side by side: they stack.
            if (LocalDensity.current.fontScale >= LARGE_FONT_SCALE) {
                Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    parts.forEach { grams(it, Modifier.fillMaxWidth()) }
                }
            } else {
                Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    parts.forEach { grams(it, Modifier.weight(1f)) }
                }
            }
        }
        val (lead, rest) = MacroOnboardingText.estimate(start.assessmentDays, strings)
        val strong = Ink.text.resolve()
        BasicText(
            buildAnnotatedString {
                withStyle(SpanStyle(color = strong, fontWeight = FontWeight.SemiBold)) { append(lead) }
                append(rest)
            },
            modifier = Modifier.padding(horizontal = 4.dp).padding(top = 14.dp),
            style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()),
        )
    }
}

/** The day's calories as one bar, each macro as wide as its part of them. A reader hears [spoken] for the whole of it. */
@Composable
private fun SplitBar(
    parts: List<Part>,
    spoken: String,
) {
    Row(
        Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = spoken },
        horizontalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        // A row takes no weight of nothing: a macro with no part of the calories has no part of the bar.
        for (part in parts.filter { it.share.share > 0 }) {
            Box(
                Modifier
                    .weight(part.share.share.toFloat())
                    .height(14.dp)
                    .clip(RoundedCornerShape(4.dp))
                    .background(part.color.resolve()),
            )
        }
    }
}

/** A macro's grams, and under them its name in its colour and its part of the calories. */
@Composable
private fun Grams(
    part: Part,
    grams: String,
    percent: String,
    modifier: Modifier = Modifier,
) {
    Column(modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Measure(grams, stringResource(R.string.onboarding_grams), base = 40f)
        val words = stringResource(R.string.onboarding_macro_share, part.label, percent)
        val at = words.indexOf(part.label)
        BasicText(
            AnnotatedString(
                words,
                listOf(
                    AnnotatedString.Range(SpanStyle(color = part.color.resolve()), at, at + part.label.length),
                ),
            ),
            style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()),
        )
    }
}

/** The smallest a unit is beside its number, and how much smaller than the number it is (iOS's `Measure`). */
private const val SMALLEST_UNIT = 12f
private const val UNIT_SHARE = 0.36f

/**
 * A hero number and its unit on one baseline, read as one phrase: "2,670 kcal a day". The number gives way first, shrinking to
 * leave the unit its room; [stacked] puts the unit under it.
 */
@Composable
private fun Measure(
    value: String,
    unit: String,
    base: Float,
    modifier: Modifier = Modifier,
    stacked: Boolean = false,
) {
    val density = LocalDensity.current
    val spoken = stringResource(R.string.number_with_unit, value, unit)
    val points = numeralPoints(maxOf(SMALLEST_UNIT, base * UNIT_SHARE), density.fontScale, SMALLEST_UNIT)
    val unitText: @Composable (Modifier) -> Unit = {
        BasicText(
            unit,
            modifier = it,
            style =
                TextStyle(
                    fontSize = with(density) { points.dp.toSp() },
                    fontWeight = FontWeight.SemiBold,
                    color = Ink.text2.resolve(),
                ),
        )
    }
    val phrase = modifier.clearAndSetSemantics { text = AnnotatedString(spoken) }
    if (stacked) {
        Column(phrase) {
            NumeralText(value, base.sp, weight = FontWeight.ExtraBold)
            unitText(Modifier)
        }
    } else {
        Row(phrase, horizontalArrangement = Arrangement.spacedBy((base * 0.08f).dp)) {
            NumeralText(
                value,
                base.sp,
                Modifier.weight(1f, fill = false).alignByBaseline(),
                weight = FontWeight.ExtraBold,
            )
            unitText(Modifier.alignByBaseline())
        }
    }
}
