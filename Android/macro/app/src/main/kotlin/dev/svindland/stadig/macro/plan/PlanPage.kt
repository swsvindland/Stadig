package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.MAX_CONTENT_WIDTH
import dev.svindland.stadig.macro.PageHeading
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.composer.ClearOfTheComposer
import dev.svindland.stadig.macro.composer.LocalFootRoom
import dev.svindland.stadig.macro.dayPatterns
import dev.svindland.stadig.macro.scrollsOnce
import dev.svindland.stadig.macro.shared.MacroChangePlanViewModel
import dev.svindland.stadig.macro.shared.MacroChangingPlan
import dev.svindland.stadig.macro.shared.MacroFinishLineViewModel
import dev.svindland.stadig.macro.shared.MacroLifeChoices
import dev.svindland.stadig.macro.shared.MacroLifeModeViewModel
import dev.svindland.stadig.macro.shared.MacroOffer
import dev.svindland.stadig.macro.shared.MacroPlanChanges
import dev.svindland.stadig.macro.shared.MacroPlanPlace
import dev.svindland.stadig.macro.shared.MacroPlanScreen
import dev.svindland.stadig.macro.shared.MacroPlanSheetsViewModel
import dev.svindland.stadig.macro.shared.MacroPlanState
import dev.svindland.stadig.macro.shared.MacroPlanViewModel
import dev.svindland.stadig.macro.shared.MacroStartPlanViewModel
import dev.svindland.stadig.macro.shared.MacroTargetsCard
import dev.svindland.stadig.macro.shared.MacroTargetsViewModel
import dev.svindland.stadig.macro.shared.PlanText
import dev.svindland.stadig.macro.shared.USING_THE_PLANS
import dev.svindland.stadig.macro.shared.heldOn

/** What the buttons on Plan do. */
class PlanTaps(
    val retry: () -> Unit,
    val start: (MacroOffer) -> Unit,
    val choose: (offer: String) -> Unit,
    val replan: () -> Unit,
    /** Keep my plan and Keep cutting. */
    val change: (MacroChangingPlan) -> Unit,
    /** Adjust, and Set my own targets. */
    val setTargets: () -> Unit,
    /** Back from the person's own targets. */
    val usePlansTargets: () -> Unit,
    val openCheckIns: () -> Unit,
    val setFinishLine: () -> Unit,
    /** The life mode with this id. */
    val openLife: (id: String) -> Unit,
    /** A new one, one of [MacroLifeChoices]. */
    val startLife: (choice: String) -> Unit,
)

/**
 * The Plan tab: the assessment while it runs, then a plan to start, then the plan in force. [sheets], [targets], [finishLine]
 * and [life] have what its buttons open, and [starting] and [changing] do what the others ask for.
 */
@Composable
fun PlanPage(
    model: MacroPlanViewModel,
    starting: MacroStartPlanViewModel,
    changing: MacroChangePlanViewModel,
    sheets: MacroPlanSheetsViewModel,
    targets: MacroTargetsViewModel,
    finishLine: MacroFinishLineViewModel,
    life: MacroLifeModeViewModel,
    onOpenCheckIns: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val sent by starting.sent.collectAsStateWithLifecycle()
    val changed by changing.sent.collectAsStateWithLifecycle()
    val revision = state.screen?.revision ?: 0
    PlanContent(
        state,
        sent,
        changed.heldOn(revision),
        PlanTaps(
            retry = model::retry,
            start = { starting.start(it.id, it.checkIn, onRefused = model::readAgain) },
            choose = sheets::chooseOver,
            replan = sheets::replan,
            change = { changing.change(it, revision, onRefused = model::readAgain) },
            setTargets = { targets.open() },
            usePlansTargets = { changing.usePlansTargets(revision, onRefused = model::readAgain) },
            openCheckIns = onOpenCheckIns,
            setFinishLine = finishLine::open,
            openLife = life::open,
            startLife = life::begin,
        ),
        modifier,
    )
}

/**
 * [PlanPage]'s content for a [state]: nothing to look up, so a test or a preview can host it directly. [sent] is the id of the offer
 * whose Start takes no tap ([MacroStartPlanViewModel.sent]), and [held] the other buttons that take none ([MacroChangePlanViewModel.sent]).
 */
@Composable
fun PlanContent(
    state: MacroPlanState,
    sent: String?,
    held: Set<MacroChangingPlan>,
    taps: PlanTaps,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier
            .fillMaxSize()
            .background(Ink.ground.resolve()),
        contentAlignment = Alignment.TopCenter,
    ) {
        // Before there's anything on the page, nothing can have moved under a finger.
        val hold = if (state.isEmpty) Modifier else Modifier.ignoringSecondTap(state.places(), fromTheFirst = false)
        ClearOfTheComposer {
            Column(
                hold
                    .safeDrawingPadding()
                    .padding(LocalFootRoom.current.composer)
                    .widthIn(max = MAX_CONTENT_WIDTH)
                    .fillMaxSize()
                    .testTag("plan.screen")
                    .scrollsOnce(answered = !state.isEmpty)
                    .padding(LocalFootRoom.current.fade)
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                // What has no card of its own stands a little further in than the cards do.
                val inset = Modifier.padding(horizontal = 4.dp)
                val screen = state.screen
                if (!state.isEmpty) Header(screen?.place, taps.replan.takeIf { screen?.canReplan == true }, inset)
                if (state.problem != null) {
                    BasicText(
                        stringResource(R.string.plan_problem),
                        modifier = inset.semantics { liveRegion = LiveRegionMode.Polite },
                        style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
                    )
                    InkButton(
                        stringResource(R.string.try_again),
                        enabled = true,
                        testTag = "plan.retry",
                        onClick = taps.retry,
                    )
                }
                if (screen != null) {
                    Cards(screen, sent, held, taps)
                }
            }
        }
    }
}

