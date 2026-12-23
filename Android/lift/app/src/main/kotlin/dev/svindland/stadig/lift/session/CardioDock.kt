package dev.svindland.stadig.lift.session

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.InkStepper
import dev.svindland.stadig.design.InkStepperRow
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.STEPPER_BUTTON_WIDTH
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.CardioField
import dev.svindland.stadig.lift.shared.CardioFieldView
import dev.svindland.stadig.lift.shared.CardioStage
import dev.svindland.stadig.lift.shared.ConditioningView
import dev.svindland.stadig.lift.shared.LiveText
import dev.svindland.stadig.lift.shared.LoggerView
import dev.svindland.stadig.lift.shared.Rating
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest

private const val CARDIO_CLOCK_SP = 40
private const val CARDIO_RATING_HEIGHT = 56
private const val CARDIO_RATING_SP = 15
private const val CARDIO_RATING_SMALLEST_SP = 10
private val CARDIO_RATING_GAP = 8.dp
private val CARDIO_RATING_PADDING = 6.dp
private val CARDIO_RATING_DOT = 8.dp
private val CARDIO_RATING_DOT_GAP = 6.dp

/** The font scale from which a first time's note is left out. */
private const val DOUBLE_TEXT = 2f

/** What a cardio dock does with what's tapped: the requests it makes, each naming the set it was drawn from. */
private class CardioTaps(
    private val logger: LoggerView,
    private val send: (SessionRequest) -> Unit,
    private val onLogging: () -> Unit,
    refused: (String) -> Boolean,
    onTyped: (String) -> Unit,
) {
    val entry =
        CardioEntry("cardio", { refused(it.name) }, { onTyped(it.name) }) { action, field, step, text ->
            send(
                SessionRequest.of(
                    action,
                    itemID = logger.itemID,
                    setID = logger.setID,
                    step = step,
                    text = text,
                    field = field,
                ),
            )
        }

    fun tap(action: String) = send(SessionRequest.of(action, itemID = logger.itemID, setID = logger.setID))

    fun rate(rating: Rating) {
        onLogging()
        send(
            SessionRequest.of(
                SessionActions.CARDIO_RATE,
                itemID = logger.itemID,
                setID = logger.setID,
                rating = rating.raw,
            ),
        )
    }

    fun logHowFar() {
        onLogging()
        tap(SessionActions.CARDIO_LOG)
    }
}

/**
 * Where a cardio piece's numbers go, in the dock and in a correction alike: [screen] is what their tags begin with, as iOS's
 * identifiers do, [request] sends a number stepped or typed for what the page is about, [refused] says whether what was typed into a
 * field was refused, which makes it the [refusedStepper], and [onTyped] is told which one is being typed into.
 */
internal class CardioEntry(
    private val screen: String,
    val refused: (CardioField) -> Boolean,
    private val onTyped: (CardioField) -> Unit = {},
    val refusedStepper: BringIntoViewRequester? = null,
    private val request: (action: String, field: CardioField, step: Int?, text: String?) -> Unit,
) {
    fun tag(field: CardioField) =
        when (field) {
            CardioField.Intensity -> "$screen.intensity"
            CardioField.Amount -> "$screen.amount"
            CardioField.Setting -> "$screen.setting"
            CardioField.Minutes -> "$screen.time"
        }

    fun step(
        field: CardioField,
        by: Int,
    ) = request(SessionActions.CARDIO_STEP, field, by, null)

    fun type(
        field: CardioField,
        text: String,
    ) {
        onTyped(field)
        request(SessionActions.CARDIO_TYPE, field, null, text)
    }
}

/**
 * A cardio piece, at the stage Swift says it's at: what it asks for and its clock, then the numbers it came to and how it went,
 * and how far they got where they didn't finish. Every number, range and sentence is Swift's, and so is what a tap leads to;
 * this lays them out as iOS's `CardioControls` does. There is no heart rate line (P57). [refused] says whether what was last
 * typed into a field (by its tag) was refused, and [onTyped] is told which one is being typed into.
 */
