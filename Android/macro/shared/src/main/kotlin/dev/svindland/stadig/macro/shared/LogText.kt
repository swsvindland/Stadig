package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.time.LocalDate
import java.util.Locale

/** A number and what it's of, which the page sets apart: "1,601" and "kcal left". */
data class LogMeasure(
    val value: String,
    val unit: String,
)

/**
 * The Log tab's sentences, in iOS's words (LogTab.swift and MealCards.swift). What a number is, and whether it's left or over, is
 * Swift's. `locale` is the one for numbers (`numberLocale()`). A time and a date come as the page writes them, since whether
 * it's "12:30" or "12:30 PM" is the phone's own setting: "Thu, Nov 12".
 */
object LogText {
    /** "Thursday, November 12, Logged": a day of the strip for a screen reader, with whether there's food in it. [date] is in full. */
    fun spokenDay(
        date: String,
        logged: Boolean,
        strings: Strings,
    ): String = if (logged) strings.get(R.string.list_joined, date, strings.get(R.string.log_logged)) else date

    // The day's line

    /** What the calories are. What's left is said once, after the protein when there's some to say it for both. */
    fun calories(
        summary: MacroDaySummary,
        strings: Strings,
        locale: Locale,
    ): LogMeasure {
        val unit =
            when (summary.reading) {
                MacroReadings.LEFT if summary.protein != null -> strings.get(R.string.log_kcal)
                MacroReadings.PLANNED -> strings.get(R.string.log_kcal_planned)
                else -> MacroTodayText.caloriesUnit(summary.reading, strings)
            }
        return LogMeasure(MacroNumbers.whole(summary.kcal, locale), unit)
    }

    /** The protein left or over; null without a target. */
    fun protein(
        summary: MacroDaySummary,
        strings: Strings,
        locale: Locale,
    ): LogMeasure? {
        val grams = summary.protein ?: return null
        val unit = if (summary.proteinOver) R.string.log_protein_over else R.string.log_protein_left
        return LogMeasure(MacroNumbers.whole(grams, locale), strings.get(unit))
    }

    /** "624 planned": today's food for later. */
    fun planned(
        summary: MacroDaySummary,
        strings: Strings,
        locale: Locale,
    ): String? = summary.planned?.let { strings.get(R.string.log_planned, MacroNumbers.whole(it, locale)) }

    /** All of it: "1,601 kcal · 102 g protein left · 624 planned". */
    fun line(
        summary: MacroDaySummary,
        strings: Strings,
        locale: Locale,
    ): String {
        val measures = listOfNotNull(calories(summary, strings, locale), protein(summary, strings, locale))
        val said = measures.map { strings.get(R.string.number_with_unit, it.value, it.unit) }
        return (said + listOfNotNull(planned(summary, strings, locale))).reduce { line, part ->
            strings.get(R.string.log_beside, line, part)
        }
    }

    // What's there to catch up

    /** "Log all 3 · 1,840 kcal". */
    fun logAll(
        all: MacroCatchUpAll,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.log_all, all.meals, kcal(all.kcal, strings, locale))

    /** "Lunch · 12:30", for a usual meal. */
    fun usualTitle(
        usual: MacroUsualMeal,
        time: String,
        strings: Strings,
    ): String = strings.get(R.string.log_beside, usual.title, time)

    /** "Same as yesterday · 650 kcal". [day] is [relative]'s. */
    fun usualDetail(
        usual: MacroUsualMeal,
        day: String,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.log_same_as, day, kcal(usual.kcal, strings, locale))

    /** "Log Fish, potatoes and oil at 12:30, as yesterday": a usual meal's +, for a screen reader. */
    fun spokenUsual(
        usual: MacroUsualMeal,
        time: String,
        day: String,
        strings: Strings,
    ): String = strings.get(R.string.log_usual_spoken, usual.fullName, time, day)

    /** "yesterday", within a sentence, "tomorrow" for food taken there, or [date]: the day as the page writes it. */
    fun relative(
        day: MacroRelativeDay,
        strings: Strings,
        date: (LocalDate) -> String,
    ): String =
        when (day.said) {
            MacroRelativeDays.TODAY -> strings.get(R.string.log_today)
            MacroRelativeDays.YESTERDAY -> strings.get(R.string.log_yesterday)
            MacroPlacedDays.TOMORROW -> strings.get(R.string.log_tomorrow)
            else -> date(LocalDate.parse(day.day))
        }

    // The Now row

    /** "Same as yesterday · 650", "Breakfast wrap · 360", and a food by its name alone. [day] is [relative]'s, of `sameAs`. */
    fun chip(
        chip: MacroNowChip,
        day: String?,
        strings: Strings,
        locale: Locale,
    ): String {
        val kcal = MacroNumbers.whole(chip.kcal, locale)
        return when (chip.kind) {
            MacroNowChips.SAME_AS -> strings.get(R.string.log_same_as, day.orEmpty(), kcal)
            MacroNowChips.MEAL -> strings.get(R.string.log_beside, chip.name, kcal)
            else -> chip.name
        }
    }

