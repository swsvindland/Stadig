package dev.svindland.stadig.lift.session

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.DropdownMenu
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTag
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.LocalIncreasedContrast
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.exercise.GuideDrawing
import dev.svindland.stadig.lift.shared.DockKind
import dev.svindland.stadig.lift.shared.ExerciseText
import dev.svindland.stadig.lift.shared.FocusView
import dev.svindland.stadig.lift.shared.LiveText
import dev.svindland.stadig.lift.shared.LiveView
import dev.svindland.stadig.lift.shared.LookView
import dev.svindland.stadig.lift.shared.NextExerciseView
import dev.svindland.stadig.lift.shared.OtherRow
import dev.svindland.stadig.lift.shared.RowState
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.lift.shared.SetRowView
import dev.svindland.stadig.lift.shared.WarmupsView
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * The page's scrolling content: the exercise in front of you, the next one and the whole session. Or another one opened from the
 * whole session with [onLook] (`LiveView.look`), with Do this now in place of what's next. [onExercise] opens an exercise's own page.
 */
@Composable
internal fun SessionBody(
    live: LiveView,
    send: (SessionRequest) -> Unit,
    onSwap: (String) -> Unit,
    onLook: (OtherRow) -> Unit,
    onExercise: ((String) -> Unit)?,
) {
    val resting = live.dock.kind == DockKind.Rest
    live.focus?.let { FocusedExercise(it, resting, live.look, send, onExercise) }
    live.next?.let { NextLine(it) }
    WholeSession(live, send, onSwap, onLook, onExercise)
    Spacer(Modifier.height(12.dp))
}

/** The exercise the page shows: what it is and how to do it today, then its sets. [look] is there when it isn't the one in front of you. */
@Composable
private fun FocusedExercise(
    focus: FocusView,
    resting: Boolean,
    look: LookView?,
    send: (SessionRequest) -> Unit,
    onExercise: ((String) -> Unit)?,
) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        // The drill's drawing, which Swift gives none of while resting: the dock is tall.
        val drawing = focus.howTo
        val still: (@Composable () -> Unit)? =
            if (drawing == null || onExercise == null) {
                null
            } else {
                { HowToStill(focus.name, drawing) { onExercise(focus.exerciseID) } }
            }
        BesideStill(still, Modifier.padding(horizontal = 4.dp).padding(top = if (resting) 2.dp else 8.dp)) {
            WhatItIs(focus, resting, inFront = look == null, it)
        }
        look?.doNow?.let {
            DoNowRow(
                it,
                onDoNow = { send(SessionRequest.of(SessionActions.DO_NOW, itemID = look.itemID)) },
                onRetake = { send(SessionRequest.of(SessionActions.RETAKE_TEST, itemID = look.itemID)) },
                modifier = Modifier.padding(horizontal = 4.dp),
            )
        }
        val conditioning = focus.conditioning
        val instructions = focus.instructions
        if (conditioning != null) {
            Conditioning(conditioning, focus, send)
        } else if (instructions != null) {
            HowItsDone(instructions)
        } else if (focus.sets.isNotEmpty() || focus.warmups != null) {
            SetList(focus, send)
        }
    }
}

/** Which exercise it is, and what to know of it today: its block, its name, what it's instead of and the advice. */
@Composable
private fun WhatItIs(
    focus: FocusView,
    resting: Boolean,
    inFront: Boolean,
    modifier: Modifier,
) {
    val strings = strings()
    // While resting the dock is tall: the name is smaller (the advice waits for the set, which Swift sends as none).
    Column(modifier, verticalArrangement = Arrangement.spacedBy(if (resting) 3.dp else 4.dp)) {
        Eyebrow(
            LiveText.eyebrow(focus, strings),
            modifier = Modifier.testTag("session.eyebrow"),
            // The accent is for the exercise in front of you.
            color = if (inFront) LocalAccent.current.resolve() else Ink.text3.resolve(),
        )
        BasicText(
            focus.name,
            modifier = Modifier.testTag("session.exerciseName").semantics { heading() },
            style =
                TextStyle(
                    fontSize = if (resting) 28.sp else 32.sp,
                    lineHeight = if (resting) 32.sp else 36.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = (-0.8).sp,
                    color = Ink.text.resolve(),
                ),
        )
        focus.insteadOf?.let {
            BasicText(
                stringResource(R.string.session_instead_of, it),
                modifier = Modifier.testTag("session.insteadOf"),
                style = TextStyle(fontSize = 12.sp, color = Ink.text2.resolve()),
            )
        }
        focus.supersetWarmup?.let {
            BasicText(
                it,
                modifier = Modifier.testTag("session.supersetWarmup"),
                style =
                    TextStyle(
                        fontSize = 15.sp,
                        lineHeight = 20.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Ink.text.resolve(),
                    ),
            )
        }
        focus.advice?.let {
            BasicText(it, style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()))
        }
    }
}

