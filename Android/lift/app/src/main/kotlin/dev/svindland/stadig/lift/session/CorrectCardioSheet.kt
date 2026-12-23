package dev.svindland.stadig.lift.session

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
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
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.CardioField
import dev.svindland.stadig.lift.shared.CardioFieldView
import dev.svindland.stadig.lift.shared.ConditioningDoneView
import dev.svindland.stadig.lift.shared.EditNumber
import dev.svindland.stadig.lift.shared.EditView
import dev.svindland.stadig.lift.shared.LiveText
import dev.svindland.stadig.lift.shared.Rating
import dev.svindland.stadig.lift.shared.RefusedNumber
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/** What the sheet's tags begin with, as iOS's identifiers do. */
private const val SCREEN = "editCardio"

/** "Done: level 8 · 120 floors · 15 min" on a finished piece's own page, and the way to put it right while there is one. */
@Composable
internal fun CardioDoneLine(
    done: ConditioningDoneView,
    onCorrect: () -> Unit,
) {
    val words: @Composable (Modifier) -> Unit = {
        BasicText(
            LiveText.cardioDone(done, strings()),
            modifier = it.testTag("session.cardioDone"),
            style =
                TextStyle(
                    fontSize = 15.sp,
                    lineHeight = 20.sp,
                    fontFeatureSettings = "tnum",
                    color = Ink.text2.resolve(),
                ),
        )
    }
    val correct: @Composable () -> Unit = {
        if (done.canCorrect) {
            LookButton(
                stringResource(R.string.cardio_correct),
                icon = DesignR.drawable.ic_pencil,
                testTag = "session.correctCardio",
                onClick = onCorrect,
            )
        }
    }
    if (largeText()) {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            words(Modifier)
            correct()
        }
    } else {
        Row(
            Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            words(Modifier.weight(1f))
            correct()
        }
    }
}

/**
 * Corrects a finished cardio piece (iOS's `CorrectCardioSheet`): its [numbers], its time and how it went, with the dock's own fields.
 * What it asked for and the heart rate stay. Swift holds the numbers as they stand ([edit]), as it does a set's, so this is their
 * picture and an open correction survives a recreate; see [EditSetSheet] for what is sent when.
 */
@Composable
internal fun CorrectCardioSheet(
    edit: EditView,
    numbers: List<CardioFieldView>,
    problem: BridgeProblem?,
    onRetry: () -> Unit,
    send: (SessionRequest) -> Unit,
) {
    val refusedStepper = remember { BringIntoViewRequester() }
    // The last one refused is the news.
    val refused = edit.refused.lastOrNull()?.number

    fun tap(
        action: String,
        rating: String? = null,
    ) = send(SessionRequest.of(action, itemID = edit.itemID, setID = edit.setID, rating = rating))
    PageSheet(
        tag = "$SCREEN.sheet",
        barLabel = stringResource(R.string.edit_cancel),
        barTag = "$SCREEN.cancel",
        // The sheet swiped away or backed out of is Cancel.
        onDismiss = { tap(SessionActions.EDIT_CANCEL) },
        onBar = { tap(SessionActions.EDIT_CANCEL) },
        foot = {
            CorrectionSave(
                screen = SCREEN,
                enabled = edit.rating != null,
                refused = edit.refused,
                reason = numbers.find { it.field.number() == refused }?.accepts,
                refusedStepper = refusedStepper,
                onSave = { tap(SessionActions.EDIT_SAVE) },
            )
        },
    ) {
        val sheetFocus = LocalFocusManager.current
        SheetHeading(eyebrow = stringResource(R.string.edit_cardio_eyebrow), title = edit.name)
        if (problem != null) {
            BasicText(
                stringResource(R.string.session_problem),
                modifier = Modifier.testTag("$SCREEN.problem").semantics { liveRegion = LiveRegionMode.Polite },
                style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
            )
            InkSecondaryButton(
                stringResource(SharedR.string.try_again),
                testTag = "$SCREEN.retry",
                onClick = onRetry,
            )
        }
        CardioFields(
            numbers,
            CardioEntry(
                screen = SCREEN,
                refused = { RefusedNumber(it.number(), part = null) in edit.refused },
                refusedStepper = refusedStepper,
            ) { action, field, step, text ->
                // A step first sends what is open in a field.
                if (action !in TYPED_ACTIONS) sheetFocus.clearFocus()
                send(
                    SessionRequest.of(
                        action,
                        itemID = edit.itemID,
                        setID = edit.setID,
                        step = step,
                        text = text,
                        draft = SessionActions.DRAFT_EDIT,
                        field = field,
                    ),
                )
            },
        )
        BasicText(
            stringResource(R.string.edit_hint),
            modifier = Modifier.padding(horizontal = 4.dp),
            style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()),
        )
        Column(
            Modifier.fillMaxWidth().inkCard().padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            // One logged with its minutes alone has no rating yet, and is saved with one.
            SectionEyebrow(
                stringResource(R.string.edit_cardio_how),
                detail = if (edit.rating == null) stringResource(R.string.edit_cardio_pick) else null,
            )
            CardioRatings(
                filled = Rating.entries.firstOrNull { it.raw == edit.rating },
                chosen = true,
                screen = SCREEN,
                onRate = {
                    sheetFocus.clearFocus()
                    tap(SessionActions.EDIT_RATING, rating = it.raw)
                },
            )
        }
    }
}

/** What a field is called among a correction's refused numbers. */
private fun CardioField.number() =
    when (this) {
        CardioField.Intensity -> EditNumber.Intensity
        CardioField.Amount -> EditNumber.Amount
        CardioField.Setting -> EditNumber.Setting
        CardioField.Minutes -> EditNumber.Minutes
    }
