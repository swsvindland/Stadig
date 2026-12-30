package dev.svindland.stadig.macro.log

import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.Placeable
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.RowsFocus
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.ThinRuler
import dev.svindland.stadig.design.inTheRowsPlace
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.takesAKeyboardsFocus
import dev.svindland.stadig.macro.Measure
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.LogMeasure
import dev.svindland.stadig.macro.shared.LogText
import dev.svindland.stadig.macro.shared.MacroCatchUpAll
import dev.svindland.stadig.macro.shared.MacroDaySummary

/** The line's numerals at the default text size. */
private const val NUMERAL = 20f

private val PART_GAP = 5.dp
private val LINE_GAP = 2.dp

/**
 * What's left of the day in a line ("1,601 kcal · 102 g protein left · 624 planned"), over a thin ruler of its calories. It's where the
 * [focus] on the day's foods goes once the last of them is deleted, and the day [isEmpty].
 */
@Composable
internal fun DayLine(
    summary: MacroDaySummary,
    format: LogFormat,
    focus: RowsFocus,
    isEmpty: Boolean,
    modifier: Modifier = Modifier,
) {
    val strings = format.strings
    val spoken = LogText.line(summary, strings, format.numbers)
    Column(modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) {
        val number: @Composable (LogMeasure) -> Unit = { Measure(it.value, it.unit, base = NUMERAL) }
        val calories = LogText.calories(summary, strings, format.numbers)
        val protein = LogText.protein(summary, strings, format.numbers)
        val planned = LogText.planned(summary, strings, format.numbers)
        val parts =
            buildList<@Composable () -> Unit> {
                add { number(calories) }
                if (protein != null) add { number(protein) }
                if (planned != null) add { Small(planned) }
            }
        Parts(
            parts,
            Modifier
                .testTag("log.left")
                .inTheRowsPlace(focus, isEmpty)
                // With foods there it would be a stop on the way to them, with nothing to do.
                .then(if (isEmpty) Modifier.takesAKeyboardsFocus() else Modifier)
                .clearAndSetSemantics { text = AnnotatedString(spoken) },
        )
        summary.fraction?.let {
            ThinRuler(
                it.toFloat(),
                LocalAccent.current.resolve(),
                Modifier.clearAndSetSemantics {},
            )
        }
    }
}

@Composable
private fun Small(text: String) =
    BasicText(
        text,
        style = TextStyle(fontSize = 12.sp, fontFeatureSettings = "tnum", color = Ink.text3.resolve()),
    )

/**
 * [parts] on one line with dots between them. Where they don't all fit it breaks at a dot, which then isn't drawn, and at the large
 * text sizes it has a part to a line, as iOS has.
 */
@Composable
private fun Parts(
    parts: List<@Composable () -> Unit>,
    modifier: Modifier = Modifier,
) {
    val large = LocalDensity.current.fontScale >= STACKED_FONT_SCALE
    Layout(
        contents = listOf({ for (part in parts) part() }, { repeat(parts.size - 1) { Small("·") } }),
        modifier = modifier,
    ) { (partsToMeasure, dotsToMeasure), constraints ->
        val gap = PART_GAP.roundToPx()
        val loose = Constraints(maxWidth = constraints.maxWidth)
        val texts = partsToMeasure.map { it.measure(loose) }
        val dots = dotsToMeasure.map { it.measure(loose) }
        val whole = texts.sumOf { it.width } + dots.sumOf { it.width + 2 * gap }

        // Each line's parts, by their places among all of them.
        val lines = mutableListOf(mutableListOf<Int>())
        var width = 0
        for ((index, text) in texts.withIndex()) {
            val beside = if (index == 0) 0 else width + gap + dots[index - 1].width + gap
            val breaks = if (large) whole > constraints.maxWidth else beside + text.width > constraints.maxWidth
            if (index > 0 && breaks) {
                lines += mutableListOf(index)
                width = text.width
            } else {
                lines.last() += index
                width = beside + text.width
            }
        }

        val above = lines.map { line -> line.maxOf { texts[it].baseline } }
        val heights =
            lines.mapIndexed { row, line -> above[row] + line.maxOf { texts[it].height - texts[it].baseline } }
        val height = heights.sum() + LINE_GAP.roundToPx() * (lines.size - 1)
        layout(constraints.maxWidth, constraints.constrainHeight(height)) {
            var top = 0
            for ((row, line) in lines.withIndex()) {
                val baseline = top + above[row]
                var left = 0
                for (index in line) {
                    if (index != line.first()) {
                        val dot = dots[index - 1]
                        dot.placeRelative(left + gap, baseline - dot.baseline)
                        left += gap + dot.width + gap
                    }
                    texts[index].placeRelative(left, baseline - texts[index].baseline)
                    left += texts[index].width
                }
                top += heights[row] + LINE_GAP.roundToPx()
            }
        }
    }
}

private fun Constraints.constrainHeight(height: Int) = height.coerceIn(minHeight, maxHeight)

private val Placeable.baseline get() = this[FirstBaseline].let { if (it == Int.MIN_VALUE) height else it }

/** Everything a past day has still to catch up, in one tap: "Log all 3 · 1,840 kcal". */
@Composable
internal fun LogAll(
    all: MacroCatchUpAll,
    format: LogFormat,
    onLog: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val color = Ink.words(LocalAccent.current).resolve()
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .testTag("catchUp.logAll")
            .clickable(role = Role.Button, onClick = onLog)
            .padding(horizontal = 4.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Image(
            painterResource(R.drawable.ic_plus_circle),
            contentDescription = null,
            colorFilter = ColorFilter.tint(color),
            modifier = Modifier.size(20.dp),
        )
        BasicText(
            LogText.logAll(all, format.strings, format.numbers),
            style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, fontWeight = FontWeight.SemiBold, color = color),
        )
    }
}
