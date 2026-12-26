package dev.svindland.stadig.lift.session

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.nameAndHint
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.DockKind
import dev.svindland.stadig.lift.shared.DockSaying
import dev.svindland.stadig.lift.shared.DockSpeech
import dev.svindland.stadig.lift.shared.JustLoggedView
import dev.svindland.stadig.lift.shared.LiveText
import dev.svindland.stadig.lift.shared.LiveView
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import kotlinx.coroutines.delay
import kotlin.math.roundToInt

/** From this font scale the dock's rows stack one over the other, as iOS's do at accessibility sizes. */
internal const val DOCK_STACKED_FONT_SCALE = 1.5f

private const val MILLIS_A_SECOND = 1_000L

/** The most of the screen the dock takes before it scrolls: the page above it keeps a place to show the set. */
private const val DOCK_MAX_SHARE = 0.66f

/** What it leaves the sets above it all the same, where the page is shorter than the screen: the root's message is under it. */
private val SETS_LEAST = 64.dp

/**
 * The bottom of the session page, as iOS's `BottomPanel`: exactly one of the set to log, the rest, the question before
 * mobility, and the end. It words what [live]'s dock says and sends what the person does through [send], each request naming
 * the item and set of the view it was drawn from; it decides nothing. [onFinish] is Finish session, which the feedback sheet
 * answers.
 *
 * Logging a set (or taking one back) is announced through a polite live region, as iOS announces it: the engine's message
 * for what the rating changed, or "Logged". So is each question a cardio piece comes to ([DockSpeech] says which and when), and
 * why a number was refused, which holds the tap that would have logged the set ([RefusalNews]). [onExercise] opens the page of the
 * drill a rest can be used for.
 */
@Composable
fun Dock(
    live: LiveView,
    send: (SessionRequest) -> Unit,
    onFinish: () -> Unit,
    onExercise: (String) -> Unit,
) {
    val dock = live.dock
    val strings = strings()
    val logged = stringResource(R.string.logger_logged)
    val saved = stringResource(R.string.test_saved)
    val howDidItGo = stringResource(R.string.cardio_how_did_it_go)
    val howFar = stringResource(R.string.cardio_how_far)
    // What was last said, and how many times something was.
    var announcement by remember { mutableStateOf(Announcement("", 0)) }
    val place = DockSpeech.place(live)
    var before by remember { mutableStateOf(place) }
    // What Undo was last tapped for, until the dock has something else in front.
    var undoing by remember { mutableStateOf<JustLoggedView?>(null) }
    val undo: (JustLoggedView) -> Unit = { logged ->
        undoing = logged
        send(SessionRequest.of(SessionActions.UNDO, setID = logged.undoes))
    }
    val refusedStepper = remember { BringIntoViewRequester() }
    LaunchedEffect(place, dock.kind) {
        when (DockSpeech.said(before, live, undoing?.undoes)) {
            DockSaying.Logged -> announcement = announcement.say(dock.rest?.message ?: logged)
            DockSaying.Saved -> announcement = announcement.say(saved)
            DockSaying.HowDidItGo -> announcement = announcement.say(howDidItGo)
            DockSaying.HowFar -> announcement = announcement.say(howFar)
            DockSaying.Undone -> undoing?.let { announcement = announcement.say(LiveText.undone(it, strings)) }
            null -> Unit
        }
        before = place
        undoing = null
    }
    DockSlab(dockStep(live)) {
        when (dock.kind) {
            DockKind.Logger -> {
                dock.logger?.let { logger ->
                    key(logger.setID) {
                        val reason = refusedReason(logger.refused, logger.conditioning?.fields)
                        RefusalNews(logger.refusedNews, reason, refusedStepper) { announcement = announcement.say(it) }
                    }
                    SetLogger(logger, send, RefusedNumbers(logger.refused, refusedStepper))
                }
            }

            DockKind.Rest -> {
                dock.rest?.let { rest ->
                    RestPanel(
                        rest,
                        send,
                        onUndo = undo,
                        onExercise = onExercise,
                    )
                }
            }

            DockKind.Mobility -> {
                dock.mobility?.let { MobilityQuestion(it, send) }
            }

            DockKind.Done -> {
                EverySetDone(dock.undo, onFinish, onUndo = undo)
            }
        }
        Said(announcement, tag = "session.announcement")
    }
}

