package dev.svindland.stadig.macro.plan

import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.nameAndHint
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.MacroOffer
import dev.svindland.stadig.macro.shared.MacroPlanDecision

// What there is to decide about a running plan, over its phase: iOS's `PlanChangeCard`. Which of them there are is Swift's to say.

/** The goals the plan was made for, now they're no longer the person's, with Replan for the goals as they stand. */
@Composable
internal fun GoalsChangedCard(
    change: String,
    onReplan: () -> Unit,
    modifier: Modifier = Modifier,
) = PlanCard(spacing = 10.dp, modifier) {
    News(stringResource(R.string.plan_goals_changed), change, "plan.goalsChanged")
    val replan = stringResource(R.string.plan_goals_replan)
    InkButton(
        replan,
        enabled = true,
        testTag = "plan.goalsReplan",
        onClick = onReplan,
        description = nameAndHint(replan, stringResource(R.string.plan_goals_replan_hint)),
    )
}

/**
 * What the plan's decision week decided, and why, with a way to keep cutting where the data decided it. The button is dimmed while the
 * tap on it is [sent].
 */
@Composable
internal fun DecisionCard(
    decision: MacroPlanDecision,
    sent: Boolean,
    onKeepCutting: () -> Unit,
    modifier: Modifier = Modifier,
) = PlanCard(spacing = 10.dp, modifier) {
    News(decision.title, decision.detail, "plan.decision")
    if (decision.keepCutting) {
        val keep = stringResource(R.string.plan_keep_cutting)
        InkSecondaryButton(
            keep,
            "plan.keepCutting",
            onKeepCutting,
            enabled = !sent,
            description = nameAndHint(keep, stringResource(R.string.plan_keep_cutting_hint)),
        )
    }
}

/** A card's [title] and what it has to say, one thing to a screen reader. */
@Composable
private fun News(
    title: String,
    words: String,
    testTag: String,
) = Column(
    Modifier.testTag(testTag).semantics(mergeDescendants = true) {},
    verticalArrangement = Arrangement.spacedBy(4.dp),
) {
    CardEyebrow(title, color = LocalAccent.current)
    BasicText(words, style = bodyStyle().copy(color = Ink.text.resolve()))
}

/**
 * A change to the plan that the week's check-in found: what it is and why, to use or to leave. It's asked once a week, so
 * [keeping][onKeep] the plan puts it away until the next. Both buttons are dimmed while a tap on either is [sent], since one is instead of
 * the other.
 */
@Composable
internal fun PlanCheckCard(
    offer: MacroOffer,
    sent: Boolean,
    onUse: () -> Unit,
    onKeep: () -> Unit,
    modifier: Modifier = Modifier,
) = PlanCard(
    spacing = 10.dp,
    modifier
        .testTag("plan.check")
        .border(1.dp, LocalAccent.current.resolve().copy(alpha = 0.4f), RoundedCornerShape(22.dp)),
) {
    CardEyebrow(stringResource(R.string.plan_check), color = LocalAccent.current)
    BasicText(offer.headline, style = bodyStyle().copy(color = Ink.text.resolve()))
    PhaseChips(offer.phases, "plan.check.phases")
    WhyDisclosure(offer.reasons, offer.confidence, testTag = "plan.check.why")
    if (offer.givesWay) GivesWay()
    BesideOrStacked {
        InkButton(
            stringResource(R.string.plan_check_use),
            enabled = !sent,
            testTag = "plan.useUpdated",
            onClick = onUse,
        )
        val keep = stringResource(R.string.plan_check_keep)
        InkSecondaryButton(
            keep,
            "plan.keepPlan",
            onKeep,
            enabled = !sent,
            description = nameAndHint(keep, stringResource(R.string.plan_check_keep_hint)),
        )
    }
}

/** Buttons side by side, each as wide as its words want and an even share of what's left, or one over the other where they don't fit. */
@Composable
private fun BesideOrStacked(content: @Composable () -> Unit) =
    Layout(content, Modifier.fillMaxWidth()) { measurables, constraints ->
        val gap = 8.dp.roundToPx()
        val room = constraints.maxWidth
        val wanted = measurables.map { it.maxIntrinsicWidth(Constraints.Infinity) }
        val spare = room - wanted.sum() - gap * (wanted.size - 1)
        if (spare >= 0) {
            val buttons =
                measurables.zip(wanted) { button, width ->
                    button.measure(Constraints.fixedWidth(width + spare / wanted.size))
                }
            layout(room, buttons.maxOf { it.height }) {
                var x = 0
                for (button in buttons) {
                    button.placeRelative(x, 0)
                    x += button.width + gap
                }
            }
        } else {
            val buttons = measurables.map { it.measure(Constraints.fixedWidth(room)) }
            layout(room, buttons.sumOf { it.height } + gap * (buttons.size - 1)) {
                var y = 0
                for (button in buttons) {
                    button.placeRelative(0, y)
                    y += button.height + gap
                }
            }
        }
    }
