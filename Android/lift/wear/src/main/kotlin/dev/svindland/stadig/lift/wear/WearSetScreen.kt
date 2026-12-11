package dev.svindland.stadig.lift.wear

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.wear.compose.foundation.lazy.TransformingLazyColumn
import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import androidx.wear.compose.material3.Button
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.Text
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.Ruler
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.shared.Prompt
import dev.svindland.stadig.lift.shared.Rating
import dev.svindland.stadig.lift.shared.SampleSessionState
import dev.svindland.stadig.lift.shared.SampleSessionViewModel
import dev.svindland.stadig.lift.shared.SessionProblem
import dev.svindland.stadig.lift.shared.detailRes
import dev.svindland.stadig.lift.shared.formatLoad
import dev.svindland.stadig.lift.shared.labelRes
import dev.svindland.stadig.lift.shared.messageRes
import java.text.NumberFormat
import dev.svindland.stadig.lift.shared.R as SharedR

/** The scoreboard for the sample session on a watch: the set in front of you, the three ratings, and how far along. */
@Composable
fun WearSetScreen(model: SampleSessionViewModel) {
    val state by model.state.collectAsStateWithLifecycle()
    WearSetContent(state = state, onRate = model::rate)
}

@Composable
fun WearSetContent(
    state: SampleSessionState,
    onRate: (Rating) -> Unit,
) {
    val listState = rememberTransformingLazyColumnState()
    ScreenScaffold(scrollState = listState) { contentPadding ->
        // A column that curves with the round screen and answers the crown (the scaffold's default rotary input).
        TransformingLazyColumn(
            state = listState,
            contentPadding = contentPadding,
            modifier = Modifier.background(Ink.ground.resolve()),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            val prompt = state.prompt
            if (prompt != null) {
                item { SetHero(prompt) }
            } else if (state.isComplete) {
                item { Complete() }
            }
            state.error?.let { problem -> item { Problem(problem) } }
            if (prompt != null) {
                // Easy above, Just right in the middle in the accent, Missed below: the Watch app's order.
                for (rating in Rating.entries) item { RatingButton(rating, enabled = !state.busy, onRate = onRate) }
            }
            if (state.total > 0) item { Progress(done = state.done, total = state.total) }
        }
    }
}

@Composable
private fun SetHero(prompt: Prompt) {
    val locale = LocalConfiguration.current.locales[0]
    val load = prompt.loadKg
    val spoken =
        if (load == null) {
            pluralStringResource(SharedR.plurals.set_spoken_bodyweight, prompt.targetReps, prompt.targetReps)
        } else {
            pluralStringResource(
                SharedR.plurals.set_spoken_load,
                prompt.targetReps,
                formatLoad(load, locale),
                prompt.targetReps,
            )
        }
    val position =
        stringResource(
            if (prompt.isWarmup) SharedR.string.warmup_position else SharedR.string.set_position,
            prompt.setNumber,
            prompt.setCount,
        )
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Eyebrow(position, Modifier.testTag("scoreboard.eyebrow"))
        // Shrinks to fit two lines rather than clipping: a long name never pushes the numbers off the screen.
        BasicText(
            text = prompt.exerciseName,
            modifier = Modifier.testTag("scoreboard.exercise").semantics { heading() },
            style =
                TextStyle(
                    fontSize = 18.sp,
                    fontWeight = FontWeight.ExtraBold,
                    letterSpacing = (-0.4).sp,
                    color = Ink.text.resolve(),
                    textAlign = TextAlign.Center,
                ),
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            autoSize = TextAutoSize.StepBased(minFontSize = 13.sp, maxFontSize = 18.sp),
        )
        Row(
            Modifier.semantics(mergeDescendants = true) { contentDescription = spoken },
            horizontalArrangement = Arrangement.spacedBy(4.dp),
            verticalAlignment = Alignment.Bottom,
        ) {
            val reps = NumberFormat.getIntegerInstance(locale).format(prompt.targetReps)
            val repsUnit = pluralStringResource(SharedR.plurals.unit_reps, prompt.targetReps)
            if (load != null) {
                NumeralText(formatLoad(load, locale), base = 44.sp, modifier = Modifier.alignByBaseline())
                Words(stringResource(SharedR.string.unit_kg))
                Words(stringResource(SharedR.string.times) + " " + reps + " " + repsUnit, Ink.text2.resolve())
            } else {
                NumeralText(reps, base = 44.sp, modifier = Modifier.alignByBaseline())
                Words(repsUnit)
            }
        }
        if (load == null) Words(stringResource(SharedR.string.bodyweight), Ink.text2.resolve())
    }
}