private val MacroPlanState.isEmpty get() = screen == null && problem == null

/**
 * What moves the page's buttons as it changes: a plan that's started has its cards where the button was, another offer has its own
 * there, a card that's answered goes and has the next one in its place, and what's said of a failed read pushes all of them down.
 */
private fun MacroPlanState.places(): Any =
    listOf(
        problem,
        screen?.canReplan,
        // The person's own targets have a line and a button of their own, and in the assessment a card.
        screen?.targets?.own != null,
        screen?.goals,
        screen?.decision,
        screen?.check?.id,
        screen?.next?.id,
        screen?.recommendation?.id,
        // Life is the last card, and what starts one is under its rows.
        screen?.finishLine != null,
        screen?.life?.map { it.id },
    )

/** Where the plan is, its phase's dates or how far the assessment is, then "Plan", and the plan's menu beside them when it has one. */
@Composable
private fun Header(
    place: MacroPlanPlace?,
    onReplan: (() -> Unit)?,
    modifier: Modifier = Modifier,
) = Row(
    modifier.fillMaxWidth(),
    verticalAlignment = Alignment.CenterVertically,
    horizontalArrangement = Arrangement.spacedBy(12.dp),
) {
    val line = PlanText.eyebrow(place, strings(), dayPatterns(), textLocale())
    PageHeading(line, eyebrowTag = "plan.place", stringResource(R.string.plan_title), Modifier.weight(1f))
    if (onReplan != null) PlanMenu(onReplan)
}

/**
 * The cards in iOS's order, which has maintenance last once there's a plan, and before what's recommended until then. Life is after them all:
 * on iOS it's in Settings.
 */
@Composable
private fun Cards(
    screen: MacroPlanScreen,
    sent: String?,
    held: Set<MacroChangingPlan>,
    taps: PlanTaps,
) {
    val offerCard: @Composable (MacroOffer) -> Unit = { offer ->
        OfferCard(
            offer,
            sent = sent == offer.id,
            onStart = { taps.start(offer) },
            onChoose = { taps.choose(offer.id) },
        )
    }
    val targetsCard: @Composable (MacroTargetsCard) -> Unit = {
        TargetsCard(
            it,
            goingBack = USING_THE_PLANS in held,
            onAdjust = taps.setTargets,
            onGoBack = taps.usePlansTargets,
        )
    }
    if (screen.canReplan) {
        screen.goals?.let { GoalsChangedCard(it, taps.replan) }
        screen.decision?.let {
            val keepCutting = MacroChangingPlan(MacroPlanChanges.KEEP_CUTTING, it.plan)
            DecisionCard(it, sent = keepCutting in held, onKeepCutting = { taps.change(keepCutting) })
        }
        screen.check?.let { PlanCheck(it, sent, held, taps) }
        screen.next?.let { offerCard(it) }
        screen.phase?.let { PhaseCard(it) }
        screen.targets?.let { targetsCard(it) }
        screen.year?.let { YearCard(it) }
        screen.nextCheckIn?.let { CheckInRow(it, onOpen = taps.openCheckIns) }
        screen.finishLine?.let { FinishLineRow(it, onOpen = taps.setFinishLine) }
        screen.maintenance?.let { MaintenanceCard(it) }
    } else {
        // The person's own through the assessment, which runs under them all the same.
        screen.targets?.let { targetsCard(it) }
        screen.assessment?.let { AssessmentCard(it, onSetTargets = taps.setTargets) }
        screen.maintenance?.let { MaintenanceCard(it) }
        screen.recommendation?.let { offerCard(it) }
        screen.finishLine?.let { FinishLineRow(it, onOpen = taps.setFinishLine) }
    }
    screen.life?.let { LifeCard(it, onOpen = taps.openLife, onStart = taps.startLife) }
}

/** The change the week's check-in found. Every check names its check-in ([MacroOffer.checkIn]), which is what's kept over. */
@Composable
private fun PlanCheck(
    offer: MacroOffer,
    sent: String?,
    held: Set<MacroChangingPlan>,
    taps: PlanTaps,
) {
    val keepPlan = MacroChangingPlan(MacroPlanChanges.KEEP_PLAN, offer.checkIn ?: return)
    PlanCheckCard(
        offer,
        sent = sent == offer.id || keepPlan in held,
        onUse = { taps.start(offer) },
        onKeep = { taps.change(keepPlan) },
    )
}
