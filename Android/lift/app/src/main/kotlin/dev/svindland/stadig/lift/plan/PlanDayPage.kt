package dev.svindland.stadig.lift.plan

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.shared.PlanDayView
import dev.svindland.stadig.lift.shared.PlanDayViewModel
import dev.svindland.stadig.lift.shared.PlanHeatView
import dev.svindland.stadig.lift.shared.PlanSlotView
import dev.svindland.stadig.lift.shared.PlanText
import dev.svindland.stadig.lift.today.stacksForLargeText
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * A day in full: a card for each part of the session, with every exercise in it, what's asked of it and why it's there. A tap on one opens
 * its page ([onExercise]), as the sauna's or the steam room's does.
 */
@Composable
internal fun PlanDayPage(
    model: PlanDayViewModel,
    onBack: () -> Unit,
    onExercise: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val screen = state.screen
    val day = screen?.day
    // The block was replanned, or its day has gone from it.
    val gone = screen != null && day == null
    LaunchedEffect(gone) { if (gone) onBack() }
    PlanSubpage(
        "plan.dayPage",
        eyebrow = day?.let { PlanText.dayEyebrow(it, strings()) }.orEmpty(),
        title = day?.name,
        problem = state.problem != null,
        onBack = onBack,
        onRetry = model::retry,
        modifier = modifier,
    ) { if (day != null) Day(day, onExercise) }
}

@Composable
private fun Day(
    day: PlanDayView,
    onExercise: (String) -> Unit,
) {
    val strings = strings()
    for (block in day.blocks) {
        RowCard(
            block.label,
            block.slots.map { slot -> { SlotRow(slot, onOpen = { onExercise(slot.exerciseID) }) } },
            Modifier.testTag("day.block"),
            PlanText.blockMinutes(block, strings),
        )
    }
    day.heat?.let { heat ->
        RowCard(
            day.recoveryLabel,
            listOf({ HeatRow(heat, onOpen = { onExercise(heat.exerciseID) }) }),
            Modifier.testTag("day.recovery"),
            stringResource(SharedR.string.plan_optional),
        )
    }
    RowCard(
        stringResource(SharedR.string.plan_overflow),
        day.overflow.map { title -> { PlanRow(minHeight = 44.dp) { CardText(title) } } },
        Modifier.testTag("day.overflow"),
    )
    Caption(
        stringResource(SharedR.string.plan_day_footer),
        Modifier.padding(horizontal = 4.dp).testTag("day.footer"),
    )
}

/** An exercise, and what's asked of it at its end, or under it at large text. */
@Composable
private fun SlotRow(
    slot: PlanSlotView,
    onOpen: () -> Unit,
) {
    val strings = strings()
    AmountRow("day.slot", slot.name, slot.amount?.let { PlanText.amount(it, strings) }, onOpen) {
        PlanText.strengthLine(slot, strings)?.let { Caption(it) }
        slot.line?.let { Caption(it, Modifier.testTag("plan.styleLine"), Ink.text2.resolve()) }
        slot.reason?.let { Caption(it, ink = Ink.text2.resolve()) }
        PlanText.inTheRests(slot, strings)?.let { Caption(it) }
    }
}

/** The sauna or steam room after the session, as an exercise's row is. */
@Composable
private fun HeatRow(
    heat: PlanHeatView,
    onOpen: () -> Unit,
) {
    AmountRow("day.heat", heat.name, PlanText.minutes(heat.minutes, strings()), onOpen) {
        Caption(stringResource(SharedR.string.plan_heat_detail), ink = Ink.text2.resolve())
    }
}

@Composable
private fun AmountRow(
    tag: String,
    name: String,
    amount: String?,
    onOpen: () -> Unit,
    lines: @Composable () -> Unit,
) {
    val value: @Composable (Modifier) -> Unit = { modifier ->
        amount?.let {
            BasicText(
                it,
                modifier = modifier,
                style =
                    TextStyle(
                        fontSize = 15.sp,
                        lineHeight = 20.sp,
                        fontWeight = FontWeight.SemiBold,
                        fontFeatureSettings = "tnum",
                        color = Ink.text2.resolve(),
                    ),
            )
        }
    }
    val stacked = stacksForLargeText()
    PlanRow(Modifier.testTag(tag).clickable(role = Role.Button, onClick = onOpen), minHeight = 48.dp) {
        // In a row of their own: lined up with each other, they'd otherwise sit at the top of one that's taller than they are.
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Column(Modifier.weight(1f).alignByBaseline(), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                RowName(name)
                if (stacked) value(Modifier)
                lines()
            }
            if (!stacked) value(Modifier.alignByBaseline())
        }
    }
}
