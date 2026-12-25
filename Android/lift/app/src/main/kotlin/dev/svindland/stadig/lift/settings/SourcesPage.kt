package dev.svindland.stadig.lift.settings

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.SourceRow
import dev.svindland.stadig.design.SourceTopicCard
import dev.svindland.stadig.lift.shared.SourcesViewModel
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/** Every source, by what it's for. What a page's own numbers rest on is a sheet over that page (`SourcesLink`). */
@Composable
internal fun SourcesPage(
    model: SourcesViewModel,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    SettingsColumn(
        "sources.page",
        eyebrow = stringResource(SharedR.string.settings_title),
        title = stringResource(DesignR.string.sources_title),
        problem = state.problem != null,
        onBack = onBack,
        onRetry = model::retry,
        modifier = modifier,
        detail = stringResource(DesignR.string.sources_purpose),
        problemWords = stringResource(SharedR.string.settings_sources_problem),
    ) {
        for (topic in state.screen?.topics.orEmpty()) {
            SourceTopicCard(topic.title, topic.summary) {
                for (study in topic.citations) SourceRow(study.title, study.authors, study.published, study.url)
            }
        }
    }
}
