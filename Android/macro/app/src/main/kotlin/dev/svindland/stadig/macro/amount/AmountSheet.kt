package dev.svindland.stadig.macro.amount

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.key.utf16CodePoint
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.MessageButton
import dev.svindland.stadig.design.MomentRow
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.PickerWords
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.SheetCard
import dev.svindland.stadig.design.SheetColumn
import dev.svindland.stadig.design.SheetFrame
import dev.svindland.stadig.design.SheetProblem
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.repeatingClickable
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.Measure
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.composer.Marker
import dev.svindland.stadig.macro.log.logFormat
import dev.svindland.stadig.macro.shared.AmountText
import dev.svindland.stadig.macro.shared.MacroAmount
import dev.svindland.stadig.macro.shared.MacroAmountChoice
import dev.svindland.stadig.macro.shared.MacroAmountKeys
import dev.svindland.stadig.macro.shared.MacroAmountSheet
import dev.svindland.stadig.macro.shared.MacroAmountShown
import dev.svindland.stadig.macro.shared.MacroAmountViewModel
import dev.svindland.stadig.macro.shared.MacroKinds
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.macro.shared.MacroPlaceIntents
import dev.svindland.stadig.macro.shared.MacroProblem
import dev.svindland.stadig.macro.shared.MacroSheetState
import dev.svindland.stadig.macro.shared.MacroTodayText
import java.time.ZoneId
import dev.svindland.stadig.macro.shared.R as SharedR

/**
 * How much of a food, over the page that opened it: one that's logged, with its time and Delete, or one to log. The amount opens selected,
 * so the first key replaces it. Nothing while [model] has none open. [onTake] picks one that's logged out on the page, by its id, to be moved
 * or copied ([MacroPlaceIntents]); without it that isn't offered. [onDelete] is told of one by its id as its Delete is pressed.
 */
@Composable
internal fun AmountSheet(
    model: MacroAmountViewModel,
    onTake: ((food: String, intent: String) -> Unit)? = null,
    onDelete: (food: String) -> Unit = {},
) {
    val page = amountPage(model, onTake, onDelete) ?: return
    SheetFrame(
        tag = "amount.panel",
        barLabel = page.barLabel,
        barTag = page.barTag,
        onBar = model::close,
        onDismiss = model::close,
        done = page.done,
        step = page.step,
        title = page.title,
        onKey = page.onKey,
        foot = { page.foot(this) },
    ) { page.body(this) }
}

