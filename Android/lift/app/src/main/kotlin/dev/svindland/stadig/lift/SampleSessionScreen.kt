package dev.svindland.stadig.lift

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.Ruler
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.shared.Prompt
import dev.svindland.stadig.lift.shared.Rating
import dev.svindland.stadig.lift.shared.SampleSessionState
import dev.svindland.stadig.lift.shared.SampleSessionViewModel
import dev.svindland.stadig.lift.shared.SessionProblem
import java.text.NumberFormat
import java.util.Locale

/** The widest the content gets: on a tablet, a desktop window or an unfolded phone it sits centred at this. */
private val MAX_CONTENT_WIDTH = 560.dp

/** From this font scale the three ratings stack, as iOS stacks them at accessibility text sizes. */
private const val STACKED_FONT_SCALE = 1.5f

/** The scoreboard for the sample session: the set in front of you and the three ratings that log it. */
@Composable
fun SampleSessionScreen(model: SampleSessionViewModel) {
    val state by model.state.collectAsStateWithLifecycle()
    SampleSessionContent(state = state, onRate = model::rate)
}

@Composable
fun SampleSessionContent(
    state: SampleSessionState,
    onRate: (Rating) -> Unit,
) {
    Box(
        Modifier
            .fillMaxSize()
            .background(Ink.ground.resolve()),
        contentAlignment = Alignment.TopCenter,
    ) {
        // The set scrolls where the text is large; the ratings and the ruler stay put at the bottom, so a thumb
        // finds each rating in the same place for every set, whatever is above it.
        Column(
            Modifier
                .safeDrawingPadding()
                .widthIn(max = MAX_CONTENT_WIDTH)
                .fillMaxSize()
                .padding(horizontal = 20.dp, vertical = 16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            val prompt = state.prompt
            Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
                if (prompt != null) {
                    SetHero(prompt)
                } else if (state.isComplete) {
                    Complete()
                }
            }
            state.error?.let { Problem(it) }
            if (prompt != null) Ratings(enabled = !state.busy, onRate = onRate)
            Progress(done = state.done, total = state.total)
        }
    }
}

@Composable
private fun SetHero(prompt: Prompt) {
    val locale = LocalConfiguration.current.locales[0]
    val load = prompt.loadKg
    val spoken =
        if (load == null) {
            pluralStringResource(R.plurals.set_spoken_bodyweight, prompt.targetReps, prompt.targetReps)
        } else {
            pluralStringResource(
                R.plurals.set_spoken_load,
                prompt.targetReps,
                formatLoad(load, locale),
                prompt.targetReps,
            )
        }
    val position =
        stringResource(
            if (prompt.isWarmup) R.string.warmup_position else R.string.set_position,
            prompt.setNumber,
            prompt.setCount,
        )
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Eyebrow(position, Modifier.testTag("scoreboard.eyebrow"))
        // Shrinks to fit two lines rather than clipping: a long name never pushes the numbers off the screen.
        BasicText(
            text = prompt.exerciseName,
            modifier = Modifier.testTag("scoreboard.exercise").semantics { heading() },
            style =
                TextStyle(
                    fontSize = 34.sp,
                    fontWeight = FontWeight.ExtraBold,
                    letterSpacing = (-0.8).sp,
                    color = Ink.text.resolve(),
                ),
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            autoSize = TextAutoSize.StepBased(minFontSize = 20.sp, maxFontSize = 34.sp),
        )
        Column(
            Modifier
                .padding(top = 8.dp)
                .semantics(mergeDescendants = true) { contentDescription = spoken },
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            val reps = NumberFormat.getIntegerInstance(locale).format(prompt.targetReps)
            val repsUnit = pluralStringResource(R.plurals.unit_reps, prompt.targetReps)
            if (load != null) {
                Figure(
                    formatLoad(load, locale),
                    stringResource(R.string.unit_kg),
                    base = 96.sp,
                    unitColor = Ink.text3.resolve(),
                )
                Figure(
                    reps,
                    repsUnit,
                    base = 56.sp,
                    unitColor = Ink.text2.resolve(),
                    prefix = stringResource(R.string.times),
                )
            } else {
                Figure(reps, repsUnit, base = 96.sp, unitColor = Ink.text2.resolve())
                Text(
                    stringResource(R.string.bodyweight),
                    color = Ink.text2.resolve(),
                    style = TextStyle(fontSize = 22.sp, fontWeight = FontWeight.SemiBold),
                )
            }
        }
    }
}

/**
 * A number as a numeral with its unit small beside it on the same baseline ("20 kg", "× 7 reps"). The numeral takes
 * the room there is and shrinks to half to fit; the unit and the prefix keep their size.
 */
@Composable
private fun Figure(
    number: String,
    unit: String,
    base: TextUnit,
    unitColor: Color,
    prefix: String? = null,
) {
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        if (prefix != null) {
            Text(
                prefix,
                modifier = Modifier.alignByBaseline(),
                color = Ink.text3.resolve(),
                style = TextStyle(fontSize = 28.sp, fontWeight = FontWeight.SemiBold),
            )
        }
        NumeralText(number, base = base, modifier = Modifier.alignByBaseline().weight(1f, fill = false))
        Text(
            unit,
            modifier = Modifier.alignByBaseline(),
            color = unitColor,
            style = TextStyle(fontSize = (base.value / 3).coerceAtLeast(20f).sp, fontWeight = FontWeight.Bold),
        )
    }
}

