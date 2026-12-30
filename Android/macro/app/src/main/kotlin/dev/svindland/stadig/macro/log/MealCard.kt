package dev.svindland.stadig.macro.log

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.DropdownMenu
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.CoversThePage
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.MenuItem
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.readersPlace
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.Measure
import dev.svindland.stadig.macro.composer.ScrollsByItself
import dev.svindland.stadig.macro.shared.LogText
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroKinds
import dev.svindland.stadig.macro.shared.MacroLogState
import dev.svindland.stadig.macro.shared.MacroLogViewModel
import dev.svindland.stadig.macro.shared.MacroMealCard
import dev.svindland.stadig.macro.shared.MacroMealStates
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.macro.shared.R as SharedR

/** The card's own corners (`inkCard`), which what slides in under a swiped row keeps to. */
private val CARD_SHAPE = RoundedCornerShape(22.dp)

/**
 * A meal: what it's called and when, its protein, carbs and fat, what it adds up to and its menu, then its foods, of which those
 * that are going are swiped away. A tap on a food has [onOpen] open its amount, [onAdd] opens the logger where another food
 * would join it, and [onName] asks for a name to save it by.
 *
 * A tap on its head picks out all of it. While foods are picked out it has a + in its menu's place, which takes them to it.
 */
@Composable
internal fun MealCard(
    meal: MacroMealCard,
    placeMillis: Long,
    state: MacroLogState,
    model: MacroLogViewModel,
    focus: LogFocus,
    format: LogFormat,
    onOpen: (MacroFoodRow) -> Unit,
    onAdd: () -> Unit,
    onName: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val selection = state.selection
    val isPicked = meal.foods.all { it.id in selection.ids }
    Column(modifier.fillMaxWidth().inkCard().clip(CARD_SHAPE)) {
        Row {
            MealHeader(meal, isPicked, format, onPick = { model.toggle(meal) }, Modifier.weight(1f))
            if (selection.isEmpty) {
                MealMenu(
                    meal,
                    onAdd = onAdd,
                    onPick = { model.toggle(meal) },
                    onRepeat = { model.repeat(meal) },
                    onName = onName,
                    onUpdate = { model.update(meal) },
                    onRemove = {
                        focus.leave(state, meal.foods.map { it.id }, from = meal.menuPlace)
                        model.delete(meal)
                    },
                )
            } else {
                val time = remember(placeMillis, format) { format.time(placeMillis) }
                PlusButton(
                    selection.placeWords(time, format),
                    "log.addToMeal",
                    onAdd,
                    Modifier.padding(horizontal = 4.dp),
                    mark = selection.placeMark,
                )
            }
        }
        meal.foods.forEachIndexed { index, food ->
            key(food.id) {
                // Under the header it's the card's whole width, and between foods it starts where they do.
                val inset = if (index == 0) 0.dp else 16.dp
                Box(
                    Modifier
                        .fillMaxWidth()
                        .padding(start = inset)
                        .height(1.dp)
                        .background(Ink.hairline.resolve()),
                )
                FoodRow(
                    food,
                    state.isGoing(food),
                    if (selection.isEmpty) null else food.id in selection.ids,
                    format,
                    onOpen = { onOpen(food) },
                    onPick = { model.toggle(food) },
                    onAgain = { model.again(food) },
                    onDelete = {
                        focus.leave(state, listOf(food.id))
                        model.delete(food)
                    },
                    focus.rows,
                )
            }
        }
    }
}