/** The exercise's name and advice with its [still] beside them, or under them where the text is large. */
@Composable
private fun BesideStill(
    still: (@Composable () -> Unit)?,
    modifier: Modifier,
    words: @Composable (Modifier) -> Unit,
) {
    if (still == null) {
        words(modifier)
    } else if (largeText()) {
        Column(modifier, verticalArrangement = Arrangement.spacedBy(10.dp)) {
            words(Modifier)
            still()
        }
    } else {
        Row(modifier, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            words(Modifier.weight(1f))
            still()
        }
    }
}

private val STILL = 72.dp
private val STILL_CORNER = RoundedCornerShape(18.dp)

/** One of the drawings that show how the drill [name] is done. A tap opens its page, with every step. */
@Composable
private fun HowToStill(
    name: String,
    drawing: String,
    onOpen: () -> Unit,
) {
    Box(
        Modifier
            .size(STILL)
            .testTag("session.howTo")
            .clip(STILL_CORNER)
            .background(Ink.surface.resolve())
            .clickable(role = Role.Button, onClick = onOpen)
            .spokenAs(ExerciseText.howTo(name, strings()))
            .padding(6.dp),
        contentAlignment = Alignment.Center,
    ) { GuideDrawing(drawing) }
}

/** A cardio piece's plan, and once it's logged what was done, to put right: it has no set list. */
@Composable
private fun Conditioning(
    plan: String,
    focus: FocusView,
    send: (SessionRequest) -> Unit,
) {
    Column(
        Modifier
            .fillMaxWidth()
            .inkCard()
            .padding(14.dp)
            .testTag("session.conditioning"),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        BasicText(
            plan,
            style =
                TextStyle(
                    fontSize = 17.sp,
                    fontWeight = FontWeight.SemiBold,
                    fontFeatureSettings = "tnum",
                    color = Ink.text.resolve(),
                ),
        )
        focus.conditioningDone?.let { done ->
            CardioDoneLine(
                done,
                onCorrect = { send(SessionRequest.of(SessionActions.EDIT_OPEN, itemID = focus.itemID)) },
            )
        }
    }
}

/** The current exercise's sets: the warm-ups folded into one line, the done ones quiet with their rating, the one in front of you marked Now. */
@Composable
private fun SetList(
    focus: FocusView,
    send: (SessionRequest) -> Unit,
) {
    Column(Modifier.fillMaxWidth().inkCard().padding(horizontal = 14.dp, vertical = 2.dp)) {
        focus.warmups?.let { WarmupLine(it) }
        focus.sets.forEachIndexed { index, row ->
            if (index > 0 || focus.warmups != null) Hairline()
            SetRow(row, focus.itemID, send)
        }
    }
}

@Composable
private fun Hairline() {
    Box(Modifier.fillMaxWidth().height(1.dp).background(Ink.hairline.resolve()))
}

/** Every warm-up in a line: "Warm-up · 40×5 · 60×3", ticked once they are done. */
@Composable
private fun WarmupLine(warmups: WarmupsView) {
    val strings = strings()
    val locale = numberLocale()
    val words = LiveText.warmups(warmups, strings, locale)
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 44.dp)
            .testTag("session.warmups")
            .semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        SetNumber("W", if (warmups.done) NumberState.Done else NumberState.Pending)
        BasicText(
            words,
            modifier = Modifier.weight(1f).padding(vertical = 6.dp),
            style = TextStyle(fontSize = 15.sp, fontFeatureSettings = "tnum", color = Ink.text2.resolve()),
        )
        if (warmups.done) Done()
    }
}

