package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/**
 * The sentences of the meal so far and of a saved meal's page, in iOS's words (MealViews.swift). What a meal comes to and when it's logged
 * are Swift's. `locale` is the one for numbers (`numberLocale()`).
 */
object MealText {
    /** The saved meal it is, else "12:30 PM · 3 foods". */
    fun title(
        meal: MacroMeal,
        strings: Strings,
        locale: Locale,
        clock: LoggerClock,
    ): String {
        meal.name?.let { return it }
        val foods = foods(meal.foods.size, strings, locale)
        return meal.startMillis?.let { strings.get(R.string.log_beside, clock.time(it), foods) } ?: foods
    }

    /** "Log 5 foods · 405 kcal", "Log 4 of 5 at Sat 7:30 PM · 300 kcal": the time only when it isn't now, and the day when it isn't today. */
    fun log(
        meal: MacroMeal,
        strings: Strings,
        locale: Locale,
        clock: LoggerClock,
    ): String {
        val all = meal.foods.size
        val kept = MacroNumbers.whole(meal.kept, locale)
        val count =
            if (meal.kept == all) {
                foods(all, strings, locale)
            } else {
                strings.get(R.string.saved_meal_some, kept, MacroNumbers.whole(all, locale))
            }
        val kcal = strings.get(R.string.receipt_kcal, MacroNumbers.whole(meal.kcal, locale))
        val time =
            meal.time?.takeIf { it.kind != MacroLoggerTimes.NOW }
                ?: return strings.get(R.string.saved_meal_log, count, kcal)
        val notToday = time.copy(away = time.day.said != MacroRelativeDays.TODAY)
        return strings.get(R.string.saved_meal_log_at, count, LoggerText.onTheClock(notToday, strings, clock), kcal)
    }

    /** "A name for these 3 foods, to log them together next time." */
    fun nameNote(
        foods: Int,
        strings: Strings,
    ): String = strings.plural(R.plurals.meal_name_note, foods, foods)

    private fun foods(
        count: Int,
        strings: Strings,
        locale: Locale,
    ): String = strings.plural(R.plurals.logger_food_count, count, MacroNumbers.whole(count, locale))
}
