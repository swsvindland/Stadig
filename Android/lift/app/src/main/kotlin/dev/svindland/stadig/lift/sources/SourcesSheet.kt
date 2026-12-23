package dev.svindland.stadig.lift.sources

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.SourceRow
import dev.svindland.stadig.design.SourceTopicCard
import dev.svindland.stadig.design.SourcesButton
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.session.PageSheet
import dev.svindland.stadig.lift.session.SheetHeading
import dev.svindland.stadig.lift.shared.SourcesView
import dev.svindland.stadig.lift.shared.liftSources
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.design.R as DesignR

/**
 * iOS's `SourcesLink`: "Sources" under the numbers of the page iOS calls [screen], opening the studies they rest on. Which those
 * are is Swift's answer to [ask], asked for on the tap; one that fails is said under the link, and the next tap asks again.
 */
@Composable
internal fun SourcesLink(
    screen: String,
    modifier: Modifier = Modifier,
    ask: suspend (screen: String) -> BridgeResult<SourcesView> = ::liftSources,
) {
    var open by rememberSaveable { mutableStateOf(false) }
    var answer by remember { mutableStateOf<BridgeResult<SourcesView>?>(null) }
    if (open) {
        LaunchedEffect(screen) {
            val got = ask(screen)
            answer = got
            if (got is BridgeResult.Failed) open = false
        }
    }
    Column(modifier) {
        SourcesButton(testTag = "$screen.sources", onClick = { open = true })
        if (answer is BridgeResult.Failed) {
            BasicText(
                stringResource(R.string.sources_problem),
                modifier =
                    Modifier
                        .padding(bottom = 8.dp)
                        .testTag("sources.problem")
                        .semantics { liveRegion = LiveRegionMode.Polite },
                style = TextStyle(fontSize = 13.sp, lineHeight = 17.sp, color = Ink.bad.resolve()),
            )
        }
    }
    val shown = answer
    if (open && shown is BridgeResult.Ok) {
        SourcesSheet(shown.value, title = stringResource(DesignR.string.sources_title), onClose = { open = false })
    }
}

/**
 * iOS's `SourcesSheet`: the topics a page rests on, with the rest of the app's list a tap away. It's given [sources] and what to
 * call itself, and knows nothing of the page that opened it.
 */
@Composable
internal fun SourcesSheet(
    sources: SourcesView,
    title: String,
    onClose: () -> Unit,
) {
    var all by rememberSaveable { mutableStateOf(false) }
    PageSheet(
        tag = "sources.sheet",
        barLabel = stringResource(DesignR.string.sources_done),
        barTag = "sources.done",
        onBar = onClose,
        onDismiss = onClose,
    ) {
        SheetHeading(eyebrow = null, title = title, detail = stringResource(DesignR.string.sources_purpose))
        for (topic in if (all) sources.topics + sources.others else sources.topics) {
            SourceTopicCard(topic.title, topic.summary, Modifier.padding(top = 8.dp)) {
                for (study in topic.citations) SourceRow(study.title, study.authors, study.published, study.url)
            }
        }
        if (!all && sources.others.isNotEmpty()) {
            InkSecondaryButton(
                stringResource(DesignR.string.sources_all),
                testTag = "sources.all",
                onClick = { all = true },
                modifier = Modifier.padding(top = 8.dp),
            )
        }
    }
}
