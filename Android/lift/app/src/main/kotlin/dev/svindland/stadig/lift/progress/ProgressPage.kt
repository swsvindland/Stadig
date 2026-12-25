package dev.svindland.stadig.lift.progress

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.InkSegmented
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.nameAndHint
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.plan.Caption
import dev.svindland.stadig.lift.plan.OpensMark
import dev.svindland.stadig.lift.plan.PlanColumn
import dev.svindland.stadig.lift.plan.PlanRow
import dev.svindland.stadig.lift.plan.RowCard
import dev.svindland.stadig.lift.plan.RowName
import dev.svindland.stadig.lift.shared.HistoryText
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.shared.ProgressRange
import dev.svindland.stadig.lift.shared.ProgressScreen
import dev.svindland.stadig.lift.shared.ProgressText
import dev.svindland.stadig.lift.shared.ProgressViewModel
import dev.svindland.stadig.lift.shared.StatLineView
import dev.svindland.stadig.lift.today.PageHeading
import dev.svindland.stadig.lift.today.stacksForLargeText
import dev.svindland.stadig.lift.shared.R as SharedR

/** What a tap on Progress does. */
internal class OnProgress(
    val retry: () -> Unit = {},
    val range: (ProgressRange) -> Unit = {},
    val lift: (exerciseID: String) -> Unit = {},
    val shape: () -> Unit = {},
    val ratings: () -> Unit = {},
    val history: () -> Unit = {},
)

/**
 * Progress, for [model]: Strength large with each lift under it, the other scores in a card that opens Your shape, and Your shape,
 * Your ratings and History as rows. Month and Year beside the title are what its changes are over. [onRetry] is Try again's.
 */
@Composable
internal fun ProgressPage(
    model: ProgressViewModel,
    onLift: (exerciseID: String) -> Unit,
    onShape: () -> Unit,
    onRatings: () -> Unit,
    onHistory: () -> Unit,
    modifier: Modifier = Modifier,
    onRetry: () -> Unit = model::retry,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val range by model.range.collectAsStateWithLifecycle()
    ProgressContent(state, range, OnProgress(onRetry, model::show, onLift, onShape, onRatings, onHistory), modifier)
}

@Composable
internal fun ProgressContent(
    state: PageState<ProgressScreen>,
    range: ProgressRange,
    onProgress: OnProgress,
    modifier: Modifier = Modifier,
) {
    val screen = state.screen
    PlanColumn("progress.screen", problem = state.problem != null, modifier) {
        // Nothing before the first answer: the title would move down as what goes over it came.
        if (screen != null || state.problem != null) Header(screen, range, onProgress.range)
        if (state.problem != null) ProgressProblem(onProgress.retry)
        val strength = screen?.strength ?: return@PlanColumn
        // A lift that's scored has a taller row, and what's under it moves.
        Column(
            Modifier.ignoringSecondTap(strength.lifts.map { it.exerciseID }, fromTheFirst = false),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            StrengthCard(strength)
            LiftsCard(strength.lifts, onProgress.lift)
            if (screen.others.isNotEmpty()) OtherScores(screen.others, onProgress.shape)
            RowCard(title = null, rows = links(screen, onProgress))
        }
    }
}

/** The block's week over the title, and the range beside them, or under them where the text is large. */
@Composable
private fun Header(
    screen: ProgressScreen?,
    range: ProgressRange,
    onRange: (ProgressRange) -> Unit,
) {
    val eyebrow = screen?.block?.let { ProgressText.block(it, strings()) }
    val title = stringResource(SharedR.string.progress_title)
    val picker: @Composable (Modifier) -> Unit = { modifier ->
        InkSegmented(
            options =
                listOf(
                    ProgressRange.MONTH.token to stringResource(SharedR.string.progress_month),
                    ProgressRange.YEAR.token to stringResource(SharedR.string.progress_year),
                ),
            selected = range.token,
            testTagPrefix = "progress.range",
            onSelect = { picked -> onRange(ProgressRange.entries.first { it.token == picked }) },
            modifier = modifier,
            groupLabel = stringResource(SharedR.string.progress_range),
            fitWords = true,
        )
    }
    if (stacksForLargeText()) {
        PageHeading(eyebrow, title, eyebrowTag = "progress.eyebrow")
        picker(Modifier)
    } else {
        PageHeading(eyebrow, title, eyebrowTag = "progress.eyebrow") { picker(Modifier.width(RANGE_WIDTH)) }
    }
}

private val RANGE_WIDTH = 132.dp

/** Endurance, Agility and Discipline across, or one under the other where the text is large. It's one button, and says all three. */
@Composable
private fun OtherScores(
    others: List<StatLineView>,
    onOpen: () -> Unit,
) {
    val said =
        nameAndHint(
            ProgressText.scores(others, strings(), textLocale()),
            stringResource(SharedR.string.progress_opens_shape),
        )
    val card =
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .inkCard()
            .testTag("progress.otherScores")
            .clickable(role = Role.Button, onClick = onOpen)
            .spokenAs(said)
            .padding(horizontal = 16.dp, vertical = 14.dp)
    if (stacksForLargeText()) {
        Column(card, verticalArrangement = Arrangement.spacedBy(14.dp)) {
            for (line in others) ScoreCell(line.label, line.score, line.change, line.trend)
        }
    } else {
        // On their foot: a change that goes under its name makes that cell the taller one.
        Row(card, horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.Bottom) {
            for (line in others) ScoreCell(line.label, line.score, line.change, line.trend, Modifier.weight(1f))
        }
    }
}

/** The rows under the cards, each to a page of its own. */
@Composable
private fun links(
    screen: ProgressScreen,
    onProgress: OnProgress,
): List<@Composable () -> Unit> {
    val ratings = screen.ratings?.let { ProgressText.ratings(it, strings()) }
    return listOfNotNull(
        {
            LinkRow(
                stringResource(SharedR.string.progress_shape),
                stringResource(SharedR.string.progress_shape_caption),
                "progress.shape",
                onProgress.shape,
            )
        },
        ratings?.let {
            { LinkRow(stringResource(SharedR.string.progress_ratings), it, "progress.ratings", onProgress.ratings) }
        },
        {
            LinkRow(
                stringResource(SharedR.string.history_title),
                HistoryText.counts(screen.sessions, screen.activities, strings()),
                "progress.history",
                onProgress.history,
            )
        },
    )
}

/** What a page is called, with a line on what's there. */
@Composable
internal fun LinkRow(
    title: String,
    caption: String,
    tag: String,
    onOpen: () -> Unit,
) {
    PlanRow(Modifier.testTag(tag).clickable(role = Role.Button, onClick = onOpen)) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
            RowName(title)
            Caption(caption)
        }
        OpensMark()
    }
}
