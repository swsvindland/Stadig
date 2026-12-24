package dev.svindland.stadig.lift.session

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.nameAndHint
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.lift.LocalMessageHeight
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.BackState
import dev.svindland.stadig.lift.shared.BackView
import dev.svindland.stadig.lift.shared.DoNowView
import dev.svindland.stadig.lift.shared.LiveText
import dev.svindland.stadig.lift.shared.RestView
import dev.svindland.stadig.design.R as DesignR

// Looking at another exercise mid-session, as iOS's ExerciseLook.swift: the way back to the one in front of you, and doing the one
// looked at now. Which exercise shows, whether it can be done now and every sentence about it are Swift's (`LiveView.look`).

/** A page shorter than this has no room for the dock and another exercise's sets: iOS's `tooShort`, in the same points. */
private val SHORT_PAGE = 740.dp

/**
 * Whether the page is too short to show another exercise's sets over the dock: its height inside the system's bars and the
 * cutout, less the root's message while it's under it. The keyboard doesn't count, or typing a load would fold the dock it's typed in.
 */
@Composable
internal fun tooShort(): Boolean {
    val density = LocalDensity.current
    val bars = WindowInsets.systemBars.union(WindowInsets.displayCutout)
    val height = LocalWindowInfo.current.containerSize.height - bars.getTop(density) - bars.getBottom(density)
    return with(density) { (height - LocalMessageHeight.current).toDp() } < SHORT_PAGE
}

/**
 * The way back, over the dock for as long as another exercise shows. It names the exercise in front of you, since the dock under
 * it still logs that one's set or runs its rest. Where the dock is folded away it's given that [rest], and keeps its countdown.
 */
@Composable
internal fun BackToCurrent(
    back: BackView,
    rest: RestView?,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val shape = RoundedCornerShape(22.dp)
    val clock = rest?.let { countdown(it) }
    val label =
        if (clock == null) {
            stringResource(R.string.session_back_to, back.name)
        } else {
            stringResource(R.string.session_back_to_resting, back.name, clock)
        }
    val hint =
        stringResource(if (back.state == BackState.Done) R.string.dock_every_set_done else R.string.session_back_hint)
    val bar =
        modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .clip(shape)
            .background(Ink.surface.resolve())
            .border(1.dp, Ink.hairline.resolve(), shape)
            .testTag("session.backToCurrent")
            .clickable(role = Role.Button, onClick = onBack)
            // The countdown is in the name, not a state: a state that changes by the second is said by the second.
            .spokenAs(nameAndHint(label, hint))
            .padding(start = 18.dp, end = 10.dp, top = 8.dp, bottom = 8.dp)
    if (largeText()) {
        // The name has the bar's whole width: beside the way back, "Conventional" is broken in two on a narrow phone.
        Column(bar, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                StateOf(back.state, Modifier.weight(1f))
                BackWords()
            }
            BackName(back.name, clock)
        }
    } else {
        Row(
            bar,
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                StateOf(back.state)
                BackName(back.name, clock)
            }
            BackWords()
        }
    }
}

/** Where the exercise in front of you stands: "Now", "Up next", or every set done. */
@Composable
private fun StateOf(
    state: BackState,
    modifier: Modifier = Modifier,
) {
    Eyebrow(
        stringResource(
            when (state) {
                BackState.Now -> R.string.session_now
                BackState.UpNext -> R.string.session_up_next
                BackState.Done -> R.string.dock_every_set_done
            },
        ),
        modifier,
        color = LocalAccent.current.resolve(),
    )
}

/** Its name, and the rest's countdown under it while the dock isn't there to show it. */
@Composable
private fun BackName(
    name: String,
    clock: String?,
) {
    BasicText(
        name,
        maxLines = 2,
        overflow = TextOverflow.Ellipsis,
        style =
            TextStyle(
                fontSize = 15.sp,
                lineHeight = 20.sp,
                fontWeight = FontWeight.SemiBold,
                color = Ink.text.resolve(),
            ),
    )
    if (clock != null) {
        BasicText(
            clock,
            style =
                TextStyle(
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold,
                    fontFeatureSettings = "tnum",
                    color = Ink.text2.resolve(),
                ),
        )
    }
}

@Composable
private fun BackWords() {
    IconWords(
        stringResource(R.string.session_back),
        icon = DesignR.drawable.ic_turn_back,
        modifier =
            Modifier
                .heightIn(min = 36.dp)
                .clip(CircleShape)
                .background(Ink.raised.resolve())
                .padding(horizontal = 14.dp),
    )
}

/** The time left of [rest], as the dock's clock says it. */
@Composable
private fun countdown(rest: RestView): String {
    val now by tickingNow(alignedTo = rest.endsAtMillis, until = rest.endsAtMillis)
    return LiveText.clock(secondsLeft(rest.endsAtMillis, now))
}

/**
 * Do this now, for the exercise looked at, with what becomes of the one in front of you beside it; or why not, when it's done,
 * skipped or coming up by itself. A saved mobility test has no sets to tap, so Take it again is how a wrong result is put right.
 * Stacked at large text, where the note beside the button would be a word to a line.
 */
@Composable
internal fun DoNowRow(
    offer: DoNowView,
    onDoNow: () -> Unit,
    onRetake: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val buttons: @Composable () -> Unit = {
        if (offer.offered) {
            LookButton(
                stringResource(R.string.session_do_now),
                icon = DesignR.drawable.ic_to_front,
                testTag = "session.doNow",
                onClick = onDoNow,
            )
        }
        if (offer.retake) {
            LookButton(
                stringResource(R.string.test_again),
                icon = DesignR.drawable.ic_counterclockwise,
                testTag = "session.retakeMobility",
                onClick = onRetake,
            )
        }
    }
    val note: @Composable (Modifier) -> Unit = {
        BasicText(
            offer.words,
            modifier = it.testTag("session.doNowNote"),
            style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text2.resolve()),
        )
    }
    if (largeText()) {
        Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            buttons()
            note(Modifier)
        }
    } else {
        Row(
            modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            buttons()
            note(Modifier.weight(1f))
        }
    }
}

/** A choice about the exercise that shows: iOS's secondary button at its regular size, only as wide as its words. */
@Composable
internal fun LookButton(
    text: String,
    icon: Int,
    testTag: String,
    onClick: () -> Unit,
) {
    IconWords(
        text,
        icon,
        Modifier
            .heightIn(min = 48.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(Ink.raised.resolve())
            .testTag(testTag)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 16.dp),
    )
}

/** A mark and its words, side by side, the mark as large as the text is; the words say what it is, so it's for the eye alone. */
@Composable
private fun IconWords(
    text: String,
    icon: Int,
    modifier: Modifier,
) {
    Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Image(
            painterResource(icon),
            contentDescription = null,
            colorFilter = ColorFilter.tint(Ink.text.resolve()),
            modifier = Modifier.size(with(LocalDensity.current) { 18.sp.toDp() }),
        )
        BasicText(
            text,
            style = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
        )
    }
}
