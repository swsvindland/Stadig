package dev.svindland.stadig.macro.log

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.LocalIncreasedContrast
import dev.svindland.stadig.design.SwipeAction
import dev.svindland.stadig.design.SwipedRow
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.LogText
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.macro.shared.R as SharedR

/** A food for later is set back, less so for a person who has asked for more contrast. */
private const val LATER_ALPHA = 0.55f
private const val LATER_ALPHA_INCREASED = 0.8f

/**
 * A food in its card: the name it's said by and its amount, and its calories. A tap opens its amount. Swiped towards the start it's
 * deleted, and towards the end it's logged again; a reader has both as the row's actions.
 *
 * It's aside for as long as it's [going], and slides back when the delete failed or was taken back.
 */
@Composable
internal fun FoodRow(
    food: MacroFoodRow,
    going: Boolean,
    format: LogFormat,
    onOpen: () -> Unit,
    onAgain: () -> Unit,
    onDelete: () -> Unit,
    modifier: Modifier = Modifier,
) {
    SwipedRow(
        towardsStart =
            SwipeAction(
                stringResource(SharedR.string.log_delete),
                DesignR.drawable.ic_delete,
                Ink.bad,
                "log.entry.delete",
                onDelete,
            ),
        towardsEnd =
            SwipeAction(
                stringResource(SharedR.string.log_again),
                R.drawable.ic_again,
                LocalAccent.current,
                "log.entry.again",
                onAgain,
            ),
        away = going,
        modifier = modifier,
    ) {
        Food(food, format, onOpen, onAgain, onDelete)
    }
}

@Composable
private fun Food(
    food: MacroFoodRow,
    format: LogFormat,
    onOpen: () -> Unit,
    onAgain: () -> Unit,
    onDelete: () -> Unit,
) {
    val spoken = LogText.spokenRow(food, format.strings, format.numbers)
    val delete = stringResource(SharedR.string.log_delete)
    val again = stringResource(SharedR.string.log_again)
    val later = if (LocalIncreasedContrast.current) LATER_ALPHA_INCREASED else LATER_ALPHA
    Row(
        Modifier
            .fillMaxWidth()
            .background(Ink.surface.resolve())
            .testTag("log.entry")
            .clickable(role = Role.Button, onClick = onOpen)
            .clearAndSetSemantics {
                text = AnnotatedString(spoken)
                customActions =
                    listOf(
                        CustomAccessibilityAction(delete) { true.also { onDelete() } },
                        CustomAccessibilityAction(again) { true.also { onAgain() } },
                    )
            }.heightIn(min = 48.dp)
            // Set back until its time: it's in the day's log, but it doesn't count yet.
            .alpha(if (food.later) later else 1f)
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        if (food.later) {
            Image(
                painterResource(R.drawable.ic_clock),
                contentDescription = null,
                colorFilter = ColorFilter.tint(Ink.text2.resolve()),
                modifier = Modifier.size(14.dp),
            )
        }
        BasicText(
            buildAnnotatedString {
                append(food.name)
                append(" ")
                withStyle(SpanStyle(fontSize = 12.sp, color = Ink.text3.resolve())) { append(food.caption) }
            },
            modifier = Modifier.weight(1f),
            style = TextStyle(fontSize = 17.sp, lineHeight = 22.sp, color = Ink.text.resolve()),
        )
        BasicText(
            LogText.foodCalories(food, format.strings, format.numbers),
            style =
                TextStyle(
                    fontSize = 17.sp,
                    lineHeight = 22.sp,
                    fontWeight = FontWeight.SemiBold,
                    fontFeatureSettings = "tnum",
                    color = Ink.text.resolve(),
                ),
        )
    }
}
