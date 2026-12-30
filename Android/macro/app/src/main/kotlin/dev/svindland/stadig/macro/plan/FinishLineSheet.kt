package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.layout.fillMaxWidth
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
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Footnote
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.MessageButton
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.SheetCard
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.design.SheetProblem
import dev.svindland.stadig.design.SheetSave
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.NumeralField
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.amount.isWindowShort
import dev.svindland.stadig.macro.rememberTyping
import dev.svindland.stadig.macro.savesOnEnter
import dev.svindland.stadig.macro.shared.LifeText
import dev.svindland.stadig.macro.shared.MacroFinishLine
import dev.svindland.stadig.macro.shared.MacroFinishLineViewModel
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.macro.shared.MacroProblem
import dev.svindland.stadig.macro.shared.ReceiptText

/**
 * Sets the finish line: a waist typed in the person's own unit, or the default (0.46 of their height) again. Typing the default as it's
 * shown keeps it the default, which is Swift's to see. Nothing while [model] hasn't it open.
 */
@Composable
internal fun FinishLineSheet(model: MacroFinishLineViewModel) {
    val shown by model.state.collectAsStateWithLifecycle()
    val state = shown ?: return
    val comesTo = state.screen?.comesTo
    // It comes up with the waist in it, or not until it's known why it can't.
    if (comesTo == null && state.problem == null) return
    // With the keyboard up there's little left on a phone on its side, so there Save comes last in what scrolls.
    val short = isWindowShort()
    val canSave = comesTo?.canSave == true && state.showsAllThatsSet && !state.saving
    val save: @Composable () -> Unit = {
        SheetSave(
            stringResource(R.string.finish_line_save),
            "finishLine.save",
            enabled = canSave,
            onSave = model::save,
        )
    }
    PageSheet(
        tag = "finishLine.sheet",
        barLabel = stringResource(R.string.finish_line_cancel),
        barTag = "finishLine.cancel",
        onBar = model::close,
        onDismiss = model::close,
        done = state.done,
        step = listOf(state.problem),
        foot = { if (!short) save() },
    ) { close ->
        SheetHeading(
            eyebrow = stringResource(R.string.finish_line_plan),
            title = stringResource(R.string.finish_line_title),
            detail = stringResource(R.string.finish_line_detail),
        )
        state.problem?.let { problem ->
            // Before there's anything else on the sheet, that's what there is to let go of.
            Failed(problem, state.saving, model) {
                if (comesTo ==
                    null
                ) {
                    close(model::close)
                } else {
                    model.dismiss(problem)
                }
            }
        }
        val line = comesTo?.line ?: return@PageSheet
        SheetCard {
            val onSave = if (canSave) model::save else null
            Waist(state.screen?.text, line, enabled = !state.saving, onType = model::type, onSave)
        }
        Footnote(LifeText.note(line, strings(), numberLocale()))
        if (!line.isDefault) {
            InkSecondaryButton(
                LifeText.useDefault(line, strings(), numberLocale()),
                testTag = "finishLine.default",
                enabled = !state.saving,
                onClick = model::useDefault,
            )
        }
        if (short) save()
    }
}

/** The waist in its field: what's [typed], or the line's own while nothing is. The keyboard is up as the sheet is, as on iOS. */
@Composable
private fun Waist(
    typed: String?,
    line: MacroFinishLine,
    enabled: Boolean,
    onType: (String) -> Unit,
    onSave: (() -> Unit)?,
) {
    val set = MacroNumbers.marked(line.waist, numberLocale())
    val focus = remember { FocusRequester() }
    var begun by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        // Once, and not again as the screen is made again.
        if (!begun) focus.requestFocus()
        begun = true
    }
    NumeralField(
        typed ?: set,
        nothing = set,
        line.unit,
        label = LifeText.field(line, strings()),
        tag = "finishLine.field",
        base = 48,
        KeyboardType.Decimal,
        enabled,
        rememberTyping(),
        onType,
        Modifier.fillMaxWidth(),
        field = Modifier.focusRequester(focus).savesOnEnter(onSave),
    )
}

@Composable
private fun Failed(
    problem: MacroProblem,
    saving: Boolean,
    model: MacroFinishLineViewModel,
    onDismiss: () -> Unit,
) = SheetProblem(
    about = problem,
    words = ReceiptText.failed(problem, planShows = true, strings()) ?: stringResource(R.string.finish_line_problem),
    testTag = "finishLine.problem",
    trying = saving,
    tryAgain =
        MessageButton(stringResource(R.string.try_again), "finishLine.tryAgain") { model.tryAgain(problem) }
            .takeIf { problem.again != null },
    dismiss = MessageButton(stringResource(R.string.root_dismiss), "finishLine.dismiss", onDismiss),
)