    /**
     * A chip for a screen reader: "Log the same as yesterday: Oatmeal, Milk, whole, 440 kcal", "Log Breakfast wrap, 2 foods, 360
     * kcal", "Log Blueberries, raw again".
     */
    fun spokenChip(
        chip: MacroNowChip,
        day: String?,
        strings: Strings,
        locale: Locale,
    ): String {
        val kcal = kcal(chip.kcal, strings, locale)
        val detail = chip.detail ?: chip.name
        return when (chip.kind) {
            MacroNowChips.SAME_AS -> strings.get(R.string.log_same_as_spoken, day.orEmpty(), detail, kcal)
            MacroNowChips.MEAL -> strings.plural(R.plurals.log_meal_spoken, chip.foods, chip.name, chip.foods, kcal)
            else -> strings.get(R.string.log_again_spoken, detail)
        }
    }

    // A meal's card

    /** "12:30", or "12:30 · later" when all of it is still to come. */
    fun mealTime(
        meal: MacroMealCard,
        time: String,
        strings: Strings,
    ): String = if (meal.later) strings.get(R.string.log_beside, time, strings.get(R.string.log_later)) else time

    /** "Lunch, 12:30, 650 kcal, 26 g protein": a card's header for a screen reader. */
    fun spokenMeal(
        meal: MacroMealCard,
        time: String,
        strings: Strings,
        locale: Locale,
    ): String {
        val protein = strings.get(R.string.log_grams_protein, meal.protein)
        val parts = listOf(meal.title, mealTime(meal, time, strings), kcal(meal.kcal, strings, locale), protein)
        return parts.reduce { said, part -> strings.get(R.string.list_joined, said, part) }
    }

    /** "62 P": a macro's grams on a card, by the first letter of its name. */
    fun grams(
        kind: String,
        grams: Int,
        strings: Strings,
        locale: Locale,
    ): String {
        val letter = MacroTodayText.macro(kind, strings).take(1)
        return strings.get(R.string.number_with_unit, MacroNumbers.whole(grams, locale), letter)
    }

    /** "165", or "≈165" for a guess: beside a food. */
    fun foodCalories(
        food: MacroFoodRow,
        strings: Strings,
        locale: Locale,
    ): String {
        val kcal = MacroNumbers.whole(food.kcal, locale)
        return if (food.estimate) strings.get(R.string.log_about, kcal) else kcal
    }

    /** "Yogurt, Greek, plain, nonfat, 170 g, later": a food for a screen reader, before [spokenCalories]. */
    fun spokenFood(
        food: MacroFoodRow,
        strings: Strings,
    ): String {
        val said = strings.get(R.string.list_joined, food.fullName, food.caption)
        return if (food.later) strings.get(R.string.list_joined, said, strings.get(R.string.log_later)) else said
    }

    /** A food's row for a screen reader, in one: "Yogurt, Greek, plain, nonfat, 170 g, 165 calories". */
    fun spokenRow(
        food: MacroFoodRow,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.list_joined, spokenFood(food, strings), spokenCalories(food, strings, locale))

    /** The same with the macro it's most of, as a meal's own page has it: "Yogurt, Greek, plain, nonfat, 170 g, 165 calories, 22 g Protein". */
    fun spokenMealFood(
        food: MacroFoodRow,
        strings: Strings,
        locale: Locale,
    ): String {
        val said = spokenRow(food, strings, locale)
        val (macro, grams) = food.lead ?: return said
        val lead =
            strings.get(
                R.string.log_grams_spoken,
                MacroNumbers.whole(grams, locale),
                MacroTodayText.macro(macro, strings),
            )
        return strings.get(R.string.list_joined, said, lead)
    }

    /** "22 P": the macro a food is most of, under its calories. Null for one with none, as water. */
    fun lead(
        food: MacroFoodRow,
        strings: Strings,
        locale: Locale,
    ): String? = food.lead?.let { (macro, grams) -> grams(macro, grams, strings, locale) }

    private val MacroFoodRow.lead: Pair<String, Int>? get() = leadMacro?.let { macro -> leadGrams?.let { macro to it } }

    /** "165 calories", or "about 165 calories" for a guess. */
    fun spokenCalories(
        food: MacroFoodRow,
        strings: Strings,
        locale: Locale,
    ): String {
        val said = if (food.estimate) R.string.log_calories_about_spoken else R.string.log_calories_spoken
        return strings.get(said, MacroNumbers.whole(food.kcal, locale))
    }

    private fun kcal(
        kcal: Int,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.number_with_unit, MacroNumbers.whole(kcal, locale), strings.get(R.string.log_kcal))
}