@Composable
internal fun CardioDock(
    cardio: ConditioningView,
    logger: LoggerView,
    send: (SessionRequest) -> Unit,
    onLogging: () -> Unit,
    refused: (String) -> Boolean,
    onTyped: (String) -> Unit,
) {
    val taps = CardioTaps(logger, send, onLogging, refused, onTyped)
    when (cardio.stage) {
        CardioStage.Ready -> Ready(cardio, taps)
        CardioStage.Running -> Running(cardio, logger.timerStartedMillis, taps)
        CardioStage.Confirming -> Confirming(cardio, taps)
        CardioStage.HowFar -> HowFar(cardio, taps)
    }
}

/**
 * "Level 8 until 120 floors · about 15 min", and the first time on a machine what to read off it at the end. That is left out at
 * double text, where it would push Start and Done towards the screen's edge, as iOS leaves it out at its largest sizes.
 */
@Composable
private fun Asked(cardio: ConditioningView) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        BasicText(
            cardio.summary,
            modifier = Modifier.testTag("cardio.target"),
            style =
                TextStyle(
                    fontSize = 16.sp,
                    lineHeight = 21.sp,
                    fontWeight = FontWeight.SemiBold,
                    fontFeatureSettings = "tnum",
                    color = Ink.text.resolve(),
                ),
        )
        cardio.noteForTheEnd?.takeIf { LocalDensity.current.fontScale < DOUBLE_TEXT }?.let {
            BasicText(
                it,
                modifier = Modifier.testTag("cardio.note"),
                style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()),
            )
        }
    }
}

@Composable
private fun Ready(
    cardio: ConditioningView,
    taps: CardioTaps,
) {
    val start: @Composable (Modifier) -> Unit = {
        InkButton(
            stringResource(R.string.logger_start),
            enabled = true,
            testTag = "logger.startTimer",
            onClick = { taps.tap(SessionActions.CONDITIONING_START) },
            modifier = it,
        )
    }
    val done: @Composable (Modifier) -> Unit = {
        InkSecondaryButton(
            stringResource(R.string.logger_done),
            testTag = "logger.done",
            onClick = { taps.tap(SessionActions.CONDITIONING_DONE) },
            modifier = it,
        )
    }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Asked(cardio)
        if (largeText()) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                start(Modifier)
                done(Modifier)
            }
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                start(Modifier.weight(1f))
                done(Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun Running(
    cardio: ConditioningView,
    startedMillis: Long?,
    taps: CardioTaps,
) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Asked(cardio)
        if (startedMillis != null) {
            val now by tickingNow(alignedTo = startedMillis)
            val clock = LiveText.elapsed(secondsSince(startedMillis, now))
            val spoken = stringResource(R.string.logger_timer_elapsed)
            NumeralText(
                clock,
                base = CARDIO_CLOCK_SP.sp,
                weight = FontWeight.ExtraBold,
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .testTag("logger.timer")
                        .semantics { contentDescription = "$spoken $clock" },
            )
        }
        InkButton(
            stringResource(R.string.logger_done),
            enabled = true,
            testTag = "logger.done",
            onClick = { taps.tap(SessionActions.CONDITIONING_DONE) },
        )
    }
}

/** The numbers to put right, then how it went. At large text they come first, and the way back to the clock after them. */
@Composable
private fun Confirming(
    cardio: ConditioningView,
    taps: CardioTaps,
) {
    val keepGoing: @Composable () -> Unit = {
        if (cardio.offersKeepGoing) KeepGoing { taps.tap(SessionActions.CARDIO_KEEP_GOING) }
    }
    val missing: @Composable () -> Unit = {
        cardio.missingNumbers?.let {
            BasicText(
                it,
                modifier = Modifier.testTag("cardio.needsNumbers"),
                style =
                    TextStyle(
                        fontSize = 15.sp,
                        lineHeight = 20.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Ink.text.resolve(),
                    ),
            )
        }
    }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        if (largeText()) {
            Eyebrow(stringResource(R.string.cardio_how_did_it_go))
            CardioFields(cardio.fields, taps.entry)
            missing()
            keepGoing()
        } else {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Eyebrow(stringResource(R.string.cardio_how_did_it_go), modifier = Modifier.weight(1f))
                keepGoing()
            }
            missing()
            CardioFields(cardio.fields, taps.entry)
        }
        // Just right is the accent as a set's is, but not while there's a number to read first.
        CardioRatings(filled = if (cardio.needsNumbers) null else Rating.JustRight, onRate = taps::rate)
    }
}

