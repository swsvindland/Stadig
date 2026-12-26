package dev.svindland.stadig.lift.plan

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredHeight
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.CardRow
import dev.svindland.stadig.design.ChoiceCard
import dev.svindland.stadig.design.CoversThePage
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.dayPatterns
import dev.svindland.stadig.lift.shared.ChoiceOption
import dev.svindland.stadig.lift.shared.NextBlockDayView
import dev.svindland.stadig.lift.shared.NextBlockPlanView
import dev.svindland.stadig.lift.shared.NextBlockScreen
import dev.svindland.stadig.lift.shared.NextBlockViewModel
import dev.svindland.stadig.lift.shared.PlanText
import dev.svindland.stadig.lift.sheets.ProblemOnSheet
import dev.svindland.stadig.lift.sheets.isEnding
import dev.svindland.stadig.lift.today.asSuffix
import dev.svindland.stadig.swift.SheetState
import dev.svindland.stadig.lift.shared.R as SharedR

private const val TAG = "nextBlock"

/**
 * The next block, or one that's planned rebuilt: iOS's `NextBlockView`. What the person is doing now, where Swift has to ask, and then the
 * plan, which nothing keeps until its button is pressed.
 *
 * It's over whichever tab opened it, and can open itself: a plan that couldn't be started any more, with the sheet closed since, comes back
 * with the one that's needed now. Each opening is a sheet of its own, so one on its way down closes nothing but itself.
 */
@Composable
internal fun NextBlockSheet(model: NextBlockViewModel) {
    val state = model.state.collectAsStateWithLifecycle().value ?: return
    val replan by model.replan.collectAsStateWithLifecycle()
    // There's nothing of it until Swift has planned, or couldn't. Back is for it already, and not for the page it's coming over.
    if (state.screen == null && state.problem == null) {
        BackHandler { model.close(state.opening) }
        return
    }
    key(state.opening) {
        CoversThePage()
        Sheet(state, replan, model, onClose = { model.close(state.opening) })
    }
}

@Composable
private fun Sheet(
    state: SheetState<NextBlockScreen>,
    replan: Boolean,
    model: NextBlockViewModel,
    onClose: () -> Unit,
) {
    val screen = state.screen
    val plan = screen?.plan
    PageSheet(
        tag = "$TAG.sheet",
        barLabel = stringResource(SharedR.string.sheet_cancel),
        barTag = "$TAG.cancel",
        onBar = onClose,
        onDismiss = onClose,
        done = state.done,
        // The answer that's tapped gives way to a plan, and that to another, which an answer quicker than a frame says only by its id. What
        // couldn't be done is said over it all.
        step = listOf(screen?.kind, plan?.previewID, state.another, state.problem != null),
        foot = {
            if (plan != null) {
                InkButton(
                    PlanText.startButton(replan, strings()),
                    enabled = !state.isEnding,
                    testTag = "$TAG.start",
                    onClick = model::start,
                )
            }
        },
    ) {
        state.problem?.let {
            ProblemOnSheet(
                it,
                TAG,
                trying = state.isEnding,
                onDismiss = if (screen == null) null else model::dismissProblem,
            )
        }
        if (screen == null) return@PageSheet
        if (state.another && plan != null) Another(plan.previewID)
        val strings = strings()
        SheetHeading(
            eyebrow = PlanText.nextBlockEyebrow(screen, replan, strings),
            title = PlanText.nextBlockTitle(screen, strings),
            detail = PlanText.nextBlockDetail(screen, strings, dayPatterns(), textLocale()),
        )
        for (phase in screen.phases) Phase(phase, enabled = !state.isEnding) { model.answer(phase.id) }
        if (plan != null) {
            Summary(plan)
            EachWeek(plan.days)
        }
    }
}

/** What was read isn't what would be started. It's over the plan, and the button that was pressed is under it: [previewID]'s is scrolled to. */
@Composable
private fun Another(previewID: String) {
    val place = remember { BringIntoViewRequester() }
    LaunchedEffect(previewID) { place.bringIntoView() }
    BasicText(
        stringResource(SharedR.string.next_block_another),
        modifier =
            Modifier
                .bringIntoViewRequester(place)
                .fillMaxWidth()
                .inkCard()
                .padding(16.dp)
                .testTag("$TAG.another")
                .semantics { liveRegion = LiveRegionMode.Polite },
        style =
            TextStyle(
                fontSize = 15.sp,
                lineHeight = 21.sp,
                fontWeight = FontWeight.SemiBold,
                color = Ink.text.resolve(),
            ),
    )
}

@Composable
private fun Phase(
    phase: ChoiceOption,
    enabled: Boolean,
    onPick: () -> Unit,
) = ChoiceCard(
    title = phase.label,
    detail = phase.detail,
    selected = false,
    enabled = enabled,
    testTag = "$TAG.phase" + phase.id.asSuffix(),
    onClick = onPick,
)

/** Its split, how long it is and what it's for, and the reasons a tap away. */
@Composable
private fun Summary(plan: NextBlockPlanView) {
    val strings = strings()
    var showsWhy by rememberSaveable { mutableStateOf(false) }
    Column(
        Modifier
            .fillMaxWidth()
            .testTag("$TAG.plan")
            .inkCard()
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        FlowRow(
            Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalArrangement = Arrangement.spacedBy(6.dp),
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            BasicText(
                plan.split,
                modifier = Modifier.padding(end = 8.dp).semantics { heading() },
                style =
                    TextStyle(
                        fontSize = 20.sp,
                        lineHeight = 25.sp,
                        fontWeight = FontWeight.Bold,
                        color = Ink.text.resolve(),
                    ),
            )
            // As high as a finger needs, over what's above and below it: it doesn't hold them apart.
            val line = with(LocalDensity.current) { 20.sp.toDp() }
            Box(
                Modifier
                    .height(line)
                    .requiredHeight(maxOf(48.dp, line))
                    .testTag("$TAG.why")
                    .clickable(role = Role.Button) { showsWhy = !showsWhy },
                contentAlignment = Alignment.Center,
            ) { CardText(PlanText.whyButton(showsWhy, strings)) }
        }
        CardText(PlanText.nextBlockLength(plan, strings))
        RowName(plan.headline)
        if (showsWhy) {
            Column(
                Modifier.testTag("$TAG.reasons").padding(top = 2.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                for (reason in plan.reasons) Bullet(reason)
                plan.confidence?.let {
                    BasicText(it, style = TextStyle(fontSize = 13.sp, lineHeight = 18.sp, color = Ink.text3.resolve()))
                }
            }
        }
    }
}

/** A week of it: each day by its name, its time and its lifts. */
@Composable
private fun EachWeek(days: List<NextBlockDayView>) {
    val strings = strings()
    RowCard(
        stringResource(SharedR.string.next_block_each_week),
        days.map { day ->
            {
                CardRow(Modifier.testTag("$TAG.day").semantics(mergeDescendants = true) {}) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        FlowRow(
                            Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            itemVerticalAlignment = Alignment.CenterVertically,
                        ) {
                            RowName(day.name, Modifier.padding(end = 8.dp))
                            Caption(PlanText.nextBlockDayMinutes(day, strings))
                        }
                        Caption(PlanText.nextBlockLifts(day, strings))
                    }
                }
            }
        },
    )
}
