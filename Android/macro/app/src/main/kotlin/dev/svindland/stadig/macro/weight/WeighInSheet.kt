package dev.svindland.stadig.macro.weight

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.DropdownMenu
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.CoversThePage
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Footnote
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.MenuItem
import dev.svindland.stadig.design.MessageButton
import dev.svindland.stadig.design.MomentRow
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.PickerWords
import dev.svindland.stadig.design.RefusalSaid
import dev.svindland.stadig.design.RowsFocus
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.SheetCard
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.design.SheetProblem
import dev.svindland.stadig.design.SheetSave
import dev.svindland.stadig.design.SwipeAction
import dev.svindland.stadig.design.SwipedRow
import dev.svindland.stadig.design.followedBy
import dev.svindland.stadig.design.inTheRowsPlace
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.isDoneTyping
import dev.svindland.stadig.design.rememberRowsFocus
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.takesAKeyboardsFocus
import dev.svindland.stadig.macro.NumeralField
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.RoundStep
import dev.svindland.stadig.macro.amount.isWindowShort
import dev.svindland.stadig.macro.log.LogFormat
import dev.svindland.stadig.macro.log.logFormat
import dev.svindland.stadig.macro.rememberTyping
import dev.svindland.stadig.macro.savesOnEnter
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.macro.shared.MacroProblem
import dev.svindland.stadig.macro.shared.MacroWeighInDraft
import dev.svindland.stadig.macro.shared.MacroWeighInRow
import dev.svindland.stadig.macro.shared.MacroWeighInScreen
import dev.svindland.stadig.macro.shared.MacroWeighInViewModel
import dev.svindland.stadig.macro.shared.MacroWeight
import dev.svindland.stadig.macro.shared.TodayMoreText
import dev.svindland.stadig.macro.shortDate
import java.time.ZoneId

/** The card's own corners (`inkCard`), which what slides in under a swiped row keeps to. */
private val CARD_SHAPE = RoundedCornerShape(22.dp)

/**
 * A weigh-in, ready with the last weight so most mornings it's a nudge and Save, with the last few to check, ignore or delete. Nothing
 * while [model] hasn't one open. [clock] is where the calendar stops: a weight nobody has had yet can't be saved.
 */
@Composable
internal fun WeighInSheet(
    model: MacroWeighInViewModel,
    clock: () -> Long,
) {
    val state = model.state.collectAsStateWithLifecycle().value ?: return
    val ofARow by model.readingProblem.collectAsStateWithLifecycle()
    val screen = state.screen ?: return
    val comesTo = screen.comesTo
    // It comes up with the last weight in it, or not until it's known why it can't.
    if (comesTo == null && state.problem == null) return
    val format = logFormat()
    val canSave = comesTo?.canSave == true && state.showsAllThatsSet && !state.saving
    // With the keyboard up there's little left on a phone on its side, so there Save comes last in what scrolls.
    val short = isWindowShort()
    // It's asked for what's called this as it goes, which can be after the sheet has gone.
    val called = { weight: MacroWeight, millis: Long -> called(weight, millis, format) }
    val onSave = { model.save(called) }
    val save: @Composable () -> Unit = {
        SheetSave(stringResource(R.string.weigh_in_save), "weighIn.save", enabled = canSave, onSave = onSave)
    }
    PageSheet(
        tag = "weighIn.sheet",
        barLabel = stringResource(R.string.weigh_in_cancel),
        barTag = "weighIn.cancel",
        onBar = model::close,
        onDismiss = model::close,
        done = state.done,
        step = listOf(state.problem, ofARow, comesTo?.recent?.map { it.id }),
        title = stringResource(R.string.weight_weigh_in),
        foot = { if (!short) save() },
    ) { close ->
        // Out here, since the last of the rows takes what they're in along.
        val focus = rememberRowsFocus()
        val day = screen.draft.day
        SheetHeading(
            eyebrow = if (day == null) stringResource(R.string.weigh_in_today) else shortDate(day, format.words),
            title = stringResource(R.string.weight_weigh_in),
        )
        state.problem?.let { problem ->
            Failed(
                problem,
                "weighIn",
                state.saving,
                format,
                onTryAgain = { model.tryAgain(problem, called) },
                // Before there's anything else on the sheet, that's what there is to let go of.
                onDismiss = { if (comesTo == null) close(model::close) else model.dismiss(problem) },
            )
        }
        ofARow?.let { problem ->
            Failed(
                problem,
                "weighIn.recent",
                saving = false,
                format,
                onTryAgain = { model.tryAgainWithTheReading(problem) },
                onDismiss = { model.dismissTheReadings(problem) },
            )
        }
        if (comesTo == null) return@PageSheet
        SheetCard {
            Weight(
                screen.draft,
                comesTo,
                format,
                state.saving,
                answered = !state.waiting,
                model,
                onSave = onSave.takeIf { canSave },
            )
        }
        SheetCard(ofRows = true) {
            MomentRow(
                stringResource(R.string.weigh_in_when),
                comesTo.dateMillis,
                format.moment(comesTo.dateMillis),
                ZoneId.systemDefault(),
                "weighIn.date",
                PickerWords(stringResource(R.string.weigh_in_cancel), stringResource(R.string.weigh_in_ok)),
                clock = clock,
                onPick = model::pick,
            )
        }
        if (comesTo.later) {
            BasicText(
                stringResource(R.string.weigh_in_later),
                modifier =
                    Modifier
                        .padding(horizontal = 4.dp)
                        .testTag("weighIn.later")
                        .semantics { liveRegion = LiveRegionMode.Polite },
                style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
            )
        }
        val none = comesTo.recent.isEmpty()
        Footnote(
            stringResource(R.string.weigh_in_note),
            Modifier
                .testTag("weighIn.note")
                .inTheRowsPlace(focus, empty = none)
                // Only for the focus of the last of them: with rows there it would be a stop on the way to them, with nothing to do.
                .then(if (none) Modifier.takesAKeyboardsFocus() else Modifier),
        )
        if (!none) Recent(comesTo, focus, format, model)
        if (short) save()
    }
}

