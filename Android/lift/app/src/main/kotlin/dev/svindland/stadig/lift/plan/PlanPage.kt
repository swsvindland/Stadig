package dev.svindland.stadig.lift.plan

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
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
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.tellsOfEnter
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.dayPatterns
import dev.svindland.stadig.lift.lifemodes.LifeModeSheet
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.shared.PlanOptionsView
import dev.svindland.stadig.lift.shared.PlanScreen
import dev.svindland.stadig.lift.shared.PlanText
import dev.svindland.stadig.lift.shared.PlanViewModel
import dev.svindland.stadig.lift.shared.SettingsText
import dev.svindland.stadig.lift.shared.TodaySheet
import dev.svindland.stadig.lift.shared.TodaySheetsViewModel
import dev.svindland.stadig.lift.today.PageHeading
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * Plan, for [model]: the block and its weeks, the next one when it's near, what's out of step, what the block favours, this week's
 * sessions and the life modes. With no block it says so, and offers the assessment.
 *
 * [onWhy], [onEveryDay] and [onDay] (a block's id and a day's) open its pages, [onSession] a session that's done, in full, [onFocus] and
 * [onSettings] Settings', and [onNextBlock] the sheet that plans the next block, or rebuilds one. [sheets] has the life modes' sheets over
 * it. [launchDay] is a debug launch's: the next day's page opens as soon as there is one, and [onLaunched] says it has; [launchSheet] is a
 * sheet it opens, and [onSheetLaunched] says so. [onRetry] is Try again's, for a page that couldn't be read.
 */
@Composable
internal fun PlanPage(
    model: PlanViewModel,
    sheets: TodaySheetsViewModel,
    onWhy: () -> Unit,
    onEveryDay: () -> Unit,
    onDay: (String, String) -> Unit,
    onNextBlock: (replan: Boolean) -> Unit,
    onSession: (String) -> Unit,
    onFocus: () -> Unit,
    onSettings: () -> Unit,
    modifier: Modifier = Modifier,
    launchDay: Boolean = false,
    onLaunched: () -> Unit = {},
    launchSheet: TodaySheet? = null,
    onSheetLaunched: () -> Unit = {},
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
    LaunchedEffect(launchSheet) {
        if (launchSheet != null) {
            sheets.open(launchSheet)
            onSheetLaunched()
        }
    }
    val sheet by sheets.sheet.collectAsStateWithLifecycle()
    PlanContent(
        state,
        OnPlan(
            onRetry,
            model::prioritise,
            model::startAssessment,
            onWhy,
            onEveryDay,
            onDay,
            onNextBlock,
            sheets::open,
            onSession,
            onFocus,
            onSettings,
        ),
        modifier,
        sheet,
    )
    // A life mode's is the only one of Today's sheets that opens here.
    if (sheet != null) {
        CoversThePage()
        LifeModeSheet(sheets)
    }
}

/** What a tap on Plan does. */
internal class OnPlan(
    val retry: () -> Unit = {},
    val prioritise: (Boolean) -> Unit = {},
    val startAssessment: () -> Unit = {},
    val why: () -> Unit = {},
    val everyDay: () -> Unit = {},
    val day: (String, String) -> Unit = { _, _ -> },
    /** Plans the next block, or with true rebuilds one that's planned. */
    val nextBlock: (replan: Boolean) -> Unit = {},
    val life: (TodaySheet) -> Unit = {},
    val session: (String) -> Unit = {},
    /** The areas to bring up. */
    val focus: () -> Unit = {},
    val settings: () -> Unit = {},
)

