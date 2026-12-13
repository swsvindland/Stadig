package dev.svindland.stadig.lift.session

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.EditView
import dev.svindland.stadig.lift.shared.Rating
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.lift.shared.SetKind
import dev.svindland.stadig.lift.shared.labelRes
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * Corrects a logged set (iOS's `EditSetSheet`): the weight, the reps, a rest-pause or drop set's parts and how it felt. Swift
 * holds the numbers as they stand (`edit`), so the sheet is only its picture: a step or a typed number is a request that
 * names the set, and the answer redraws it, which is why an open correction survives a recreate. Save and Cancel end it.
 *
 * A number typed into a field is sent when the field loses focus, which a tap on Save or a rating doesn't do in touch mode: so
 * each of those lets go of the focus first, and what was typed is sent before it (the dock does the same). Cancel doesn't: a
 * typed edit is dropped with the correction, as Swift drops it once the correction is closed (ruling P112).
 */
@Composable
internal fun EditSetSheet(
    edit: EditView,
    typedInvalid: Boolean,
    problem: BridgeProblem?,
    onRetry: () -> Unit,
    send: (SessionRequest) -> Unit,
) {
    val strings = strings()
    // Which field was last typed into: a refusal is said under that one.
    var typed by rememberSaveable { mutableStateOf<String?>(null) }

    fun about(
        action: String,
        step: Int? = null,
        text: String? = null,
        rating: String? = null,
        draft: Boolean = false,
    ) = SessionRequest.of(
        action,
        itemID = edit.itemID,
        setID = edit.setID,
        step = step,
        text = text,
        rating = rating,
        draft = if (draft) SessionActions.DRAFT_EDIT else null,
    )
    PageSheet(
        tag = "editSet.sheet",
        barLabel = stringResource(R.string.edit_cancel),
        barTag = "editSet.cancel",
        // The sheet swiped away or backed out of is Cancel.
        onDismiss = { send(about(SessionActions.EDIT_CANCEL)) },
        onBar = { send(about(SessionActions.EDIT_CANCEL)) },
        foot = {
            val focus = LocalFocusManager.current
            InkButton(
                stringResource(R.string.edit_save),
                enabled = true,
                testTag = "editSet.save",
                onClick = {
                    // What is typed is sent now, in the queue before Save. The sheet stays until Swift's answer closes the
                    // correction: a Save that fails leaves it here, with the problem said in it, to Save again.
                    focus.clearFocus()
                    send(about(SessionActions.EDIT_SAVE))
                },
            )
        },
    ) {
        val focus = LocalFocusManager.current
        // Every request but a typed one first sends what is open in a field.
        val sendCommitted: (SessionRequest) -> Unit = { request ->
            if (request.action !in TYPED_ACTIONS) focus.clearFocus()
            send(request)
        }
        SheetHeading(eyebrow = stringResource(R.string.edit_eyebrow), title = edit.name)
        if (problem != null) {
            BasicText(
                stringResource(R.string.session_problem),
                modifier = Modifier.testTag("editSet.problem").semantics { liveRegion = LiveRegionMode.Polite },
                style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
            )
            InkSecondaryButton(stringResource(SharedR.string.try_again), testTag = "editSet.retry", onClick = onRetry)
        }
        LoadAndReps(
            load = edit.load,
            loadTitle = edit.loadTitle,
            reps = edit.reps,
            repsLabel = stringResource(R.string.logger_reps),
            // The correction keeps its titles, as iOS's does.
            showsLoadTitle = true,
            showsRepsTitle = true,
            tagPrefix = "editSet",
            request = { action, step, text -> about(action, step = step, text = text, draft = true) },
            send = sendCommitted,
            refused = { field -> typedInvalid && typed == field },
            onTyped = { typed = it },
        )
        edit.parts?.let { parts ->
            SetPartsRow(
                parts,
                PartsTarget.edit(edit),
                sendCommitted,
                typedInvalid = typedInvalid && typed == "part",
                onTyped = { typed = "part" },
            )
        }
        BasicText(
            stringResource(R.string.edit_hint),
            modifier = Modifier.padding(horizontal = 4.dp),
            style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()),
        )
        if (edit.kind == SetKind.Rated) {
            Column(
                Modifier.fillMaxWidth().inkCard().padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                SectionEyebrow(stringResource(R.string.edit_felt))
                Choices(
                    options = Rating.entries.map { it.raw to strings.get(it.labelRes()) },
                    selected = edit.rating.orEmpty(),
                    tagPrefix = "editSet.rating",
                    onSelect = { raw -> sendCommitted(about(SessionActions.EDIT_RATING, rating = raw)) },
                )
            }
        }
    }
}
