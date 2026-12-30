package dev.svindland.stadig.lift.session

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkStepper
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.repeatingClickable
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.standsHere
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.EditNumber
import dev.svindland.stadig.lift.shared.EditView
import dev.svindland.stadig.lift.shared.LiveText
import dev.svindland.stadig.lift.shared.LoggerView
import dev.svindland.stadig.lift.shared.PartView
import dev.svindland.stadig.lift.shared.PartsView
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.lift.shared.SetStyle
import dev.svindland.stadig.lift.shared.figure
import dev.svindland.stadig.lift.shared.line
import dev.svindland.stadig.lift.shared.loadToTypeOver

/**
 * The set whose parts a row changes, and which numbers: the dock's (`draft` "dock", tags `logger.*`) or the open correction's
 * ("edit", tags `editSet.*`). Every request names the item and set of the view the row was drawn from (P63).
 */
internal data class PartsTarget(
    val itemID: String,
    val setID: String,
    val draft: String,
    val tagPrefix: String,
) {
    companion object {
        fun dock(logger: LoggerView) = PartsTarget(logger.itemID, logger.setID, SessionActions.DRAFT_DOCK, "logger")

        fun edit(edit: EditView) = PartsTarget(edit.itemID, edit.setID, SessionActions.DRAFT_EDIT, "editSet")
    }
}

/** A rest-pause set's bursts to a row on the phone: the planned three; a fourth goes on the next. */
private const val BURSTS_A_ROW = 3

/** A drop, with its weight, takes a wider place than a burst. */
private val DROP_MIN_WIDTH = 224.dp

private val PART_HEIGHT = 48.dp