@Composable
internal fun PlanContent(
    state: PageState<PlanScreen>,
    onPlan: OnPlan,
    modifier: Modifier = Modifier,
    sheet: TodaySheet? = null,
) {
    val screen = state.screen
    PlanColumn("plan.screen", state, modifier) {
        // Nothing before the first answer: the title would move down as what goes over it came.
        if (screen != null || state.problem != null) {
            PageHeading(
                eyebrow = screen?.block?.let { PlanText.eyebrow(it, strings(), dayPatterns(), textLocale()) },
                title = stringResource(SharedR.string.plan_title),
                eyebrowTag = "plan.eyebrow",
            ) { screen?.let { OptionsMenu(it.options, onPlan) } }
        }
        if (state.problem != null) PlanProblem(onPlan.retry)
        if (screen != null) {
            // A card that comes or goes moves what's under it, and the second tap of two would land on that. A sheet that's saved goes at
            // once on a phone whose animations are off.
            Column(
                Modifier.ignoringSecondTap(screen.places() to sheet, fromTheFirst = false),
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
        screen.prompt?.let { NextBlockCard(it, onPlan = { onPlan.nextBlock(false) }) }
        screen.replan?.let { OutOfStepCard(it, onReplan = { onPlan.nextBlock(true) }) }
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
        NoBlockCard("plan.noBlock", stringResource(SharedR.string.plan_no_block_detail)) {
            // iOS's card has no way on (P161): someone whose setup ended without a block has no other.
            if (screen.canStartAssessment) {
                InkButton(
                    stringResource(SharedR.string.plan_start_assessment),
                    enabled = true,
                    testTag = "plan.startAssessment",
                    onClick = onPlan.startAssessment,
                    modifier = Modifier.padding(top = 8.dp),
                )
            }
        }
    }
    LifeCard(screen.life, onOpen = { onPlan.life(TodaySheet.LifeMode(periodID = it, choice = null)) })
}

/** What puts a card on the page or takes one off it: while these are the same, everything is where it was. */
private fun PlanScreen.places(): List<Any?> =
    listOf(
        block?.id,
        prompt?.kind,
        replan?.reasons,
        priorities?.size,
        week?.rows?.map { it.day to it.state },
        life.map { it.periodID },
    )

/**
 * The header's menu: what changes the plan from outside it. The next block and a replan while they're offered, a life mode of each kind, and
 * what the next block is to go by; and Settings. The switch shows what Swift has saved, so it moves once that has answered.
 */
@Composable
private fun OptionsMenu(
    options: PlanOptionsView,
    onPlan: OnPlan,
) {
    var open by remember { mutableStateOf(false) }

    @Composable
    fun item(
        words: String,
        mark: Int,
        tag: String,
        onPick: () -> Unit,
    ) = DropdownMenuItem(
        text = { BasicText(words, style = TextStyle(fontSize = 16.sp, color = Ink.text.resolve())) },
        // On its way out it's still there to be tapped.
        onClick = {
            if (open) {
                open = false
                onPick()
            }
        },
        modifier = Modifier.testTag(tag),
        leadingIcon = { LineMark(mark, 22.sp, Ink.text.resolve()) },
    )

    @Composable
    fun lifeMode(
        words: Int,
        mark: Int,
        tag: String,
        kind: String,
    ) = item(stringResource(words), mark, tag) { onPlan.life(TodaySheet.LifeMode(periodID = null, choice = kind)) }
    Box {
        RoundButton(
            icon = DesignR.drawable.ic_more,
            description = stringResource(SharedR.string.plan_options),
            tag = "plan.options",
            onClick = { open = true },
        )
        if (open) CoversThePage()
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, Modifier.tellsOfEnter()) {
            if (options.planNextBlock) {
                item(stringResource(SharedR.string.plan_next_block), R.drawable.ic_sparkles, "plan.nextBlockMenu") {
                    onPlan.nextBlock(false)
                }
            }
            options.replan?.let { offer ->
                item(
                    PlanText.replanMenu(offer, strings()),
                    R.drawable.ic_replan,
                    "plan.replanMenu",
                ) { onPlan.nextBlock(true) }
            }
            MenuHeading(SharedR.string.plan_life)
            lifeMode(SharedR.string.today_add_vacation, DesignR.drawable.ic_airplane, "plan.addVacation", "vacation")
            lifeMode(SharedR.string.today_add_crunch, DesignR.drawable.ic_briefcase, "plan.addCrunch", "crunch")
            lifeMode(SharedR.string.today_add_injury, DesignR.drawable.ic_bandage, "plan.addInjury", "injury")
            lifeMode(SharedR.string.today_add_illness, DesignR.drawable.ic_thermometer, "plan.addIllness", "illness")
            MenuHeading(SharedR.string.plan_options_next_block)
            item(
                stringResource(SharedR.string.plan_focus, SettingsText.focus(options.focus, strings())),
                R.drawable.ic_welcome_scope,
                "plan.focus",
                onPlan.focus,
            )
            Row(
                Modifier
                    .testTag("plan.prioritise")
                    .toggleable(options.autoPrioritise, role = Role.Switch) {
                        open = false
                        onPlan.prioritise(it)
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
            HorizontalDivider(color = Ink.hairline.resolve())
            item(
                stringResource(SharedR.string.settings_title),
                DesignR.drawable.ic_gear,
                "plan.settings",
                onPlan.settings,
            )
        }
    }
}

/** Over the items of one kind. */
@Composable
private fun MenuHeading(words: Int) =
    Eyebrow(
        stringResource(words),
        Modifier.padding(horizontal = 12.dp, vertical = 8.dp).semantics { heading() },
    )
