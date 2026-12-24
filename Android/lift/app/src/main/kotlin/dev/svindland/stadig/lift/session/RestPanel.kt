package dev.svindland.stadig.lift.session

import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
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
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.Ruler
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.JustLoggedView
import dev.svindland.stadig.lift.shared.LiveText
import dev.svindland.stadig.lift.shared.NextSetView
import dev.svindland.stadig.lift.shared.RestView
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.design.R as DesignR

/**
 * The rest, in the dock where the logger was: the countdown large, a ruler draining under it, ±15 s and skip, a drill to use
 * the time (which opens its page through [onExercise]) and the set that's next. The countdown runs from Swift's `endsAtMillis`, so
 * a recreate or a fold picks it up where it was; it only counts, and stops at 0:00 (Swift ends the rest and the logger takes its
 * place).
 */
@Composable
internal fun RestPanel(
    rest: RestView,
    send: (SessionRequest) -> Unit,
    onUndo: (JustLoggedView) -> Unit,
    onExercise: ((String) -> Unit)?,
) {
    val strings = strings()
    val now by tickingNow(alignedTo = rest.endsAtMillis, until = rest.endsAtMillis)
    val left = secondsLeft(rest.endsAtMillis, now)
    val clock = LiveText.clock(left)
    val total = (rest.endsAtMillis - rest.startedMillis).coerceAtLeast(1)
    val fraction = (rest.endsAtMillis - now).coerceAtLeast(0).toFloat() / total
    val spokenLeft = stringResource(R.string.rest_left)
    Column(Modifier.testTag("rest.panel"), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Column(Modifier.padding(horizontal = 4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Eyebrow(
                    LiveText.restEyebrow(rest.logged, strings),
                    modifier = Modifier.weight(1f).testTag("rest.eyebrow"),
                )
                val logged = rest.logged
                if (logged != null && logged.undoable) {
                    UndoButton(logged, tag = "rest.undo") {
                        onUndo(logged)
                        send(SessionRequest.of(SessionActions.UNDO))
                    }
                }
            }
            // The phone's page doesn't say what the last rating changed under its set for long: the engine's words are here too.
            rest.message?.let {
                BasicText(
                    it,
                    modifier = Modifier.testTag("rest.message"),
                    style = TextStyle(fontSize = 13.sp, lineHeight = 17.sp, color = Ink.text2.resolve()),
                )
            }
        }
        NumeralText(
            clock,
            base = CLOCK_BASE_SP.sp,
            weight = FontWeight.ExtraBold,
            modifier =
                Modifier
                    .testTag("rest.clock")
                    .semantics {
                        contentDescription = spokenLeft
                        stateDescription = clock
                    },
        )
        Column(Modifier.padding(horizontal = 0.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            // The countdown over it says what's left: the ruler is for the eye alone.
            Box(Modifier.clearAndSetSemantics { }) {
                Ruler(fraction, LocalAccent.current.resolve(), height = RULER_HEIGHT.dp, divisions = 10)
            }
            Eyebrow(
                LiveText.restOf(rest.startedMillis, rest.endsAtMillis, strings),
                modifier = Modifier.testTag("rest.length"),
                color = Ink.text3.resolve(),
            )
        }
        RestButtons(send)
        val next = rest.next
        if (rest.filler != null || next != null) {
            Column(Modifier.padding(horizontal = 4.dp)) {
                // A hairline over each row, as iOS's dock draws them.
                rest.filler?.let {
                    DockHairline()
                    val id = rest.fillerID
                    Filler(it, onOpen = if (onExercise != null && id != null) ({ onExercise(id) }) else null)
                }
                next?.let {
                    DockHairline()
                    NextSet(it)
                }
            }
        }
    }
}

private const val CLOCK_BASE_SP = 116
private const val RULER_HEIGHT = 28

/** Fifteen seconds less, fifteen more, and skip: skip has a row of its own where a third of the dock would break its words. */
@Composable
private fun RestButtons(send: (SessionRequest) -> Unit) {
    val less = stringResource(R.string.rest_less_spoken)
    val more = stringResource(R.string.rest_more_spoken)
    val skip = stringResource(R.string.rest_skip_spoken)
    val lessButton: @Composable (Modifier) -> Unit = { m ->
        InkSecondaryButton(
            stringResource(R.string.rest_less),
            testTag = "rest.less",
            onClick = { send(SessionRequest.of(SessionActions.REST_LESS)) },
            modifier = m,
            description = less,
        )
    }
    val moreButton: @Composable (Modifier) -> Unit = { m ->
        InkSecondaryButton(
            stringResource(R.string.rest_more),
            testTag = "rest.more",
            onClick = { send(SessionRequest.of(SessionActions.REST_MORE)) },
            modifier = m,
            description = more,
        )
    }
    val skipButton: @Composable (Modifier) -> Unit = { m ->
        InkSecondaryButton(
            stringResource(R.string.session_skip),
            testTag = "rest.skip",
            onClick = { send(SessionRequest.of(SessionActions.REST_SKIP)) },
            modifier = m,
            description = skip,
        )
    }
    if (largeText()) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                lessButton(Modifier.weight(1f))
                moreButton(Modifier.weight(1f))
            }
            skipButton(Modifier)
        }
    } else {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            lessButton(Modifier.weight(1f))
            moreButton(Modifier.weight(1f))
            skipButton(Modifier.weight(1f))
        }
    }
}

