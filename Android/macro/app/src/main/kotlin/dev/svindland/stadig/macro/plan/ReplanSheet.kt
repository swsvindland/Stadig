package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.MacroPlanSheetsState
import dev.svindland.stadig.macro.shared.MacroPlanSheetsViewModel

/**
 * Replan: the plan from today for the goals as they are, with the goals it's for under what it is. Nothing is saved until it's used, or
 * a phase is chosen over it, in a sheet over this one.
 */
@Composable
internal fun ReplanSheet(
    state: MacroPlanSheetsState,
    model: MacroPlanSheetsViewModel,
) {
    val sheet = state.replan ?: return
    val offer = sheet.offer
    PageSheet(
        tag = "replan.sheet",
        barLabel = stringResource(R.string.plan_sheet_cancel),
        barTag = "replan.cancel",
        onBar = model::closeReplan,
        onDismiss = model::closeReplan,
        done = state.isDone,
        // What's under a finger as the plan comes, is another day's, or goes down for what's said over it.
        step = listOf(offer?.id, state.problem, sheet.unread, sheet.hasChanged),
        title = stringResource(R.string.replan_title),
        foot = {
            InkButton(
                stringResource(R.string.replan_use),
                enabled = state.canReplan,
                testTag = "replan.use",
                onClick = model::useReplan,
            )
            ChooseAnother("replan.choose", enabled = state.canReplan, weight = FontWeight.SemiBold) {
                if (offer != null) model.chooseOver(offer.id)
            }
        },
    ) {
        if (state.chooser == null) {
            PlanSheetProblem(state, sheet.unread, sheet.isReading, sheet.hasChanged, "replan", model)
        }
        if (offer != null || sheet.unread == null) {
            PlanCard(spacing = 12.dp) {
                CardEyebrow(stringResource(R.string.replan_title), color = LocalAccent.current)
                if (offer == null) {
                    BasicText(
                        stringResource(R.string.replan_working),
                        modifier = Modifier.testTag("replan.working"),
                        style = bodyStyle().copy(color = Ink.text2.resolve()),
                    )
                } else {
                    OfferWords(offer, name = "replan")
                    if (offer.givesWay) GivesWay()
                }
            }
        }
        if (state.chooser != null) PhaseChooserSheet(state, model)
    }
}