/** The same for any sheet to have as a page; null while [model] has none open. */
@Composable
internal fun amountPage(
    model: MacroAmountViewModel,
    onTake: ((food: String, intent: String) -> Unit)? = null,
    onDelete: (food: String) -> Unit = {},
): SheetPage? {
    val sheet = model.sheet.collectAsStateWithLifecycle().value ?: return null
    val state = model.state.collectAsStateWithLifecycle().value ?: return null
    val amount = state.screen?.amount
    var keys by remember { mutableIntStateOf(0) }
    val press = { kind: String, value: String? ->
        keys += 1
        model.press(kind, value)
    }
    val isLogged = sheet.entry != null
    val said: Any? = state.problem ?: "changed".takeIf { state.screen?.hasChanged == true }
    var answered by remember { mutableIntStateOf(0) }
    val place = placeOfTheKeys()
    val keypad: @Composable (Modifier) -> Unit = { AmountKeypad(fractions = amount?.fractions ?: true, press, it) }
    val save: @Composable (Modifier) -> Unit = { AmountSave(sheet, state, model::save, it) }
    // What's under it moves up as what's said goes, so a second tap is held back here. The keys and Save stay where they are, unless they're
    // among it: there the next digit would be another.
    val quantity: @Composable (Modifier) -> Unit = { modifier ->
        if (amount != null) {
            Quantity(
                amount,
                keys,
                stays = place == KeysPlace.AMONG,
                model::press,
                modifier,
            )
        }
    }
    val column: @Composable (Modifier) -> Unit = { modifier ->
        SheetColumn(modifier) {
            AmountProblem(
                state,
                onTryAgain = {
                    answered += 1
                    model.tryAgain(it)
                },
                onDismiss = {
                    answered += 1
                    model.dismiss(it)
                },
            )
            val take = onTake?.let { take -> { intent: String -> model.take { food -> take(food, intent) } } }
            val delete = {
                sheet.entry?.let(onDelete)
                model.delete()
            }
            AmountBody(sheet, state, model, take, delete) {
                if (place == KeysPlace.AMONG) {
                    // Its rows share what room there is, and what scrolls has no end of it.
                    keypad(Modifier.height(IntrinsicSize.Min))
                    save(Modifier)
                } else {
                    quantity(Modifier)
                }
            }
        }
    }
    val body: @Composable (Modifier) -> Unit = { modifier ->
        Column(modifier.ignoringSecondTap(said ?: Unit, fromTheFirst = false)) {
            // Brought into sight by each key it would have the keys move, and the second of two noughts land on 8.
            if (place == KeysPlace.AMONG) quantity(Modifier.padding(horizontal = 16.dp).padding(bottom = 8.dp))
            column(Modifier.weight(1f, fill = false))
        }
    }
    return SheetPage(
        barLabel = stringResource(if (isLogged) R.string.amount_cancel else R.string.amount_close),
        barTag = if (isLogged) "entryEditor.cancel" else "portion.close",
        title = sheet.name,
        done = state.done,
        isRead = state.screen != null,
        isOut = state.saving,
        // What's under a finger as the sheet opens, as something comes to be said over it, and as the choices become another unit's. That it's
        // said no longer is none: the first key ends it, and the next can be as quick as the second tap of two. A tap on what answers it is
        // one, as the sheet can get shorter by it, and its bar comes down to where the finger is.
        step = listOf(amount == null, amount?.unit, timesSaid(said), answered),
        onKey = { typed(it, press) || returned(it) { if (state.canSave) model.save() } },
        foot = {
            if (place == KeysPlace.FOOT) {
                keypad(Modifier)
                save(Modifier.padding(top = 12.dp))
            }
        },
        body = {
            if (place == KeysPlace.BESIDE) {
                Row(Modifier.padding(end = 16.dp)) {
                    Column(Modifier.weight(1f)) {
                        body(Modifier.weight(1f, fill = false))
                        save(Modifier.padding(horizontal = 16.dp))
                    }
                    keypad(Modifier.width(KEYS_BESIDE))
                }
            } else {
                body(Modifier)
            }
        },
    )
}

/** How often something has come to be said: another count for each, and none for its going. */
@Composable
private fun timesSaid(what: Any?): Int {
    val last = remember { LastSaid() }
    if (what != last.what) {
        last.what = what
        if (what != null) last.times += 1
    }
    return last.times
}

private class LastSaid {
    var what: Any? = null
    var times = 0
}

/** Where the keys are, and Save with them. */
private enum class KeysPlace {
    /** At the sheet's foot, where they stay as what's over them scrolls. */
    FOOT,

    /** Beside what they set: in a short window they'd leave it no room over them, and Save would be out of the window. */
    BESIDE,

    /** Scrolling with the rest, under the amount, which stays: with too little across as well, as in a phone's split screen. */
    AMONG,
}

@Composable
private fun placeOfTheKeys(): KeysPlace {
    val across =
        with(LocalDensity.current) {
            LocalWindowInfo.current.containerSize.width
                .toDp()
        }
    return when {
        !isWindowShort() -> KeysPlace.FOOT
        across >= WIDE_ENOUGH -> KeysPlace.BESIDE
        else -> KeysPlace.AMONG
    }
}

/** A window as short as a phone's on its side: what stands still at a sheet's foot leaves little or nothing of what's over it. */
@Composable
internal fun isWindowShort(): Boolean =
    with(LocalDensity.current) {
        LocalWindowInfo.current.containerSize.height
            .toDp()
    } < SHORT

private val SHORT = 480.dp
private val WIDE_ENOUGH = 480.dp
private val KEYS_BESIDE = 224.dp

/** The amount's, and with the keys scrolling under it, where it's to leave them as much room as it can. */
private val NUMERAL = 48.sp
private val LOW_NUMERAL = 32.sp

/** What a keyboard's key types, as iOS has it: a digit, either mark, and delete. */
private fun typed(
    event: KeyEvent,
    press: (kind: String, value: String?) -> Unit,
): Boolean {
    val character = event.utf16CodePoint.toChar()
    when {
        event.key == Key.Backspace || event.key == Key.Delete -> if (event.isPress) press(MacroAmountKeys.DELETE, null)
        character in '0'..'9' -> if (event.isPress) press(MacroAmountKeys.DIGIT, character.toString())
        character == '.' || character == ',' -> if (event.isPress) press(MacroAmountKeys.POINT, null)
        else -> return false
    }
    return true
}

