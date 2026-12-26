package dev.svindland.stadig.lift.progress

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.ChangeDirection
import dev.svindland.stadig.design.ChangeLabel
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.RoundButton
import dev.svindland.stadig.design.ThinRuler
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.plan.Caption
import dev.svindland.stadig.lift.plan.PlanColumn
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.shared.ScoreChangeView
import dev.svindland.stadig.lift.shared.ScoreText
import dev.svindland.stadig.lift.today.PageHeading
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

// What Today's card, Progress and the pages over it draw of a score alike.

/** Swift has made a change under a point 0 already. */
internal val ScoreChangeView.direction: ChangeDirection
    get() =
        when {
            points > 0 -> ChangeDirection.Up
            points < 0 -> ChangeDirection.Down
            else -> ChangeDirection.Steady
        }

/** How far a score has moved or, before there's anything to measure from, where it's heading in a word. Nothing before that's known. */
@Composable
internal fun Moved(
    change: ScoreChangeView?,
    trend: String,
) {
    val strings = strings()
    if (change != null) {
        ChangeLabel(
            ScoreText.change(change, strings),
            ScoreText.changeSpoken(change, strings, textLocale()),
            change.direction,
        )
    } else {
        ScoreText.trend(trend, strings)?.let {
            BasicText(
                it,
                style =
                    TextStyle(
                        fontSize = 12.sp,
                        lineHeight = 16.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = trendInk(trend).resolve(),
                    ),
            )
        }
    }
}

private fun trendInk(trend: String) =
    when (trend) {
        "ahead", "onPace" -> Ink.words(Ink.good)
        "regressing" -> Ink.words(Ink.ok)
        else -> Ink.text3
    }

/**
 * A score in a card of several: its name with how it has moved, the number, and a ruler of a hundred. The card it's in is one button, and
 * says it.
 */
@Composable
internal fun ScoreCell(
    label: String,
    score: Int?,
    change: ScoreChangeView?,
    trend: String,
    modifier: Modifier = Modifier,
) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        // How it has moved goes under a long name rather than into it.
        FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Caption(label, Modifier.padding(end = 4.dp))
            if (score != null) Moved(change, trend)
        }
        NumeralText(
            ScoreText.score(score, strings()),
            base = 30.sp,
            color = (if (score == null) Ink.text3 else Ink.text).resolve(),
        )
        ThinRuler((score ?: 0) / FULL_SCORE, LocalAccent.current.resolve())
    }
}

private const val FULL_SCORE = 100f

/** A card's title with a note at its end, or under it where the two can't share a line. */
@Composable
internal fun TitleAndNote(
    title: String,
    note: String,
) {
    FlowRow(
        Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        itemVerticalAlignment = Alignment.CenterVertically,
    ) {
        BasicText(
            title,
            modifier = Modifier.padding(end = 8.dp).semantics { heading() },
            style = TextStyle(fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
        )
        Caption(note)
    }
}

/** Which app measures a score, in its colour: "Lift", "Macro" or "Lift + Macro". A row says what's in it, and a reader hears it there. */
@Composable
internal fun SourceChip(apps: List<String>) {
    val name =
        when {
            apps.size > 1 -> SharedR.string.shape_source_both
            apps.firstOrNull() == MACRO -> SharedR.string.shape_source_macro
            else -> SharedR.string.shape_source_lift
        }
    Row(
        Modifier.clip(CircleShape).background(Ink.raised.resolve()).padding(horizontal = 7.dp, vertical = 3.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        for (app in apps) Box(Modifier.size(6.dp).background(appInk(app).resolve(), CircleShape))
        BasicText(
            stringResource(name),
            style = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = Ink.text2.resolve()),
        )
    }
}

/** The colour of the app that measures a score. */
internal fun appInk(app: String) = if (app == MACRO) Ink.macro else Ink.lift

private const val MACRO = "macroTrack"

/** A page over Progress or over Your shape: Back, and its title, once that's known, under where it's from. */
@Composable
internal fun ProgressSubpage(
    tag: String,
    eyebrow: String,
    title: String?,
    state: PageState<*>,
    onBack: () -> Unit,
    onRetry: () -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit,
) {
    PlanColumn(tag, state, modifier) {
        RoundButton(
            icon = DesignR.drawable.ic_chevron_left,
            description = stringResource(R.string.session_back),
            tag = "progress.back",
            onClick = onBack,
        )
        if (title != null) PageHeading(eyebrow, title)
        if (state.problem != null) ProgressProblem(onRetry)
        content()
    }
}

/** The scores couldn't be read: what's here is from before, if anything is. */
@Composable
internal fun ProgressProblem(onRetry: () -> Unit) {
    BasicText(
        stringResource(SharedR.string.progress_problem),
        modifier = Modifier.testTag("progress.problem").semantics { liveRegion = LiveRegionMode.Polite },
        style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
    )
    InkButton(stringResource(SharedR.string.try_again), enabled = true, testTag = "progress.retry", onClick = onRetry)
}
