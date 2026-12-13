package dev.svindland.stadig.lift.session

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.InkStepper
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.LocalIncreasedContrast
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.Controls
import dev.svindland.stadig.lift.shared.LiveText
import dev.svindland.stadig.lift.shared.LoadTitle
import dev.svindland.stadig.lift.shared.LoggerView
import dev.svindland.stadig.lift.shared.Rating
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.lift.shared.SetKind
import dev.svindland.stadig.lift.shared.detailRes
import dev.svindland.stadig.lift.shared.formatLoadNumber
import dev.svindland.stadig.lift.shared.labelRes
import dev.svindland.stadig.lift.shared.line
import dev.svindland.stadig.lift.shared.shortDetailRes
import dev.svindland.stadig.lift.shared.R as SharedR

private const val RATING_HEIGHT = 84
private const val CLOCK_SP = 40

/**
 * The set in front of you: its header, then the controls its kind takes (strength, timed, conditioning or the sauna). Every
 * number is Swift's and every request names the set it was drawn from, so one about a set that is no longer in front changes
 * nothing. [onLogging] is told when a tap logs the set, so the dock can announce it.
 */
@Composable
internal fun SetLogger(
    logger: LoggerView,
    typedInvalid: Boolean,
    send: (SessionRequest) -> Unit,
    onLogging: () -> Unit,
) {
    // Which field was last typed into: a refusal is said under that one, and a set of its own starts with none.
    key(logger.setID) {
        var typed by rememberSaveable { mutableStateOf<String?>(null) }
        Column(Modifier.testTag("logger.panel"), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            LoggerHeader(logger)
            when (logger.controls) {
                Controls.Strength -> {
                    StrengthControls(
                        logger,
                        send,
                        onLogging,
                        refused = { field -> typedInvalid && typed == field },
                        onTyped = { typed = it },
                    )
                }

                Controls.Timed -> {
                    TimedControls(logger, send, onLogging)
                }

                Controls.Conditioning -> {
                    ConditioningControls(logger, send, onLogging)
                }

                Controls.Heat -> {
                    logger.heat?.let { heat ->
                        HeatDock(
                            heat,
                            logger,
                            send,
                            onLogging,
                            refused = typedInvalid && typed == "heat",
                            onTyped = { typed = "heat" },
                        )
                    }
                }
            }
        }
    }
}

/** Which set it is, and what it was last time; the plates under the set at large text, beside it otherwise. */
@Composable
private fun LoggerHeader(logger: LoggerView) {
    val strings = strings()
    val locale = LocalConfiguration.current.locales[0]
    val words = LiveText.header(logger.header, strings, locale)
    val plates = LiveText.plates(logger.platesPerSide, logger.plateUnit, strings, locale)
    val platesText: @Composable () -> Unit = {
        plates?.let {
            BasicText(
                it,
                modifier = Modifier.testTag("logger.plates"),
                maxLines = 1,
                style = TextStyle(fontSize = 12.sp, fontFeatureSettings = "tnum", color = Ink.text2.resolve()),
            )
        }
    }
    if (largeText()) {
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Eyebrow(words, modifier = Modifier.testTag("logger.header"))
            platesText()
        }
    } else {
        Row(
            Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.Top,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Eyebrow(words, modifier = Modifier.weight(1f).testTag("logger.header"))
            platesText()
        }
    }
}

private fun about(
    logger: LoggerView,
    action: String,
    step: Int? = null,
    text: String? = null,
    rating: String? = null,
    reps: Int? = null,
    draft: Boolean = false,
) = SessionRequest.of(
    action,
    itemID = logger.itemID,
    setID = logger.setID,
    step = step,
    text = text,
    rating = rating,
    reps = reps,
    draft = if (draft) SessionActions.DRAFT_DOCK else null,
)

