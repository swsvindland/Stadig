package dev.svindland.stadig.macro.log

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import dev.svindland.stadig.design.RowsFocus
import dev.svindland.stadig.design.rememberRowsFocus
import dev.svindland.stadig.macro.shared.MacroLogState
import dev.svindland.stadig.macro.shared.MacroMealCard

/**
 * The focus on the day's foods, a keyboard's and a screen reader's, which goes on to another as they're deleted: one of them, a meal by its
 * menu, or what's picked out by the bar, which isn't on the page.
 */
internal class LogFocus(
    val rows: RowsFocus,
) {
    /** The page's own: brings a food in sight that isn't drawn yet. There can be a day's hours between it and the one that goes. */
    var bring: (food: String) -> Unit = {}

    /** Called before [foods] are deleted from the day in [state]. The reader's focus is on the first of them, or on the button [from]. */
    fun leave(
        state: MacroLogState,
        foods: List<String>,
        from: String? = null,
    ) {
        val first = foods.firstOrNull() ?: return
        rows.leave(first, state.rowsAround(foods), from = from ?: first) { bring(it) }
    }
}

@Composable
internal fun rememberLogFocus(): LogFocus {
    val rows = rememberRowsFocus()
    return remember(rows) { LogFocus(rows) }
}

/** The places of the buttons that go with what they delete. */
internal const val PICKED_DELETE = "selection.delete"
internal val MacroMealCard.menuPlace get() = "log.mealMenu ${foods.first().id}"
