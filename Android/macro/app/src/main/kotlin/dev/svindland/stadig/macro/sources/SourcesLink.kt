package dev.svindland.stadig.macro.sources

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import dev.svindland.stadig.design.SourceStudy
import dev.svindland.stadig.design.SourceTopic
import dev.svindland.stadig.design.SourcesAnswer
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.SourceTopicView
import dev.svindland.stadig.macro.shared.SourcesView
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.design.SourcesLink as SharedSourcesLink

/**
 * "Sources" under the numbers of the page iOS calls [screen], opening the studies Swift says they rest on. [ask] is the app model's
 * `sources`: Today's depend on what the person tracks, so it needs the store.
 */
@Composable
internal fun SourcesLink(
    screen: String,
    ask: suspend (screen: String) -> BridgeResult<SourcesView>,
    modifier: Modifier = Modifier,
) = SharedSourcesLink(screen, app = stringResource(R.string.app_name), modifier) { ask(it).asAnswer() }

/** A page Swift has no sources for is refused as one there isn't. */
internal fun BridgeResult<SourcesView>.asAnswer(): SourcesAnswer =
    when {
        this is BridgeResult.Ok -> SourcesAnswer.Found(value.topics.map { it.shown() }, value.others.map { it.shown() })
        this == BridgeResult.Failed(BridgeProblem.InvalidInput) -> SourcesAnswer.None
        else -> SourcesAnswer.Failed
    }

private fun SourceTopicView.shown() =
    SourceTopic(title, summary, citations.map { SourceStudy(it.title, it.authors, it.published, it.url) })