/** "Wed, Dec 16, 81 kg", as the recent ones are read: what it says of the one it's for, if that can't be saved. */
private fun called(
    weight: MacroWeight,
    millis: Long,
    format: LogFormat,
): String =
    format.strings.get(
        R.string.weigh_in_reading,
        format.day(millis),
        TodayMoreText.weight(weight, format.strings, format.numbers),
    )

/** What went wrong, with what the sheet is for or with one of the recent ones. [of] is which, for the test tags: they can both be there. */
@Composable
private fun Failed(
    problem: MacroProblem,
    of: String,
    saving: Boolean,
    format: LogFormat,
    onTryAgain: () -> Unit,
    onDismiss: () -> Unit,
) = SheetProblem(
    about = problem,
    words = TodayMoreText.failed(problem, format.strings),
    testTag = "$of.problem",
    trying = saving,
    tryAgain =
        MessageButton(stringResource(R.string.try_again), "$of.tryAgain", onTryAgain)
            .takeIf { problem.again != null },
    dismiss = MessageButton(stringResource(R.string.root_dismiss), "$of.dismiss", onDismiss),
)

/**
 * The weight in its field between − and +, or over them where the text is too large to share a line. Neither takes anything while
 * [saving]. One nobody could have is said to be, once it's typed and Swift has [answered]: on the way to 82 it was 8. [onSave] is null while
 * there's nothing that can be saved.
 */
@Composable
private fun Weight(
    draft: MacroWeighInDraft,
    comesTo: MacroWeighInScreen,
    format: LogFormat,
    saving: Boolean,
    answered: Boolean,
    model: MacroWeighInViewModel,
    onSave: (() -> Unit)?,
) {
    val text = draft.text.orEmpty()
    val unit = comesTo.unit
    val typing = rememberTyping()
    val focus = remember { FocusRequester() }
    var begun by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        // With no weight to start from, type one: once, and not again as the screen is made again.
        if (!begun && text.isEmpty()) focus.requestFocus()
        begun = true
    }
    val field: @Composable (Modifier) -> Unit = { modifier ->
        NumeralField(
            if (draft.isTyped) text else MacroNumbers.marked(text, format.numbers),
            nothing = MacroNumbers.marked("0.0", format.numbers),
            unit,
            label = stringResource(R.string.weigh_in_value),
            tag = "weighIn.value",
            base = 48,
            KeyboardType.Decimal,
            enabled = !saving,
            typing,
            onType = model::type,
            modifier,
            field = Modifier.focusRequester(focus).savesOnEnter(onSave),
        )
    }
    val now = if (text.isEmpty()) "" else TodayMoreText.weight(MacroWeight(text, unit), format.strings, format.numbers)
    val step: @Composable (Int) -> Unit = { by ->
        RoundStep(
            by,
            stringResource(if (by < 0) R.string.weigh_in_lighter else R.string.weigh_in_heavier),
            now,
            if (by < 0) "weighIn.lighter" else "weighIn.heavier",
        ) {
            // It takes what's in the field further.
            typing.letGo()
            model.nudge(by)
        }
    }
    if (LocalDensity.current.fontScale >= STACKED_FONT_SCALE) {
        Column(
            Modifier.fillMaxWidth(),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            field(Modifier.fillMaxWidth())
            Row(horizontalArrangement = Arrangement.spacedBy(24.dp)) {
                step(-1)
                step(1)
            }
        }
    } else {
        Row(
            Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            step(-1)
            field(Modifier.weight(1f))
            step(1)
        }
    }
    val refused = TodayMoreText.refused(unit, format.strings)
    val isTyping = typing.text != null
    if (comesTo.refused && answered && isDoneTyping(text, isTyping)) {
        BasicText(
            refused,
            modifier = Modifier.testTag("weighIn.refused"),
            style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
        )
    }
    RefusalSaid(text, comesTo.refused, answered, isTyping, refused, tag = "weighIn.refused.announcement")
}

