package dev.svindland.stadig.lift.session

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.LocalPressPlaces
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.rememberLeavingAField
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.EditView
import dev.svindland.stadig.lift.shared.Rating
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.lift.shared.SetKind
import dev.svindland.stadig.lift.shared.labelRes

/**
 * Corrects a logged set (iOS's `EditSetSheet`): the weight, the reps, a rest-pause or drop set's parts and how it felt. Swift
 * holds the numbers as they stand (`edit`), so the sheet is only its picture: a step or a typed number is a request that
 * names the set, and the answer redraws it, which is why an open correction survives a recreate. Save and Cancel end it, but
 * for a Save over a number that was refused, which Swift holds ([CorrectionSave]).
 *
 * A number typed into a field is sent when the field loses focus, which a tap on Save, Try again or a rating doesn't do in touch
 * mode: so each of those lets go of the field first, and what was typed is sent before it. Cancel doesn't: a typed edit is dropped
 * with the correction, as Swift drops it once the correction is closed (ruling P112).
 */
@Composable
internal fun EditSetSheet(
    edit: EditView,
    problem: SessionProblem?,
    send: (SessionRequest) -> Unit,
) {
    val strings = strings()
    val refused = RefusedNumbers(edit.refused, remember { BringIntoViewRequester() })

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
        // The sheet swiped away or backed out of is Cancel. The sheet is down by then, so one that fails is said on the page.
        onDismiss = { send(about(SessionActions.EDIT_CANCEL)) },
        onBar = { send(about(SessionActions.EDIT_CANCEL)) },
        foot = {
            CorrectionSave(
                screen = "editSet",
                enabled = true,
                news = edit.refusedNews,
                reason = refusedReason(edit.refused, cardio = null),
                refusedStepper = refused.stepper,
                // One that fails leaves the sheet here, with the problem said in it, to Save again.
                onSave = { send(about(SessionActions.EDIT_SAVE)) },
            )
        },
    ) {
        val leaveField = rememberLeavingAField()
        // Every request but a typed one first sends what is open in a field.
        val sendCommitted: (SessionRequest) -> Unit = { request ->
            if (request.action !in TYPED_ACTIONS) leaveField()
            send(request)
        }
        SheetHeading(eyebrow = stringResource(R.string.edit_eyebrow), title = edit.name)
        if (problem != null) CorrectionProblem(problem, "editSet")
        // A burst more or less makes the sheet taller or shorter, and the reps move as well.
        val places = placesThatMoveWith(edit.parts?.parts?.size ?: 0)
        CompositionLocalProvider(LocalPressPlaces provides places) {
            Column(
                Modifier.fillMaxWidth().ignoringSecondTap(places.moves.intValue, fromTheFirst = false, places),
                // The sheet's own.
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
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
                    refused = refused,
                )
                edit.parts?.let { SetPartsRow(it, PartsTarget.edit(edit), sendCommitted, refused) }
            }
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

/**
 * What failed with a correction open, said in its sheet: the page's words are behind it. [screen] is what its identifiers begin with.
 * What's still in a field goes ahead of its button, as it does of Save.
 */
@Composable
internal fun CorrectionProblem(
    problem: SessionProblem,
    screen: String,
) {
    val leaveField = rememberLeavingAField()
    BasicText(
        stringResource(problem.words),
        modifier = Modifier.testTag("$screen.problem").semantics { liveRegion = LiveRegionMode.Polite },
        style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
    )
    InkSecondaryButton(
        stringResource(problem.button),
        testTag = "$screen.${problem.tag}",
        onClick = {
            leaveField()
            problem.onButton()
        },
    )
}