private val KeyEvent.isPress get() = type == KeyEventType.KeyDown

/** What the sheet couldn't do, or that its food has been changed by something else, over what it has. */
@Composable
private fun AmountProblem(
    state: MacroSheetState<MacroAmountShown>,
    onTryAgain: (MacroProblem) -> Unit,
    onDismiss: (MacroProblem) -> Unit,
) {
    val problem = state.problem
    if (problem != null) {
        val tryAgain = MessageButton(stringResource(R.string.try_again), "amount.tryAgain") { onTryAgain(problem) }
        val dismiss = MessageButton(stringResource(R.string.root_dismiss), "amount.dismiss") { onDismiss(problem) }
        SheetProblem(
            about = problem,
            words = AmountText.failed(problem, strings()),
            testTag = "amount.problem",
            trying = state.saving,
            tryAgain = tryAgain.takeIf { problem.again != null },
            // One that never opened has nothing else on it.
            dismiss = dismiss.takeIf { state.screen != null },
        )
    } else if (state.screen?.hasChanged == true) {
        SheetProblem(
            about = "changed",
            words = stringResource(SharedR.string.amount_changed),
            testTag = "amount.changed",
            trying = false,
            tryAgain = null,
        )
    }
}

/** What's over the keys: the food, its amount in each way there is to set it, and what that comes to. [middle] is the amount, or the keys. */
@Composable
private fun ColumnScope.AmountBody(
    sheet: MacroAmountSheet,
    state: MacroSheetState<MacroAmountShown>,
    model: MacroAmountViewModel,
    onTake: ((intent: String) -> Unit)?,
    onDelete: () -> Unit,
    middle: @Composable () -> Unit,
) {
    val strings = strings()
    val numbers = numberLocale()
    val screen = state.screen
    val amount = screen?.amount
    // One of a saved meal has no time of its own, and is taken out on the meal's page.
    val isLogged = sheet.entry != null && sheet.meal == null
    FoodHeader(sheet, amount)
    if (amount == null) return
    middle()
    amount.ruler?.let { AmountRuler(it, AmountText.ruler(it, strings, numbers), model::slide) }
    Column(verticalArrangement = Arrangement.spacedBy(CHIP_GAP)) {
        Choices(
            amount,
            model::choose,
            onDelete = onDelete.takeIf { isLogged },
            enabled = !state.saving,
        )
        if (amount.units.isNotEmpty()) {
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalArrangement = Arrangement.spacedBy(CHIP_GAP),
            ) {
                for (unit in amount.units) {
                    AmountChip(
                        unit.label,
                        on = unit.id == amount.unit,
                        "portion.unit",
                    ) { model.press(MacroAmountKeys.UNIT, unit.id) }
                }
            }
        }
    }
    SheetCard { ComesTo(amount) }
    val eaten = screen.toMillis ?: amount.timeMillis
    if (eaten != null && isLogged) {
        SheetCard(ofRows = true) {
            MomentRow(
                stringResource(R.string.amount_eaten),
                eaten,
                logFormat().moment(eaten),
                ZoneId.systemDefault(),
                "entryEditor.eaten",
                PickerWords(stringResource(R.string.amount_cancel), stringResource(R.string.amount_ok)),
                onPick = model::setTime,
            )
        }
        if (onTake != null) Take(enabled = state.canSave && !state.saving, onTake)
    }
}

/** Takes the food elsewhere: to another day, or to an hour of this one. */
@Composable
private fun Take(
    enabled: Boolean,
    onTake: (intent: String) -> Unit,
) {
    val button: @Composable (Int, String, String, Modifier) -> Unit = { words, tag, intent, modifier ->
        InkSecondaryButton(stringResource(words), tag, onClick = { onTake(intent) }, modifier, enabled)
    }
    val move: @Composable (Modifier) -> Unit = {
        button(SharedR.string.selection_move, "entryEditor.move", MacroPlaceIntents.MOVE, it)
    }
    val copy: @Composable (Modifier) -> Unit = {
        button(SharedR.string.selection_copy, "entryEditor.copy", MacroPlaceIntents.COPY, it)
    }
    if (LocalDensity.current.fontScale >= STACKED_FONT_SCALE) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            move(Modifier)
            copy(Modifier)
        }
    } else {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            move(Modifier.weight(1f))
            copy(Modifier.weight(1f))
        }
    }
}

/** There's an amount, and it's the one that's shown. */
private val MacroSheetState<MacroAmountShown>.canSave get() = screen?.amount?.canSave == true && showsAllThatsSet

