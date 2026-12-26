package dev.svindland.stadig.lift.session

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.numeralStyle
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.dayPatterns
import dev.svindland.stadig.lift.plan.RowCard
import dev.svindland.stadig.lift.progress.LinkRow
import dev.svindland.stadig.lift.shared.HistoryText
import dev.svindland.stadig.lift.shared.LessonTone
import dev.svindland.stadig.lift.shared.LessonView
import dev.svindland.stadig.lift.shared.StrengthMoveView
import dev.svindland.stadig.lift.shared.SummaryScreen
import dev.svindland.stadig.lift.shared.SummaryText
import dev.svindland.stadig.lift.shared.SummaryViewModel
import dev.svindland.stadig.lift.sources.SourcesLink
import dev.svindland.stadig.lift.shared.R as SharedR

/** The widest the summary gets: a column centred at this at every width, as the session's page (P80). */
private val MAX_CONTENT_WIDTH = 560.dp

private const val STAT_BASE_SP = 44
private const val MOVED_BASE_SP = 30

/**
 * What a finished session taught (iOS's `SessionSummaryView`): its minutes, sets and what was lifted in large numbers against the
 * plan and the last time, what moved, what it taught the app, and Done with what's next. Every number and sentence is Swift's,
 * worded by [SummaryText]. [onEverySet] opens the session in full, and [onDone] leaves it for Today.
 */
@Composable
fun SummaryPage(
    viewModel: SummaryViewModel,
    onDone: () -> Unit,
    modifier: Modifier = Modifier,
    onEverySet: () -> Unit = {},
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    Box(modifier.fillMaxSize().background(Ink.ground.resolve()), contentAlignment = Alignment.TopCenter) {
        Column(
            Modifier
                .safeDrawingPadding()
                .widthIn(max = MAX_CONTENT_WIDTH)
                .fillMaxSize()
                .testTag("summary.screen"),
        ) {
            Column(
                Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                val screen = state.screen
                if (screen != null) {
                    SummaryContent(screen, onEverySet)
                } else if (state.problem != null) {
                    Column(Modifier.padding(vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        BasicText(
                            stringResource(R.string.summary_problem),
                            style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
                        )
                        InkButton(
                            stringResource(SharedR.string.try_again),
                            enabled = true,
                            testTag = "summary.retry",
                            onClick = viewModel::retry,
                        )
                    }
                }
            }
            Footer(state.screen, onDone)
        }
    }
}

/** Done, and under it what's next. */
@Composable
private fun Footer(
    screen: SummaryScreen?,
    onDone: () -> Unit,
) {
    val strings = strings()
    val locale = textLocale()
    Column(
        Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 8.dp, bottom = 12.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        InkButton(stringResource(R.string.summary_done), enabled = true, testTag = "summary.done", onClick = onDone)
        screen?.nextName?.let {
            BasicText(
                SummaryText.next(it, screen.nextDay, strings, locale),
                modifier = Modifier.testTag("summary.next"),
                style = TextStyle(fontSize = 12.sp, color = Ink.text3.resolve(), textAlign = TextAlign.Center),
            )
        }
    }
}

@Composable
private fun SummaryContent(
    screen: SummaryScreen,
    onEverySet: () -> Unit,
) {
    val strings = strings()
    val locale = textLocale()
    Column(Modifier.padding(horizontal = 4.dp).padding(top = 10.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Eyebrow(
            SummaryText.eyebrow(screen.title, screen.day, strings, dayPatterns(), locale),
            modifier = Modifier.testTag("summary.eyebrow"),
            color = LocalAccent.current.resolve(),
        )
        BasicText(
            stringResource(R.string.summary_title),
            modifier = Modifier.testTag("summary.title").semantics { heading() },
            style =
                TextStyle(
                    fontSize = 32.sp,
                    lineHeight = 36.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = (-0.8).sp,
                    color = Ink.text.resolve(),
                ),
        )
    }
    Numbers(screen)
    if (screen.moved.isNotEmpty() || screen.strength != null) WhatMoved(screen)
    if (screen.lessons.isNotEmpty()) Lessons(screen.lessons)
    if (screen.everySet) {
        val caption = HistoryText.everySet(screen.sets, screen.exercises, strings)
        val title = stringResource(SharedR.string.summary_every_set)
        RowCard(title = null, rows = listOf { LinkRow(title, caption, "summary.sets", onEverySet) })
    }
}

/** Minutes, sets and what was lifted (or how much of the plan was done), each with a line on how it went. */
@Composable
private fun Numbers(screen: SummaryScreen) {
    val strings = strings()
    // Numbers keep the device's own format (P52), as the dock's do; only words use the text language.
    val locale = numberLocale()
    val minutes: @Composable (Modifier) -> Unit = {
        Stat(
            it,
            value = screen.minutes.toString(),
            unit = stringResource(R.string.summary_minutes_unit),
            caption = SummaryText.minutesLine(screen, strings),
            tag = "summary.minutes",
            captionTag = "summary.minutesLine",
        )
    }
    val sets: @Composable (Modifier) -> Unit = {
        Stat(
            it,
            value = screen.sets.toString(),
            unit = null,
            caption = SummaryText.setsLine(screen, strings),
            tag = "summary.setsNumber",
            captionTag = "summary.setsLine",
        )
    }
    val third: @Composable (Modifier) -> Unit = {
        val lifted = screen.lifted
        val rate = screen.disciplineRate
        if (lifted != null) {
            Stat(
                it,
                value = SummaryText.lifted(lifted, locale),
                unit = SummaryText.liftedUnit(lifted, strings),
                caption = SummaryText.liftedLine(screen.liftedChange, strings),
                tag = "summary.lifted",
                captionTag = "summary.liftedLine",
            )
        } else if (rate != null) {
            Stat(
                it,
                value = SummaryText.discipline(rate, locale),
                unit = null,
                caption = stringResource(SharedR.string.summary_on_plan),
                tag = "summary.discipline",
                captionTag = "summary.disciplineLine",
            )
        }
    }
    if (largeText()) {
        // The three over one another at large text, as iOS's accessibility sizes stack what is side by side.
        Column(
            Modifier.padding(horizontal = 4.dp).padding(top = 10.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            minutes(Modifier)
            sets(Modifier)
            third(Modifier)
        }
    } else {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 4.dp).padding(top = 10.dp, bottom = 4.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.Top,
        ) {
            minutes(Modifier.weight(1f))
            sets(Modifier.weight(1f))
            third(Modifier.weight(1f))
        }
    }
}

/** A numeral with its line under it, close, as iOS sets them. */
@Composable
private fun Stat(
    modifier: Modifier,
    value: String,
    unit: String?,
    caption: String,
    tag: String,
    captionTag: String,
) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(1.dp)) {
        Measure(value, unit, STAT_BASE_SP, FontWeight.ExtraBold, Modifier.testTag(tag))
        BasicText(
            caption,
            modifier = Modifier.testTag(captionTag),
            style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()),
        )
    }
}

