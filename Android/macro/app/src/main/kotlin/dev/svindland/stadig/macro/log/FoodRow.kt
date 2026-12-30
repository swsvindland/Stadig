package dev.svindland.stadig.macro.log

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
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
import androidx.compose.ui.semantics.selected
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
import dev.svindland.stadig.design.LocalUndoAction
import dev.svindland.stadig.design.RowsFocus
import dev.svindland.stadig.design.SwipeAction
import dev.svindland.stadig.design.SwipedRow
import dev.svindland.stadig.design.followedBy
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
 * A food in its card: the name it's said by and its amount, and its calories. A tap opens its amount, and a hold picks it out. Swiped
 * towards the start it's deleted, and towards the end it's logged again; a reader has all of these as the row's actions.
 *
 * While foods are picked out ([isPicked] is null when none are) a tap picks this one out too, or lets go of it, and it isn't swiped.
 *
 * It's aside for as long as it's [going], and slides back when the delete failed or was taken back. A page's
 * [focus] can be on it, by what a reader has of it.
 */
@Composable
internal fun FoodRow(
    food: MacroFoodRow,
    going: Boolean,
    isPicked: Boolean?,
    format: LogFormat,
    onOpen: () -> Unit,
    onPick: () -> Unit,
    onAgain: () -> Unit,
    onDelete: () -> Unit,
    focus: RowsFocus,
    modifier: Modifier = Modifier,
) {
    val delete =
        SwipeAction(
            stringResource(SharedR.string.log_delete),
            DesignR.drawable.ic_delete,
            Ink.bad,
            "log.entry.delete",
            onDelete,
        )
    val again =
        SwipeAction(
            stringResource(SharedR.string.log_again),
            R.drawable.ic_again,
            LocalAccent.current,
            "log.entry.again",
            onAgain,
        )
    SwipedRow(
        // One that's going slides out towards the start, whatever is picked out by then.
        towardsStart = delete.takeIf { isPicked == null || going },
        towardsEnd = again.takeIf { isPicked == null },
        away = going,
        modifier = modifier,
    ) {
        Food(food, isPicked, format, onOpen, onPick, onAgain, onDelete, focus)
    }
}

@Composable
private fun Food(
    food: MacroFoodRow,
    isPicked: Boolean?,
    format: LogFormat,
    onOpen: () -> Unit,
    onPick: () -> Unit,
    onAgain: () -> Unit,
    onDelete: () -> Unit,
    focus: RowsFocus,
) {
    val spoken = LogText.spokenRow(food, format.strings, format.numbers)
    val delete = stringResource(SharedR.string.log_delete)
    val again = stringResource(SharedR.string.log_again)
    val pick =
        when (isPicked) {
            true -> stringResource(SharedR.string.selection_deselect)
            else -> stringResource(SharedR.string.selection_select)
        }
    val undo = LocalUndoAction.current
    val later = if (LocalIncreasedContrast.current) LATER_ALPHA_INCREASED else LATER_ALPHA
    Row(
        Modifier
            .fillMaxWidth()
            .background(Ink.surface.resolve())
            .testTag("log.entry")
            .followedBy(focus, food.id)
            // The finger's way up after a hold is no tap: it opens nothing, and lets go of nothing.
            .combinedClickable(
                role = Role.Button,
                onClickLabel = pick.takeIf { isPicked != null },
                onLongClickLabel = pick,
                onLongClick = onPick,
                onClick = if (isPicked == null) onOpen else onPick,
            ).clearAndSetSemantics {
                text = AnnotatedString(spoken)
                if (isPicked != null) selected = isPicked
                customActions =
                    listOfNotNull(
                        CustomAccessibilityAction(pick) { true.also { onPick() } },
                        CustomAccessibilityAction(delete) { true.also { onDelete() } },
                        CustomAccessibilityAction(again) { true.also { onAgain() } },
                        undo(),
                    )
            }.heightIn(min = 48.dp)
            // Set back until its time: it's in the day's log, but it doesn't count yet.
            .alpha(if (food.later) later else 1f)
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        if (isPicked != null) PickedMark(isPicked)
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