/**
 * A load as the person reads it: the locale's digits and separator, at most one decimal place ("62.5", "20").
 * Presentation only: the number is Swift's.
 */
fun formatLoad(
    kg: Double,
    locale: Locale,
): String =
    NumberFormat
        .getNumberInstance(locale)
        .apply {
            minimumFractionDigits = 0
            maximumFractionDigits = 1
        }.format(kg)

/** Easy, Just right and Missed: three across, or Just right over the other two where the text is large. */
@Composable
private fun Ratings(
    enabled: Boolean,
    onRate: (Rating) -> Unit,
) {
    val stacked = LocalDensity.current.fontScale >= STACKED_FONT_SCALE
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(
            stringResource(R.string.rating_prompt),
            color = Ink.text2.resolve(),
            style = TextStyle(fontSize = 20.sp, fontWeight = FontWeight.SemiBold),
        )
        if (stacked) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                RatingButton(Rating.JustRight, enabled, stacked = true, onRate, Modifier.fillMaxWidth())
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    RatingButton(Rating.Easy, enabled, stacked = true, onRate, Modifier.weight(1f))
                    RatingButton(Rating.Missed, enabled, stacked = true, onRate, Modifier.weight(1f))
                }
            }
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                for (rating in Rating.entries) {
                    RatingButton(rating, enabled, stacked = false, onRate, Modifier.weight(1f))
                }
            }
        }
    }
}

/**
 * One rating: a dot in its colour, the word and how it felt, never colour alone. Just right, the answer most sets
 * should get, is the filled accent button; the other two sit on the raised fill with their dot (Theme.swift's
 * `RatingButtons`). The tag is iOS's identifier: "scoreboard.rating" and the raw value, first letter capitalised.
 */
@Composable
private fun RatingButton(
    rating: Rating,
    enabled: Boolean,
    stacked: Boolean,
    onRate: (Rating) -> Unit,
    modifier: Modifier = Modifier,
) {
    val filled = rating == Rating.JustRight
    val label = stringResource(rating.label())
    val detail = stringResource(rating.detail())
    val spoken = stringResource(R.string.rating_spoken, label, detail)
    val fill = if (filled) LocalAccent.current.resolve() else Ink.raised.resolve()
    val words = if (filled) Ink.onAccent.resolve() else Ink.text.resolve()
    val dot =
        when (rating) {
            Rating.Easy -> Ink.good.resolve()
            Rating.Missed -> Ink.bad.resolve()
            Rating.JustRight -> null
        }
    Column(
        modifier
            .testTag("scoreboard.rating${rating.raw.replaceFirstChar { it.uppercase() }}")
            .alpha(if (enabled) 1f else 0.5f)
            .clip(RoundedCornerShape(16.dp))
            .background(fill)
            .clickable(enabled = enabled, role = Role.Button) { onRate(rating) }
            .semantics { contentDescription = spoken }
            .heightIn(min = if (stacked) 56.dp else 72.dp)
            .padding(horizontal = 6.dp, vertical = 10.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            if (dot != null) Spacer(Modifier.size(8.dp).background(dot, CircleShape))
            Text(
                label,
                color = words,
                style = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.SemiBold),
                maxLines = 1,
                softWrap = false,
            )
        }
        // At the largest text sizes the word alone fits; the screen reader still has how it felt.
        if (!stacked) {
            Text(
                detail,
                color = if (filled) words.copy(alpha = 0.85f) else Ink.text2.resolve(),
                style = TextStyle(fontSize = 12.sp),
                maxLines = 2,
            )
        }
    }
}

private fun Rating.label(): Int =
    when (this) {
        Rating.Easy -> R.string.rating_easy
        Rating.JustRight -> R.string.rating_just_right
        Rating.Missed -> R.string.rating_missed
    }

private fun Rating.detail(): Int =
    when (this) {
        Rating.Easy -> R.string.rating_easy_detail
        Rating.JustRight -> R.string.rating_just_right_detail
        Rating.Missed -> R.string.rating_missed_detail
    }

@Composable
private fun Complete() {
    Column(
        Modifier
            .fillMaxWidth()
            .inkCard()
            .padding(20.dp)
            .testTag("scoreboard.complete"),
    ) {
        Text(
            stringResource(R.string.session_complete),
            color = Ink.text.resolve(),
            style = TextStyle(fontSize = 28.sp, fontWeight = FontWeight.Bold),
        )
    }
}

@Composable
private fun Problem(problem: SessionProblem) {
    Text(
        stringResource(
            when (problem) {
                SessionProblem.CouldNotStart -> R.string.error_could_not_start
                SessionProblem.CouldNotLog -> R.string.error_could_not_log
            },
        ),
        color = Ink.bad.resolve(),
        style = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.Medium),
        modifier = Modifier.testTag("scoreboard.error").semantics { liveRegion = LiveRegionMode.Polite },
    )
}

@Composable
private fun Progress(
    done: Int,
    total: Int,
) {
    if (total <= 0) return
    Column(Modifier.padding(top = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Ruler(fraction = done.toFloat() / total, color = LocalAccent.current.resolve())
        Text(
            pluralStringResource(R.plurals.progress_sets, total, done, total),
            color = Ink.text3.resolve(),
            style = TextStyle(fontSize = 13.sp, fontWeight = FontWeight.Medium),
        )
    }
}