/** The load and the reps, the parts of a styled set, and what logs the set: Done, "Log N reps" or how it felt. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun StrengthControls(
    logger: LoggerView,
    send: (SessionRequest) -> Unit,
    onLogging: () -> Unit,
    refused: (String) -> Boolean,
    onTyped: (String) -> Unit,
) {
    val strings = strings()
    val locale = LocalConfiguration.current.locales[0]
    var askMissed by rememberSaveable { mutableStateOf(false) }
    val refusal = stringResource(R.string.logger_refused)

    fun log(rating: Rating?) {
        onLogging()
        send(about(logger, SessionActions.LOG, rating = rating?.raw))
    }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        logger.load?.let { load ->
            InkStepper(
                value = load.line(locale, strings).orEmpty(),
                label = LiveText.loadTitle(logger.loadTitle ?: LoadTitle.Weight, strings),
                onMinus = { send(about(logger, SessionActions.LOAD, step = -1, draft = true)) },
                onPlus = { send(about(logger, SessionActions.LOAD, step = 1, draft = true)) },
                onEntry = {
                    onTyped("load")
                    send(about(logger, SessionActions.TYPE_LOAD, text = it, draft = true))
                },
                tag = "logger.load",
                entry = load.amount?.let { formatLoadNumber(it, locale) }.orEmpty(),
                error = if (refused("load")) refusal else null,
            )
        }
        InkStepper(
            value = logger.reps.toString(),
            label =
                stringResource(
                    if (logger.kind ==
                        SetKind.RepOut
                    ) {
                        R.string.logger_reps_done
                    } else {
                        R.string.logger_reps
                    },
                ),
            onMinus = { send(about(logger, SessionActions.REPS, step = -1, draft = true)) },
            onPlus = { send(about(logger, SessionActions.REPS, step = 1, draft = true)) },
            onEntry = {
                onTyped("reps")
                send(about(logger, SessionActions.TYPE_REPS, text = it, draft = true))
            },
            tag = "logger.reps",
            error = if (refused("reps")) refusal else null,
        )
        logger.parts?.let { parts ->
            SetPartsRow(
                parts,
                logger,
                send,
                typedInvalid = refused("part"),
                onTyped = { onTyped("part") },
            )
        }
        when (logger.kind) {
            SetKind.Warmup -> {
                InkButton(
                    stringResource(R.string.logger_done),
                    enabled = true,
                    testTag = "logger.done",
                    onClick = { log(null) },
                )
            }

            SetKind.RepOut -> {
                InkButton(
                    LiveText.logRepOut(logger.reps, strings),
                    enabled = true,
                    testTag = "logger.logRepOut",
                    onClick = { log(null) },
                )
            }

            SetKind.Rated -> {
                // Left out at large text, where the dock already fills most of the screen.
                if (!largeText()) {
                    BasicText(
                        stringResource(if (logger.styled) R.string.rating_prompt_styled else R.string.rating_prompt),
                        modifier = Modifier.fillMaxWidth().testTag("logger.prompt"),
                        style =
                            TextStyle(
                                fontSize = 12.sp,
                                lineHeight = 16.sp,
                                color = Ink.text2.resolve(),
                                textAlign = TextAlign.Center,
                            ),
                    )
                }
                RatingButtons { rating ->
                    if (rating == Rating.Missed && logger.missedOpensSheet) askMissed = true else log(rating)
                }
            }
        }
    }
    if (askMissed) {
        MissedSheet(
            choices = logger.missed,
            onDismiss = { askMissed = false },
            onPick = { reps ->
                askMissed = false
                onLogging()
                send(about(logger, SessionActions.LOG, rating = Rating.Missed.raw, reps = reps))
            },
        )
    }
}

/** "How many did you get?": the reps a missed set got, in a bottom sheet, as iOS asks it in a dialog. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun MissedSheet(
    choices: List<Int>,
    onDismiss: () -> Unit,
    onPick: (Int) -> Unit,
) {
    val strings = strings()
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        // Its few rows show whole at once, as the dialog's did: not half the screen to drag up.
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = Ink.surface.resolve(),
    ) {
        Column(
            Modifier
                .testTag("logger.missedSheet")
                .verticalScroll(rememberScrollState())
                .navigationBarsPadding()
                .padding(horizontal = 20.dp)
                .padding(bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            BasicText(
                stringResource(R.string.logger_missed_title),
                modifier = Modifier.padding(bottom = 4.dp).semantics { heading() },
                style = TextStyle(fontSize = 20.sp, fontWeight = FontWeight.Bold, color = Ink.text.resolve()),
            )
            for (reps in choices) {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .heightIn(min = 52.dp)
                        .testTag("logger.missed.$reps")
                        .clickable(role = Role.Button) { onPick(reps) },
                    contentAlignment = Alignment.CenterStart,
                ) {
                    BasicText(
                        LiveText.missedReps(reps, strings),
                        style =
                            TextStyle(
                                fontSize = 17.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = Ink.text.resolve(),
                            ),
                    )
                }
            }
            BasicText(
                stringResource(R.string.logger_missed_message),
                modifier = Modifier.padding(top = 8.dp),
                style = TextStyle(fontSize = 13.sp, lineHeight = 17.sp, color = Ink.text2.resolve()),
            )
        }
    }
}

/**
 * Easy, Just right and Missed: a dot in the rating's colour and its word, with how it felt under it; Just right is the filled
 * accent. At large text Just right goes across the dock and the other two under it, and only the word is shown (a screen reader
 * still reads how it felt).
 */
@Composable
private fun RatingButtons(onRate: (Rating) -> Unit) {
    if (largeText()) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            RatingButton(Rating.JustRight, onRate, Modifier.fillMaxWidth())
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                RatingButton(Rating.Easy, onRate, Modifier.weight(1f))
                RatingButton(Rating.Missed, onRate, Modifier.weight(1f))
            }
        }
    } else {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (rating in Rating.entries) RatingButton(rating, onRate, Modifier.weight(1f))
        }
    }
}

