package dev.svindland.stadig.lift.session

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Announcement
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkDialog
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.InkTextField
import dev.svindland.stadig.design.Said
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.shared.GymText
import dev.svindland.stadig.lift.shared.WeightStepScreen
import dev.svindland.stadig.lift.shared.WeightStepSheet
import dev.svindland.stadig.lift.shared.WeightStepViewModel
import dev.svindland.stadig.lift.sheets.ProblemOnSheet
import dev.svindland.stadig.swift.SheetState
import dev.svindland.stadig.lift.shared.R as SharedR

/** Asks how far one exercise's machine moves, from any of a session's menus ([WeightStepDialog]). Nothing where no session's page is. */
internal val LocalWeightSteps = staticCompositionLocalOf<(exerciseID: String) -> Unit> { {} }

/**
 * "Leg Press steps": what the exercise goes up by at the person's gym, typed in the gym's unit, or back to the gym's own. − and + move by
 * it from then on, and the sessions after plan on it. A number that can't be one is said here, and it stays open.
 */
@Composable
internal fun WeightStepDialog(model: WeightStepViewModel) {
    val state by model.state.collectAsStateWithLifecycle()
    val sheet = state ?: return
    val steps = sheet.screen?.answer
    LaunchedEffect(sheet.done) { if (sheet.done) model.close() }
    // Nothing's asked before Swift has said what there is, and what couldn't be read is said by the page under it.
    if (sheet.done || steps == null) return
    InkDialog("steps.dialog", onDismiss = model::close) { Steps(sheet, steps, model) }
}

@Composable
private fun Steps(
    sheet: SheetState<WeightStepSheet>,
    steps: WeightStepScreen,
    model: WeightStepViewModel,
) {
    val locale = numberLocale()
    val text = sheet.screen?.typed ?: GymText.stepToTypeOver(steps, locale)
    val refused = stringResource(SharedR.string.steps_refused)
    val field = remember { BringIntoViewRequester() }
    var announcement by remember { mutableStateOf(Announcement("", 0)) }
    // The field is off while its Save is out, and that takes the focus from it. What failed or was refused is to be typed over from there.
    val focus = remember { FocusRequester() }
    var isTyping by remember { mutableStateOf(false) }
    val saving by rememberUpdatedState(sheet.saving)
    LaunchedEffect(sheet.saving) { if (!sheet.saving && isTyping) focus.requestFocus() }
    RefusalNews(sheet.screen?.refusals ?: 0, refused, field) { announcement = announcement.say(it) }
    BasicText(
        stringResource(SharedR.string.steps_title, steps.name),
        Modifier.semantics { heading() },
        style = TextStyle(fontSize = 20.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
    )
    BasicText(
        stringResource(SharedR.string.steps_detail, steps.gym, steps.unit),
        style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.text2.resolve()),
    )
    InkTextField(
        value = text,
        onValueChange = model::type,
        label = stringResource(SharedR.string.session_weight_steps),
        invalid = steps.refused,
        keyboard = KeyboardType.Decimal,
        testTag = "steps.field",
        suffix = steps.unit,
        message = if (steps.refused) refused else null,
        stacked = true,
        enabled = !sheet.saving,
        onFocusChange = { if (it || !saving) isTyping = it },
        modifier = Modifier.fillMaxWidth().focusRequester(focus).bringIntoViewRequester(field),
    )
    sheet.problem?.let { ProblemOnSheet(it, "steps", trying = sheet.saving, onDismiss = null) }
    Box {
        InkButton(
            stringResource(SharedR.string.sheet_save),
            enabled = !sheet.saving,
            testTag = "steps.save",
            onClick = { model.save(text) },
        )
        Said(announcement, tag = "steps.announcement")
    }
    GymText.useTheGyms(steps, strings(), locale)?.let {
        InkSecondaryButton(it, testTag = "steps.reset", enabled = !sheet.saving, onClick = model::reset)
    }
    InkSecondaryButton(
        stringResource(SharedR.string.sheet_cancel),
        testTag = "steps.cancel",
        onClick = model::close,
    )
}
