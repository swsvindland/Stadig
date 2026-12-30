package dev.svindland.stadig.lift.plan

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.BackBar
import dev.svindland.stadig.design.CardLine
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.PageFrame
import dev.svindland.stadig.design.TightCard
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.today.PageHeading
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * The page every one of Plan's is: a [PageFrame] whose column scrolls. There's a [problem] when it couldn't be read, and it's [answered] once
 * it has been or couldn't be. [step] is what else moves its rows when it changes: the second tap of the two that did it is nobody's.
 */
@Composable
internal fun PlanColumn(
    tag: String,
    problem: Boolean,
    answered: Boolean,
    bar: (@Composable () -> Unit)?,
    modifier: Modifier = Modifier,
    step: Any? = null,
    content: @Composable ColumnScope.() -> Unit,
) = PageFrame(tag, bar, modifier) {
    // A page drawn shorter than the place it was left at moves to its end for good. Of one made again that would be the top, so it has its
    // place back with the first answer.
    val scrolls = if (answered) Modifier.verticalScroll(rememberScrollState()) else Modifier
    Column(
        Modifier
            .fillMaxSize()
            // Read at last, what's on the page takes the place of Try again, and the second tap of two would open it.
            .ignoringSecondTap(problem to step, fromTheFirst = false)
            .then(scrolls)
            .padding(start = 16.dp, top = if (bar == null) 8.dp else 4.dp, end = 16.dp, bottom = 24.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        content = content,
    )
}

/** The same for a page that [state] is read for. */
@Composable
internal fun PlanColumn(
    tag: String,
    state: PageState<*>,
    bar: (@Composable () -> Unit)?,
    modifier: Modifier = Modifier,
    step: Any? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    val problem = state.problem != null
    PlanColumn(tag, problem, answered = problem || state.screen != null, bar, modifier, step, content)
}

/** A page over Plan: Back over it, and its title under [eyebrow] once there is something to say. */
@Composable
internal fun PlanSubpage(
    tag: String,
    eyebrow: String,
    title: String?,
    state: PageState<*>,
    onBack: () -> Unit,
    onRetry: () -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit,
) {
    PlanColumn(tag, state, bar = { BackBar("plan.back", onBack) }, modifier) {
        if (title != null) PageHeading(eyebrow, title)
        if (state.problem != null) PlanProblem(onRetry)
        content()
    }
}

/** Plan couldn't be read: what's here is from before, if anything is. */
@Composable
internal fun PlanProblem(onRetry: () -> Unit) {
    BasicText(
        stringResource(R.string.plan_problem),
        modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
        style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
    )
    InkButton(stringResource(SharedR.string.try_again), enabled = true, testTag = "plan.retry", onClick = onRetry)
}

/**
 * Rows in one card with a line between them, under [title] and a [detail] at its end. Its rows are [CardRow]s, so a tap on
 * any of one counts, out to the card's edges. No rows is no card, its title included.
 */
@Composable
internal fun RowCard(
    title: String?,
    rows: List<@Composable () -> Unit>,
    modifier: Modifier = Modifier,
    detail: String? = null,
) {
    if (rows.isEmpty()) return
    TightCard(modifier) {
        if (title != null) {
            // Side by side where both fit, and under each other at large text.
            FlowRow(
                Modifier.fillMaxWidth().padding(top = 12.dp, bottom = 2.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                itemVerticalAlignment = Alignment.CenterVertically,
            ) {
                Eyebrow(title, Modifier.padding(end = 12.dp).semantics { heading() })
                if (detail != null) Caption(detail)
            }
        }
        rows.forEachIndexed { index, row ->
            if (index > 0) CardLine()
            row()
        }
    }
}

/** Small print: a caption, or a reason. */
@Composable
internal fun Caption(
    text: String,
    modifier: Modifier = Modifier,
    ink: Color = Ink.text3.resolve(),
) = BasicText(
    text,
    modifier = modifier,
    style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, fontFeatureSettings = "tnum", color = ink),
)

/** A row's own words. */
@Composable
internal fun RowName(
    text: String,
    modifier: Modifier = Modifier,
    ink: Color = Ink.text.resolve(),
) = BasicText(
    text,
    modifier = modifier,
    style = TextStyle(fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = ink),
)

/** A sentence under a card's title. */
@Composable
internal fun CardText(
    text: String,
    modifier: Modifier = Modifier,
) = BasicText(
    text,
    modifier = modifier,
    style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()),
)

/** A card's title, in its own words and size. */
@Composable
internal fun CardTitle(
    text: String,
    modifier: Modifier = Modifier,
) = BasicText(
    text,
    modifier = modifier.semantics { heading() },
    style =
        TextStyle(
            fontSize = 17.sp,
            lineHeight = 22.sp,
            fontWeight = FontWeight.SemiBold,
            color = Ink.text.resolve(),
        ),
)

/** Where there's no block: that there's none, what to do about it and, where there's a way from here, its button ([way]). iOS's `EmptyCard`. */
@Composable
internal fun NoBlockCard(
    tag: String,
    detail: String,
    way: @Composable () -> Unit = {},
) {
    Column(
        Modifier
            .fillMaxWidth()
            .testTag(tag)
            .inkCard()
            .padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Mark(R.drawable.ic_welcome_calendar, 32.dp, Ink.text3.resolve())
        CardTitle(stringResource(SharedR.string.plan_no_block))
        BasicText(
            detail,
            style =
                TextStyle(
                    fontSize = 15.sp,
                    lineHeight = 20.sp,
                    textAlign = TextAlign.Center,
                    color = Ink.text2.resolve(),
                ),
        )
        way()
    }
}
