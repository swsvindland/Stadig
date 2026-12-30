package dev.svindland.stadig.macro.log

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import dev.svindland.stadig.design.RowsFocus
import dev.svindland.stadig.design.rememberRowsFocus
import dev.svindland.stadig.macro.shared.MacroLogDay
import dev.svindland.stadig.macro.shared.MacroLogState
import dev.svindland.stadig.macro.shared.MacroMealCard

/**
 * The focus on the day's foods, a keyboard's and a screen reader's, which goes on to another as they're deleted: one of them, a meal by its
 * menu, or what's picked out by the bar, which isn't on the page.
 */
internal class LogFocus(
    val rows: RowsFocus,
) {
    /** The meals of the day by the foods in them, as it was last read, and what's been logged since the logger was opened, the last one last. */
    private var meals = emptyMap<String, MacroMealCard>()
    private var logged = emptyList<String>()

    /** Called with each reading of the day. */
    fun sees(day: MacroLogDay?) {
        val cards = day?.items.orEmpty().mapNotNull { it.meal }
        val now = cards.flatMap { meal -> meal.foods.map { it.id to meal } }.toMap()
        logged += now.keys - meals.keys
        meals = now
    }

    /** Called before [foods] are deleted from the day in [state]. The reader's focus is on the first of them, or on the button [from]. */
    fun leave(
        state: MacroLogState,
        foods: List<String>,
        from: String? = null,
    ) {
        val first = foods.firstOrNull() ?: return
        rows.leave(first, state.rowsAround(foods), from = from ?: first)
    }

    /**
     * Called as the logger is opened at [millis] by what goes once there's a food at that time. Afterwards the focus is on the meal that has
     * taken the last of what was logged, for whichever time that was, or with nothing more on this day on what opened it.
     */
    fun logsAt(millis: Long) {
        logged = emptyList()
        val from = timePlace(millis)
        rows.opens(from) {
            // What has been taken back since is in none.
            val meal = logged.mapNotNull(meals::get).lastOrNull()
            (meal?.headPlace ?: from).also(rows.bring)
        }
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

/** The place of what opens the logger at a time, and goes once there's a food then. */
internal fun timePlace(millis: Long) = "log.time $millis"

/** The place of a meal's head: that of the hour it's at, which is back where the meal was once that has gone. */
internal val MacroMealCard.headPlace get() = timePlace(startMillis)

/** Whether the [place] is this meal's head or one of its foods. */
internal fun MacroMealCard.has(place: String): Boolean = headPlace == place || foods.any { it.id == place }
