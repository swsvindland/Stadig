package dev.svindland.stadig.lift

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.session.secondsLeft
import dev.svindland.stadig.lift.session.tickingNow
import dev.svindland.stadig.lift.shared.LiveBarView
import dev.svindland.stadig.lift.shared.LiveBarViewModel
import dev.svindland.stadig.lift.shared.LiveText
import dev.svindland.stadig.lift.shared.PlanText
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * The session running behind the tabs, over their bar: its rest counting down, or the exercise in front, and Resume. Without a session
 * it takes no room. It's there only on the tabs' own first pages, and asks Swift only while it's there ([LiveBarViewModel]); a read that
 * failed leaves what it said, or nothing, since the page over it says so too.
 */
@Composable
internal fun SessionBar(
    bar: LiveBarViewModel,
    onResume: () -> Unit,
) {
    val state by bar.state.collectAsStateWithLifecycle()
    state.screen?.live?.let { SessionBarContent(it, onResume) }
}

/** One button, read once and never by itself: the countdown would have a screen reader say every second of it. */
@Composable
internal fun SessionBarContent(
    live: LiveBarView,
    onResume: () -> Unit,
) {
    val words = PlanText.bar(live, strings())
    val clock = live.restEndsAtMillis?.let { countdown(it) }
    val resume = stringResource(SharedR.string.live_bar_resume)
    val parts = listOfNotNull(words, clock, resume)
    val spoken = parts.reduce { said, next -> stringResource(R.string.session_bar_spoken, said, next) }
    val weight = if (clock == null) FontWeight.Normal else FontWeight.SemiBold
    val edge = Ink.hairline.resolve()
    val ink = Ink.text.resolve()
    Row(
        Modifier
            .fillMaxWidth()
            .background(Ink.surface.resolve())
            // A card scrolled down to the bar is its own colour, so a line parts them, as over the tabs.
            .drawWithContent {
                drawContent()
                drawRect(edge, size = Size(size.width, 1.dp.toPx()))
            }.testTag("session.accessory")
            .clickable(role = Role.Button, onClick = onResume)
            .spokenAs(spoken)
            .heightIn(min = 52.dp)
            .padding(horizontal = 16.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        // The figure gives its room to the words when they are large.
        if (LocalDensity.current.fontScale < STACKED_FONT_SCALE) {
            Image(
                painterResource(R.drawable.ic_welcome_lifter),
                contentDescription = null,
                colorFilter = ColorFilter.tint(ink),
                modifier = Modifier.size(24.dp),
            )
        }
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            BasicText(
                words,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                style = TextStyle(fontSize = 15.sp, fontWeight = weight, color = ink),
            )
            clock?.let {
                BasicText(
                    it,
                    maxLines = 1,
                    style = TextStyle(fontSize = 15.sp, fontFeatureSettings = "tnum", color = ink),
                )
            }
        }
        BasicText(
            resume,
            maxLines = 1,
            style =
                TextStyle(
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = LocalAccent.current.resolve(),
                ),
        )
    }
}

/** What's left of the rest, by the second. It only counts: the view model asks Swift what comes after it. */
@Composable
private fun countdown(end: Long): String {
    val now by tickingNow(alignedTo = end, until = end)
    return LiveText.clock(secondsLeft(end, now))
}
