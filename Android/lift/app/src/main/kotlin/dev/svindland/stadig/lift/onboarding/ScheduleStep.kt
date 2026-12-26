package dev.svindland.stadig.lift.onboarding

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LARGE_FONT_SCALE
import dev.svindland.stadig.design.StepHeading
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.OnboardingScreen
import dev.svindland.stadig.lift.shared.OnboardingViewModel
import java.time.DayOfWeek
import java.time.format.TextStyle as DayStyle

/** When can you train: days a week, the longest session, and the days that suit. */
@Composable
fun ScheduleStep(
    screen: OnboardingScreen,
    viewModel: OnboardingViewModel,
) {
    StepHeading(stringResource(R.string.onboarding_schedule_title), stringResource(R.string.onboarding_schedule_detail))
    val answers = screen.answers
    val days = stringResource(R.string.onboarding_days_label)
    Block(
        stringResource(R.string.onboarding_days_label),
        pluralStringResource(R.plurals.onboarding_sessions, answers.daysPerWeek, answers.daysPerWeek),
    ) {
        NumberChoice(screen.dayOptions, answers.daysPerWeek, days, "onboarding.days") { picked ->
            viewModel.change { it.copy(daysPerWeek = picked) }
        }
    }
    val minutes = stringResource(R.string.onboarding_minutes_label)
    Block(stringResource(R.string.onboarding_minutes_title), stringResource(R.string.onboarding_minutes_unit)) {
        NumberChoice(screen.minuteOptions, answers.minutesPerSession, minutes, "onboarding.minutes") { picked ->
            viewModel.change { it.copy(minutesPerSession = picked) }
        }
        // What Swift says a session of that length holds.
        Caption(screen.sessionLength)
    }
    Block(stringResource(R.string.onboarding_preferred_title), stringResource(R.string.onboarding_optional)) {
        WeekdayChoice(answers.preferredDays, "onboarding.weekday") { change ->
            viewModel.change { it.copy(preferredDays = change(it.preferredDays)) }
        }
        Caption(stringResource(R.string.onboarding_preferred_caption))
    }
}

/** Monday first: "Mo" for its chip and "Monday" for a screen reader, in the locale of the resources. */
@Composable
internal fun rememberWeekdayNames(): Pair<List<String>, List<String>> {
    val locale = textLocale()
    return remember(locale) {
        DayOfWeek.entries.map { it.getDisplayName(DayStyle.SHORT, locale).take(CHIP_LETTERS) } to
            DayOfWeek.entries.map { it.getDisplayName(DayStyle.FULL, locale) }
    }
}

/** Seven chips share a phone's width: two letters of a day are what fits, as on iOS. */
private const val CHIP_LETTERS = 2

/** A card with its title and what the title counts, and the controls under them. */
@Composable
internal fun Block(
    title: String,
    detail: String?,
    content: @Composable () -> Unit,
) {
    Column(Modifier.fillMaxWidth().inkCard().padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        BlockTitle(title, detail)
        content()
    }
}

/** A card's title, or that of a part of it, and what it counts. */
@Composable
internal fun BlockTitle(
    title: String,
    detail: String?,
) {
    // At large text the title and what it counts no longer fit side by side: they stack.
    val titleStyle = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve())
    val detailStyle = TextStyle(fontSize = 14.sp, color = Ink.text3.resolve())
    if (LocalDensity.current.fontScale >= LARGE_FONT_SCALE) {
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            BasicText(title, Modifier.semantics { heading() }, style = titleStyle)
            if (detail != null) BasicText(detail, style = detailStyle)
        }
    } else {
        Row(
            Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.Bottom,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            BasicText(title, Modifier.semantics { heading() }, style = titleStyle)
            if (detail != null) BasicText(detail, style = detailStyle)
        }
    }
}

@Composable
internal fun Caption(
    text: String,
    modifier: Modifier = Modifier,
) {
    BasicText(text, modifier, style = TextStyle(fontSize = 13.sp, lineHeight = 17.sp, color = Ink.text3.resolve()))
}
