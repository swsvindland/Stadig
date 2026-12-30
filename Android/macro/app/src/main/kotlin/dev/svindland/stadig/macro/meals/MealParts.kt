package dev.svindland.stadig.macro.meals

import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalUndoAction
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.RowsFocus
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.SwipeAction
import dev.svindland.stadig.design.SwipedRow
import dev.svindland.stadig.design.followedBy
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.pageScroll
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.Measure
import dev.svindland.stadig.macro.composer.Marker
import dev.svindland.stadig.macro.log.LogFormat
import dev.svindland.stadig.macro.roomUnderTheMessage
import dev.svindland.stadig.macro.shared.LogText
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroKinds
import dev.svindland.stadig.macro.shared.MacroMeal
import dev.svindland.stadig.macro.shared.MacroMealFood
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.macro.shared.MacroTodayText
import dev.svindland.stadig.macro.today.macroColor
import dev.svindland.stadig.macro.shared.R as SharedR

/** How far back a food that's left out this time stands, as on iOS. */
private const val LEFT_OUT = 0.45f

private val CARD = RoundedCornerShape(20.dp)

/**
 * A page of a meal's, in the logger's sheet: all of it scrolls. What couldn't be done ([said]) is at the top of [content], and it's gone to:
 * what asked for it may be at the foot.
 */
@Composable
internal fun MealColumn(
    said: Any?,
    content: @Composable ColumnScope.() -> Unit,
) {
    val top = remember { BringIntoViewRequester() }
    LaunchedEffect(said) { if (said != null) top.bringIntoView(Rect.Zero) }
    Column(
        Modifier
            .fillMaxSize()
            .pageScroll()
            .bringIntoViewRequester(top)
            .padding(horizontal = 16.dp)
            .padding(bottom = 12.dp)
            .padding(roomUnderTheMessage() ?: PaddingValues()),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        content = content,
    )
}

/** What's kept of a meal comes to: its calories, and its macros beside them where there's room. For a reader it's one stop. */
@Composable
internal fun MealSummary(
    meal: MacroMeal,
    format: LogFormat,
) = FlowRow(
    Modifier
        .fillMaxWidth()
        .inkCard()
        .padding(16.dp)
        .testTag("meal.summary")
        .semantics(mergeDescendants = true) {},
    horizontalArrangement = Arrangement.SpaceBetween,
    verticalArrangement = Arrangement.spacedBy(8.dp),
) {
    Measure(MacroNumbers.whole(meal.kcal, format.numbers), stringResource(SharedR.string.log_kcal), base = 30f)
    FlowRow(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        for ((kind, grams, color) in listOf(
            Triple(MacroKinds.PROTEIN, meal.protein, Ink.protein),
            Triple(MacroKinds.CARBS, meal.carbs, Ink.carbs),
            Triple(MacroKinds.FAT, meal.fat, Ink.fat),
        )) {
            Column(Modifier.widthIn(min = 52.dp), Arrangement.spacedBy(3.dp), Alignment.End) {
                NumeralText(
                    stringResource(
                        SharedR.string.number_with_unit,
                        MacroNumbers.whole(grams, format.numbers),
                        stringResource(SharedR.string.today_grams),
                    ),
                    17.sp,
                    color = Ink.words(color).resolve(),
                )
                BasicText(
                    MacroTodayText.macro(kind, format.strings),
                    style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()),
                )
            }
        }
    }
}

/** The foods on one card, a [row] each. */
@Composable
internal fun MealFoods(
    foods: List<MacroMealFood>,
    row: @Composable (MacroMealFood) -> Unit,
) = Column(Modifier.fillMaxWidth().inkCard().clip(CARD)) {
    // By its id: with one gone, the reader's focus would be on whichever came in the place of the row it's on.
    for (food in foods) key(food.food.id) { row(food) }
}

/**
 * A food of a meal: its marker, its name, its amount, and its calories over the macro it's most of. A tap opens its amount ([onOpen]). Swiped
 * towards the start it's taken out, which [remove] says to a reader too. A page's [focus] can be on it, by what that has of it, and
 * [before] is what stands before it.
 */