private enum class NumberState { Pending, Now, Done }

/** A set's number in its circle: filled with the accent for the one in front of you, an outline once done. It grows into a pill where the text is large. */
@Composable
private fun SetNumber(
    text: String,
    state: NumberState,
) {
    val accent = LocalAccent.current.resolve()
    val hairline = Ink.hairline.resolve()
    val raised = Ink.raised.resolve()
    val words =
        when (state) {
            NumberState.Now -> Ink.onAccent.resolve()
            NumberState.Done -> Ink.text3.resolve()
            NumberState.Pending -> Ink.text2.resolve()
        }
    Box(
        Modifier
            .sizeIn(minWidth = 30.dp, minHeight = 30.dp)
            .clip(CircleShape)
            .background(
                if (state ==
                    NumberState.Now
                ) {
                    accent
                } else if (state == NumberState.Pending) {
                    raised
                } else {
                    Color.Transparent
                },
            ).then(if (state == NumberState.Done) Modifier.border(1.5.dp, hairline, CircleShape) else Modifier)
            .padding(horizontal = 6.dp, vertical = 4.dp)
            // The row says its number in its own words; a reader doesn't read the pill too. Its tag is for the tests.
            .clearAndSetSemantics { testTag = "session.setNumber" },
        contentAlignment = Alignment.Center,
    ) {
        BasicText(
            text,
            style =
                TextStyle(
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Bold,
                    fontFeatureSettings = "tnum",
                    color = words,
                ),
        )
    }
}

/** A check mark in the good colour: this one's done. */
@Composable
private fun Done() {
    val done = stringResource(R.string.session_done)
    Tick(Ink.good.resolve(), Modifier.semantics { contentDescription = done })
}

/** A check mark, drawn. */
@Composable
internal fun Tick(
    color: Color,
    modifier: Modifier = Modifier,
) {
    Canvas(modifier.size(16.dp)) {
        val stroke = 2.2f.dp.toPx()
        val s = size.width
        drawLine(color, Offset(s * 0.1f, s * 0.55f), Offset(s * 0.38f, s * 0.82f), stroke, StrokeCap.Round)
        drawLine(color, Offset(s * 0.38f, s * 0.82f), Offset(s * 0.92f, s * 0.2f), stroke, StrokeCap.Round)
    }
}

/**
 * One set: its number, its value, and what it is now (a rating, Skipped, Now or a chip), beside the value or under it ([ValueLine]). A
 * logged set of strength opens for a correction.
 */
@Composable
private fun SetRow(
    row: SetRowView,
    itemId: String,
    send: (SessionRequest) -> Unit,
) {
    val strings = strings()
    val locale = numberLocale()
    val number =
        when {
            row.warmup -> "W${row.number}"
            row.fast -> "F${row.number}"
            else -> row.number.toString()
        }
    val state =
        when (row.state) {
            RowState.Logged, RowState.Skipped -> NumberState.Done
            RowState.Now, RowState.UpNext -> NumberState.Now
            RowState.Open -> NumberState.Pending
        }
    val hint = stringResource(R.string.session_edit_hint)
    val base =
        Modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
    // A set that can be corrected is a button, which opens the correction; the others are read, not pressed.
    val modifier =
        if (row.editable) {
            base
                .testTag("session.loggedSet")
                .clickable(role = Role.Button, onClickLabel = hint) {
                    send(SessionRequest.of(SessionActions.EDIT_OPEN, itemID = itemId, setID = row.setID))
                }
        } else {
            base.testTag("session.setRow")
        }
    val current = row.state == RowState.Now || row.state == RowState.UpNext
    Column(
        modifier.padding(vertical = 8.dp).semantics(mergeDescendants = true) {},
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        if (row.state == RowState.Skipped) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                SetNumber(number, state)
                BasicText(
                    stringResource(SharedR.string.live_other_skipped),
                    modifier = Modifier.weight(1f),
                    style = TextStyle(fontSize = 15.sp, color = Ink.text3.resolve()),
                )
            }
        } else {
            ValueLine(
                LiveText.setLineRuns(row.line, strings, locale),
                quiet = !current,
                gap = 12.dp,
                lead = { SetNumber(number, state) },
                under = 42.dp,
            ) { SetMark(row) }
        }
        // What the last rating changed: under the set it changed, during the rest as after it.
        row.note?.let {
            BasicText(
                it,
                modifier = Modifier.padding(start = 42.dp),
                style =
                    TextStyle(
                        fontSize = 12.sp,
                        lineHeight = 16.sp,
                        color = Ink.words(LocalAccent.current).resolve(),
                    ),
            )
        }
    }
}

