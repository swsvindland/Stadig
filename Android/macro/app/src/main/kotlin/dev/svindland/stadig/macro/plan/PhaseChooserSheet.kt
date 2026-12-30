package dev.svindland.stadig.macro.plan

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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.CARD_RADIUS
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.Mark
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.ChooserText
import dev.svindland.stadig.macro.shared.MacroPhaseKind
import dev.svindland.stadig.macro.shared.MacroPlanSheetsState
import dev.svindland.stadig.macro.shared.MacroPlanSheetsViewModel
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.macro.shared.R as SharedR

/**
 * The person's own choice over what's recommended. A tap on a phase starts it, but for a mini-cut, which asks how long first, on a page
 * of its own behind this one ([MiniCutLength]).
 */
@Composable
internal fun PhaseChooserSheet(
    state: MacroPlanSheetsState,
    model: MacroPlanSheetsViewModel,
) {
    val sheet = state.chooser ?: return
    val screen = sheet.screen
    val length = sheet.length
    PageSheet(
        tag = "phaseChooser.sheet",
        barLabel = stringResource(if (sheet.asksLength) R.string.plan_sheet_back else R.string.plan_sheet_cancel),
        barTag = if (sheet.asksLength) "phaseChooser.back" else "phaseChooser.cancel",
        onBar = model::closePhases,
        onDismiss = model::closePhases,
        done = state.isDone,
        // What's under a finger as the phases come, are another day's, or go down for what's said over them.
        step = listOf(screen?.over, state.problem, sheet.unread, sheet.hasChanged),
        page = if (sheet.asksLength) "miniCut" else "phases",
        onBack = if (sheet.asksLength) model::backToPhases else null,
        title = stringResource(if (sheet.asksLength) R.string.mini_cut_title else R.string.chooser_title),
        foot = {
            if (sheet.asksLength) {
                InkButton(
                    stringResource(R.string.mini_cut_start),
                    enabled = state.canChoose && length != null,
                    testTag = "phaseChooser.miniCut.start",
                    onClick = model::startLength,
                )
            }
        },
    ) {
        PlanSheetProblem(state, sheet.unread, sheet.isReading, sheet.hasChanged, "phaseChooser", model)
        if (sheet.asksLength) {
            MiniCutLength(screen?.lengths.orEmpty(), length, state.canChooseLength, onChoose = model::chooseLength)
        } else {
            SheetHeading(
                stringResource(R.string.plan_title),
                stringResource(R.string.chooser_title),
                detail = screen?.let { ChooserText.detail(it, strings()) },
            )
            if (screen != null) Phases(screen.kinds, enabled = state.canChoose, onChoose = model::choose)
        }
    }
}

@Composable
private fun Phases(
    kinds: List<MacroPhaseKind>,
    enabled: Boolean,
    onChoose: (MacroPhaseKind) -> Unit,
) = Column(Modifier.fillMaxWidth().inkCard().clip(RoundedCornerShape(CARD_RADIUS))) {
    for ((index, kind) in kinds.withIndex()) {
        if (index > 0) {
            Box(
                Modifier
                    .padding(start = 16.dp)
                    .fillMaxWidth()
                    .height(1.dp)
                    .background(Ink.hairline.resolve()),
            )
        }
        Phase(kind, enabled) { onChoose(kind) }
    }
}

/** A phase, what it is, and whether it's the one that's recommended. It's dimmed as a button is while it takes no tap. */
@Composable
private fun Phase(
    kind: MacroPhaseKind,
    enabled: Boolean,
    onChoose: () -> Unit,
) = Row(
    Modifier
        .fillMaxWidth()
        .alpha(if (enabled) 1f else 0.4f)
        .testTag("phaseChooser.${kind.id}")
        .clickable(enabled = enabled, role = Role.Button, onClick = onChoose)
        .heightIn(min = TOUCH_TARGET)
        .padding(horizontal = 16.dp, vertical = 12.dp),
    verticalAlignment = Alignment.CenterVertically,
    horizontalArrangement = Arrangement.spacedBy(12.dp),
) {
    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
        LineOrStack(gap = 8.dp, endsTheLine = false) {
            BasicText(
                kind.label,
                style =
                    TextStyle(
                        fontSize = 16.sp,
                        lineHeight = 22.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Ink.text.resolve(),
                    ),
            )
            if (kind.recommended) Pill(stringResource(SharedR.string.plan_offer_recommended), LocalAccent.current)
        }
        ChooserText.explanation(kind.id, strings())?.let {
            BasicText(it, style = captionStyle().copy(color = Ink.text3.resolve()))
        }
    }
    Mark(DesignR.drawable.ic_chevron_right, Ink.text3.resolve(), 13.sp)
}
