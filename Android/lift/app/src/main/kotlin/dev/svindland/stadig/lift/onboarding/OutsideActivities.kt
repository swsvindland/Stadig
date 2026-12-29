package dev.svindland.stadig.lift.onboarding

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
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
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.CardRow
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.Mark
import dev.svindland.stadig.design.OpensMark
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.activities.activityMark
import dev.svindland.stadig.lift.plan.RowCard
import dev.svindland.stadig.lift.plan.RowName
import dev.svindland.stadig.lift.shared.ActivityChoices
import dev.svindland.stadig.lift.shared.OnboardingText
import dev.svindland.stadig.lift.shared.RecurringAnswer
import dev.svindland.stadig.design.R as DesignR

/**
 * What's done every week outside the gym, for setup and for Settings: each a row that opens its sheet, and Add under them, which opens it
 * for a new one ([adding]: it's open from the start). [canAdd] is false while the new one's id is spent: a second activity under it would
 * take the first's place. With [canHaveHealth] Health Connect is what may bring more in. [onChange] is given what's done to the list.
 */
@Composable
internal fun OutsideActivities(
    recurring: List<RecurringAnswer>,
    choices: ActivityChoices,
    canAdd: Boolean,
    canHaveHealth: Boolean,
    adding: Boolean = false,
    onChange: ((List<RecurringAnswer>) -> List<RecurringAnswer>) -> Unit,
) {
    var editing by rememberSaveable(stateSaver = EditingSaver) {
        mutableStateOf<RecurringAnswer?>(choices.newActivity.takeIf { adding })
    }
    RowCard(
        stringResource(R.string.outside_every_week),
        recurring.map { item ->
            {
                ActivityRow(item, choices) {
                    editing =
                        item
                }
            }
        },
    )
    InkSecondaryButton(
        stringResource(R.string.outside_add),
        testTag = "outside.add",
        icon = DesignR.drawable.ic_plus,
        enabled = canAdd,
        onClick = { editing = choices.newActivity },
    )
    if (recurring.isEmpty()) {
        val none = if (canHaveHealth) R.string.outside_none_health else R.string.outside_none
        Caption(stringResource(none), Modifier.padding(horizontal = 4.dp))
    }
    editing?.let { item ->
        RecurringSheet(
            choices = choices,
            start = item,
            isNew = recurring.none { it.id == item.id },
            onSave = { saved ->
                onChange { all ->
                    if (all.any { it.id == saved.id }) all.map { if (it.id == saved.id) saved else it } else all + saved
                }
                editing = null
            },
            onRemove = {
                onChange { all -> all.filter { it.id != item.id } }
                editing = null
            },
            onDismiss = { editing = null },
        )
    }
}

@Composable
private fun ActivityRow(
    item: RecurringAnswer,
    choices: ActivityChoices,
    onOpen: () -> Unit,
) {
    val label = choices.activities.firstOrNull { it.id == item.activity }?.label ?: item.activity
    val time = choices.timesOfDay.firstOrNull { it.id == item.timeOfDay }?.label ?: item.timeOfDay
    CardRow(Modifier.testTag("outside.activity").clickable(role = Role.Button, onClick = onOpen), minHeight = 56.dp) {
        Mark(activityMark(item.activity), LocalAccent.current.resolve(), 22.sp)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            RowName(label)
            Caption(OnboardingText.recurringCaption(item.weekdays, item.minutes, time, strings(), textLocale()))
        }
        OpensMark()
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