/** The meal in a glance, and to a reader in a sentence: "Lunch, 12:30, 650 kcal, 26 g protein". */
@Composable
private fun MealHeader(
    meal: MacroMealCard,
    isPicked: Boolean,
    format: LogFormat,
    onPick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val time = remember(meal.startMillis, format) { format.time(meal.startMillis) }
    val spoken = LogText.spokenMeal(meal, time, format.strings, format.numbers)
    val stacked = LocalDensity.current.fontScale >= STACKED_FONT_SCALE
    val title = (if (isPicked) Ink.words(LocalAccent.current) else Ink.text).resolve()
    val calories: @Composable () -> Unit = {
        Measure(MacroNumbers.whole(meal.kcal, format.numbers), format.strings.get(SharedR.string.log_kcal), base = 20f)
    }
    val pick = stringResource(if (isPicked) SharedR.string.selection_deselect else SharedR.string.selection_select)
    Row(
        modifier
            .testTag("log.meal")
            .readersPlace(meal.headPlace)
            .clickable(onClickLabel = pick, onClick = onPick)
            .clearAndSetSemantics {
                text = AnnotatedString(spoken)
                heading()
                if (isPicked) selected = true
            }.padding(start = 16.dp, top = 12.dp, bottom = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(5.dp)) {
            BasicText(
                buildAnnotatedString {
                    withStyle(SpanStyle(color = title)) { append(meal.title) }
                    append(" ")
                    withStyle(
                        SpanStyle(fontSize = 12.sp, fontWeight = FontWeight.Normal, color = Ink.text3.resolve()),
                    ) {
                        append(LogText.mealTime(meal, time, format.strings))
                    }
                },
                style =
                    TextStyle(
                        fontSize = 16.sp,
                        lineHeight = 21.sp,
                        fontWeight = FontWeight.SemiBold,
                        fontFeatureSettings = "tnum",
                        color = Ink.text.resolve(),
                    ),
            )
            Grams(meal, format, stacked)
            // Beside the name they'd leave it a word a line.
            if (stacked) calories()
        }
        if (!stacked) calories()
    }
}

/** The meal's protein, and its carbs and fat for a person who has them shown: "● 62 P". */
@Composable
private fun Grams(
    meal: MacroMealCard,
    format: LogFormat,
    stacked: Boolean,
) {
    val dots: @Composable () -> Unit = {
        Gram(MacroKinds.PROTEIN, meal.protein, Ink.protein, format)
        meal.carbs?.let { Gram(MacroKinds.CARBS, it, Ink.carbs, format) }
        meal.fat?.let { Gram(MacroKinds.FAT, it, Ink.fat, format) }
    }
    if (stacked) {
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) { dots() }
    } else {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) { dots() }
    }
}

@Composable
private fun Gram(
    kind: String,
    grams: Int,
    color: InkColor,
    format: LogFormat,
) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Box(Modifier.size(6.dp).background(color.resolve(), CircleShape))
        BasicText(
            LogText.grams(kind, grams, format.strings, format.numbers),
            style =
                TextStyle(
                    fontSize = 12.sp,
                    lineHeight = 16.sp,
                    fontFeatureSettings = "tnum",
                    color = Ink.text3.resolve(),
                ),
        )
    }
}

/**
 * What's done with a meal: added to, picked out, logged again now, saved as one or taken out of the day. Its items stay live while it
 * closes, so only the first press counts.
 */
@Composable
private fun MealMenu(
    meal: MacroMealCard,
    onAdd: () -> Unit,
    onPick: () -> Unit,
    onRepeat: () -> Unit,
    onName: () -> Unit,
    onUpdate: () -> Unit,
    onRemove: () -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    val options = stringResource(SharedR.string.log_options, meal.title)
    val addTo = stringResource(SharedR.string.log_add_to, meal.title)
    val update = stringResource(SharedR.string.meal_update, meal.save.name.orEmpty())
    val choose = { act: () -> Unit ->
        if (open) {
            open = false
            act()
        }
    }
    Box {
        Box(
            Modifier
                .size(48.dp)
                .testTag("log.mealMenu")
                .readersPlace(meal.menuPlace)
                .clickable(role = Role.Button) { open = true }
                .semantics { contentDescription = options },
            contentAlignment = Alignment.Center,
        ) {
            Image(
                painterResource(DesignR.drawable.ic_more),
                contentDescription = null,
                colorFilter = ColorFilter.tint(Ink.text3.resolve()),
                modifier = Modifier.size(20.dp),
            )
        }
        if (open) CoversThePage()
        ScrollsByItself {
            DropdownMenu(open, onDismissRequest = { open = false }, containerColor = Ink.surface.resolve()) {
                MenuItem(addTo, "log.addToMeal") { choose(onAdd) }
                MenuItem(SharedR.string.selection_select_meal, "log.selectMeal") { choose(onPick) }
                MenuItem(SharedR.string.log_repeat_now, "log.hourMenu.repeat") { choose(onRepeat) }
                when (meal.save.state) {
                    MacroMealStates.NEW -> MenuItem(SharedR.string.meal_save_menu, "log.saveMeal") { choose(onName) }
                    MacroMealStates.CHANGED -> MenuItem(update, "log.updateMeal") { choose(onUpdate) }
                }
                MenuItem(SharedR.string.log_remove, "log.hourMenu.remove", destructive = true) { choose(onRemove) }
            }
        }
    }
}
