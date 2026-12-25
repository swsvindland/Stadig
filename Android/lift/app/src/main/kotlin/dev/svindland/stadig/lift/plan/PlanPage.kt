package dev.svindland.stadig.lift.plan

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.DropdownMenu
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.CoversThePage
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSwitch
import dev.svindland.stadig.design.RoundButton
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.tellsOfEnter
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.dayPatterns
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.shared.PlanOptionsView
import dev.svindland.stadig.lift.shared.PlanScreen
import dev.svindland.stadig.lift.shared.PlanText
import dev.svindland.stadig.lift.shared.PlanViewModel
import dev.svindland.stadig.lift.today.PageHeading
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * Plan, for [model]: the block and its weeks, the next one when it's near, what's out of step, what the block favours, this week's
 * sessions and the life modes. With no block it says so, and offers the assessment.
 *
 * [onWhy], [onEveryDay] and [onDay] (a block's id and a day's) open its pages, and [onSession] a session that's done, in full. [launchDay]
 * is a debug launch's: the next day's page opens as soon as there is one, and [onLaunched] says it has. [onRetry] is Try again's, for a page
 * that couldn't be read.
 */
@Composable
internal fun PlanPage(
    model: PlanViewModel,
    onWhy: () -> Unit,
    onEveryDay: () -> Unit,
    onDay: (String, String) -> Unit,
    onSession: (String) -> Unit,
    modifier: Modifier = Modifier,
    launchDay: Boolean = false,
    onLaunched: () -> Unit = {},
    onRetry: () -> Unit = model::retry,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val block = state.screen?.block
    LaunchedEffect(launchDay, block?.id) {
        val day = block?.let { it.nextDayID ?: it.days.firstOrNull()?.dayID }
        if (launchDay && day != null) {
            onDay(block.id, day)
            onLaunched()
        }
    }
    PlanContent(
        state,
        OnPlan(onRetry, model::prioritise, model::startAssessment, onWhy, onEveryDay, onDay, onSession),
        modifier,
    )
}

/** What a tap on Plan does. */
internal class OnPlan(
    val retry: () -> Unit = {},
    val prioritise: (Boolean) -> Unit = {},
    val startAssessment: () -> Unit = {},
    val why: () -> Unit = {},
    val everyDay: () -> Unit = {},
    val day: (String, String) -> Unit = { _, _ -> },
    val session: (String) -> Unit = {},
)

@Composable
internal fun PlanContent(
    state: PageState<PlanScreen>,
    onPlan: OnPlan,
    modifier: Modifier = Modifier,
) {
    val screen = state.screen
    PlanColumn("plan.screen", problem = state.problem != null, modifier) {
        // Nothing before the first answer: the title would move down as what goes over it came.
        if (screen != null || state.problem != null) {
            PageHeading(
                eyebrow = screen?.block?.let { PlanText.eyebrow(it, strings(), dayPatterns(), textLocale()) },
                title = stringResource(SharedR.string.plan_title),
                eyebrowTag = "plan.eyebrow",
            ) { screen?.let { OptionsMenu(it.options, onPlan.prioritise) } }
        }
        if (state.problem != null) PlanProblem(onPlan.retry)
        if (screen != null) {
            // A card that comes or goes moves what's under it, and the second tap of two would land on that.
            Column(
                Modifier.ignoringSecondTap(screen.places(), fromTheFirst = false),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) { Cards(screen, onPlan) }
        }
    }
}

/** The page's cards, in iOS's order. */
@Composable
private fun Cards(
    screen: PlanScreen,
    onPlan: OnPlan,
) {
    val block = screen.block
    if (block != null) {
        BlockCard(block, onPlan.why)
        screen.prompt?.let { NextBlockCard(it) }
        screen.replan?.let { OutOfStepCard(it) }
        screen.priorities?.let { PrioritiesCard(it) }
        screen.week?.let { week ->
            ThisWeekCard(
                week,
                block.days.size,
                onDay = { onPlan.day(block.id, it) },
                onSession = onPlan.session,
                onEveryDay = onPlan.everyDay,
            )
        }
    } else {
        NoBlockCard(screen.canStartAssessment, onPlan.startAssessment)
    }
    LifeCard(screen.life)
}

/** What puts a card on the page or takes one off it: while these are the same, everything is where it was. */
private fun PlanScreen.places(): List<Any?> =
    listOf(block?.id, prompt?.kind, replan?.reasons, priorities?.size, week?.rows?.map { it.day to it.state })

/** iOS's card, with a way on that it hasn't (P161): someone whose setup ended without a block has no other. */
@Composable
private fun NoBlockCard(
    canStart: Boolean,
    onStart: () -> Unit,
) {
    Column(
        Modifier
            .fillMaxWidth()
            .testTag("plan.noBlock")
            .inkCard()
            .padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Mark(R.drawable.ic_welcome_calendar, 32.dp, Ink.text3.resolve())
        CardTitle(stringResource(SharedR.string.plan_no_block))
        BasicText(
            stringResource(SharedR.string.plan_no_block_detail),
            style =
                TextStyle(
                    fontSize = 15.sp,
                    lineHeight = 20.sp,
                    textAlign = TextAlign.Center,
                    color = Ink.text2.resolve(),
                ),
        )
        if (canStart) {
            InkButton(
                stringResource(SharedR.string.plan_start_assessment),
                enabled = true,
                testTag = "plan.startAssessment",
                onClick = onStart,
                modifier = Modifier.padding(top = 8.dp),
            )
        }
    }
}

/** The header's menu. The switch shows what Swift has saved, so it moves once that has answered. */
@Composable
private fun OptionsMenu(
    options: PlanOptionsView,
    onPrioritise: (Boolean) -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    Box {
        RoundButton(
            icon = DesignR.drawable.ic_more,
            description = stringResource(SharedR.string.plan_options),
            tag = "plan.options",
            onClick = { open = true },
        )
        if (open) CoversThePage()
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, Modifier.tellsOfEnter()) {
            Eyebrow(
                stringResource(SharedR.string.plan_options_next_block),
                Modifier.padding(horizontal = 12.dp, vertical = 8.dp).semantics { heading() },
            )
            Row(
                Modifier
                    .testTag("plan.prioritise")
                    .toggleable(options.autoPrioritise, role = Role.Switch) {
                        open = false
                        onPrioritise(it)
                    }.heightIn(min = 48.dp)
                    .padding(horizontal = 12.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                BasicText(
                    stringResource(SharedR.string.plan_prioritise),
                    modifier = Modifier.weight(1f, fill = false),
                    style = TextStyle(fontSize = 16.sp, color = Ink.text.resolve()),
                )
                InkSwitch(options.autoPrioritise)
            }
        }
    }
}