/**
 * A rest-pause or drop set's parts, under its first set's weight and reps, filled in as planned: each burst's reps, each
 * drop's weight and reps. − and + change the reps, a tap on a drop's weight opens its stepper, and bursts are added or taken
 * off the end. A drop's reps read "about 8" until they're changed. Every number is Swift's: a tap sends what it did, to the
 * set this was drawn from, and the answer redraws the row. A drop's weight that was [refused] says so under its stepper, which stays open
 * for as long. A burst more or less moves what's around the row, and once there are as many as can be, what takes one off stands where "Add a
 * burst" was. The dock or the sheet this is in holds a second tap back from what has moved ([placesThatMoveWith]).
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun SetPartsRow(
    parts: PartsView,
    target: PartsTarget,
    send: (SessionRequest) -> Unit,
    refused: RefusedNumbers,
) {
    val strings = strings()
    // The weight being changed: the part's place from 0, kept through a recreate.
    var changing by rememberSaveable { mutableStateOf<Int?>(null) }
    // The one a tap has opened, and how many parts there were before any was added: what's new comes into view, and only as it comes.
    var opened by remember { mutableStateOf<Int?>(null) }
    var had by remember { mutableIntStateOf(parts.parts.size) }
    if (parts.parts.size < had) had = parts.parts.size
    val burst = parts.style == SetStyle.RestPause
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Eyebrow(
                stringResource(if (burst) R.string.logger_then_bursts else R.string.logger_then_drops),
                modifier = Modifier.weight(1f),
            )
            if (parts.canRemoveBurst) {
                val description = stringResource(R.string.logger_remove_burst)
                Box(
                    Modifier
                        .size(PART_HEIGHT)
                        .testTag("${target.tagPrefix}.removeBurst")
                        .standsHere()
                        .clickable(role = Role.Button) { send(request(target, SessionActions.REMOVE_BURST)) }
                        .semantics { contentDescription = description },
                    contentAlignment = Alignment.Center,
                ) {
                    Glyph(plus = false)
                }
            }
            if (parts.canAddBurst) {
                Box(
                    Modifier
                        .heightIn(min = PART_HEIGHT)
                        .testTag("${target.tagPrefix}.addBurst")
                        .standsHere()
                        .clickable(role = Role.Button) { send(request(target, SessionActions.ADD_BURST)) }
                        .padding(horizontal = 6.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        Glyph(plus = true)
                        BasicText(
                            stringResource(R.string.logger_add_burst),
                            style =
                                TextStyle(
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = Ink.text2.resolve(),
                                ),
                        )
                    }
                }
            }
        }
        if (parts.parts.isEmpty()) {
            parts.empty?.let {
                BasicText(
                    LiveText.partsEmpty(it, strings),
                    modifier = Modifier.testTag("${target.tagPrefix}.partsEmpty"),
                    style = TextStyle(fontSize = 12.sp, color = Ink.text3.resolve()),
                )
            }
        } else {
            FlowRow(
                Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
                maxItemsInEachRow = if (burst) BURSTS_A_ROW else 1,
            ) {
                parts.parts.forEachIndexed { index, part ->
                    PartControl(
                        part = part,
                        index = index,
                        style = parts.style,
                        target = target,
                        send = send,
                        onWeight = {
                            changing = if (changing == index) null else index
                            opened = changing
                        },
                        modifier =
                            Modifier
                                .weight(1f)
                                .then(if (burst) Modifier else Modifier.widthIn(min = DROP_MIN_WIDTH))
                                .then(if (index >= had) Modifier.comesInSight() else Modifier),
                    )
                }
            }
            if (parts.style == SetStyle.DropSet) {
                parts.parts.forEachIndexed { index, part ->
                    val isRefused = refused.has(EditNumber.Load, index)
                    if (index == changing || isRefused) {
                        key(index) {
                            PartWeight(
                                part = part,
                                index = index,
                                target = target,
                                send = {
                                    // Put right, it stays open to go on with, unless another is.
                                    if (isRefused && changing == null) changing = index
                                    send(it)
                                },
                                error = isRefused,
                                modifier =
                                    Modifier
                                        .refusedStepper(refused, EditNumber.Load, index)
                                        .then(if (index == opened) Modifier.comesInSight() else Modifier),
                            )
                        }
                    }
                }
            }
        }
    }
}

private fun request(
    target: PartsTarget,
    action: String,
    part: Int? = null,
    step: Int? = null,
    text: String? = null,
) = SessionRequest.of(
    action,
    itemID = target.itemID,
    setID = target.setID,
    step = step,
    text = text,
    part = part,
    draft = target.draft,
)

/** One burst or drop: its reps between − and +, and a drop's weight before them, which a tap opens to change. */
@Composable
private fun PartControl(
    part: PartView,
    index: Int,
    style: SetStyle,
    target: PartsTarget,
    send: (SessionRequest) -> Unit,
    onWeight: () -> Unit,
    modifier: Modifier,
) {
    val strings = strings()
    val locale = numberLocale()
    val number = index + 1
    val drop = style == SetStyle.DropSet
    // Swift reads the drop's weight as the exercise's basis words it.
    val weight = if (drop) part.load else null
    val name = LiveText.partName(style, number, strings)
    val label = LiveText.partLabel(style, number, weight, locale, strings)
    val value = LiveText.partReps(part, strings)
    val change = stringResource(R.string.logger_part_change_weight)
    Row(
        modifier
            .heightIn(min = PART_HEIGHT)
            .clip(RoundedCornerShape(14.dp))
            .background(Ink.raised.resolve())
            .testTag("${target.tagPrefix}.part.$number")
            // One element for a screen reader: "Drop 1, 35 kg, about 8 reps"; its buttons stay their own, so it can't be cleared whole.
            .semantics(mergeDescendants = true) {
                contentDescription = label
                stateDescription = value
            },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (drop && weight != null) {
            val figure = weight.figure(locale, strings)
            Box(
                Modifier
                    .heightIn(min = PART_HEIGHT)
                    .testTag("${target.tagPrefix}.part.$number.weight")
                    .standsHere()
                    .clickable(role = Role.Button, onClickLabel = change, onClick = onWeight)
                    .padding(horizontal = 10.dp),
                contentAlignment = Alignment.Center,
            ) {
                RunsText(
                    listOfNotNull(
                        figure?.let { LiveText.Run(it.numeral, true) },
                        figure?.let { LiveText.Run(" " + it.words, false) },
                    ).ifEmpty { listOf(LiveText.Run(weight.line(locale, strings).orEmpty(), true)) },
                    figureSp = PART_FIGURE_SP,
                )
            }
            Box(Modifier.size(width = 1.dp, height = 24.dp).background(Ink.hairline.resolve()))
        }
        StepButton(
            plus = false,
            tag = "${target.tagPrefix}.part.$number.minus",
            description = stringResource(R.string.logger_part_fewer, name),
        ) {
            send(request(target, SessionActions.PART_REPS, part = index, step = -1))
        }
        Row(
            // The row's state says the reps.
            Modifier.weight(1f).clearAndSetSemantics {},
            horizontalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterHorizontally),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (part.guess) {
                BasicText(
                    stringResource(R.string.logger_part_about),
                    maxLines = 1,
                    style = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Ink.text2.resolve()),
                )
            }
            BasicText(
                part.reps.toString(),
                maxLines = 1,
                style =
                    TextStyle(
                        fontSize = PART_FIGURE_SP.sp,
                        fontWeight = FontWeight.ExtraBold,
                        fontFeatureSettings = "tnum",
                        color = Ink.text.resolve(),
                    ),
            )
        }
        StepButton(
            plus = true,
            tag = "${target.tagPrefix}.part.$number.plus",
            description = stringResource(R.string.logger_part_more, name),
        ) {
            send(request(target, SessionActions.PART_REPS, part = index, step = 1))
        }
    }
}

