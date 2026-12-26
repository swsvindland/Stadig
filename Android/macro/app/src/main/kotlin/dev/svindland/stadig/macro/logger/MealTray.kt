package dev.svindland.stadig.macro.logger

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.nameAndHint
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.shared.LoggerText
import dev.svindland.stadig.macro.shared.MacroMealTray
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.macro.shared.R as SharedR

private val TRAY = RoundedCornerShape(16.dp)

/** What it opens comes up over it. */
private const val UP = 180f

/** The meal that what's logged now would join: what it is, its foods and their calories. A tap opens it. For a reader it's one stop. */
@Composable
internal fun MealTray(
    meal: MacroMealTray,
    format: LoggerFormat,
    onOpen: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val what = LoggerText.spokenMeal(meal, format.strings, format.numbers, format.clock)
    val spoken = nameAndHint(what, stringResource(SharedR.string.logger_meal_hint))
    val title =
        TextStyle(fontSize = 15.sp, lineHeight = 20.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve())
    Row(
        modifier
            .fillMaxWidth()
            .clip(TRAY)
            .testTag("logger.meal")
            .clickable(role = Role.Button, onClick = onOpen)
            .clearAndSetSemantics { text = AnnotatedString(spoken) }
            .background(Ink.surface.resolve())
            .padding(horizontal = 14.dp, vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
            BasicText(LoggerText.meal(meal, format.strings, format.numbers, format.clock), style = title)
            BasicText(
                LoggerText.mealsFoods(meal, format.strings),
                style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text2.resolve()),
            )
        }
        BasicText(
            LoggerText.mealsCalories(meal, format.strings, format.numbers),
            style = title.copy(fontFeatureSettings = "tnum"),
        )
        Image(
            painterResource(DesignR.drawable.ic_chevron_down),
            contentDescription = null,
            colorFilter = ColorFilter.tint(Ink.text3.resolve()),
            modifier = Modifier.size(with(LocalDensity.current) { 14.sp.toDp() }).rotate(UP),
        )
    }
}
