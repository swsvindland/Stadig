package dev.svindland.stadig.lift.onboarding

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.CardRow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.Mark
import dev.svindland.stadig.design.OpensMark
import dev.svindland.stadig.design.StepHeading
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.activities.activityMark
import dev.svindland.stadig.lift.shared.OnboardingScreen
import dev.svindland.stadig.lift.shared.OnboardingState
import dev.svindland.stadig.lift.shared.OnboardingText
import dev.svindland.stadig.lift.shared.OnboardingViewModel
import dev.svindland.stadig.lift.shared.RecurringAnswer
import dev.svindland.stadig.design.R as DesignR

/**
 * Classes and sport outside the gym, each a row that opens its sheet, and Add under them. The activities are
 * Swift's answers: the sheet edits one and the step sends the list again.
 */
@Composable
fun OutsideStep(
    screen: OnboardingScreen,
    state: OnboardingState,
    viewModel: OnboardingViewModel,
) {
    var editing by rememberSaveable(stateSaver = EditingSaver) { mutableStateOf<RecurringAnswer?>(null) }
    StepHeading(stringResource(R.string.onboarding_outside_title), stringResource(R.string.onboarding_outside_detail))
    val recurring = screen.answers.recurring
    if (recurring.isNotEmpty()) {
        Block(stringResource(R.string.outside_every_week), null) {
            val locale = textLocale()
            val strings = strings()
            for (item in recurring) {
                val label = screen.activities.firstOrNull { it.id == item.activity }?.label ?: item.activity
                val time = screen.timesOfDay.firstOrNull { it.id == item.timeOfDay }?.label ?: item.timeOfDay
                val caption = OnboardingText.recurringCaption(item.weekdays, item.minutes, time, strings, locale)
                CardRow(
                    Modifier.testTag("outside.activity").clickable(role = Role.Button) { editing = item },
                    minHeight = 56.dp,
                ) {
                    Mark(activityMark(item.activity), LocalAccent.current.resolve(), 22.sp)
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        BasicText(
                            label,
                            style =
                                TextStyle(
                                    fontSize = 17.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = Ink.text.resolve(),
                                ),
                        )
                        Caption(caption)
                    }
                    OpensMark()
                }
            }
        }
    }
    InkSecondaryButton(
        stringResource(R.string.outside_add),
        testTag = "outside.add",
        icon = DesignR.drawable.ic_plus,
        // "Add" starts from what Swift sends for a new one, whose id is fresh on every answer: while a change that used it
        // is out or failed, the id is spent, and a second activity under it would replace the first.
        enabled = screen.newActivity.id !in state.draftActivityIds,
        onClick = { editing = screen.newActivity },
    )
    if (recurring.isEmpty()) Caption(stringResource(R.string.outside_none))
    editing?.let { item ->
        RecurringSheet(
            screen = screen,
            start = item,
            isNew = recurring.none { it.id == item.id },
            onSave = { saved ->
                viewModel.change { answers ->
                    val has = answers.recurring.any { it.id == saved.id }
                    answers.copy(
                        recurring =
                            if (has) {
                                answers.recurring.map {
                                    if (it.id ==
                                        saved.id
                                    ) {
                                        saved
                                    } else {
                                        it
                                    }
                                }
                            } else {
                                answers.recurring + saved
                            },
                    )
                }
                editing = null
            },
            onRemove = {
                viewModel.change { answers -> answers.copy(recurring = answers.recurring.filter { it.id != item.id }) }
                editing = null
            },
            onDismiss = { editing = null },
        )
    }
}

/** The open sheet's activity survives a recreate (a rotation, a font-size change): saved as a list of its parts. */
internal val EditingSaver =
    Saver<RecurringAnswer?, Any>(
        save = { item ->
            item?.let {
                listOf(it.id, it.activity, it.weekdays.joinToString(","), it.minutes, it.intensity, it.timeOfDay)
            } ?: emptyList<Any>()
        },
        restore = { saved ->
            val parts = saved as List<*>
            if (parts.isEmpty()) {
                null
            } else {
                RecurringAnswer(
                    id = parts[0] as String,
                    activity = parts[1] as String,
                    weekdays = (parts[2] as String).split(",").mapNotNull { it.toIntOrNull() },
                    minutes = parts[3] as Int,
                    intensity = parts[4] as Int,
                    timeOfDay = parts[5] as String,
                )
            }
        },
    )
