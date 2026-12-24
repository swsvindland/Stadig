package dev.svindland.stadig.macro.log

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.MAX_CONTENT_WIDTH
import dev.svindland.stadig.macro.PageHeading
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.LogText
import dev.svindland.stadig.macro.shared.MacroLogState
import dev.svindland.stadig.macro.shared.MacroLogViewModel
import dev.svindland.stadig.macro.shortDate

/** The Log tab: a day, and what's left of it. */
@Composable
fun LogPage(
    model: MacroLogViewModel,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    LogContent(state, onRetry = model::retry, modifier = modifier)
}

/** [LogPage]'s content for a [state]: nothing to look up, so a test or a preview can host it directly. */
@Composable
fun LogContent(
    state: MacroLogState,
    onRetry: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier
            .fillMaxSize()
            .background(Ink.ground.resolve()),
        contentAlignment = Alignment.TopCenter,
    ) {
        Column(
            Modifier
                .safeDrawingPadding()
                .widthIn(max = MAX_CONTENT_WIDTH)
                .fillMaxSize()
                .testTag("log.list")
                .verticalScroll(rememberScrollState())
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            // What has no card of its own stands a little further in than the cards do.
            val inset = Modifier.padding(horizontal = 4.dp)
            state.day.let { it ?: state.strip?.today }?.let { day ->
                val locale = textLocale()
                val date = remember(day, locale) { shortDate(day, locale) }
                PageHeading(date, eyebrowTag = "log.date", stringResource(R.string.log_title), inset)
            }
            if (state.problem != null) {
                BasicText(
                    stringResource(R.string.log_problem),
                    modifier = inset.semantics { liveRegion = LiveRegionMode.Polite },
                    style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
                )
                InkButton(
                    stringResource(R.string.try_again),
                    enabled = true,
                    testTag = "log.retry",
                    onClick = onRetry,
                )
            }
            state.screen?.let { screen ->
                BasicText(
                    LogText.line(screen.summary, strings(), numberLocale()),
                    modifier = inset.testTag("log.left"),
                    style = TextStyle(fontSize = 20.sp, lineHeight = 26.sp, color = Ink.text.resolve()),
                )
            }
        }
    }
}
