package dev.svindland.stadig.lift.progress

import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.plan.Caption
import dev.svindland.stadig.lift.shared.ProgressViewModel
import dev.svindland.stadig.lift.sources.SourcesLink
import dev.svindland.stadig.lift.shared.R as SharedR

/** How far your ratings can be believed, from Progress's row and drawn from its screen. It moves only on evidence. */
@Composable
internal fun RatingsPage(
    model: ProgressViewModel,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val title = stringResource(SharedR.string.progress_ratings)
    ProgressSubpage(
        "progress.ratingsPage",
        eyebrow = stringResource(SharedR.string.progress_title),
        title = title,
        problem = state.problem != null,
        onBack = onBack,
        onRetry = model::retry,
        modifier = modifier,
    ) {
        val ratings = state.screen?.ratings ?: return@ProgressSubpage
        ScoreCard("progress.ratingsCard", title) {
            Line(ratings.label, FontWeight.SemiBold)
            ratings.tendency?.let { Line(it, FontWeight.Normal) }
            val checks = pluralStringResource(SharedR.plurals.ratings_checks, ratings.checks, ratings.checks)
            Caption(checks, ink = Ink.text2.resolve())
        }
        SourcesLink("progress.ratingsPage", Modifier.padding(horizontal = 4.dp))
    }
}

@Composable
private fun Line(
    text: String,
    weight: FontWeight,
) = BasicText(
    text,
    modifier = Modifier.testTag("progress.ratingsLine"),
    style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, fontWeight = weight, color = Ink.text.resolve()),
)