/** What a set is now: the rating it was given, that it's the one up, or what there is to know of one to come. Nothing for one skipped. */
@Composable
private fun SetMark(row: SetRowView) {
    when (row.state) {
        RowState.Logged -> row.ratingLabel?.let { RatingMark(row.rating, it) }
        RowState.Skipped -> Unit
        RowState.Now -> Chip(stringResource(R.string.session_now), accent = true)
        RowState.UpNext -> Chip(stringResource(R.string.session_up_next), accent = true)
        RowState.Open -> row.chip?.let { Chip(LiveText.chip(it, strings()), accent = false) }
    }
}

/**
 * A set's value with what's said of it, its [mark], at the end of the line, as iOS has them. The mark goes under the value where the text
 * is large, and where the value beside it would have to be smaller than iOS makes it: a rep-out beside "As many as you can" on a narrow
 * phone. [lead] is what comes before both, and [under] how far in the mark starts when it's under.
 */
@Composable
internal fun ValueLine(
    runs: List<LiveText.Run>,
    quiet: Boolean,
    gap: Dp,
    modifier: Modifier = Modifier,
    lead: @Composable () -> Unit = {},
    under: Dp = 0.dp,
    mark: @Composable () -> Unit,
) {
    val large = largeText()
    val words = valueWords(runs, quiet)
    val measurer = rememberTextMeasurer()
    val figures: @Composable () -> Unit = { Value(runs, quiet) }
    Layout(contents = listOf(lead, figures, mark), modifier = modifier) { (leads, values, marks), constraints ->
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val before = leads.firstOrNull()?.measure(loose)
        val start = if (before == null) 0 else before.width + gap.roundToPx()
        val room = (constraints.maxWidth - start).coerceAtLeast(0)
        val beside = marks.firstOrNull()?.let { room - gap.roundToPx() - it.maxIntrinsicWidth(Constraints.Infinity) }
        val stacked = beside != null && (large || measurer.width(words, MIN_SCALE) > beside)
        val value = values.first().measure(loose.copy(maxWidth = if (stacked || beside == null) room else beside))
        val inset = under.roundToPx()
        val said =
            marks.firstOrNull()?.measure(
                if (stacked) loose.copy(maxWidth = (constraints.maxWidth - inset).coerceAtLeast(0)) else loose,
            )
        // One line is in the middle of a row that is taller, as a best set's is.
        val besides = if (stacked) 0 else maxOf(said?.height ?: 0, constraints.minHeight)
        val line = maxOf(before?.height ?: 0, value.height, besides)
        val below = line + UNDER_GAP.roundToPx()
        val height = if (stacked) below + (said?.height ?: 0) else line
        layout(constraints.maxWidth, height.coerceAtLeast(constraints.minHeight)) {
            before?.placeRelative(0, (line - before.height) / 2)
            value.placeRelative(start, (line - value.height) / 2)
            said?.let {
                if (stacked) {
                    it.placeRelative(inset, below)
                } else {
                    it.placeRelative(constraints.maxWidth - it.width, (line - it.height) / 2)
                }
            }
        }
    }
}

/**
 * A set's value as iOS's `SetValue` sets it: the figures 20 sp bold, the unit and the parts 13 sp semibold in the grey, on one line
 * that shrinks to 0.7, as iOS's. What still doesn't fit there, a drop set most of all, iOS cuts short; here it goes on to another line
 * at the next burst or drop, and where the text is large it does so before it shrinks. The words and where they split are
 * [LiveText.setLineRuns]'s.
 */
