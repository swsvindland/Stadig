package dev.svindland.stadig.lift

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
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
 * The session running behind the tabs, over their bar or at the end of their sidebar: its rest counting down, or the exercise in front, and
 * Resume. Without a session it takes no room. It's there only where the tabs are, and asks Swift only while it's there ([LiveBarViewModel]).
 *
 * A read that failed leaves what it said, or nothing. The page over it can have been read all the same, so the root says it then
 * ([LiveBarViewModel.pageRead]).
 */
@Composable
internal fun SessionBar(
    bar: LiveBarViewModel,
    onResume: () -> Unit,
    clock: () -> Long = System::currentTimeMillis,
) {
    val state by bar.state.collectAsStateWithLifecycle()
    state.screen?.live?.let { SessionBarContent(it, onResume, clock) }
}

/**
 * One button, read once and never by itself: the countdown would have a screen reader say every second of it. In large text the words go
 * on to a second line, and only an exercise with a longer name than that is cut short; a screen reader has it whole.
 */
@Composable
internal fun SessionBarContent(
    live: LiveBarView,
    onResume: () -> Unit,
    clock: () -> Long = System::currentTimeMillis,
) {
    val words = PlanText.bar(live, strings())
    val left = live.restEndsAtMillis?.let { countdown(it, clock) }
    val resume = stringResource(SharedR.string.live_bar_resume)
    val parts = listOfNotNull(words, left, resume)
    val spoken = parts.reduce { said, next -> stringResource(R.string.session_bar_spoken, said, next) }
    val large = LocalDensity.current.fontScale >= STACKED_FONT_SCALE
    val weight = if (left == null) FontWeight.Normal else FontWeight.SemiBold
    val edge = Ink.hairline.resolve()
    val ink = Ink.text.resolve()
    val button =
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
            // On its side a phone can have its buttons, or the camera, at the bar's end: they're over its colour, not its words.
            .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal))
            .heightIn(min = 52.dp)
    BoxWithConstraints {
        if (maxWidth < NARROWEST_PHONE) {
            // A sidebar's last thing, in line with what's over it. Beside Resume there an exercise would have half a name.
            Column(
                button.padding(start = 28.dp, end = 16.dp, top = 8.dp, bottom = 8.dp),
                verticalArrangement = Arrangement.spacedBy(2.dp, Alignment.CenterVertically),
            ) {
                Said(words, left, weight, ink, lines = 2)
                Resume(resume)
            }
        } else {
            Row(
                button.padding(horizontal = 16.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                // The figure gives its room to the words when they are large.
                if (!large) {
                    Image(
                        painterResource(R.drawable.ic_welcome_lifter),
                        contentDescription = null,
                        colorFilter = ColorFilter.tint(ink),
                        modifier = Modifier.size(24.dp),
                    )
                }
                Said(words, left, weight, ink, lines = if (large) 2 else 1, Modifier.weight(1f))
                Resume(resume)
            }
        }
    }
}

/** The rest and what's [left] of it, or the exercise in front. */
@Composable
private fun Said(
    words: String,
    left: String?,
    weight: FontWeight,
    ink: Color,
    lines: Int,
    modifier: Modifier = Modifier,
) = Row(modifier, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
    BasicText(
        words,
        maxLines = lines,
        overflow = TextOverflow.Ellipsis,
        style = TextStyle(fontSize = 15.sp, fontWeight = weight, color = ink),
    )
    left?.let {
        BasicText(
            it,
            maxLines = 1,
            style = TextStyle(fontSize = 15.sp, fontFeatureSettings = "tnum", color = ink),
        )
    }
}

@Composable
private fun Resume(word: String) =
    BasicText(
        word,
        maxLines = 1,
        style = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = LocalAccent.current.resolve()),
    )

/** Anything narrower is a sidebar, 300 dp at its widest. */
private val NARROWEST_PHONE = 320.dp

/** What's left of the rest, by the second. It only counts: the view model asks Swift what comes after it. */
@Composable
private fun countdown(
    end: Long,
    clock: () -> Long,
): String {
    val now by tickingNow(alignedTo = end, until = end, clock = clock)
    return LiveText.clock(secondsLeft(end, now))
}