/** The sheet's one action, which stays as what's over it scrolls. */
@Composable
private fun AmountSave(
    sheet: MacroAmountSheet,
    state: MacroSheetState<MacroAmountShown>,
    onSave: () -> Unit,
    modifier: Modifier,
) {
    val strings = strings()
    val numbers = numberLocale()
    val amount = state.screen?.amount
    val time = state.screen?.toMillis?.let { logFormat().time(it) }
    val plain = stringResource(if (sheet.entry != null) R.string.amount_save_plain else R.string.amount_add_plain)
    InkButton(
        when {
            // The one it opens with, a moment before there's a number for it.
            amount == null -> plain

            sheet.entry != null -> AmountText.save(amount, strings, numbers)

            else -> AmountText.add(amount, time, strings, numbers)
        },
        enabled = state.canSave && !state.saving,
        testTag = if (sheet.entry != null) "entryEditor.save" else "portion.add",
        onClick = onSave,
        modifier = modifier,
        // The keys are over it, and the calories in it get longer with each: a second line would move the next one from under the finger.
        steady = true,
    )
}

/** The food: its marker, its name as the catalog has it, and where its numbers are from. */
@Composable
private fun FoodHeader(
    sheet: MacroAmountSheet,
    amount: MacroAmount?,
) {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Marker(amount?.marker.orEmpty(), Ink.raised)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            BasicText(
                amount?.name ?: sheet.name,
                modifier = Modifier.semantics { heading() },
                style = line(17f, FontWeight.SemiBold, Ink.text),
            )
            amount?.brand?.let { BasicText(it, style = line(15f, FontWeight.Normal, Ink.text2)) }
            amount?.let { AmountText.source(it, strings()) }?.let {
                BasicText(it, Modifier.testTag("food.source"), style = line(12f, FontWeight.Normal, Ink.text3))
            }
        }
    }
}

@Composable
private fun line(
    size: Float,
    weight: FontWeight,
    color: InkColor,
) = TextStyle(fontSize = size.sp, lineHeight = (size * 1.3f).sp, fontWeight = weight, color = color.resolve())

/**
 * The amount in big numerals between − and +. A keyboard types on it from the start. After a key of the keypad,
 * which is [keys] more of them, it's scrolled to: where the keys leave little room it may be over the edge. Where it [stays] and they
 * scroll under it, its unit is under it whatever is typed: one that went on to another line as it got longer would push them down.
 */
@Composable
private fun Quantity(
    amount: MacroAmount,
    keys: Int,
    stays: Boolean,
    onKey: (kind: String, value: String?) -> Unit,
    modifier: Modifier = Modifier,
) {
    val strings = strings()
    val numbers = numberLocale()
    val name = stringResource(R.string.amount_name)
    val spoken = AmountText.spoken(amount, strings, numbers)
    val focus = remember { FocusRequester() }
    val place = remember { BringIntoViewRequester() }
    LaunchedEffect(Unit) { focus.requestFocus() }
    LaunchedEffect(keys, amount.shown) { if (keys > 0) place.bringIntoView() }
    Row(
        modifier.fillMaxWidth().bringIntoViewRequester(place),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Step("−", stringResource(R.string.amount_less), "amount.minus") { onKey(MacroAmountKeys.LESS, null) }
        val shown: @Composable (Modifier) -> Unit = {
            // The amount it opens with, which the first key takes the place of.
            val mark = LocalAccent.current.resolve().copy(alpha = if (amount.state.selected) 0.22f else 0f)
            NumeralText(
                AmountText.shown(amount, numbers),
                if (stays) LOW_NUMERAL else NUMERAL,
                it.background(mark, RoundedCornerShape(10.dp)).padding(horizontal = 6.dp),
            )
        }
        val unit: @Composable (Modifier) -> Unit = {
            BasicText(AmountText.unit(amount, strings), it, style = line(20f, FontWeight.SemiBold, Ink.text2))
        }
        val quantity =
            Modifier
                .weight(1f)
                .testTag("amount.quantity")
                .focusRequester(focus)
                .focusable()
                .clearAndSetSemantics {
                    contentDescription = name
                    stateDescription = spoken
                }
        if (stays) {
            Column(quantity, horizontalAlignment = Alignment.CenterHorizontally) {
                shown(Modifier)
                unit(Modifier)
            }
        } else {
            FlowRow(quantity, horizontalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterHorizontally)) {
                shown(Modifier.alignByBaseline())
                unit(Modifier.alignByBaseline())
            }
        }
        Step("+", stringResource(R.string.amount_more), "amount.plus") { onKey(MacroAmountKeys.MORE, null) }
    }
}

