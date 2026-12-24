package dev.svindland.stadig.macro.log

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxState
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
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
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.LogText
import dev.svindland.stadig.macro.shared.MacroFoodRow
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.launch
import dev.svindland.stadig.macro.shared.R as SharedR

/** How much of its width a row is swiped before letting go does something: more than a thumb drifts as the page is scrolled. */
private const val SWIPED = 0.4f

/** A food for later is set back, less so for a person who has asked for more contrast. */
private const val LATER_ALPHA = 0.55f
private const val LATER_ALPHA_INCREASED = 0.8f

/**
 * A food in its card: the name it's said by and its amount, and its calories. Swiped towards the start it's deleted, and towards the
 * end it's logged again; a reader has both as the row's actions.
 *
 * [onDelete] says whether it's gone from the log. The day that comes without it has no row for it; a row that's still there when that
 * failed, or when another [revision] of the day comes, slides back.
 */
@Composable
internal fun FoodRow(
    food: MacroFoodRow,
    revision: Long,
    format: LogFormat,
    onAgain: () -> Unit,
    onDelete: () -> Deferred<Boolean>,
    modifier: Modifier = Modifier,
) {
    // Not saved: an Undo brings the same food back, which would find itself swiped away.
    val swipe = remember { SwipeToDismissBoxState(SwipeToDismissBoxValue.Settled) { it * SWIPED } }
    val scope = rememberCoroutineScope()
    LaunchedEffect(revision) {
        if (swipe.settledValue == SwipeToDismissBoxValue.EndToStart) swipe.snapTo(SwipeToDismissBoxValue.Settled)
    }
    SwipeToDismissBox(
        swipe,
        backgroundContent = { UnderTheRow(swipe.dismissDirection) },
        modifier = modifier,
        onDismiss = { to ->
            scope.launch {
                if (to == SwipeToDismissBoxValue.StartToEnd) onAgain()
                val gone = to == SwipeToDismissBoxValue.EndToStart && onDelete().await()
                if (!gone) swipe.reset()
            }
        },
    ) {
        // Deleted by a reader's action, the row hasn't gone aside and has nowhere to come back from.
        Food(food, format, onAgain, onDelete = { val _ = onDelete() })
    }
}

/** What a swipe does, seen as the row goes aside. */
@Composable
private fun RowScope.UnderTheRow(direction: SwipeToDismissBoxValue) {
    val deletes =
        when (direction) {
            SwipeToDismissBoxValue.EndToStart -> true
            SwipeToDismissBoxValue.StartToEnd -> false
            SwipeToDismissBoxValue.Settled -> return
        }
    val on = MaterialTheme.colorScheme.onPrimary
    Row(
        Modifier
            .weight(1f)
            .fillMaxHeight()
            .background((if (deletes) Ink.bad else LocalAccent.current).resolve())
            .testTag(if (deletes) "log.entry.delete" else "log.entry.again")
            .clearAndSetSemantics {}
            .padding(horizontal = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp, if (deletes) Alignment.End else Alignment.Start),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Image(
            painterResource(if (deletes) R.drawable.ic_delete else R.drawable.ic_again),
            contentDescription = null,
            colorFilter = ColorFilter.tint(on),
            modifier = Modifier.size(20.dp),
        )
        BasicText(
            stringResource(if (deletes) SharedR.string.log_delete else SharedR.string.log_again),
            style = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = on),
        )
    }
}

@Composable
private fun Food(
    food: MacroFoodRow,
    format: LogFormat,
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
