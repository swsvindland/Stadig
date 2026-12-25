package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.dayPatterns
import dev.svindland.stadig.macro.shared.MacroYear
import dev.svindland.stadig.macro.shared.MacroYearPart
import dev.svindland.stadig.macro.shared.PlanText

private val PART_GAP = 4.dp
private const val NAME_LINES = 2

/** How far a phase's name, and when it starts, shrink to stand under their part of the line, as on iOS. */
private const val LEAST_NAME = 0.7f
private const val LEAST_START = 0.8f
private const val STEP = 0.1f

/**
 * The year as its phases on one line, each as long as it runs: the one now in the accent, the rest on the track, with when each starts.
 * The plan's long view is under it.
 */
@Composable
internal fun YearCard(
    year: MacroYear,
    modifier: Modifier = Modifier,
) {
    PlanCard(spacing = 12.dp, modifier.testTag("plan.year")) {
        LineOrStack {
            CardEyebrow(stringResource(R.string.plan_year))
            year.until?.let {
                BasicText(
                    PlanText.until(it, strings(), textLocale()),
                    style = captionStyle().copy(color = Ink.text3.resolve()),
                )
            }
        }
        Phases(year.parts)
        BasicText(year.arc, style = captionStyle().copy(color = Ink.text3.resolve()))
    }
}

/** What stands under a phase's part of the line. */
private data class Words(
    val part: MacroYearPart,
    val starts: String,
)

/**
 * The line, with each phase's words under its part of it, all of one size. Where a short phase has no room for its own (a small phone,
 * the larger text sizes) iOS cuts them; here they're a list under the line instead.
 */
@Composable
private fun Phases(parts: List<MacroYearPart>) {
    val strings = strings()
    val patterns = dayPatterns()
    val locale = textLocale()
    val now = stringResource(R.string.plan_now)
    val words =
        remember(parts, strings, patterns, locale) {
            parts.map { Words(it, PlanText.starts(it, strings, patterns, locale)) }
        }
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val name = bodyStyle().copy(fontWeight = FontWeight.SemiBold, color = Ink.text.resolve())
    val start = captionStyle().copy(color = Ink.text3.resolve())
    BoxWithConstraints(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}) {
        val width = with(density) { (maxWidth - PART_GAP * (parts.size - 1)).toPx() }
        val sizes =
            remember(words, width, density, measurer) {
                val all = parts.sumOf { it.weight }
                UnderTheLine(
                    words.map { it to (width * it.part.weight / all).toInt() },
                    now,
                    name,
                    start,
                    measurer,
                ).sizes()
            }
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(PART_GAP)) {
                for (part in words) {
                    Column(
                        Modifier.weight(part.part.weight.toFloat()),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Bar(part.part.now)
                        if (sizes != null) Under(part, sizes, now)
                    }
                }
            }
            if (sizes == null) for (part in words) InAList(part, name, start)
        }
    }
}

@Composable
private fun Bar(now: Boolean) =
    Box(
        Modifier
            .fillMaxWidth()
            .height(6.dp)
            .background((if (now) LocalAccent.current else Ink.track).resolve(), CircleShape),
    )

/** The sizes the words under the line are written in, and whether the phase now has room for its weeks as well as "Now". */
private data class Sizes(
    val name: TextStyle,
    val start: TextStyle,
    val saysWeeks: Boolean,
)

@Composable
private fun Under(
    words: Words,
    sizes: Sizes,
    now: String,
) = Column(verticalArrangement = Arrangement.spacedBy(1.dp)) {
    BasicText(words.part.label, style = if (words.part.now) sizes.name.copy(color = nowColor()) else sizes.name)
    BasicText(if (words.part.now && !sizes.saysWeeks) now else words.starts, style = sizes.start)
}

@Composable
private fun InAList(
    words: Words,
    name: TextStyle,
    start: TextStyle,
) = LineOrStack {
    BasicText(words.part.label, style = if (words.part.now) name.copy(color = nowColor()) else name)
    BasicText(words.starts, style = start)
}

@Composable
private fun nowColor() = Ink.words(LocalAccent.current).resolve()

/** Whether every phase's words fit the width in pixels their part of the line has, and how large. */
private class UnderTheLine(
    private val parts: List<Pair<Words, Int>>,
    private val now: String,
    private val name: TextStyle,
    private val start: TextStyle,
    private val measurer: TextMeasurer,
) {
    /** The largest that all of them fit in; null when none is. */
    fun sizes(): Sizes? {
        val names =
            shrinking(name, LEAST_NAME).firstOrNull { style ->
                parts.all { (words, room) -> fitsAName(words, room, style) }
            }
        val starts =
            shrinking(start, LEAST_START).firstOrNull { style ->
                parts.all { (words, room) -> fits(if (words.part.now) now else words.starts, room, style) }
            }
        if (names == null || starts == null) return null
        return Sizes(
            names,
            starts,
            saysWeeks =
                parts.all { (words, room) ->
                    !words.part.now ||
                        fits(words.starts, room, starts)
                },
        )
    }

    private fun shrinking(
        style: TextStyle,
        least: Float,
    ) = generateSequence(1f) { it - STEP }
        .takeWhile { it > least - STEP / 2 }
        .map { style.copy(fontSize = style.fontSize * it, lineHeight = style.lineHeight * it) }

    /** On two lines at the most, with no word broken. */
    private fun fitsAName(
        words: Words,
        room: Int,
        style: TextStyle,
    ): Boolean {
        val laidOut = measurer.measure(words.part.label, style, constraints = Constraints(maxWidth = room))
        return laidOut.lineCount <= NAME_LINES && laidOut.multiParagraph.minIntrinsicWidth <= room
    }

    private fun fits(
        words: String,
        room: Int,
        style: TextStyle,
    ) = measurer.measure(words, style, softWrap = false, maxLines = 1).size.width <= room
}
