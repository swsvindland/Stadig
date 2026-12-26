package dev.svindland.stadig.lift.plan

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.CardRow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.dayPatterns
import dev.svindland.stadig.lift.shared.NextBlockPromptView
import dev.svindland.stadig.lift.shared.PlanBlockView
import dev.svindland.stadig.lift.shared.PlanText
import dev.svindland.stadig.lift.shared.PriorityView
import dev.svindland.stadig.lift.shared.ReplanPromptView
import dev.svindland.stadig.lift.today.stacksForLargeText
import dev.svindland.stadig.lift.shared.R as SharedR

/** The block running now: its split, what it's for and which week it is, why, and the weeks as bars of their load. */
@Composable
internal fun BlockCard(
    block: PlanBlockView,
    onWhy: () -> Unit,
) {
    val strings = strings()
    val words: @Composable (Modifier) -> Unit = { modifier ->
        Column(modifier, verticalArrangement = Arrangement.spacedBy(3.dp)) {
            BasicText(
                block.split,
                modifier = Modifier.testTag("plan.split").semantics { heading() },
                style =
                    TextStyle(
                        fontSize = 20.sp,
                        lineHeight = 25.sp,
                        fontWeight = FontWeight.Bold,
                        letterSpacing = (-0.4).sp,
                        color = Ink.text.resolve(),
                    ),
            )
            CardText(PlanText.blockLine(block, strings), Modifier.testTag("plan.blockLine"))
        }
    }
    val why: @Composable () -> Unit = {
        Box(
            Modifier
                .heightIn(min = 48.dp)
                .testTag("plan.why")
                .clickable(role = Role.Button, onClick = onWhy)
                .padding(vertical = 4.dp),
        ) { Caption(stringResource(SharedR.string.plan_why), ink = Ink.text2.resolve()) }
    }
    Column(
        Modifier
            .fillMaxWidth()
            .testTag("plan.block")
            .inkCard()
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        if (stacksForLargeText()) {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                words(Modifier)
                why()
            }
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                words(Modifier.weight(1f))
                why()
            }
        }
        block.deloadReason?.let { reason ->
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                LineMark(R.drawable.ic_deload, 18.sp, Ink.text2.resolve())
                BasicText(
                    reason,
                    modifier = Modifier.testTag("plan.deloadReason"),
                    style = TextStyle(fontSize = 13.sp, lineHeight = 18.sp, color = Ink.text2.resolve()),
                )
            }
        }
        WeekBars(block.bars)
    }
}

/** The next block: when it starts once it's planned, or that it can be planned, with the way to ([onPlan]). */
@Composable
internal fun NextBlockCard(
    prompt: NextBlockPromptView,
    onPlan: () -> Unit,
) {
    val strings = strings()
    val title = PlanText.promptTitle(prompt, strings, dayPatterns(), textLocale())
    Column(
        Modifier
            .fillMaxWidth()
            .testTag("plan.nextBlockCard")
            .inkCard()
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        if (prompt.kind == "waiting") {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                LineMark(R.drawable.ic_welcome_calendar, 22.sp, Ink.text.resolve())
                CardTitle(title, Modifier.testTag("plan.upcoming"))
            }
        } else {
            CardTitle(title)
        }
        CardText(PlanText.promptDetail(prompt, strings))
        if (prompt.kind != "waiting") {
            InkButton(
                stringResource(SharedR.string.plan_next_block),
                enabled = true,
                testTag = "plan.nextBlock",
                onClick = onPlan,
                modifier = Modifier.padding(top = 4.dp),
                icon = R.drawable.ic_sparkles,
            )
        }
    }
}

/** What no longer fits the plan, and the way to rebuild it ([onReplan]). */
@Composable
internal fun OutOfStepCard(
    prompt: ReplanPromptView,
    onReplan: () -> Unit,
) {
    val strings = strings()
    Column(
        Modifier
            .fillMaxWidth()
            .testTag("plan.outOfStep")
            .inkCard()
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        CardTitle(PlanText.replanTitle(prompt, strings))
        for (reason in prompt.reasons) Bullet(reason)
        InkButton(
            PlanText.replanButton(prompt, strings),
            enabled = true,
            testTag = "plan.replan",
            onClick = onReplan,
            icon = R.drawable.ic_replan,
        )
    }
}

/** What the block does more or less of, each with the score it moves; that it's balanced when there's nothing. */
@Composable
internal fun PrioritiesCard(priorities: List<PriorityView>) {
    val strings = strings()
    val rows =
        priorities.map<PriorityView, @Composable () -> Unit> { priority ->
            {
                CardRow(Modifier.testTag("plan.priority").semantics(mergeDescendants = true) {}, minHeight = 42.dp) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                        RowName(priority.label)
                        Caption(PlanText.priorityReason(priority, strings))
                    }
                    priority.score?.let {
                        NumeralText(
                            "%d".format(numberLocale(), it),
                            base = 20.sp,
                            color = Ink.text2.resolve(),
                        )
                    }
                }
            }
        }
    val balanced: @Composable () -> Unit = {
        CardRow(minHeight = 42.dp) { CardText(stringResource(SharedR.string.plan_balanced)) }
    }
    RowCard(
        stringResource(SharedR.string.plan_priorities),
        rows.ifEmpty {
            listOf(balanced)
        },
        Modifier.testTag("plan.priorities"),
    )
}

/** A line with a small dot in front of its first line. */
@Composable
internal fun Bullet(text: String) {
    val ink = Ink.text2.resolve()
    val lift = with(LocalDensity.current) { DOT_LIFT.roundToPx() }
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(
            Modifier
                .alignBy { it.measuredHeight + lift }
                .size(5.dp)
                .clip(CircleShape)
                .background(ink),
        )
        CardText(text, Modifier.weight(1f).alignByBaseline())
    }
}

/** From a line's foot to its dot, which sits in the middle of its small letters. */
private val DOT_LIFT = 2.5.sp

/** A drawing beside words that say it: for the eye alone. */
@Composable
internal fun Mark(
    icon: Int,
    size: Dp,
    ink: Color,
) = Image(
    painterResource(icon),
    contentDescription = null,
    colorFilter = ColorFilter.tint(ink),
    modifier = Modifier.size(size),
)

/** A [Mark] at the start of a line of text [height] tall, which grows as that does. */
@Composable
internal fun LineMark(
    icon: Int,
    height: TextUnit,
    ink: Color,
) = Mark(icon, with(LocalDensity.current) { height.toDp() }, ink)
