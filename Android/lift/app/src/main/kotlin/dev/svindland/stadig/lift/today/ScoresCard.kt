package dev.svindland.stadig.lift.today

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.nameAndHint
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.progress.ScoreCell
import dev.svindland.stadig.lift.progress.TitleAndNote
import dev.svindland.stadig.lift.shared.ScoreText
import dev.svindland.stadig.lift.shared.ScoreView
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * Today's four scores, two beside each other, or one under the other where the text is large. The rest is on Progress, which a tap
 * anywhere on it opens: it's one button, and says all four.
 */
@Composable
internal fun ScoresCard(
    scores: List<ScoreView>,
    onOpen: () -> Unit,
) {
    val strings = strings()
    val locale = textLocale()
    val columns = if (stacksForLargeText()) 1 else 2
    val title = stringResource(SharedR.string.today_scores)
    val more = stringResource(SharedR.string.today_all_progress)
    val all =
        ScoreText.together(
            scores.map { ScoreText.named(it.label, it.score, it.change, strings, locale) },
            strings,
        )
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .inkCard()
            .testTag("today.scores")
            .clickable(role = Role.Button, onClick = onOpen)
            .spokenAs(nameAndHint(nameAndHint(title, all), more))
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        TitleAndNote(title, more)
        for (line in scores.chunked(columns)) {
            Row(horizontalArrangement = Arrangement.spacedBy(18.dp), verticalAlignment = Alignment.Bottom) {
                for (score in line) {
                    val place = Modifier.weight(1f).testTag("today.score${score.stat.asSuffix()}")
                    ScoreCell(score.label, score.score, score.change, score.trend, place)
                }
                repeat(columns - line.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}
