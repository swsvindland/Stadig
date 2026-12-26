package dev.svindland.stadig.lift.plan

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.CardRow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.dayPatterns
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.shared.PlanBlockView
import dev.svindland.stadig.lift.shared.PlanScreen
import dev.svindland.stadig.lift.shared.PlanText
import dev.svindland.stadig.lift.shared.PlanViewModel
import dev.svindland.stadig.lift.sources.SourcesLink
import dev.svindland.stadig.lift.shared.R as SharedR

/** Why the block looks the way it does, from its card: the headline and every reason, what they rest on, and the block in numbers. */
@Composable
internal fun BlockWhyPage(
    model: PlanViewModel,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    ClosesWithTheBlock(state, onBack)
    PlanSubpage(
        "plan.whyPage",
        eyebrow = stringResource(SharedR.string.plan_title),
        title = stringResource(SharedR.string.plan_why),
        problem = state.problem != null,
        onBack = onBack,
        onRetry = model::retry,
        modifier = modifier,
    ) { state.screen?.block?.let { Why(it) } }
}

/** There's nothing on a block's page once the block has gone. */
@Composable
internal fun ClosesWithTheBlock(
    state: PageState<PlanScreen>,
    onBack: () -> Unit,
) {
    val screen = state.screen
    val gone = screen != null && screen.block == null
    LaunchedEffect(gone) { if (gone) onBack() }
}

@Composable
private fun Why(block: PlanBlockView) {
    val strings = strings()
    Column(
        Modifier
            .fillMaxWidth()
            .testTag("plan.whyCard")
            .inkCard()
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        CardTitle(block.headline)
        for (reason in block.reasons) Bullet(reason)
        block.confidence?.let {
            BasicText(it, style = TextStyle(fontSize = 13.sp, lineHeight = 18.sp, color = Ink.text3.resolve()))
        }
    }
    SourcesLink("plan.why", Modifier.padding(horizontal = 4.dp))
    val facts =
        listOf(
            stringResource(
                SharedR.string.plan_why_dates,
            ) to PlanText.dates(block, strings, dayPatterns(), textLocale()),
            stringResource(SharedR.string.plan_why_split) to block.split,
            stringResource(SharedR.string.plan_why_sessions) to PlanText.sessions(block, strings),
        )
    RowCard(title = null, facts.map { (label, value) -> { Fact(label, value) } }, Modifier.testTag("plan.whyFacts"))
}

/** A fact and its value, which goes under it where the two don't fit on a line. */
@Composable
private fun Fact(
    label: String,
    value: String,
) {
    CardRow(Modifier.semantics(mergeDescendants = true) {}) {
        FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            CardText(label, Modifier.padding(end = 12.dp))
            BasicText(
                value,
                style =
                    TextStyle(
                        fontSize = 15.sp,
                        lineHeight = 20.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Ink.text.resolve(),
                    ),
            )
        }
    }
}