@Composable
internal fun Value(
    runs: List<LiveText.Run>,
    quiet: Boolean,
    modifier: Modifier = Modifier,
) {
    val words = valueWords(runs, quiet)
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val least = if (largeText()) 1f else MIN_SCALE
    BoxWithConstraints(modifier) {
        val room = constraints.maxWidth
        val fits = remember(words, density, least, room) { measurer.width(words, least) <= room }
        if (fits) {
            BasicText(
                words.whole,
                maxLines = 1,
                style = words.style,
                autoSize = TextAutoSize.StepBased(minFontSize = (FIGURE_SP * MIN_SCALE).sp, maxFontSize = FIGURE_SP.sp),
            )
        } else {
            BasicText(words.parts, style = remember(words, density, room) { measurer.sizedFor(words, room) })
        }
    }
}

/** A value's text: [whole] is for one line, and [parts] breaks only before a burst or a drop. */
private data class ValueWords(
    val whole: AnnotatedString,
    val parts: AnnotatedString,
    val style: TextStyle,
) {
    /** The small words are in em of the figure's size, so this shrinks both together. */
    fun at(scale: Float) = style.copy(fontSize = (FIGURE_SP * scale).sp)
}

@Composable
private fun valueWords(
    runs: List<LiveText.Run>,
    quiet: Boolean,
): ValueWords {
    val figure = (if (quiet) Ink.text2 else Ink.text).resolve()
    val small = Ink.text2.resolve()
    return remember(runs, figure, small) {
        fun words(text: (String) -> String) =
            buildAnnotatedString {
                for (run in runs) {
                    if (run.figure) {
                        append(text(run.text))
                    } else {
                        withStyle(
                            SpanStyle(fontSize = SMALL_EM.em, fontWeight = FontWeight.SemiBold, color = small),
                        ) { append(text(run.text)) }
                    }
                }
            }
        ValueWords(
            whole = words { it },
            parts = words { it.replace(WITHIN_A_PART, "\u00A0") },
            style =
                TextStyle(
                    fontSize = FIGURE_SP.sp,
                    fontWeight = FontWeight.Bold,
                    fontFeatureSettings = "tnum",
                    color = figure,
                ),
        )
    }
}

/** How wide the whole value is on one line at [scale]. */
private fun TextMeasurer.width(
    words: ValueWords,
    scale: Float,
): Int = measure(words.whole, words.at(scale), softWrap = false, maxLines = 1).size.width

/**
 * The size at which no part of the value is broken in [room] pixels, the full one if that will do. A smaller text isn't narrower by
 * exactly as much, so what the widths give is where to begin, and it's laid out to see.
 */
private fun TextMeasurer.sizedFor(
    words: ValueWords,
    room: Int,
): TextStyle {
    fun holds(style: TextStyle): Boolean {
        val laidOut = measure(words.parts, style, constraints = Constraints(maxWidth = room))
        return (1 until laidOut.lineCount).all { words.parts[laidOut.getLineStart(it) - 1] == ' ' }
    }
    if (holds(words.style)) return words.style
    var scale = (room / measure(words.parts, words.style).multiParagraph.minIntrinsicWidth).coerceIn(SMALLEST_SCALE, 1f)
    while (scale > SMALLEST_SCALE && !holds(words.at(scale))) scale -= SCALE_STEP
    return words.at(scale)
}

/** A space in a value that isn't the one before a burst ("+ 4") or a drop ("→ 40 × 7"), the only places where a line may end. */
private val WITHIN_A_PART = Regex(" (?![+→])")

private const val FIGURE_SP = 20f
private const val SMALL_EM = 13f / FIGURE_SP
private const val MIN_SCALE = 0.7f

/** Where looking for a size ends, for a row with next to no room: nothing a phone leaves a value comes near it. */
private const val SMALLEST_SCALE = 0.2f
private const val SCALE_STEP = 0.01f

/** Between a value and the mark under it. */
private val UNDER_GAP = 2.dp

/** A rating's dot and its label, which says it in words too: the dot is never the only mark. */
@Composable
private fun RatingMark(
    rating: String?,
    label: String,
) {
    val dot =
        when (rating) {
            "green" -> Ink.good
            "orange" -> Ink.ok
            "red" -> Ink.bad
            else -> Ink.text3
        }.resolve()
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Box(Modifier.size(10.dp).clip(CircleShape).background(dot))
        BasicText(label, style = TextStyle(fontSize = 12.sp, color = Ink.text2.resolve()))
    }
}