@Composable
internal fun MealFoodRow(
    food: MacroMealFood,
    going: Boolean,
    format: LogFormat,
    tag: String,
    remove: String,
    @DrawableRes icon: Int,
    onOpen: () -> Unit,
    onRemove: () -> Unit,
    focus: RowsFocus,
    before: @Composable RowScope.() -> Unit = {},
) = SwipedRow(
    towardsStart = SwipeAction(remove, icon, Ink.bad, "$tag.remove", onRemove),
    towardsEnd = null,
    away = going,
) {
    val spoken = LogText.spokenMealFood(food.food, format.strings, format.numbers)
    val undo = LocalUndoAction.current
    Row(Modifier.fillMaxWidth().background(Ink.surface.resolve()), verticalAlignment = Alignment.CenterVertically) {
        before()
        Row(
            Modifier
                .weight(1f)
                .testTag(tag)
                .followedBy(focus, food.food.id)
                .clickable(role = Role.Button, onClick = onOpen)
                .clearAndSetSemantics {
                    text = AnnotatedString(spoken)
                    customActions =
                        listOfNotNull(CustomAccessibilityAction(remove) { true.also { onRemove() } }, undo())
                }.heightIn(min = 56.dp)
                .alpha(if (food.kept) 1f else LEFT_OUT)
                .padding(horizontal = 16.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            // The name needs the room of both once the text is large: the calories go under it, and the picture goes.
            val stacked = LocalDensity.current.fontScale >= STACKED_FONT_SCALE
            val calories = LogText.foodCalories(food.food, format.strings, format.numbers)
            if (!stacked) Marker(food.food.marker, Ink.raised)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                BasicText(
                    food.food.name,
                    style =
                        TextStyle(
                            fontSize = 17.sp,
                            lineHeight = 22.sp,
                            fontWeight = FontWeight.Medium,
                            color = Ink.text.resolve(),
                        ),
                )
                BasicText(
                    food.food.caption,
                    style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()),
                )
                // By itself, it says of what it is.
                if (stacked) {
                    val kcal = stringResource(SharedR.string.log_kcal)
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Calories(stringResource(SharedR.string.number_with_unit, calories, kcal))
                        Lead(food.food, format, Modifier.align(Alignment.CenterVertically))
                    }
                }
            }
            if (!stacked) {
                Column(verticalArrangement = Arrangement.spacedBy(2.dp), horizontalAlignment = Alignment.End) {
                    Calories(calories)
                    Lead(food.food, format)
                }
            }
        }
    }
}

@Composable
private fun Calories(words: String) =
    BasicText(
        words,
        style =
            TextStyle(
                fontSize = 17.sp,
                lineHeight = 22.sp,
                fontWeight = FontWeight.SemiBold,
                fontFeatureSettings = "tnum",
                color = Ink.text.resolve(),
            ),
    )

/** The macro a [food] is most of, in its colour: "22 P". Nothing for one with none. */
@Composable
private fun Lead(
    food: MacroFoodRow,
    format: LogFormat,
    modifier: Modifier = Modifier,
) {
    val words = LogText.lead(food, format.strings, format.numbers) ?: return
    BasicText(
        words,
        modifier = modifier,
        style =
            TextStyle(
                fontSize = 12.sp,
                lineHeight = 16.sp,
                fontWeight = FontWeight.Medium,
                fontFeatureSettings = "tnum",
                color = Ink.words(macroColor(food.leadMacro.orEmpty())).resolve(),
            ),
    )
}

/** What a page of a meal that isn't there says instead of one. */
@Composable
internal fun NoMeal(
    title: String,
    note: String,
    tag: String,
    modifier: Modifier = Modifier,
) = Column(
    modifier
        .fillMaxWidth()
        .padding(vertical = 32.dp)
        .testTag(tag)
        .semantics(mergeDescendants = true) {},
    verticalArrangement = Arrangement.spacedBy(6.dp),
    horizontalAlignment = Alignment.CenterHorizontally,
) {
    val style =
        TextStyle(fontSize = 15.sp, lineHeight = 21.sp, textAlign = TextAlign.Center, color = Ink.text2.resolve())
    BasicText(
        title,
        style =
            style.copy(
                fontSize = 20.sp,
                lineHeight = 26.sp,
                fontWeight = FontWeight.SemiBold,
                color = Ink.text.resolve(),
            ),
    )
    BasicText(note, style = style)
}
