package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.time.LocalDate
import java.util.Locale

/**
 * How a page writes times and dates, which only the app can say: whether it's "12:30" or "12:30 PM" is the phone's own setting. [date] is
 * in short, "Sat, Dec 12", and [weekday] the day's short name, "Sat".
 */
class LoggerClock(
    val time: (Long) -> String,
    val date: (LocalDate) -> String,
    val weekday: (LocalDate) -> String,
)

/**
 * The logger's sentences, in iOS's words (LoggerSheet.swift, LoggerComposer.swift, LoggerSearch.swift and MealViews.swift). What's listed,
 * at which time and in what order, is Swift's. `locale` is the one for numbers (`numberLocale()`).
 */
object LoggerText {
    // When

    /** When what's added is eaten: "Today · Now", "Yesterday · 7:30 PM". */
    fun eatenWhen(
        time: MacroLoggerTime,
        strings: Strings,
        clock: LoggerClock,
    ): String = strings.get(R.string.log_beside, whichDay(time, strings, clock), whatTime(time, strings, clock))

    /** The day of that, for a line of its own: "Today", "Yesterday", "Sat, Dec 12". */
    fun whichDay(
        time: MacroLoggerTime,
        strings: Strings,
        clock: LoggerClock,
    ): String =
        when (time.day.said) {
            MacroRelativeDays.TODAY -> strings.get(R.string.logger_today)
            MacroRelativeDays.YESTERDAY -> strings.get(R.string.logger_yesterday)
            else -> clock.date(LocalDate.parse(time.day.day))
        }

    /** And the time: "Now", "7:30 PM". */
    fun whatTime(
        time: MacroLoggerTime,
        strings: Strings,
        clock: LoggerClock,
    ): String = if (time.kind == MacroLoggerTimes.NOW) strings.get(R.string.logger_now) else clock.time(time.millis)

    /** What the empty field says where that's nowhere in sight: "Add to yesterday", and null for today. */
    fun addTo(
        day: MacroRelativeDay,
        strings: Strings,
        clock: LoggerClock,
    ): String? =
        if (day.said == MacroRelativeDays.TODAY) {
            null
        } else {
            strings.get(R.string.log_add_to, LogText.relative(day, strings, clock.date))
        }

    /** "30m ago", "2h ago". */
    fun ago(
        minutes: Int,
        strings: Strings,
        locale: Locale,
    ): String =
        if (minutes < MINUTES_IN_AN_HOUR) {
            strings.get(R.string.logger_minutes_ago, MacroNumbers.whole(minutes, locale))
        } else {
            strings.get(R.string.logger_hours_ago, MacroNumbers.whole(minutes / MINUTES_IN_AN_HOUR, locale))
        }

    /** A time picked on the clock: "7:30 PM", and with its day where that isn't the one on screen, "Sat 11:30 PM". */
    fun onTheClock(
        time: MacroLoggerTime,
        strings: Strings,
        clock: LoggerClock,
    ): String {
        val at = clock.time(time.millis)
        if (!time.away) return at
        return strings.get(R.string.logger_day_and_time, clock.weekday(LocalDate.parse(time.day.day)), at)
    }

    /** Over the clock: "Eaten at", or on another day "Eaten Sat, Dec 12 at". */
    fun eatenAt(
        day: MacroRelativeDay,
        strings: Strings,
        clock: LoggerClock,
    ): String =
        if (day.said == MacroRelativeDays.TODAY) {
            strings.get(R.string.logger_eaten_at)
        } else {
            strings.get(R.string.logger_eaten_on, clock.date(LocalDate.parse(day.day)))
        }

    // What's listed

    /** "Same as yesterday", "Log again for 12:30 PM"; null for rows with nothing over them. [time] is the logger's. */
    fun title(
        group: MacroLoggerGroup,
        time: MacroLoggerTime,
        strings: Strings,
        clock: LoggerClock,
    ): String? =
        when (group.kind) {
            MacroLoggerGroups.SAME_AS -> {
                strings.get(
                    R.string.logger_same_as,
                    group.day?.let { LogText.relative(it, strings, clock.date) }.orEmpty(),
                )
            }

            MacroLoggerGroups.LOG_AGAIN_FOR -> {
                strings.get(R.string.logger_log_again_for, clock.time(time.millis))
            }

            MacroLoggerGroups.MY_MEALS -> {
                strings.get(R.string.logger_my_meals)
            }

            MacroLoggerGroups.LOG_AGAIN -> {
                strings.get(R.string.logger_log_again)
            }

            MacroLoggerGroups.FAVORITES -> {
                strings.get(R.string.logger_favorites)
            }

            MacroLoggerGroups.MY_FOODS -> {
                strings.get(R.string.logger_my_foods)
            }

            MacroLoggerGroups.FOODS -> {
                strings.get(R.string.logger_foods)
            }

            else -> {
                null
            }
        }