/** A small capsule: "Now", "As many as you can". */
@Composable
private fun Chip(
    text: String,
    accent: Boolean,
    modifier: Modifier = Modifier,
) {
    val fill = if (accent) LocalAccent.current.resolve().copy(alpha = 0.16f) else Ink.raised.resolve()
    Box(
        modifier
            .defaultMinSize(minHeight = 26.dp)
            .clip(CircleShape)
            .background(fill)
            .padding(horizontal = 10.dp, vertical = 3.dp),
        contentAlignment = Alignment.Center,
    ) {
        BasicText(
            text,
            style =
                TextStyle(
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = (if (accent) Ink.words(LocalAccent.current) else Ink.text2).resolve(),
                ),
        )
    }
}

/** The exercise after this one, with its figures. */
@Composable
private fun NextLine(next: NextExerciseView) {
    val strings = strings()
    val locale = numberLocale()
    Row(
        Modifier
            .fillMaxWidth()
            .padding(horizontal = 6.dp)
            .padding(top = 2.dp)
            .testTag("session.next")
            .semantics(mergeDescendants = true) {},
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.Top,
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Eyebrow(stringResource(R.string.session_next))
            BasicText(
                next.name,
                style = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
            )
        }
        BasicText(
            LiveText.itemLine(next, strings, locale),
            modifier = Modifier.weight(1f).padding(top = 2.dp),
            style =
                TextStyle(
                    fontSize = 12.sp,
                    lineHeight = 16.sp,
                    fontFeatureSettings = "tnum",
                    color = Ink.text2.resolve(),
                    textAlign = TextAlign.End,
                ),
        )
    }
}

/** Every exercise: a tap opens it on the page, its menu says what can be done to it. The plan's notes for the day head it. */
@Composable
private fun WholeSession(
    live: LiveView,
    send: (SessionRequest) -> Unit,
    onSwap: (String) -> Unit,
    onLook: (OtherRow) -> Unit,
    onExercise: ((String) -> Unit)?,
) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        WholeSessionTitle()
        if (live.notes.isNotEmpty()) {
            Column(
                Modifier
                    .padding(horizontal = 4.dp)
                    .testTag("session.notes")
                    .semantics(mergeDescendants = true) {},
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                for (note in live.notes) {
                    BasicText(
                        note,
                        style = TextStyle(fontSize = 13.sp, lineHeight = 18.sp, color = Ink.text2.resolve()),
                    )
                }
            }
        }
        Column(Modifier.fillMaxWidth().inkCard().padding(horizontal = 14.dp)) {
            live.others.forEachIndexed { index, row ->
                if (index > 0) Hairline()
                OtherExerciseRow(row, send, onSwap, onOpen = { onLook(row) }, onExercise = onExercise)
            }
        }
    }
}

/** The section's name, and what a tap on a row does; under the name at large text, where the two don't fit side by side. */
@Composable
private fun WholeSessionTitle() {
    val modifier = Modifier.fillMaxWidth().padding(horizontal = 4.dp).padding(top = 14.dp)
    val title: @Composable (Modifier) -> Unit = {
        Eyebrow(stringResource(R.string.session_whole), modifier = it.semantics { heading() })
    }
    val hint: @Composable () -> Unit = {
        BasicText(
            stringResource(R.string.session_whole_hint),
            style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()),
        )
    }
    if (largeText()) {
        Column(modifier, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            title(Modifier)
            hint()
        }
    } else {
        Row(modifier, verticalAlignment = Alignment.CenterVertically) {
            title(Modifier.weight(1f))
            hint()
        }
    }
}

/** How far a finished row steps back: 0.6, and 0.8 with Increase Contrast (iOS's `setBack`). */
private const val BACK = 0.6f
private const val INCREASED_BACK = 0.8f

/** The wash behind the row that shows in place of the current one: how strong, how far past the row's sides, and its corners. */
private const val WASH = 0.06f
private val WASH_BLEED = 8.dp
private val WASH_CORNER = 12.dp

