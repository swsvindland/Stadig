package dev.svindland.stadig.macro.onboarding

import androidx.annotation.DrawableRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.StepHeading
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.MacroChoice
import dev.svindland.stadig.macro.shared.MacroOnboardingAnswers
import dev.svindland.stadig.macro.shared.MacroOnboardingScreen
import dev.svindland.stadig.macro.shared.MacroOnboardingText
import dev.svindland.stadig.macro.shared.MacroOnboardingViewModel

/** What the person wants, who they are and how they train, in iOS's order. */
@Composable
fun AboutStep(
    screen: MacroOnboardingScreen,
    answers: MacroOnboardingAnswers,
    viewModel: MacroOnboardingViewModel,
) {
    Column(verticalArrangement = Arrangement.spacedBy(28.dp)) {
        StepHeading(
            stringResource(R.string.onboarding_about_title),
            detail = null,
            modifier = Modifier.padding(horizontal = 4.dp),
        )
        Goals(screen, answers, viewModel)
        You(screen, answers, viewModel)
        Training(screen, answers, viewModel)
    }
}

@Composable
private fun Goals(
    screen: MacroOnboardingScreen,
    answers: MacroOnboardingAnswers,
    viewModel: MacroOnboardingViewModel,
) {
    RowGroup(stringResource(R.string.onboarding_goals)) {
        screen.goals.forEachIndexed { index, goal ->
            if (index > 0) RowDivider(start = markedRowStart())
            CheckRow(
                goal.label,
                goalMark(goal.id),
                checked = goal.id in answers.goals,
                testTag = "onboarding.goal.${goal.id}",
                onToggle = {
                    viewModel.change {
                        it.copy(goals = if (goal.id in it.goals) it.goals - goal.id else it.goals + goal.id)
                    }
                },
            )
        }
    }
}

/** A goal's drawing, the one Stadig Lift has for it; none for a goal Swift adds before it has one. */
@DrawableRes
private fun goalMark(goal: String): Int? =
    when (goal) {
        "leaner" -> R.drawable.ic_goal_leaner
        "biggerAndStronger" -> R.drawable.ic_goal_bigger_and_stronger
        "stronger" -> R.drawable.ic_goal_stronger
        "fitter" -> R.drawable.ic_goal_fitter
        "moreMobile" -> R.drawable.ic_goal_more_mobile
        "healthier" -> R.drawable.ic_goal_healthier
        else -> null
    }

@Composable
private fun You(
    screen: MacroOnboardingScreen,
    answers: MacroOnboardingAnswers,
    viewModel: MacroOnboardingViewModel,
) {
    val pickingYear by viewModel.pickingYear.collectAsStateWithLifecycle()
    val focus = LocalFocusManager.current
    var heightHasFocus by remember { mutableStateOf(false) }
    // Read as up or down, so the page isn't composed again for every frame of the keyboard's way there.
    val ime = WindowInsets.ime
    val density = LocalDensity.current
    val keyboardIsUp by remember(ime, density) { derivedStateOf { ime.getBottom(density) > 0 } }
    RowGroup(stringResource(R.string.onboarding_you)) {
        // Units first, so numbers are typed in the units already chosen.
        MenuRow(
            stringResource(R.string.onboarding_units),
            listOf(
                MacroChoice("kg", stringResource(R.string.onboarding_units_kg)),
                MacroChoice("lb", stringResource(R.string.onboarding_units_lb)),
            ),
            picked = answers.weightUnit,
            testTag = "onboarding.units",
            onPick = { unit -> viewModel.change { it.copy(weightUnit = unit) } },
        )
        RowDivider()
        MenuRow(
            stringResource(R.string.onboarding_sex),
            screen.sexes,
            picked = answers.sex,
            testTag = "onboarding.sex",
            onPick = { sex -> viewModel.change { it.copy(sex = sex) } },
        )
        RowDivider()
        // The year to show is Swift's until one is picked.
        val year = answers.birthYear ?: screen.birthYear
        PickerRow(
            stringResource(R.string.onboarding_born),
            year.toString(),
            testTag = "onboarding.birthYear",
            onOpen = { viewModel.pickYear(true) },
        )
        // Sends the height's keyboard away, one that was still on its way up as Born was tapped too, and keeps it from coming back when the
        // sheet closes. With none up there's nothing to send, and someone typing on a real keyboard would lose their place. It goes by the
        // field's own focus: Android can have closed its connection to the keyboard by then, and the view is no text editor without one.
        LaunchedEffect(pickingYear, keyboardIsUp) {
            if (pickingYear && keyboardIsUp && heightHasFocus) focus.clearFocus()
        }
        // Once the keyboard has gone: opened while it was still up, the sheet has now and then closed itself again.
        if (pickingYear && !keyboardIsUp) {
            BirthYearSheet(
                first = screen.firstYear,
                last = screen.lastYear,
                shown = year,
                onPick = { picked ->
                    viewModel.pickYear(false)
                    viewModel.change { it.copy(birthYear = picked) }
                },
                onDismiss = { viewModel.pickYear(false) },
            )
        }
        RowDivider()
        NumberRow(
            answers.heightText,
            stringResource(R.string.onboarding_height),
            placeholder = stringResource(R.string.onboarding_height_placeholder),
            unit = screen.lengthSymbol,
            testTag = "onboarding.height",
            refusal =
                if (screen.heightRefused) {
                    MacroOnboardingText.heightRefused(
                        screen.lengthSymbol,
                        screen.shortestHeight,
                        screen.tallestHeight,
                        strings(),
                    )
                } else {
                    null
                },
            answered = screen.answers == answers,
            // Back to the height before its keyboard had gone: the years that were waiting for that aren't wanted now.
            onFocusChange = {
                heightHasFocus = it
                if (it) viewModel.pickYear(false)
            },
            onType = { text ->
                viewModel.change { it.copy(heightText = text) }
                viewModel.state.value.answers
                    ?.heightText
                    .orEmpty()
            },
        )
    }
}

/** The days a week has, which the training days stay within. */
private val WEEK = 0..7

@Composable
private fun Training(
    screen: MacroOnboardingScreen,
    answers: MacroOnboardingAnswers,
    viewModel: MacroOnboardingViewModel,
) {
    RowGroup(stringResource(R.string.onboarding_training)) {
        StepperRow(
            MacroOnboardingText.daysAWeek(answers.daysPerWeek, strings()),
            value = answers.daysPerWeek,
            range = WEEK,
            fewer = stringResource(R.string.onboarding_days_fewer),
            more = stringResource(R.string.onboarding_days_more),
            testTag = "onboarding.trainingDays",
            onChange = { days -> viewModel.change { it.copy(daysPerWeek = days) } },
        )
        RowDivider()
        MenuRow(
            stringResource(R.string.onboarding_experience),
            screen.experiences,
            picked = answers.experience,
            testTag = "onboarding.experience",
            onPick = { experience -> viewModel.change { it.copy(experience = experience) } },
        )
    }
}
