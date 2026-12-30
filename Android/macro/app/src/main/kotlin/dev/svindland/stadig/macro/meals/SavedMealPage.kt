package dev.svindland.stadig.macro.meals

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Footnote
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.RowsFocus
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.design.inTheRowsPlace
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.takesAKeyboardsFocus
import dev.svindland.stadig.macro.log.PickedMark
import dev.svindland.stadig.macro.logger.LoggerFormat
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroMeal
import dev.svindland.stadig.macro.shared.MacroMealFood
import dev.svindland.stadig.macro.shared.MacroMealState
import dev.svindland.stadig.macro.shared.MacroMealViewModel
import dev.svindland.stadig.macro.shared.MealText
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.macro.shared.R as SharedR

/**
 * A saved meal: its foods, each kept or left out this time, and what those come to. A tap on one opens its amount ([onOpen]), which is
 * changed for good, and a swipe takes it out of the meal. Under them it's renamed and deleted, which [onDelete] asks about first. [problem]
 * is what couldn't be read or saved, over them: [said] tells one from the next.
 */
@Composable
internal fun SavedMealPage(
    state: MacroMealState,
    model: MacroMealViewModel,
    focus: RowsFocus,
    format: LoggerFormat,
    onOpen: (MacroFoodRow) -> Unit,
    onDelete: () -> Unit,
    said: Any?,
    problem: @Composable () -> Unit,
) = MealColumn(said) {
    val meal = state.meal
    problem()
    if (meal != null) {
        SheetHeading(stringResource(SharedR.string.saved_meal_eyebrow), meal.name.orEmpty())
        MealSummary(meal, format.log)
        Eyebrow(stringResource(SharedR.string.saved_meal_foods), Modifier.padding(horizontal = 4.dp))
        MealFoods(meal.foods) { food ->
            MealFoodRow(
                food,
                going = state.going == food.food.id,
                format.log,
                "savedMeal.food",
                stringResource(SharedR.string.saved_meal_remove),
                DesignR.drawable.ic_delete,
                onOpen = { onOpen(food.food) },
                onRemove = { model.remove(food) { focus.leave(food.food.id, meal.foods.map { it.food.id }) } },
                focus = focus,
            ) { Kept(food) { model.toggle(food) } }
        }
        Footnote(stringResource(SharedR.string.saved_meal_note))
        InkSecondaryButton(stringResource(SharedR.string.saved_meal_rename), "savedMeal.rename", model::askName)
        InkSecondaryButton(
            stringResource(SharedR.string.saved_meal_delete),
            "savedMeal.delete",
            onDelete,
            destructive = true,
        )
    } else if (state.read) {
        NoMeal(
            stringResource(SharedR.string.saved_meal_none),
            stringResource(SharedR.string.saved_meal_none_note),
            "savedMeal.none",
            Modifier.inTheRowsPlace(focus).takesAKeyboardsFocus(),
        )
    }
}

/** Logs what's kept of the meal, at the logger's time. */
@Composable
internal fun SavedMealFoot(
    meal: MacroMeal,
    format: LoggerFormat,
    onLog: () -> Unit,
) = InkButton(
    MealText.log(meal, format.strings, format.numbers, format.clock),
    enabled = meal.kept > 0,
    "savedMeal.log",
    onLog,
)

/** Whether a food is logged with the meal this time. For a reader it says what a tap does, as on iOS. */
@Composable
private fun Kept(
    food: MacroMealFood,
    onToggle: () -> Unit,
) = Box(
    Modifier
        .size(56.dp)
        .testTag("savedMeal.include")
        .clickable(role = Role.Button, onClick = onToggle)
        .spokenAs(
            stringResource(
                if (food.kept) SharedR.string.saved_meal_leave_out else SharedR.string.saved_meal_include,
                food.food.fullName,
            ),
        ),
    contentAlignment = Alignment.Center,
) { PickedMark(food.kept) }
