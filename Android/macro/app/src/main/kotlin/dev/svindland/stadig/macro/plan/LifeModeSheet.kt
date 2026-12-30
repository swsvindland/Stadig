package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.DayRow
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.MessageButton
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.PickerWords
import dev.svindland.stadig.design.SheetCard
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.design.SheetProblem
import dev.svindland.stadig.design.SheetSave
import dev.svindland.stadig.design.SwitchRow
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.LifeText
import dev.svindland.stadig.macro.shared.MacroLifeModeViewModel
import dev.svindland.stadig.macro.shared.MacroLifeScreen
import dev.svindland.stadig.macro.shared.MacroProblem
import dev.svindland.stadig.macro.shared.ReceiptText
import dev.svindland.stadig.macro.shortDate

/**
 * Starts or changes time away, an illness or a crunch: when it begins, and when it ends or that it runs until it's better. Nothing while
 * [model] hasn't one open.
 */
@Composable
internal fun LifeModeSheet(model: MacroLifeModeViewModel) {
    val shown by model.state.collectAsStateWithLifecycle()
    val state = shown ?: return
    val screen = state.screen?.screen
    // It comes up with its dates, or not until it's known why it can't. One whose period had gone by then never does.
    if (screen == null && state.problem == null) {
        LaunchedEffect(state.done) { if (state.done) model.close() }
        return
    }
    PageSheet(
        tag = "lifeMode.sheet",
        barLabel = stringResource(R.string.life_cancel),
        barTag = "lifeMode.cancel",
        onBar = model::close,
        onDismiss = model::close,
        done = state.done,
        step = listOf(state.problem),
        foot = {
            SheetSave(
                stringResource(R.string.life_save),
                "lifeMode.save",
                enabled = screen?.canSave == true && state.showsAllThatsSet && !state.saving,
                onSave = model::save,
            )
        },
    ) { close ->
        if (screen != null) {
            SheetHeading(
                eyebrow = LifeText.eyebrow(screen, strings()),
                title = screen.label,
                detail = LifeText.purpose(screen.kind, strings()),
            )
        }
        state.problem?.let { problem ->
            // Before there's anything else on the sheet, that's what there is to let go of.
            Failed(problem, state.saving, model) { if (screen == null) close(model::close) else model.dismiss(problem) }
        }
        if (screen == null) return@PageSheet
        Eyebrow(stringResource(R.string.life_when), Modifier.padding(horizontal = 4.dp).semantics { heading() })
        When(screen, model)
        if (!screen.isNew) {
            if (screen.canEndToday) {
                InkSecondaryButton(
                    stringResource(R.string.life_end_today),
                    testTag = "lifeMode.endToday",
                    enabled = !state.saving,
                    onClick = model::endToday,
                )
            }
            InkSecondaryButton(
                stringResource(R.string.life_delete),
                testTag = "lifeMode.delete",
                enabled = !state.saving,
                destructive = true,
                onClick = model::delete,
            )
        }
    }
}

/** Its dates. The end is one the period can have: the calendar has none before the start. */
@Composable
private fun When(
    screen: MacroLifeScreen,
    model: MacroLifeModeViewModel,
) = SheetCard(ofRows = true) {
    val draft = screen.draft
    val words = PickerWords(stringResource(R.string.life_cancel), stringResource(R.string.life_ok))
    val locale = textLocale()
    DayRow(
        stringResource(R.string.life_starts),
        draft.start,
        shortDate(draft.start, locale),
        "lifeMode.start",
        words,
        onPick = model::moveStart,
    )
    if (screen.allowsOpenEnd) {
        SwitchRow(
            stringResource(R.string.life_open_ended),
            on = draft.openEnded,
            tag = "lifeMode.openEnded",
            onChange = model::setOpenEnded,
        )
    }
    if (!draft.openEnded) {
        DayRow(
            stringResource(R.string.life_ends),
            screen.until,
            shortDate(screen.until, locale),
            "lifeMode.end",
            words,
            first = draft.start,
            onPick = model::moveEnd,
        )
    }
}

@Composable
private fun Failed(
    problem: MacroProblem,
    saving: Boolean,
    model: MacroLifeModeViewModel,
    onDismiss: () -> Unit,
) = SheetProblem(
    about = problem,
    words = ReceiptText.failed(problem, planShows = true, strings()) ?: stringResource(R.string.life_problem),
    testTag = "lifeMode.problem",
    trying = saving,
    tryAgain =
        MessageButton(stringResource(R.string.try_again), "lifeMode.tryAgain") { model.tryAgain(problem) }
            .takeIf { problem.again != null },
    dismiss = MessageButton(stringResource(R.string.root_dismiss), "lifeMode.dismiss", onDismiss),
)