/** A row of the whole session: its name, how far along and a mark for now or done, which open it ([onOpen]), and its menu. */
@Composable
private fun OtherExerciseRow(
    row: OtherRow,
    send: (SessionRequest) -> Unit,
    onSwap: (String) -> Unit,
    onOpen: () -> Unit,
    onExercise: ((String) -> Unit)?,
) {
    // A row that is over, finished or skipped, steps back unless it is the one that shows, as iOS's `setBack`: the engine's
    // two facts, which iOS's `isDone` is the either of.
    val over = (row.done || row.skipped) && !row.shown
    val contrast = LocalIncreasedContrast.current
    val wash = if (row.shown && !row.current) Ink.text.resolve().copy(alpha = WASH) else Color.Transparent
    Row(
        Modifier
            .fillMaxWidth()
            .drawBehind {
                val bleed = WASH_BLEED.toPx()
                drawRoundRect(
                    wash,
                    topLeft = Offset(-bleed, 0f),
                    size = Size(size.width + 2 * bleed, size.height),
                    cornerRadius = CornerRadius(WASH_CORNER.toPx()),
                )
            }.alpha(
                if (!over) {
                    1f
                } else if (contrast) {
                    INCREASED_BACK
                } else {
                    BACK
                },
            ),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        OpensExercise(row, onOpen, Modifier.weight(1f))
        // A row without a menu keeps its room, so the marks and the chevrons line up.
        if (onExercise != null || row.options.offersAnything()) {
            RowMenu(row, send, onSwap, onExercise)
        } else {
            Spacer(Modifier.width(ROW_MENU))
        }
    }
}

/** The part of a row that opens its exercise: the row's full height, and all of it but the menu. */
@Composable
private fun OpensExercise(
    row: OtherRow,
    onOpen: () -> Unit,
    modifier: Modifier,
) {
    val strings = strings()
    // Nothing further to open on the one that shows, so nothing is said of what a tap does.
    val hint =
        when {
            row.shown -> null
            row.current -> stringResource(R.string.session_look_back_hint)
            else -> stringResource(R.string.session_look_hint)
        }
    Row(
        modifier
            .heightIn(min = 52.dp)
            .testTag("session.exercise")
            .clickable(role = Role.Button, onClickLabel = hint, onClick = onOpen)
            .semantics { if (row.shown) selected = true },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Column(Modifier.weight(1f).padding(vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            BasicText(
                row.name,
                style =
                    TextStyle(
                        fontSize = 15.sp,
                        fontWeight = if (row.current) FontWeight.SemiBold else FontWeight.Normal,
                        color = Ink.text.resolve(),
                    ),
            )
            BasicText(
                LiveText.otherStatus(row, strings),
                style = TextStyle(fontSize = 12.sp, fontFeatureSettings = "tnum", color = Ink.text2.resolve()),
            )
        }
        if (row.current) {
            BasicText(
                stringResource(R.string.session_now),
                style =
                    TextStyle(
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Ink.words(LocalAccent.current).resolve(),
                    ),
            )
        } else if (row.done && !row.skipped) {
            Done()
        }
        // Its room stays on the one that shows, so the column lines up.
        Image(
            painterResource(DesignR.drawable.ic_chevron_right),
            contentDescription = null,
            colorFilter = ColorFilter.tint(Ink.text3.resolve()),
            modifier = Modifier.size(16.dp).alpha(if (row.shown) 0f else 1f),
        )
    }
}

/** A row's menu button: a fingertip across. */
private val ROW_MENU = 48.dp

/** An exercise row's menu. */
@Composable
private fun RowMenu(
    row: OtherRow,
    send: (SessionRequest) -> Unit,
    onSwap: (String) -> Unit,
    onExercise: ((String) -> Unit)?,
) {
    var open by remember { mutableStateOf(false) }
    val description = stringResource(R.string.session_item_options, row.name)
    Box {
        Box(
            Modifier
                .size(ROW_MENU)
                .testTag("session.itemOptions")
                .clickable(role = Role.Button) { open = true }
                .semantics { contentDescription = description },
            contentAlignment = Alignment.Center,
        ) {
            Image(
                painterResource(DesignR.drawable.ic_more),
                contentDescription = null,
                colorFilter = ColorFilter.tint(Ink.text2.resolve()),
                modifier = Modifier.size(24.dp),
            )
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            ItemMenuItems(row.options, row.itemID, skipWords = R.string.session_skip, send = send, onSwap = onSwap) {
                open = false
            }
            if (onExercise != null) {
                AboutItem {
                    open = false
                    onExercise(row.exerciseID)
                }
            }
        }
    }
}