/** The last few weigh-ins, the newest first. */
@Composable
private fun Recent(
    screen: MacroWeighInScreen,
    focus: RowsFocus,
    format: LogFormat,
    model: MacroWeighInViewModel,
) {
    Row(
        Modifier.fillMaxWidth().padding(start = 4.dp, end = 4.dp, top = 8.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Eyebrow(stringResource(R.string.weigh_in_recent), Modifier.semantics { heading() })
        BasicText(
            stringResource(R.string.weigh_in_swipe),
            // A reader has no such swipe: the row has it as an action, and in its menu.
            modifier = Modifier.semantics { hideFromAccessibility() },
            style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()),
        )
    }
    Column(Modifier.fillMaxWidth().inkCard().clip(CARD_SHAPE)) {
        screen.recent.forEachIndexed { index, row ->
            key(row.id) {
                if (index > 0) {
                    Box(
                        Modifier
                            .fillMaxWidth()
                            .padding(start = 16.dp)
                            .height(1.dp)
                            .background(Ink.hairline.resolve()),
                    )
                }
                val day = remember(row, format) { shortDate(row.day, format.words) }
                val weight = TodayMoreText.weight(row.weight, format.strings, format.numbers)
                val spoken = stringResource(R.string.weigh_in_reading, day, weight)
                Reading(
                    row,
                    focus,
                    day,
                    weight,
                    spoken,
                    onIgnoreOrUse = { model.ignoreOrUse(row, spoken) },
                    onDelete = {
                        focus.leave(row.id, screen.recent.map { it.id })
                        model.delete(row, spoken)
                    },
                )
            }
        }
    }
}

/**
 * One of them. Swiped towards the start it's ignored, or counts again. A tap has a menu with that and Delete, which has no Undo and so no
 * swipe of its own. A reader has both as the row's actions, and hears it as [spoken].
 */
@Composable
private fun Reading(
    row: MacroWeighInRow,
    focus: RowsFocus,
    day: String,
    weight: String,
    spoken: String,
    onIgnoreOrUse: () -> Unit,
    onDelete: () -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    val change = if (row.ignored) R.string.weigh_in_use else R.string.weigh_in_ignore
    val changeWords = stringResource(change)
    val delete = stringResource(R.string.weigh_in_delete)
    val ignored = stringResource(R.string.weigh_in_ignored)
    // Its items stay live while it closes, so only the first press counts.
    val choose = { act: () -> Unit ->
        if (open) {
            open = false
            act()
        }
    }
    SwipedRow(
        towardsStart =
            SwipeAction(
                changeWords,
                if (row.ignored) R.drawable.ic_check else R.drawable.ic_ignore,
                Ink.ok,
                "weighIn.recent.swiped",
                onIgnoreOrUse,
            ),
        towardsEnd = null,
        away = false,
    ) {
        Row(
            Modifier
                .fillMaxWidth()
                .background(Ink.surface.resolve())
                .testTag("weighIn.recent")
                .followedBy(focus, row.id)
                .clickable(role = Role.Button) {
                    focus.opens(row.id)
                    open = true
                }.clearAndSetSemantics {
                    text = AnnotatedString(spoken)
                    if (row.ignored) stateDescription = ignored
                    customActions =
                        listOfNotNull(
                            CustomAccessibilityAction(changeWords) { true.also { onIgnoreOrUse() } },
                            CustomAccessibilityAction(delete) { true.also { onDelete() } }.takeIf { row.canDelete },
                        )
                }.heightIn(min = 48.dp)
                .padding(horizontal = 16.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            BasicText(
                day,
                modifier = Modifier.weight(1f),
                style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()),
            )
            if (row.health) {
                Image(
                    painterResource(R.drawable.ic_heart),
                    contentDescription = null,
                    colorFilter = ColorFilter.tint(Ink.protein.resolve()),
                    modifier = Modifier.size(14.dp),
                )
            }
            BasicText(
                weight,
                style =
                    TextStyle(
                        fontSize = 15.sp,
                        lineHeight = 20.sp,
                        fontWeight = FontWeight.SemiBold,
                        fontFeatureSettings = "tnum",
                        color = (if (row.ignored) Ink.text3 else Ink.text).resolve(),
                        textDecoration = if (row.ignored) TextDecoration.LineThrough else null,
                    ),
            )
        }
        if (open) CoversThePage()
        DropdownMenu(open, onDismissRequest = { open = false }, containerColor = Ink.surface.resolve()) {
            MenuItem(change, "weighIn.recent.change") { choose(onIgnoreOrUse) }
            if (row.canDelete) {
                MenuItem(R.string.weigh_in_delete, "weighIn.recent.delete", destructive = true) { choose(onDelete) }
            }
        }
    }
}