/** − or +, which goes on while it's held. */
@Composable
private fun Step(
    symbol: String,
    name: String,
    tag: String,
    onClick: () -> Unit,
) = Box(
    Modifier
        .size(48.dp)
        .clip(CircleShape)
        .background(Ink.raised.resolve())
        .testTag(tag)
        .repeatingClickable(onClick)
        .spokenAs(name),
    contentAlignment = Alignment.Center,
) {
    BasicText(
        symbol,
        style =
            TextStyle(
                fontSize = 24.sp,
                fontWeight = FontWeight.Medium,
                color = Ink.text.resolve(),
                textAlign = TextAlign.Center,
            ),
    )
}

/** Half to double the usual amount, and Delete after them for a food that's logged. */
@Composable
private fun Choices(
    amount: MacroAmount,
    onChoose: (MacroAmountChoice) -> Unit,
    onDelete: (() -> Unit)?,
    enabled: Boolean,
) {
    val strings = strings()
    val numbers = numberLocale()
    FlowRow(
        Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalArrangement = Arrangement.spacedBy(CHIP_GAP),
    ) {
        for (choice in amount.choices) {
            AmountChip(
                AmountText.choice(choice, amount, strings, numbers),
                choice.chosen,
                "portion.quick",
            ) { onChoose(choice) }
        }
        if (onDelete != null) Delete(enabled, onDelete)
    }
}

/** By itself and in red, a step from the chips it's beside. */
@Composable
private fun Delete(
    enabled: Boolean,
    onClick: () -> Unit,
) = Box(
    Modifier
        .heightIn(min = CHIP)
        .widthIn(min = 48.dp)
        .alpha(if (enabled) 1f else 0.4f)
        .testTag("entryEditor.delete")
        .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
        .padding(horizontal = 6.dp),
    contentAlignment = Alignment.Center,
) { BasicText(stringResource(R.string.amount_delete), style = line(13f, FontWeight.SemiBold, Ink.bad)) }

/** A chip as iOS draws it, and what's between two rows of them: Compose has a fingertip's 48 dp hit each, and no more, or two would share it. */
private val CHIP = 32.dp
private val CHIP_GAP = 16.dp

/** iOS's `InkChip`: the raised grey, or the text's colour when it's the one. */
@Composable
private fun AmountChip(
    label: String,
    on: Boolean,
    tag: String,
    onClick: () -> Unit,
) = Box(
    Modifier
        .heightIn(min = CHIP)
        .testTag(tag)
        .clip(CircleShape)
        .background((if (on) Ink.text else Ink.raised).resolve())
        .clickable(role = Role.RadioButton, onClick = onClick)
        .semantics { selected = on }
        .padding(horizontal = 12.dp, vertical = 6.dp),
    contentAlignment = Alignment.Center,
) { BasicText(label, style = line(13f, FontWeight.SemiBold, if (on) Ink.ground else Ink.text2)) }

/** The calories and the macros, on one line where there's room. For a reader it's one stop. */
@Composable
private fun ComesTo(amount: MacroAmount) {
    val numbers = numberLocale()
    val macros =
        listOf(
            Triple(MacroKinds.PROTEIN, amount.protein, Ink.protein),
            Triple(MacroKinds.CARBS, amount.carbs, Ink.carbs),
            Triple(MacroKinds.FAT, amount.fat, Ink.fat),
        )
    FlowRow(
        Modifier.fillMaxWidth().testTag("amount.summary").semantics(mergeDescendants = true) {},
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Measure(MacroNumbers.whole(amount.kcal, numbers), stringResource(SharedR.string.log_kcal), base = 30f)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            for ((kind, grams, color) in macros) {
                Column(Modifier.widthIn(min = 52.dp), Arrangement.spacedBy(3.dp), Alignment.End) {
                    NumeralText(
                        stringResource(
                            SharedR.string.number_with_unit,
                            MacroNumbers.whole(grams, numbers),
                            stringResource(SharedR.string.today_grams),
                        ),
                        17.sp,
                        color = Ink.words(color).resolve(),
                    )
                    BasicText(MacroTodayText.macro(kind, strings()), style = line(12f, FontWeight.Normal, Ink.text3))
                }
            }
        }
    }
}