/** The way back from a Done pressed by mistake, quiet beside the question it's no answer to. */
@Composable
private fun KeepGoing(onClick: () -> Unit) {
    val label = stringResource(R.string.cardio_keep_going)
    val hint = stringResource(R.string.cardio_keep_going_hint)
    Box(
        Modifier
            .heightIn(min = 48.dp)
            .testTag("cardio.keepGoing")
            // What it does is the action's to say: "double tap to go back to the clock".
            .clickable(role = Role.Button, onClickLabel = hint, onClick = onClick)
            .semantics { contentDescription = label }
            .padding(horizontal = 4.dp),
        contentAlignment = Alignment.Center,
    ) {
        BasicText(
            label,
            style = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Ink.text2.resolve()),
        )
    }
}

/** "How far did you get?": the amount alone, and the way back for a rating tapped by mistake. */
@Composable
private fun HowFar(
    cardio: ConditioningView,
    taps: CardioTaps,
) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Eyebrow(stringResource(R.string.cardio_how_far))
        CardioFields(cardio.fields, taps.entry)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            InkSecondaryButton(
                stringResource(R.string.cardio_back),
                testTag = "cardio.back",
                onClick = { taps.tap(SessionActions.CARDIO_BACK) },
                modifier = Modifier.weight(1f),
                description = stringResource(R.string.cardio_back_spoken),
            )
            InkButton(
                stringResource(R.string.cardio_log),
                enabled = true,
                testTag = "cardio.logHowFar",
                onClick = taps::logHowFar,
                modifier = Modifier.weight(2f),
            )
        }
    }
}

/**
 * How hard and how much, large and side by side where there's the room for both; then the incline or the easy part and the time,
 * which mostly stay as they are, a quieter row each.
 */
@Composable
internal fun CardioFields(
    fields: List<CardioFieldView>,
    entry: CardioEntry,
) {
    val (main, quiet) = fields.partition { it.field == CardioField.Intensity || it.field == CardioField.Amount }
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        BoxWithConstraints(Modifier.fillMaxWidth()) {
            if (main.size > 1 && !largeText() && maxWidth >= SIDE_BY_SIDE_MIN_WIDTH) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (field in main) MainField(field, entry, narrow = true, Modifier.weight(1f))
                }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (field in main) MainField(field, entry, narrow = false, Modifier)
                }
            }
        }
        for (field in quiet) {
            InkStepperRow(
                value = field.number,
                label = field.label,
                onMinus = { entry.step(field.field, by = -1) },
                onPlus = { entry.step(field.field, by = 1) },
                onEntry = { entry.type(field.field, it) },
                tag = entry.tag(field.field),
                modifier = Modifier.refusedStepper(entry.refusedStepper, entry.refused(field.field)),
                entry = field.typedText,
                error = field.accepts.takeIf { entry.refused(field.field) },
                unit = field.symbol.takeUnless { field.blank || field.labelSaysUnit },
                spoken = LiveText.cardioSpoken(field, strings()),
                stacked = largeText(),
            )
        }
    }
}

/** One of the two that say how it went, outlined in the accent until it's filled in. [narrow] is half the dock: its unit goes after its name. */
@Composable
private fun MainField(
    field: CardioFieldView,
    entry: CardioEntry,
    narrow: Boolean,
    modifier: Modifier,
) {
    InkStepper(
        value = field.number,
        label = field.label,
        onMinus = { entry.step(field.field, by = -1) },
        onPlus = { entry.step(field.field, by = 1) },
        onEntry = { entry.type(field.field, it) },
        tag = entry.tag(field.field),
        modifier = modifier.refusedStepper(entry.refusedStepper, entry.refused(field.field)),
        entry = field.typedText,
        error = field.accepts.takeIf { entry.refused(field.field) },
        buttonWidth = if (narrow) SIDE_BY_SIDE_BUTTON_WIDTH else STEPPER_BUTTON_WIDTH,
        unit = field.symbol.takeUnless { field.labelSaysUnit || (field.blank && !narrow) },
        unitWithLabel = narrow,
        spoken = LiveText.cardioSpoken(field, strings()),
        outlined = field.blank,
    )
}

