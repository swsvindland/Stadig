package dev.svindland.stadig.lift.plan

import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.OpensMark
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.shared.PlanDayCard
import dev.svindland.stadig.lift.shared.PlanLiftView
import dev.svindland.stadig.lift.shared.PlanText
import dev.svindland.stadig.lift.shared.PlanViewModel
import dev.svindland.stadig.lift.today.stacksForLargeText
import dev.svindland.stadig.lift.shared.R as SharedR

/** Every day of the block, each a card with its lifts that opens the day in full ([onDay], with the block's id and the day's). */
@Composable
internal fun BlockDaysPage(
    model: PlanViewModel,
    onDay: (String, String) -> Unit,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    ClosesWithTheBlock(state, onBack)
    PlanSubpage(
        "plan.daysPage",
        eyebrow = stringResource(SharedR.string.plan_title),
        title = stringResource(SharedR.string.plan_days),
        problem = state.problem != null,
        onBack = onBack,
        onRetry = model::retry,
        modifier = modifier,
    ) {
        state.screen?.block?.let { block ->
            for (day in block.days) key(day.dayID) { DayCard(day) { onDay(block.id, day.dayID) } }
        }
    }
}

@Composable
private fun DayCard(
    day: PlanDayCard,
    onOpen: () -> Unit,
) {
    val strings = strings()
    val accent = LocalAccent.current.resolve()
    val shape = RoundedCornerShape(22.dp)
    val outline = if (day.next) Modifier.border(1.5.dp, accent.copy(alpha = 0.6f), shape) else Modifier
    val time: @Composable (Alignment.Horizontal) -> Unit = {
        Column(horizontalAlignment = it, verticalArrangement = Arrangement.spacedBy(1.dp)) {
            Caption(PlanText.minutes(day.minutes, strings))
            day.mobilityMinutes?.let { minutes -> Caption(PlanText.mobility(minutes, strings)) }
        }
    }
    val stacked = stacksForLargeText()
    Column(
        Modifier
            .fillMaxWidth()
            .clip(shape)
            .inkCard()
            .then(outline)
            .testTag("plan.blockDay")
            .clickable(role = Role.Button, onClick = onOpen)
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            FlowRow(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                BasicText(
                    day.name,
                    modifier = Modifier.alignByBaseline(),
                    style =
                        TextStyle(
                            fontSize = 17.sp,
                            lineHeight = 22.sp,
                            fontWeight = FontWeight.Bold,
                            letterSpacing = (-0.2).sp,
                            color = Ink.text.resolve(),
                        ),
                )
                if (day.next) Eyebrow(stringResource(SharedR.string.plan_next), Modifier.alignByBaseline(), accent)
            }
            if (!stacked) time(Alignment.End)
            Box(Modifier.padding(top = 3.dp)) { OpensMark() }
        }
        if (stacked) time(Alignment.Start)
        for (lift in day.lifts) LiftLine(lift)
        PlanText.extras(day, strings)?.let { Caption(it) }
    }
}

/** A lift and its sets, which go under it at large text; then the weeks it ends in something else. */
@Composable
private fun LiftLine(lift: PlanLiftView) {
    val sets = PlanText.lift(lift, strings())
    val style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, fontFeatureSettings = "tnum")
    val name: @Composable (Modifier) -> Unit = { BasicText(lift.name, it, style.copy(color = Ink.text.resolve())) }
    val amount: @Composable () -> Unit = { BasicText(sets, style = style.copy(color = Ink.text2.resolve())) }
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        if (stacksForLargeText()) {
            name(Modifier)
            amount()
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                name(Modifier.weight(1f))
                amount()
            }
        }
        lift.line?.let { Caption(it, Modifier.testTag("plan.styleLine"), Ink.text2.resolve()) }
    }
}