/**
 * A number and its unit as one phrase ("70 kg"): the figure in the numeral's style, the unit small beside it. One line, shrinking
 * to half its size before it wraps.
 */
@Composable
internal fun Measure(
    value: String,
    unit: String?,
    base: Int,
    weight: FontWeight,
    modifier: Modifier = Modifier,
    color: Color = Ink.text.resolve(),
) {
    val style = numeralStyle(base.sp, weight).copy(color = color)
    val small = Ink.text2.resolve()
    val words =
        buildAnnotatedString {
            append(value)
            if (!unit.isNullOrEmpty()) {
                withStyle(
                    SpanStyle(
                        fontSize = maxOf(12f, base * UNIT_SHARE).sp,
                        fontWeight = FontWeight.SemiBold,
                        color = small,
                        letterSpacing = 0.sp,
                    ),
                ) {
                    append(" ")
                    append(unit)
                }
            }
        }
    BasicText(
        words,
        modifier = modifier,
        maxLines = 1,
        overflow = TextOverflow.Clip,
        style = style,
        autoSize = TextAutoSize.StepBased(minFontSize = style.fontSize / 2, maxFontSize = style.fontSize),
    )
}

/** The unit's size as a share of the figure's, as iOS's `Measure`. */
private const val UNIT_SHARE = 0.36f

/** What moved: each lift's estimate before and after, then Strength with its ruler. */
@Composable
private fun WhatMoved(screen: SummaryScreen) {
    val strings = strings()
    // Numbers keep the device's own format (P52), as the dock's do; only words use the text language.
    val locale = numberLocale()
    Column(
        Modifier
            .fillMaxWidth()
            .inkCard()
            .padding(16.dp)
            .testTag("summary.moved"),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Eyebrow(stringResource(R.string.summary_moved))
        screen.moved.forEachIndexed { index, best ->
            if (index > 0) Rule()
            MovedRow(
                title = best.name,
                caption = SummaryText.bestCaption(best, strings, locale),
                before = SummaryText.estimate(best.before, locale),
                after = SummaryText.estimate(best.after, locale),
                unit = SummaryText.unit(screen.unit, strings),
                tag = "summary.movedRow",
            )
        }
        screen.strength?.let { strength ->
            if (screen.moved.isNotEmpty()) Rule()
            MovedRow(
                title = stringResource(R.string.summary_strength),
                caption = SummaryText.strengthCaption(strength, strings),
                before = strength.before.toString(),
                after = strength.after.toString(),
                unit = null,
                tag = "summary.strength",
            )
            StrengthRuler(strength)
        }
        SourcesLink("summary")
    }
}

/** A thin line between the card's rows. */
@Composable
private fun Rule() {
    Box(Modifier.fillMaxWidth().height(1.dp).background(Ink.hairline.resolve()))
}

/**
 * The name with before and after beside it and what's behind them under both, so a lift's three-figure estimates don't squeeze
 * the line onto two; at large text the figures go under the name.
 */