private const val PART_FIGURE_SP = 22f

/** A drop's weight, stepped through what the gym makes or typed, under the row it belongs to. */
@Composable
private fun PartWeight(
    part: PartView,
    index: Int,
    target: PartsTarget,
    send: (SessionRequest) -> Unit,
    error: Boolean,
    modifier: Modifier,
) {
    val strings = strings()
    val locale = numberLocale()
    val amount = part.amount ?: return
    val weight = part.load ?: return
    val style = SetStyle.DropSet
    val name = LiveText.partName(style, index + 1, strings)
    InkStepper(
        value = weight.line(locale, strings).orEmpty(),
        label = name,
        onMinus = { send(request(target, SessionActions.PART_LOAD, part = index, step = -1)) },
        onPlus = { send(request(target, SessionActions.PART_LOAD, part = index, step = 1)) },
        onEntry = { send(request(target, SessionActions.TYPE_PART_LOAD, part = index, text = it)) },
        tag = "${target.tagPrefix}.part.${index + 1}.load",
        modifier = modifier,
        entry = loadToTypeOver(amount, locale),
        error = if (error) stringResource(R.string.logger_refused) else null,
    )
}

/** A minus or a plus, a fingertip wide, the glyph small. */
@Composable
private fun StepButton(
    plus: Boolean,
    tag: String,
    description: String,
    onClick: () -> Unit,
) {
    val line = Ink.text2.resolve()
    Box(
        Modifier
            .size(PART_HEIGHT)
            .testTag(tag)
            .repeatingClickable(onClick)
            .semantics { contentDescription = description },
        contentAlignment = Alignment.Center,
    ) {
        Canvas(Modifier.size(16.dp)) {
            val stroke = 2f.dp.toPx()
            val middle = size.width / 2
            drawLine(line, Offset(0f, middle), Offset(size.width, middle), stroke, StrokeCap.Round)
            if (plus) drawLine(line, Offset(middle, 0f), Offset(middle, size.height), stroke, StrokeCap.Round)
        }
    }
}

@Composable
private fun Glyph(plus: Boolean) {
    val line = Ink.text2.resolve()
    Canvas(Modifier.size(14.dp)) {
        val stroke = 2f.dp.toPx()
        val middle = size.width / 2
        drawLine(line, Offset(0f, middle), Offset(size.width, middle), stroke, StrokeCap.Round)
        if (plus) drawLine(line, Offset(middle, 0f), Offset(middle, size.height), stroke, StrokeCap.Round)
    }
}