/**
 * Easy, Just right and Didn't finish: three across, or one under another at large text and wherever three would cut a word short.
 * At normal text the words may shrink a little to stay side by side. Someone who has asked for larger text isn't shown it smaller
 * than normal for that. [filled] is in the accent: the usual one, or with [chosen] the answer given.
 */
@Composable
internal fun CardioRatings(
    filled: Rating?,
    onRate: (Rating) -> Unit,
    chosen: Boolean = false,
    screen: String = "cardio",
) {
    val ratings = listOf(Rating.Easy, Rating.JustRight, Rating.Missed)
    val density = LocalDensity.current
    val smallest =
        if (density.fontScale > 1f) with(density) { CARDIO_RATING_SP.dp.toSp() } else CARDIO_RATING_SMALLEST_SP.sp
    val measurer = rememberTextMeasurer()
    val words = ratings.map { stringResource(it.label()) }
    val widest = words.maxOf { measurer.measure(it, ratingStyle(smallest), maxLines = 1).size.width }
    val each: @Composable (Rating, Modifier) -> Unit = { rating, modifier ->
        val answer = if (chosen) modifier.semantics { selected = rating == filled } else modifier
        CardioRating(rating, rating == filled, smallest, screen, onRate, answer)
    }
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val across = (maxWidth - CARDIO_RATING_GAP * (ratings.size - 1)) / ratings.size
        val room = across - CARDIO_RATING_PADDING * 2 - CARDIO_RATING_DOT - CARDIO_RATING_DOT_GAP
        if (largeText() || with(density) { widest.toDp() } > room) {
            Column(verticalArrangement = Arrangement.spacedBy(CARDIO_RATING_GAP)) {
                for (rating in ratings) each(rating, Modifier.fillMaxWidth())
            }
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(CARDIO_RATING_GAP)) {
                for (rating in ratings) each(rating, Modifier.weight(1f))
            }
        }
    }
}

private fun Rating.label() =
    when (this) {
        Rating.Easy -> R.string.cardio_easy
        Rating.JustRight -> R.string.cardio_just_right
        Rating.Missed -> R.string.cardio_didnt_finish
    }

private fun ratingStyle(size: TextUnit) = TextStyle(fontSize = size, fontWeight = FontWeight.SemiBold)

@Composable
private fun CardioRating(
    rating: Rating,
    filled: Boolean,
    smallest: TextUnit,
    screen: String,
    onRate: (Rating) -> Unit,
    modifier: Modifier,
) {
    val dot =
        when (rating) {
            Rating.Easy -> Ink.good
            Rating.JustRight -> Ink.ok
            Rating.Missed -> Ink.bad
        }.resolve()
    val tag =
        when (rating) {
            Rating.Easy -> "$screen.ratingEasy"
            Rating.JustRight -> "$screen.ratingJustRight"
            Rating.Missed -> "$screen.ratingMissed"
        }
    Row(
        modifier
            .heightIn(min = CARDIO_RATING_HEIGHT.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(if (filled) LocalAccent.current.resolve() else Ink.raised.resolve())
            .testTag(tag)
            .clickable(role = Role.Button) { onRate(rating) }
            .padding(horizontal = CARDIO_RATING_PADDING, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(CARDIO_RATING_DOT_GAP, Alignment.CenterHorizontally),
    ) {
        if (!filled) Box(Modifier.size(CARDIO_RATING_DOT).clip(CircleShape).background(dot))
        // Whole words: three across leave no room to break "Didn't finish" in two.
        BasicText(
            stringResource(rating.label()),
            maxLines = 1,
            style = ratingStyle(CARDIO_RATING_SP.sp).copy(color = (if (filled) Ink.onAccent else Ink.text).resolve()),
            autoSize = TextAutoSize.StepBased(minFontSize = smallest, maxFontSize = CARDIO_RATING_SP.sp),
        )
    }
}