@Composable
private fun MovedRow(
    title: String,
    caption: String,
    before: String,
    after: String,
    unit: String?,
    tag: String,
) {
    val strings = strings()
    val name: @Composable (Modifier) -> Unit = {
        BasicText(
            title,
            modifier = it,
            style = TextStyle(fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
        )
    }
    val figures: @Composable () -> Unit = {
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.Bottom) {
            BasicText(
                SummaryText.movedBefore(before, strings),
                style =
                    TextStyle(
                        fontSize = 20.sp,
                        fontWeight = FontWeight.Bold,
                        fontFeatureSettings = "tnum",
                        color = Ink.text3.resolve(),
                    ),
            )
            Measure(after, unit, MOVED_BASE_SP, FontWeight.Bold)
        }
    }
    Column(
        Modifier.fillMaxWidth().testTag(tag).semantics(mergeDescendants = true) {},
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        if (largeText()) {
            name(Modifier)
            figures()
        } else {
            Row(
                Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.Bottom,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                name(Modifier.weight(1f))
                figures()
            }
        }
        BasicText(caption, style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()))
    }
}

/** Strength between two levels: where it was in the accent, today's gain in green, the levels' names and today's gain under it. */
@Composable
private fun StrengthRuler(strength: StrengthMoveView) {
    val strings = strings()
    val label =
        TextStyle(
            fontSize = 10.sp,
            fontWeight = FontWeight.SemiBold,
            letterSpacing = 0.6.sp,
            color = Ink.text3.resolve(),
        )
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        GainRuler(
            strength.fromFraction.toFloat(),
            strength.toFraction.toFloat(),
            Modifier.testTag("summary.strengthRuler"),
        )
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            BasicText(SummaryText.score(strength.lowerName, strength.lowerScore, strings).uppercase(), style = label)
            BasicText(
                SummaryText.strengthGain(strength, strings).uppercase(),
                modifier = Modifier.testTag("summary.strengthGain"),
                style = label.copy(color = Ink.good.resolve()),
            )
            BasicText(SummaryText.score(strength.upperName, strength.upperScore, strings).uppercase(), style = label)
        }
    }
}

/** A score's gain on the ruler between two levels: where it was in the accent, today's gain in green (iOS's `GainRuler`). */
@Composable
private fun GainRuler(
    from: Float,
    to: Float,
    modifier: Modifier = Modifier,
) {
    val track = Ink.track.resolve()
    val good = Ink.good.resolve()
    val accent = LocalAccent.current.resolve()
    val tick = Ink.tick.resolve()
    Canvas(modifier.fillMaxWidth().height(14.dp).clearAndSetSemantics { }) {
        val radius = CornerRadius(4.dp.toPx())
        drawRoundRect(track, size = size, cornerRadius = radius)
        drawRoundRect(good, size = Size(maxOf(size.height * 0.5f, size.width * to), size.height), cornerRadius = radius)
        drawRoundRect(accent, size = Size(size.width * from, size.height), cornerRadius = radius)
        val stroke = 1.5f.dp.toPx()
        for (index in 1 until TICKS) {
            val x = Math.round(size.width * index / TICKS).toFloat()
            drawRect(tick, topLeft = Offset(x - stroke / 2, 0f), size = Size(stroke, size.height))
        }
    }
}

private const val TICKS = 10

/** What the session taught, a dot in the tone's colour with the lesson and, under it, why. */
@Composable
private fun Lessons(lessons: List<LessonView>) {
    Column(
        Modifier
            .fillMaxWidth()
            .inkCard()
            .padding(horizontal = 14.dp, vertical = 2.dp)
            .testTag("summary.lessons"),
    ) {
        lessons.forEachIndexed { index, lesson ->
            if (index > 0) Rule()
            Row(
                Modifier
                    .fillMaxWidth()
                    .heightIn(min = 52.dp)
                    .padding(vertical = 8.dp)
                    .testTag("summary.lesson")
                    .semantics(mergeDescendants = true) {},
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                // The dot is a mark, not a word: the lesson's title says it, and a screen reader skips the colour.
                Box(
                    Modifier
                        .size(8.dp)
                        .clip(CircleShape)
                        .background(lesson.tone.color())
                        .clearAndSetSemantics { },
                )
                Column(verticalArrangement = Arrangement.spacedBy(1.dp)) {
                    BasicText(
                        lesson.title,
                        style =
                            TextStyle(
                                fontSize = 16.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = Ink.text.resolve(),
                            ),
                    )
                    lesson.detail?.let {
                        BasicText(
                            it,
                            style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()),
                        )
                    }
                }
            }
        }
    }
}

/** The dot: green for a load going up or a weight found, amber held, red a miss, the accent rest. */
@Composable
private fun LessonTone.color(): Color =
    when (this) {
        LessonTone.Good -> Ink.good.resolve()
        LessonTone.Ok -> Ink.ok.resolve()
        LessonTone.Bad -> Ink.bad.resolve()
        LessonTone.Accent -> LocalAccent.current.resolve()
    }
