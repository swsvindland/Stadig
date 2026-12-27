package dev.svindland.stadig.macro.meals

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Footnote
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.RowsFocus
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.design.inTheRowsPlace
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.takesAKeyboardsFocus
import dev.svindland.stadig.macro.logger.LoggerFormat
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroMealSave
import dev.svindland.stadig.macro.shared.MacroMealState
import dev.svindland.stadig.macro.shared.MacroMealStates
import dev.svindland.stadig.macro.shared.MacroMealViewModel
import dev.svindland.stadig.macro.shared.MealText
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.macro.shared.R as SharedR

/**
 * The meal so far: the foods logged around the logger's time, which the next one joins. A tap on a food opens its amount ([onOpen]), and a
 * swipe deletes it. [problem] is what couldn't be read or saved, over them: [said] tells one from the next.
 */
@Composable
internal fun MealPage(
    state: MacroMealState,
    model: MacroMealViewModel,
    focus: RowsFocus,
    format: LoggerFormat,
    onOpen: (MacroFoodRow) -> Unit,
    said: Any?,
    problem: @Composable () -> Unit,
) = MealColumn(said) {
    val meal = state.meal
    problem()
    if (meal != null) {
        SheetHeading(
            stringResource(SharedR.string.meal_eyebrow),
            MealText.title(meal, format.strings, format.numbers, format.clock),
        )
        MealSummary(meal, format.log)
        MealFoods(meal.foods) { food ->
            MealFoodRow(
                food,
                going = state.going == food.food.id,
                format.log,
                "mealSheet.entry",
                stringResource(SharedR.string.log_delete),
                DesignR.drawable.ic_delete,
                onOpen = { onOpen(food.food) },
                onRemove = { model.remove(food) { focus.leave(food.food.id, meal.foods.map { it.food.id }) } },
                focus = focus,
            )
        }
        Footnote(stringResource(SharedR.string.meal_note))
    } else if (state.read) {
        NoMeal(
            stringResource(SharedR.string.meal_none),
            stringResource(SharedR.string.meal_none_note),
            "mealSheet.none",
            Modifier.inTheRowsPlace(focus).takesAKeyboardsFocus(),
        )
    }
}

/** Saves the foods as a meal, has the meal that they are take their amounts, or says that they're saved. */
@Composable
internal fun MealFoot(
    save: MacroMealSave,
    onSave: () -> Unit,
    onUpdate: () -> Unit,
) = when (save.state) {
    MacroMealStates.NEW -> {
        InkButton(stringResource(SharedR.string.meal_save), enabled = true, "mealSheet.saveMeal", onSave)
    }

    // One over the other: a meal's name can be long, and nothing is cut.
    MacroMealStates.CHANGED -> {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            InkSecondaryButton(stringResource(SharedR.string.meal_save_new), "mealSheet.saveMeal", onSave)
            InkButton(
                stringResource(SharedR.string.meal_update, save.name.orEmpty()),
                enabled = true,
                "mealSheet.updateMeal",
                onUpdate,
            )
        }
    }

    MacroMealStates.SAVED -> {
        FootNote(stringResource(SharedR.string.meal_saved_as, save.name.orEmpty()), "mealSheet.saved")
    }

    else -> {
        FootNote(stringResource(SharedR.string.meal_alone), "mealSheet.alone")
    }
}

@Composable
private fun FootNote(
    words: String,
    tag: String,
) = BasicText(
    words,
    Modifier.fillMaxWidth().padding(vertical = 10.dp).testTag(tag),
    style =
        TextStyle(
            fontSize = 15.sp,
            lineHeight = 20.sp,
            fontWeight = FontWeight.Medium,
            textAlign = TextAlign.Center,
            color = Ink.text2.resolve(),
        ),
)
