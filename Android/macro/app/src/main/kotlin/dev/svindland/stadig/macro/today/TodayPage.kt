package dev.svindland.stadig.macro.today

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
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.MAX_CONTENT_WIDTH
import dev.svindland.stadig.macro.PageHeading
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.composer.ClearOfTheComposer
import dev.svindland.stadig.macro.composer.LocalFootRoom
import dev.svindland.stadig.macro.shared.MacroTodayPlace
import dev.svindland.stadig.macro.shared.MacroTodayState
import dev.svindland.stadig.macro.shared.MacroTodayText
import dev.svindland.stadig.macro.shared.MacroTodayViewModel
import dev.svindland.stadig.macro.shortDate

/**
 * Today: the date and where the plan is, what's left of the day's calories and macros, and this week. It pads itself for the
 * system bars (`safeDrawingPadding`, which a parent's consumed insets reduce).
 */
@Composable
fun TodayPage(
    model: MacroTodayViewModel,
    onOpenDay: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    TodayContent(state, onRetry = model::retry, onOpenDay = onOpenDay, modifier = modifier)
}

/** [TodayPage]'s content for a [state]: nothing to look up, so a test or a preview can host it directly. */
@Composable
fun TodayContent(
    state: MacroTodayState,
    onRetry: () -> Unit,
    onOpenDay: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier
            .fillMaxSize()
            .background(Ink.ground.resolve()),
        contentAlignment = Alignment.TopCenter,
    ) {
        ClearOfTheComposer {
            Column(
                Modifier
                    .safeDrawingPadding()
                    .widthIn(max = MAX_CONTENT_WIDTH)
                    .fillMaxSize()
                    .testTag("today.screen")
                    .verticalScroll(rememberScrollState())
                    .padding(LocalFootRoom.current)
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                // What has no card of its own stands a little further in than the cards do.
                val inset = Modifier.padding(horizontal = 4.dp)
                if (state.problem != null) {
                    BasicText(
                        stringResource(R.string.today_problem),
                        modifier = inset.semantics { liveRegion = LiveRegionMode.Polite },
                        style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
                    )
                    InkButton(
                        stringResource(R.string.try_again),
                        enabled = true,
                        testTag = "today.retry",
                        onClick = onRetry,
                    )
                }
                state.screen?.let { screen ->
                    Header(screen.day, screen.place, inset)
                    Hero(screen.hero, inset)
                    WeekCard(screen.week, onOpenDay)
                }
            }
        }
    }
}

/** The date and where the plan is as an eyebrow, then "Today". [today] is the day Swift says it is, as "2026-12-14". */
@Composable
private fun Header(
    today: String,
    place: MacroTodayPlace,
    modifier: Modifier = Modifier,
) {
    val locale = textLocale()
    val date = remember(today, locale) { shortDate(today, locale) }
    val line = MacroTodayText.eyebrow(date, place, strings())
    PageHeading(line, eyebrowTag = "today.date", stringResource(R.string.today_title), modifier)
}
