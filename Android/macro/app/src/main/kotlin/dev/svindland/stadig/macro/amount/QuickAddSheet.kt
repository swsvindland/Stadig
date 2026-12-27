package dev.svindland.stadig.macro.amount

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Footnote
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.InkTextField
import dev.svindland.stadig.design.MessageButton
import dev.svindland.stadig.design.SheetCard
import dev.svindland.stadig.design.SheetColumn
import dev.svindland.stadig.design.SheetFrame
import dev.svindland.stadig.design.SheetProblem
import dev.svindland.stadig.design.SheetSave
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.log.logFormat
import dev.svindland.stadig.macro.shared.AmountText
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.macro.shared.MacroQuickAdd
import dev.svindland.stadig.macro.shared.MacroQuickAddField
import dev.svindland.stadig.macro.shared.MacroQuickAddViewModel
import dev.svindland.stadig.macro.shared.R as SharedR

/** Calories and protein when that's all there is: a restaurant guess, a snack on the go. Nothing while [model] hasn't one open. */
@Composable
internal fun QuickAddSheet(model: MacroQuickAddViewModel) {
    val page = quickAddPage(model) ?: return
    SheetFrame(
        tag = "quickAdd.sheet",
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

/** The same for any sheet to have as a page; null while [model] hasn't one open. */
@Composable
internal fun quickAddPage(model: MacroQuickAddViewModel): SheetPage? {
    val state = model.state.collectAsStateWithLifecycle().value ?: return null
    val screen = state.screen ?: return null
    val strings = strings()
    val numbers = numberLocale()
    val mark = MacroNumbers.mark(numbers)
    // While the Add is out nothing is taken, a mark no more than a key.
    LaunchedEffect(mark, state.saving) { if (!state.saving) model.readBy(mark) }
    val focus = remember { MacroQuickAddField.entries.associateWith { FocusRequester() } }
    var typingIn by remember { mutableStateOf<MacroQuickAddField?>(null) }
    var begun by rememberSaveable { mutableStateOf(false) }
    val row: @Composable (MacroQuickAddField) -> Unit = { field ->
        QuickAddRow(
            field,
            screen.typed.of(field),
            onType = { model.type(field, it) },
            onFocus = { hasIt ->
                if (hasIt) {
                    typingIn = field
                } else if (typingIn == field) {
                    typingIn = null
                }
            },
            enabled = !state.saving,
            Modifier.focusRequester(focus.getValue(field)),
        )
    }
    // With the keyboard up there's a field's height left on a phone on its side, so there they come last in what scrolls.
    val short = isWindowShort()
    val canAdd = screen.comesTo?.canAdd == true && state.showsAllThatsSet && !state.saving
    val actions: @Composable () -> Unit = {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            // A number pad has no key for the next field.
            typingIn?.next?.let { next ->
                InkSecondaryButton(
                    stringResource(R.string.quick_add_next),
                    "quickAdd.next",
                    onClick = { focus.getValue(next).requestFocus() },
                    // As wide as its word, which a third of a narrow sheet broke in two.
                    Modifier.width(IntrinsicSize.Max),
                )
            }
            Row(Modifier.weight(1f)) {
                SheetSave(
                    AmountText.quickAdd(screen.comesTo, strings, numbers),
                    "quickAdd.add",
                    enabled = canAdd,
                    onSave = model::add,
                )
            }
        }
    }
    return SheetPage(
        barLabel = stringResource(R.string.amount_cancel),
        barTag = "quickAdd.cancel",
        title = stringResource(R.string.logger_quick_add),
        done = state.done,
        isRead = state.screen != null,
        isOut = state.saving,
        step = listOf(state.problem),
        onKey = { returned(it) { if (canAdd) model.add() } },
        foot = { if (!short) actions() },
        body = {
            SheetColumn {
                // Typing starts in the calories, or in the protein when they're there already: once, and not again as the screen is made again. It's
                // begun in the sheet, as the fields are: that's a window of its own, which isn't there yet when the page's effects run.
                LaunchedEffect(Unit) {
                    if (begun) return@LaunchedEffect
                    begun = true
                    val first = if (screen.typed.kcal.isEmpty()) MacroQuickAddField.KCAL else MacroQuickAddField.PROTEIN
                    focus.getValue(first).requestFocus()
                }
                state.problem?.let { problem ->
                    val tryAgain =
                        MessageButton(
                            stringResource(R.string.try_again),
                            "quickAdd.tryAgain",
                        ) { model.tryAgain(problem) }
                    SheetProblem(
                        about = problem,
                        words = AmountText.failed(problem, strings),
                        testTag = "quickAdd.problem",
                        trying = state.saving,
                        tryAgain = tryAgain.takeIf { problem.again != null },
                        dismiss =
                            MessageButton(
                                stringResource(R.string.root_dismiss),
                                "quickAdd.dismiss",
                            ) { model.dismiss(problem) },
                    )
                }
                SheetCard(ofRows = true) {
                    row(MacroQuickAddField.KCAL)
                    row(MacroQuickAddField.PROTEIN)
                }
                screen.comesTo?.let { Footnote(AmountText.note(logFormat().relative(it.day), strings)) }
                Eyebrow(stringResource(R.string.quick_add_optional), Modifier.padding(start = 4.dp, top = 8.dp))
                SheetCard(ofRows = true) {
                    row(MacroQuickAddField.CARBS)
                    row(MacroQuickAddField.FAT)
                    row(MacroQuickAddField.NAME)
                }
                if (short) actions()
            }
        },
    )
}

/**
 * One of the fields. What's typed shows as it's typed while the field has the focus, however long the model takes to say it back, or a
 * letter typed quickly would be lost.
 */
@Composable
private fun QuickAddRow(
    field: MacroQuickAddField,
    value: String,
    onType: (String) -> Unit,
    onFocus: (Boolean) -> Unit,
    enabled: Boolean,
    modifier: Modifier = Modifier,
) {
    var typed by remember { mutableStateOf<String?>(null) }
    val shown = typed ?: value
    val isName = field == MacroQuickAddField.NAME
    InkTextField(
        shown,
        onValueChange = {
            typed = it
            onType(it)
        },
        label = stringResource(field.label),
        invalid = false,
        keyboard = if (isName) KeyboardType.Text else KeyboardType.Decimal,
        testTag = field.tag,
        modifier = modifier,
        suffix = field.unit?.let { stringResource(it) },
        placeholder = if (isName) "" else stringResource(R.string.quick_add_nothing),
        enabled = enabled,
        onFocusChange = { hasIt ->
            typed = if (hasIt) shown else null
            onFocus(hasIt)
        },
    )
}

private val MacroQuickAddField.next: MacroQuickAddField? get() = MacroQuickAddField.entries.getOrNull(ordinal + 1)

private fun MacroQuickAdd.of(field: MacroQuickAddField): String =
    when (field) {
        MacroQuickAddField.KCAL -> kcal
        MacroQuickAddField.PROTEIN -> protein
        MacroQuickAddField.CARBS -> carbs
        MacroQuickAddField.FAT -> fat
        MacroQuickAddField.NAME -> name
    }

private val MacroQuickAddField.tag: String
    get() =
        when (this) {
            MacroQuickAddField.KCAL -> "quickAdd.kcal"
            MacroQuickAddField.PROTEIN -> "quickAdd.protein"
            MacroQuickAddField.CARBS -> "quickAdd.carbs"
            MacroQuickAddField.FAT -> "quickAdd.fat"
            MacroQuickAddField.NAME -> "quickAdd.name"
        }

private val MacroQuickAddField.label: Int
    get() =
        when (this) {
            MacroQuickAddField.KCAL -> R.string.quick_add_calories
            MacroQuickAddField.PROTEIN -> SharedR.string.macro_protein
            MacroQuickAddField.CARBS -> SharedR.string.macro_carbs
            MacroQuickAddField.FAT -> SharedR.string.macro_fat
            MacroQuickAddField.NAME -> R.string.quick_add_name
        }

private val MacroQuickAddField.unit: Int?
    get() =
        when (this) {
            MacroQuickAddField.KCAL -> R.string.quick_add_kcal
            MacroQuickAddField.NAME -> null
            else -> R.string.quick_add_grams
        }