/** A drill to use the rest for, by name: a tap shows how it's done, where there's a page to open ([onOpen]). */
@Composable
private fun Filler(
    name: String,
    onOpen: (() -> Unit)?,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 50.dp)
            .testTag("rest.filler")
            .then(if (onOpen == null) Modifier else Modifier.clickable(role = Role.Button, onClick = onOpen))
            .semantics(mergeDescendants = true) {}
            .padding(vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Column(Modifier.weight(1f)) {
            BasicText(
                stringResource(R.string.rest_use),
                style = TextStyle(fontSize = 12.sp, color = Ink.text3.resolve()),
            )
            BasicText(
                name,
                style = TextStyle(fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
            )
        }
        if (onOpen != null) {
            Image(
                painterResource(DesignR.drawable.ic_chevron_right),
                contentDescription = null,
                colorFilter = ColorFilter.tint(Ink.text3.resolve()),
                modifier = Modifier.size(16.dp),
            )
        }
    }
}

/**
 * The set after the rest: which, its target set in figures with the unit small (a rep-out's "+" after them), and the plates;
 * under the set at large text, where side by side cuts both short.
 */
@Composable
private fun NextSet(next: NextSetView) {
    val strings = strings()
    val locale = numberLocale()
    val label = LiveText.nextSet(next, strings)
    val target = LiveText.nextTargetRuns(next, strings, locale)
    val plates = LiveText.plates(next.platesPerSide, next.plateUnit, strings, locale)
    val words: @Composable (Modifier) -> Unit = { m ->
        Column(m, verticalArrangement = Arrangement.spacedBy(1.dp)) {
            BasicText(
                label,
                maxLines = if (largeText()) 2 else 1,
                style = TextStyle(fontSize = 12.sp, color = Ink.text3.resolve()),
            )
            RunsText(target, figureSp = 20f)
        }
    }
    val platesText: @Composable () -> Unit = {
        plates?.let {
            BasicText(
                it,
                maxLines = 1,
                style = TextStyle(fontSize = 12.sp, fontFeatureSettings = "tnum", color = Ink.text3.resolve()),
            )
        }
    }
    val modifier =
        Modifier
            .fillMaxWidth()
            .heightIn(min = 50.dp)
            .padding(vertical = 6.dp)
            .testTag("rest.next")
            .semantics(mergeDescendants = true) {}
    if (largeText()) {
        Column(modifier, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            words(Modifier)
            platesText()
        }
    } else {
        Row(
            modifier,
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            words(Modifier.weight(1f))
            platesText()
        }
    }
}