/** The small words on a numeral's baseline: "kg", "× 7 reps". */
@Composable
private fun Words(
    words: String,
    color: Color = Ink.text3.resolve(),
) {
    Text(words, color = color, style = TextStyle(fontSize = 14.sp, fontWeight = FontWeight.SemiBold))
}

/**
 * One rating: a dot in its colour, the word and how it felt, never colour alone. Just right, the answer most sets
 * should get, is the filled accent button; the other two sit on the raised fill with their dot, as on the phone and
 * in the Watch app. The tag is the phone's: "scoreboard.rating" and the raw value, first letter capitalised.
 */
@Composable
private fun RatingButton(
    rating: Rating,
    enabled: Boolean,
    onRate: (Rating) -> Unit,
) {
    val filled = rating == Rating.JustRight
    val label = stringResource(rating.labelRes())
    val detail = stringResource(rating.detailRes())
    val spoken = stringResource(SharedR.string.rating_spoken, label, detail)
    val dot =
        when (rating) {
            Rating.Easy -> Ink.good.resolve()
            Rating.Missed -> Ink.bad.resolve()
            Rating.JustRight -> null
        }
    Button(
        onClick = { onRate(rating) },
        enabled = enabled,
        modifier =
            Modifier
                .fillMaxWidth()
                .testTag("scoreboard.rating${rating.raw.replaceFirstChar { it.uppercase() }}")
                .semantics { contentDescription = spoken },
        colors =
            if (filled) {
                ButtonDefaults.buttonColors(
                    containerColor = LocalAccent.current.resolve(),
                    contentColor = Ink.onAccent.resolve(),
                    secondaryContentColor = Ink.onAccent.resolve(),
                )
            } else {
                ButtonDefaults.buttonColors(
                    containerColor = Ink.raised.resolve(),
                    contentColor = Ink.text.resolve(),
                    secondaryContentColor = Ink.text2.resolve(),
                )
            },
        icon = dot?.let { colour -> { Spacer(Modifier.size(8.dp).background(colour, CircleShape)) } },
        secondaryLabel = { Text(detail, maxLines = 1) },
        label = { Text(label, maxLines = 1) },
    )
}

@Composable
private fun Complete() {
    Text(
        stringResource(SharedR.string.session_complete),
        modifier = Modifier.testTag("scoreboard.complete").padding(vertical = 16.dp),
        color = Ink.text.resolve(),
        textAlign = TextAlign.Center,
        style = TextStyle(fontSize = 20.sp, fontWeight = FontWeight.Bold),
    )
}

@Composable
private fun Problem(problem: SessionProblem) {
    Text(
        stringResource(problem.messageRes()),
        color = Ink.bad.resolve(),
        textAlign = TextAlign.Center,
        style = TextStyle(fontSize = 14.sp, fontWeight = FontWeight.Medium),
        modifier = Modifier.testTag("scoreboard.error").semantics { liveRegion = LiveRegionMode.Polite },
    )
}

@Composable
private fun Progress(
    done: Int,
    total: Int,
) {
    Column(Modifier.padding(bottom = 8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Ruler(fraction = done.toFloat() / total, color = LocalAccent.current.resolve(), Modifier.fillMaxWidth(0.6f))
        Text(
            pluralStringResource(SharedR.plurals.progress_sets, total, done, total),
            color = Ink.text3.resolve(),
            style = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.Medium),
        )
    }
}
