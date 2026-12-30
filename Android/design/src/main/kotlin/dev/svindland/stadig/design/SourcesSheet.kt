package dev.svindland.stadig.design

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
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

/** A study or guideline, and the page it's on: a [SourceRow]. */
data class SourceStudy(
    val title: String,
    val authors: String,
    val published: String,
    val url: String,
)

/** One kind of number or advice: what the app does, and the studies behind it, as a [SourceTopicCard] has them. */
data class SourceTopic(
    val title: String,
    val summary: String,
    val studies: List<SourceStudy>,
)

/** What an app's Swift answers when it's asked what a page's numbers rest on. Each app makes one of its own contract's types. */
sealed interface SourcesAnswer {
    /** The page's own [topics], and the [others] on the app's list, for "Show every source". */
    data class Found(
        val topics: List<SourceTopic>,
        val others: List<SourceTopic>,
    ) : SourcesAnswer

    /** Swift has none for this page, however often it's asked. */
    data object None : SourcesAnswer

    /** They couldn't be read this time. */
    data object Failed : SourcesAnswer
}

/**
 * iOS's `SourcesLink`: "Sources" under the numbers of the page iOS calls [screen], opening the studies they rest on. Which those
 * are is Swift's answer to [ask], asked for on the tap; one that fails is said under the link, and the next tap asks again. A page
 * Swift has no sources for has none however often it's asked, so that is said in the link's place. [app] is what the app is called.
 */
@Composable
fun SourcesLink(
    screen: String,
    app: String,
    modifier: Modifier = Modifier,
    ask: suspend (screen: String) -> SourcesAnswer,
) {
    var open by rememberSaveable { mutableStateOf(false) }
    var answer by remember { mutableStateOf<SourcesAnswer?>(null) }
    // How many times in a row it failed: a second that said the same words would look like a tap that did nothing.
    var failures by remember { mutableIntStateOf(0) }
    if (open) {
        LaunchedEffect(screen) {
            val got = ask(screen)
            answer = got
            failures = if (got is SourcesAnswer.Found) 0 else failures + 1
            if (got !is SourcesAnswer.Found) open = false
        }
    }
    val problem = answer?.let { sourcesProblem(it, failures) }
    Column(modifier) {
        if (answer != SourcesAnswer.None) {
            SourcesButton(
                testTag = "$screen.sources",
                onClick = {
                    // The last failure's words go while it's asked again.
                    if (problem != null) answer = null
                    open = true
                },
            )
        }
        if (problem != null) {
            BasicText(
                stringResource(problem, app),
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
    if (open && shown is SourcesAnswer.Found) {
        SourcesSheet(shown, title = stringResource(R.string.sources_title), onClose = { open = false })
    }
}

/** What's said of an answer without studies, after so many [failures] in a row: null for one that has them. */
@StringRes
internal fun sourcesProblem(
    answer: SourcesAnswer,
    failures: Int,
): Int? =
    when (answer) {
        is SourcesAnswer.Found -> null
        SourcesAnswer.None -> R.string.sources_none
        SourcesAnswer.Failed -> if (failures > 1) R.string.sources_problem_again else R.string.sources_problem
    }

/**
 * iOS's `SourcesSheet`: the topics a page rests on, with the rest of the app's list a tap away. It's given [sources] and what to
 * call itself, and knows nothing of the page that opened it.
 */
@Composable
fun SourcesSheet(
    sources: SourcesAnswer.Found,
    title: String,
    onClose: () -> Unit,
) {
    var all by rememberSaveable { mutableStateOf(false) }
    PageSheet(
        tag = "sources.sheet",
        barLabel = stringResource(R.string.sources_done),
        barTag = "sources.done",
        onBar = onClose,
        onDismiss = onClose,
    ) {
        SheetHeading(eyebrow = null, title = title, detail = stringResource(R.string.sources_purpose))
        for (topic in if (all) sources.topics + sources.others else sources.topics) {
            SourceTopicCard(topic.title, topic.summary, Modifier.padding(top = 8.dp)) {
                for (study in topic.studies) SourceRow(study.title, study.authors, study.published, study.url)
            }
        }
        if (!all && sources.others.isNotEmpty()) {
            InkSecondaryButton(
                stringResource(R.string.sources_all),
                testTag = "sources.all",
                onClick = { all = true },
                modifier = Modifier.padding(top = 8.dp),
            )
        }
    }
}