    /** The name it's said by, or "Quick add 300 kcal". */
    fun name(
        row: MacroLoggerRow,
        strings: Strings,
        locale: Locale,
    ): String = if (row.kind == MacroLoggerRows.QUICK_ADD) quickAdd(row, strings, locale) else row.name

    /** "Oikos · 1 container · 146 kcal · 20 P", "12:30 PM · 5 foods · 650 kcal", "Just the number, no food". */
    fun detail(
        row: MacroLoggerRow,
        strings: Strings,
        locale: Locale,
        clock: LoggerClock,
    ): String {
        if (row.kind == MacroLoggerRows.QUICK_ADD) return strings.get(R.string.composer_quick_add_detail)
        val parts =
            listOfNotNull(
                row.timeMillis?.let(clock.time),
                row.brand,
                row.amount,
                row.foods?.let { foods(it, strings, locale) },
                kcal(row.kcal, strings, locale),
                row.protein?.let { LogText.grams(MacroKinds.PROTEIN, it, strings, locale) },
            )
        return parts.reduce { line, part -> strings.get(R.string.log_beside, line, part) }
    }

    /** All of it for a screen reader. */
    fun spoken(
        row: MacroLoggerRow,
        strings: Strings,
        locale: Locale,
        clock: LoggerClock,
    ): String =
        listOfNotNull(name(row, strings, locale), row.rest, detail(row, strings, locale, clock))
            .reduce { said, part -> strings.get(R.string.list_joined, said, part) }

    /** What its + does: "Add 1 container of Greek yogurt", "Log Oats again", "Log Lunch again, 5 foods, 650 kcal". */
    fun spokenAdd(
        row: MacroLoggerRow,
        strings: Strings,
        locale: Locale,
    ): String =
        when (row.kind) {
            MacroLoggerRows.QUICK_ADD -> quickAdd(row, strings, locale)
            MacroLoggerRows.USUAL -> spokenMeal(R.string.logger_log_again_spoken, row, strings, locale)
            MacroLoggerRows.MEAL -> spokenMeal(R.string.logger_log_meal_spoken, row, strings, locale)
            MacroLoggerRows.AGAIN -> strings.get(R.string.log_again_spoken, row.fullName)
            else -> strings.get(R.string.logger_add_spoken, row.amount.orEmpty(), row.fullName)
        }

    private fun spokenMeal(
        words: Int,
        row: MacroLoggerRow,
        strings: Strings,
        locale: Locale,
    ) = strings.get(words, row.fullName, foods(row.foods ?: 0, strings, locale), kcal(row.kcal, strings, locale))

    private fun quickAdd(
        row: MacroLoggerRow,
        strings: Strings,
        locale: Locale,
    ) = strings.get(R.string.composer_quick_add, kcal(row.kcal, strings, locale))

    // The meal so far

    /** "12:30 PM · 3 foods", or the saved meal that it is. */
    fun meal(
        meal: MacroMealTray,
        strings: Strings,
        locale: Locale,
        clock: LoggerClock,
    ): String =
        meal.name
            ?: strings.get(R.string.log_beside, clock.time(meal.startMillis), foods(meal.names.size, strings, locale))

    /** Its foods, "Oats, Milk, Banana". */
    fun mealsFoods(
        meal: MacroMealTray,
        strings: Strings,
    ): String = joined(meal.names, strings)

    /** "620 kcal". */
    fun mealsCalories(
        meal: MacroMealTray,
        strings: Strings,
        locale: Locale,
    ): String = kcal(meal.kcal, strings, locale)

    /** All of it for a screen reader, with the foods' whole names. */
    fun spokenMeal(
        meal: MacroMealTray,
        strings: Strings,
        locale: Locale,
        clock: LoggerClock,
    ): String =
        strings.get(
            R.string.logger_meal_spoken,
            meal(meal, strings, locale, clock),
            joined(meal.fullNames, strings),
            mealsCalories(meal, strings, locale),
        )

    private fun joined(
        names: List<String>,
        strings: Strings,
    ): String = names.reduceOrNull { said, name -> strings.get(R.string.list_joined, said, name) }.orEmpty()

    private fun foods(
        count: Int,
        strings: Strings,
        locale: Locale,
    ): String = strings.plural(R.plurals.logger_food_count, count, MacroNumbers.whole(count, locale))

    private fun kcal(
        kcal: Int,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.receipt_kcal, MacroNumbers.whole(kcal, locale))

    private const val MINUTES_IN_AN_HOUR = 60
}