/** What was last said to a screen reader, and how many times something was. */
internal data class Announcement(
    val text: String,
    val count: Int,
) {
    fun say(words: String) = Announcement(words, count + 1)
}

/** Says an [announcement] through a polite live region, once each time it changes; nothing until there is one. */
@Composable
internal fun Said(
    announcement: Announcement,
    tag: String,
) {
    if (announcement.text.isEmpty()) return
    Box(
        Modifier
            .size(1.dp)
            .testTag(tag)
            // The same words said twice in a row are still a change: a zero-width mark on every other one.
            .semantics {
                liveRegion = LiveRegionMode.Polite
                contentDescription = announcement.text + if (announcement.count % 2 == 0) "​" else ""
            },
    )
}

/**
 * What the dock's buttons do, which changes under the finger: the rest and the set trade places, Start gives way to Done, and the sauna goes
 * from its thermometer to how it was. A longer or shorter rest is the same one, or −15 couldn't be tapped quickly.
 */
private fun dockStep(live: LiveView): List<Any?> {
    val logger = live.dock.logger
    return listOf(
        live.dock.kind,
        logger?.setID,
        logger?.timerStartedMillis,
        logger?.heat?.startedMillis,
        logger?.heat?.finished,
    )
}

/**
 * The raised slab the dock sits in, at the bottom of the screen in thumb reach; it scrolls when large text makes it tall. The second tap of
 * a double tap made on one [step] isn't for the next, whose numbers and buttons come up in the same place.
 */
@Composable
private fun DockSlab(
    step: Any,
    content: @Composable ColumnScope.() -> Unit,
) {
    val shape = RoundedCornerShape(32.dp)
    val tallest = (LocalWindowInfo.current.containerSize.height * DOCK_MAX_SHARE).roundToInt()
    val keyboard = WindowInsets.ime
    Column(
        Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp, vertical = 4.dp)
            .layout { dock, room ->
                // The page gives it all that's left under its top. While a number is typed the sets can do without theirs.
                val sets = (SETS_LEAST.roundToPx() - keyboard.getBottom(this)).coerceAtLeast(0)
                val most = minOf(tallest, room.maxHeight - sets).coerceAtLeast(0)
                val placed = dock.measure(room.copy(minHeight = 0, maxHeight = most))
                layout(placed.width, placed.height) { placed.place(0, 0) }
            }.clip(shape)
            .background(Ink.surface.resolve())
            .border(1.dp, Ink.hairline.resolve(), shape)
            .testTag("session.dock")
            .ignoringSecondTap(step, fromTheFirst = false)
            .verticalScroll(rememberScrollState())
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        content = content,
    )
}

/** The question before mobility, in the engine's words as of now, and its two answers. */
@Composable
private fun MobilityQuestion(
    text: String,
    send: (SessionRequest) -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Eyebrow(stringResource(R.string.dock_mobility))
            BasicText(
                text,
                modifier = Modifier.testTag("session.mobilityQuestion"),
                style =
                    TextStyle(
                        fontSize = 20.sp,
                        lineHeight = 26.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Ink.text.resolve(),
                    ),
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
            InkButton(
                stringResource(R.string.dock_mobility_do_it),
                enabled = true,
                testTag = "session.mobilityDoIt",
                onClick = { send(SessionRequest.of(SessionActions.MOBILITY_DO)) },
                modifier = Modifier.weight(1f),
            )
            InkSecondaryButton(
                stringResource(R.string.session_skip),
                testTag = "session.mobilitySkip",
                onClick = { send(SessionRequest.of(SessionActions.MOBILITY_SKIP)) },
                modifier = Modifier.weight(1f),
            )
        }
    }
}

/** Every set is done: Undo for the last one (there is no rest after it to hold Undo), and Finish session. */
@Composable
private fun EverySetDone(
    undo: JustLoggedView?,
    onFinish: () -> Unit,
    onUndo: (JustLoggedView) -> Unit,
) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Eyebrow(stringResource(R.string.dock_every_set_done), modifier = Modifier.weight(1f))
        if (undo?.undoes != null) UndoButton(undo, tag = "session.undo") { onUndo(undo) }
    }
    InkButton(
        stringResource(R.string.dock_finish),
        enabled = true,
        testTag = "session.finish",
        onClick = onFinish,
    )
}