@Composable
private fun RatingButton(
    rating: Rating,
    onRate: (Rating) -> Unit,
    modifier: Modifier,
) {
    val strings = strings()
    val filled = rating == Rating.JustRight
    val label = strings.get(rating.labelRes())
    val spoken = strings.get(SharedR.string.rating_spoken, label, strings.get(rating.detailRes()))
    val dot =
        when (rating) {
            Rating.Easy -> Ink.good
            Rating.JustRight -> Ink.ok
            Rating.Missed -> Ink.bad
        }.resolve()
    val on = if (filled) Ink.onAccent.resolve() else Ink.text.resolve()
    val tag =
        when (rating) {
            Rating.Easy -> "logger.ratingGreen"
            Rating.JustRight -> "logger.ratingOrange"
            Rating.Missed -> "logger.ratingRed"
        }
    // Over the accent the small words keep their strength where the grey would sink into it.
    val detail =
        if (filled) {
            Ink.onAccent.resolve().copy(
                alpha = if (LocalIncreasedContrast.current) 1f else 0.85f,
            )
        } else {
            Ink.text2.resolve()
        }
    Column(
        modifier
            .heightIn(min = RATING_HEIGHT.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(if (filled) LocalAccent.current.resolve() else Ink.raised.resolve())
            .testTag(tag)
            .clickable(role = Role.Button) { onRate(rating) }
            .semantics { contentDescription = spoken }
            .padding(horizontal = 6.dp, vertical = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            if (!filled) Box(Modifier.size(8.dp).clip(CircleShape).background(dot))
            // Whole words: three across leave no room to break "Missed" in two.
            BasicText(
                label,
                maxLines = 1,
                style = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = on),
                autoSize = TextAutoSize.StepBased(minFontSize = 10.sp, maxFontSize = 17.sp),
            )
        }
        if (!largeText()) {
            BasicText(
                strings.get(rating.shortDetailRes()),
                maxLines = 2,
                style = TextStyle(fontSize = 12.sp, color = detail, textAlign = TextAlign.Center),
            )
        }
    }
}

/**
 * A timed set: Start with its length, then a countdown from Swift's start and Done; or, with no clock (a hold, a drill), its reps
 * and Done. The countdown only counts, and stops at 0:00: Done logs what Swift measured.
 */
@Composable
private fun TimedControls(
    logger: LoggerView,
    send: (SessionRequest) -> Unit,
    onLogging: () -> Unit,
) {
    val strings = strings()
    val seconds = logger.seconds
    val started = logger.timerStartedMillis
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        if (seconds != null) {
            if (started != null) {
                val end = started + seconds * MILLIS
                val now by tickingNow(alignedTo = started, until = end)
                val clock = LiveText.clock(secondsLeft(end, now))
                val spokenLeft = stringResource(R.string.logger_timer_left)
                NumeralText(
                    clock,
                    base = CLOCK_SP.sp,
                    weight = FontWeight.ExtraBold,
                    modifier =
                        Modifier
                            .fillMaxWidth()
                            .testTag("logger.timer")
                            .semantics { contentDescription = "$spokenLeft $clock" },
                )
            } else {
                InkSecondaryButton(
                    LiveText.startTimer(seconds, strings),
                    testTag = "logger.startTimer",
                    onClick = { send(about(logger, SessionActions.START_TIMER)) },
                )
            }
        } else {
            RunsText(
                LiveText.holdReps(logger.reps, logger.unilateral, strings),
                figureSp = 30f,
                modifier = Modifier.testTag("logger.hold"),
            )
        }
        InkButton(
            stringResource(R.string.logger_done),
            enabled = true,
            testTag = "logger.done",
            onClick = {
                onLogging()
                send(about(logger, SessionActions.LOG_TIMED))
            },
        )
    }
}

private const val MILLIS = 1_000L

/** A conditioning exercise: its plan, Start, a count-up from Swift's start, and Done. There is no heart rate line (P57). */
@Composable
private fun ConditioningControls(
    logger: LoggerView,
    send: (SessionRequest) -> Unit,
    onLogging: () -> Unit,
) {
    val conditioning = logger.conditioning ?: return
    val started = logger.timerStartedMillis
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        BasicText(
            conditioning.summary,
            modifier = Modifier.testTag("logger.conditioning"),
            style =
                TextStyle(
                    fontSize = 16.sp,
                    fontWeight = FontWeight.SemiBold,
                    fontFeatureSettings = "tnum",
                    color = Ink.text.resolve(),
                ),
        )
        if (started != null) {
            val now by tickingNow(alignedTo = started)
            val clock = LiveText.clock(secondsSince(started, now))
            val spoken = stringResource(R.string.logger_timer_elapsed)
            NumeralText(
                clock,
                base = CLOCK_SP.sp,
                weight = FontWeight.ExtraBold,
                modifier =
                    Modifier.fillMaxWidth().testTag("logger.timer").semantics {
                        contentDescription =
                            "$spoken $clock"
                    },
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
            if (started == null) {
                InkSecondaryButton(
                    stringResource(R.string.logger_start),
                    testTag = "logger.startTimer",
                    onClick = { send(about(logger, SessionActions.CONDITIONING_START)) },
                    modifier = Modifier.weight(1f),
                )
            }
            InkButton(
                stringResource(R.string.logger_done),
                enabled = true,
                testTag = "logger.done",
                onClick = {
                    onLogging()
                    send(about(logger, SessionActions.CONDITIONING_DONE))
                },
                modifier = Modifier.weight(1f),
            )
        }
    }
}
