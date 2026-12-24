package dev.svindland.stadig.lift.today

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.ThinRuler
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.shared.ScoreView
import dev.svindland.stadig.lift.shared.TodayText
import dev.svindland.stadig.lift.shared.R as SharedR

/** Today's four scores, two beside each other, or one under the other where the text is large. Not a tap until there's a Progress page. */
@Composable
internal fun ScoresCard(scores: List<ScoreView>) {
    val columns = if (stacksForLargeText()) 1 else 2
    Column(
        Modifier
            .fillMaxWidth()
            .testTag("today.scores")
            .inkCard()
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        BasicText(
            stringResource(SharedR.string.today_scores),
            modifier = Modifier.semantics { heading() },
            style = TextStyle(fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
        )
        for (line in scores.chunked(columns)) {
            Row(horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                for (score in line) Score(score, Modifier.weight(1f))
                repeat(columns - line.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

/** What it scores and where it's heading, the score, and a ruler of a hundred. A screen reader hears its name and the score. */
@Composable
private fun Score(
    score: ScoreView,
    modifier: Modifier,
) {
    val strings = strings()
    val spoken = TodayText.scoreSpoken(score, strings)
    Column(
        modifier
            .testTag("today.score${score.stat.asSuffix()}")
            .clearAndSetSemantics {
                contentDescription = score.label
                stateDescription = spoken
            },
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        // The trend goes under a long name rather than into it.
        FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            BasicText(score.label, style = TextStyle(fontSize = 12.sp, color = Ink.text3.resolve()))
            TodayText.trend(score, strings)?.let {
                val ink = trendInk(score).resolve()
                BasicText(it, style = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = ink))
            }
        }
        NumeralText(
            TodayText.score(score, strings),
            base = 30.sp,
            color = (if (score.score == null) Ink.text3 else Ink.text).resolve(),
        )
        ThinRuler((score.score ?: 0) / FULL_SCORE, LocalAccent.current.resolve())
    }
}

private const val FULL_SCORE = 100f

private fun trendInk(score: ScoreView) =
    when (score.trend) {
        "ahead", "onPace" -> Ink.good
        "regressing" -> Ink.ok
        else -> Ink.text3
    }