/** Undo for the set just logged, at the top right of the rest and of the end: the set is open again with the numbers it had. */
@Composable
internal fun UndoButton(
    logged: JustLoggedView,
    tag: String,
    onClick: () -> Unit,
) {
    val strings = strings()
    val spoken = nameAndHint(LiveText.undoLabel(logged, strings), LiveText.undoHint(logged, strings))
    Box(
        Modifier
            .heightIn(min = 48.dp)
            .widthIn(min = 48.dp)
            .testTag(tag)
            .clickable(role = Role.Button, onClick = onClick)
            .spokenAs(spoken)
            .padding(horizontal = 10.dp),
        contentAlignment = Alignment.Center,
    ) {
        BasicText(
            stringResource(R.string.dock_undo),
            style = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Ink.text2.resolve()),
        )
    }
}

/** A thin line between the rest's rows. */
@Composable
internal fun DockHairline() {
    Box(Modifier.fillMaxWidth().height(1.dp).background(Ink.hairline.resolve()))
}

/**
 * Whether the text is large enough that the dock's rows stack one over the other (as iOS's do at accessibility sizes) and
 * what only decorates is left out.
 */
@Composable
internal fun largeText(): Boolean = LocalDensity.current.fontScale >= DOCK_STACKED_FONT_SCALE

/**
 * The moment now, kept up to date on every second of [alignedTo] (a start or an end) until [until] and no further, so a
 * countdown or a clock reads whole seconds without a frame's work. Display only: nothing here decides anything. [clock] is the
 * phone's, as Swift's moments are, unless what is counted has to go on when that is set.
 */
@Composable
internal fun tickingNow(
    alignedTo: Long,
    until: Long? = null,
    clock: () -> Long = System::currentTimeMillis,
): State<Long> =
    produceState(initialValue = clock(), alignedTo, until) {
        while (true) {
            val now = clock()
            value = now
            if (until != null && now >= until) break
            delay(MILLIS_A_SECOND - Math.floorMod(now - alignedTo, MILLIS_A_SECOND))
        }
    }

/** Whole seconds from [now] to [end], counting a part of a second as the whole one, as iOS's countdown does; none before zero. */
internal fun secondsLeft(
    end: Long,
    now: Long,
): Long = Math.floorDiv(end - now + MILLIS_A_SECOND - 1, MILLIS_A_SECOND).coerceAtLeast(0)

/** Whole seconds since [start]. */
internal fun secondsSince(
    start: Long,
    now: Long,
): Long = Math.floorDiv(now - start, MILLIS_A_SECOND).coerceAtLeast(0)

/**
 * A set's value as the dock sets it: the figures [figureSp] and the unit beside them small, one line that shrinks rather than
 * wraps. The words and where they split are LiveText's.
 */
@Composable
internal fun RunsText(
    runs: List<LiveText.Run>,
    figureSp: Float,
    modifier: Modifier = Modifier,
    figureColor: Color = Ink.text.resolve(),
) {
    val small = Ink.text2.resolve()
    val words =
        buildAnnotatedString {
            for (run in runs) {
                if (run.figure) {
                    append(run.text)
                } else {
                    withStyle(
                        SpanStyle(fontSize = (SMALL_SP / figureSp).em, fontWeight = FontWeight.SemiBold, color = small),
                    ) {
                        append(run.text)
                    }
                }
            }
        }
    BasicText(
        words,
        modifier = modifier,
        maxLines = 1,
        style =
            TextStyle(
                fontSize = figureSp.sp,
                fontWeight = FontWeight.Bold,
                fontFeatureSettings = "tnum",
                color = figureColor,
            ),
        autoSize = TextAutoSize.StepBased(minFontSize = (figureSp * MIN_SCALE).sp, maxFontSize = figureSp.sp),
    )
}

private const val SMALL_SP = 14f
private const val MIN_SCALE = 0.6f
