package dev.svindland.stadig.lift.settings

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.HorizontalDivider
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkSegmented
import dev.svindland.stadig.design.MenuRow
import dev.svindland.stadig.design.PickChip
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.onboarding.Block
import dev.svindland.stadig.lift.onboarding.BlockTitle
import dev.svindland.stadig.lift.onboarding.Caption
import dev.svindland.stadig.lift.onboarding.MeasureField
import dev.svindland.stadig.lift.onboarding.NumberChoice
import dev.svindland.stadig.lift.onboarding.UnitChoices
import dev.svindland.stadig.lift.onboarding.WeekdayChoice
import dev.svindland.stadig.lift.shared.OnboardingText
import dev.svindland.stadig.lift.shared.ProfileEditScreen
import dev.svindland.stadig.lift.shared.ProfileEditViewModel
import dev.svindland.stadig.lift.shared.heightUnit
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * About you: setup's questions of the goals, the schedule and the person, asked the same way. It has no Save: what's changed is saved as the
 * page is left.
 */
@Composable
internal fun AboutYouPage(
    model: ProfileEditViewModel,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val screen = state.sheet.screen
    SettingsColumn(
        "settings.profilePage",
        eyebrow = stringResource(SharedR.string.settings_title),
        title = stringResource(SharedR.string.settings_about_you),
        // With the page on it, the root says what failed.
        problem = screen == null && state.sheet.problem != null,
        onBack = onBack,
        onRetry = {
            state.sheet.problem
                ?.again
                ?.invoke()
        },
        modifier = modifier,
    ) {
        if (screen == null) return@SettingsColumn
        Goals(screen, model)
        Schedule(screen, model)
        Block(stringResource(SharedR.string.settings_lifting_for), null) {
            InkSegmented(
                screen.experience.map { it.id to it.label },
                screen.draft.experience,
                "settings.experience",
                { picked -> model.change { it.copy(experience = picked) } },
                groupLabel = stringResource(SharedR.string.settings_lifting_for),
            )
        }
        Basics(screen, state.sheet.waiting, model)
        Caption(stringResource(SharedR.string.settings_profile_next_block))
    }
}

/** The goals as chips, two by two. */
@Composable
private fun Goals(
    screen: ProfileEditScreen,
    model: ProfileEditViewModel,
) {
    val picked = screen.goals.count { it.id in screen.draft.goals }
    val detail =
        if (picked == 0) {
            stringResource(SharedR.string.settings_goals_none)
        } else {
            pluralStringResource(SharedR.plurals.settings_goals_picked, picked, picked)
        }
    val across = if (LocalDensity.current.fontScale >= STACKED_FONT_SCALE) 1 else 2
    Block(stringResource(SharedR.string.settings_goals), detail) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            for (row in screen.goals.chunked(across)) {
                Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (goal in row) {
                        PickChip(
                            goal.label,
                            goal.id in screen.draft.goals,
                            "settings.goal${OnboardingText.identifierSuffix(goal.id)}",
                            Modifier.weight(1f).fillMaxHeight(),
                        ) {
                            model.change { draft ->
                                val without = draft.goals - goal.id
                                draft.copy(goals = if (without != draft.goals) without else without + goal.id)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun Schedule(
    screen: ProfileEditScreen,
    model: ProfileEditViewModel,
) {
    val draft = screen.draft
    val days = stringResource(R.string.onboarding_days_label)
    Block(days, pluralStringResource(R.plurals.onboarding_sessions, draft.daysPerWeek, draft.daysPerWeek)) {
        NumberChoice(screen.dayOptions, draft.daysPerWeek, days, "settings.days") { picked ->
            model.change { it.copy(daysPerWeek = picked) }
        }
        HorizontalDivider(color = Ink.hairline.resolve())
        BlockTitle(stringResource(R.string.onboarding_minutes_title), stringResource(R.string.onboarding_minutes_unit))
        NumberChoice(
            screen.minuteOptions,
            draft.minutesPerSession,
            stringResource(R.string.onboarding_minutes_label),
            "settings.minutes",
        ) { picked -> model.change { it.copy(minutesPerSession = picked) } }
        // What Swift says a session of that length holds.
        Caption(screen.sessionLength)
        HorizontalDivider(color = Ink.hairline.resolve())
        BlockTitle(stringResource(R.string.onboarding_preferred_title), stringResource(R.string.onboarding_optional))
        WeekdayChoice(draft.preferredDays, "settings.weekday") { change ->
            model.change { it.copy(preferredDays = change(it.preferredDays)) }
        }
    }
}

@Composable
private fun Basics(
    screen: ProfileEditScreen,
    waiting: Boolean,
    model: ProfileEditViewModel,
) {
    val draft = screen.draft
    val locale = numberLocale()
    val strings = strings()
    SettingsSection(stringResource(SharedR.string.settings_basics)) {
        MenuRow(
            stringResource(R.string.onboarding_body_standards_for),
            screen.sexes.map { it.id to it.label },
            draft.sex,
            "settings.sex",
            optionTag = { "settings.sex.$it" },
        ) { picked -> model.change { it.copy(sex = picked) } }
        Column(Modifier.fillMaxWidth().padding(vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            MeasureField(
                OnboardingText.measurement(draft.birthYear?.toDouble(), locale),
                screen.typing.birthYear.takeIf { "birthYear" in screen.refused },
                screen,
                stringResource(R.string.onboarding_body_birth_year),
                "settings.birthYear",
                KeyboardType.Number,
                suffix = null,
                message = OnboardingText.birthYearRange(screen.birthYears, strings),
                waiting = waiting,
                onType = model::typeBirthYear,
            )
            val unit = screen.heightUnit
            val unitName = if (unit == "inch") R.string.onboarding_unit_in else R.string.onboarding_unit_cm
            MeasureField(
                OnboardingText.measurement(screen.shownHeight, locale),
                screen.typing.height.takeIf { "height" in screen.refused },
                screen,
                stringResource(R.string.onboarding_body_height),
                "settings.height",
                KeyboardType.Decimal,
                suffix = stringResource(unitName),
                message = OnboardingText.heightRange(screen.heights, unit, strings),
                waiting = waiting,
                onType = model::typeHeight,
            )
            UnitChoices(
                draft.weightUnit,
                draft.lengthUnit,
                "settings",
                onWeight = { picked -> model.change { it.copy(weightUnit = picked) } },
                onLength = { picked -> model.change { it.copy(lengthUnit = picked) } },
            )
        }
    }
}
