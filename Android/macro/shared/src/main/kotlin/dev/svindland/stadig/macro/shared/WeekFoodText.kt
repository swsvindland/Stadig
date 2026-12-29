package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/** One of the week's numbers over its ruler: "Ultra-processed", "aim under 20%", "22" and "%", and the row for a screen reader. */
data class WeekNumberWords(
    val title: String,
    val aim: String,
    val value: String,
    val unit: String,
    val spoken: String,
)

/** The one fix: what it's about, and the line under it. */
data class WeekFixWords(
    val title: String,
    val caption: String,
)

/**
 * The sentences of this week's food on Today, in iOS's words (WeekFoodCard.swift). Which there are, and every number in them, is Swift's.
 * `locale` is the one for numbers (`numberLocale()`).
 */
object WeekFoodText {
    /** Beside "This week's food": "Last 7 complete days". Null before there are enough to say anything of. */
    fun detail(
        food: MacroWeekFood,
        strings: Strings,
    ): String? = food.numbers?.let { NutrientText.lastDays(it.days, strings) }

    fun ultra(
        ultra: MacroWeekUltra,
        strings: Strings,
        locale: Locale,
    ) = WeekNumberWords(
        title = strings.get(R.string.quality_ultra),
        aim = NutrientText.aim(ultra.aim, strings),
        value = MacroNumbers.whole(ultra.percent, locale),
        unit = strings.get(R.string.week_food_percent),
        spoken = strings.get(R.string.week_food_ultra_spoken, ultra.percent, ultra.aim),
    )

    fun fermented(
        numbers: MacroWeekNumbers,
        strings: Strings,
        locale: Locale,
    ) = WeekNumberWords(
        title = strings.get(R.string.quality_fermented),
        aim = strings.get(R.string.quality_aim_most_days),
        value = MacroNumbers.whole(numbers.fermentedDays, locale),
        unit = strings.plural(R.plurals.week_food_of_days, numbers.days, numbers.days),
        spoken =
            strings.plural(
                R.plurals.week_food_fermented_spoken,
                numbers.days,
                numbers.fermentedDays,
                numbers.days,
            ),
    )

    fun fiber(
        fiber: MacroWeekFiber,
        strings: Strings,
        locale: Locale,
    ): WeekNumberWords {
        val target = NutrientText.quantity(fiber.target, strings, locale)
        return WeekNumberWords(
            title = fiber.label,
            aim = strings.get(R.string.week_food_a_day_of, target),
            value = MacroNumbers.whole(fiber.shown, locale),
            unit = fiber.amount.unit,
            spoken =
                strings.get(
                    R.string.week_food_a_day_spoken,
                    fiber.label,
                    NutrientText.quantity(fiber.amount, strings, locale),
                    target,
                ),
        )
    }

    /** What the week calls for, and why or with what. Null for a kind this version doesn't know. */
    fun fix(
        food: MacroWeekFood,
        strings: Strings,
        locale: Locale,
    ): WeekFixWords? {
        val fix = food.fix ?: return null
        return when (fix.kind) {
            MacroWeekFixes.LOW -> {
                WeekFixWords(
                    strings.get(R.string.week_food_low, fix.nutrient.orEmpty()),
                    adds(fix, strings, locale) ?: fix.says.orEmpty(),
                )
            }

            MacroWeekFixes.HIGH -> {
                WeekFixWords(
                    strings.get(R.string.week_food_high, fix.nutrient.orEmpty()),
                    fix.sources.both(strings)?.let { strings.get(R.string.week_food_high_from, it) }
                        ?: fix.says.orEmpty(),
                )
            }

            MacroWeekFixes.ULTRA -> {
                swap(fix, food.numbers?.ultra?.aim, strings)
            }

            MacroWeekFixes.FERMENTED -> {
                fermented(fix, strings, locale)
            }

            else -> {
                null
            }
        }
    }

    /** "Your Pumpkin seeds, 1 oz, adds 156 mg." */
    private fun adds(
        fix: MacroWeekFix,
        strings: Strings,
        locale: Locale,
    ): String? {
        val food = fix.food ?: return null
        val adds = NutrientText.quantity(food.adds ?: return null, strings, locale)
        return strings.get(R.string.week_food_adds, name(food, strings), portion(food, strings, locale), adds)
    }

    private fun swap(
        fix: MacroWeekFix,
        aim: Int?,
        strings: Strings,
    ): WeekFixWords {
        val source =
            fix.sources.firstOrNull()
                ?: return WeekFixWords(
                    strings.get(R.string.week_food_less_ultra),
                    aim?.let { strings.get(R.string.week_food_less_ultra_aim, it) }.orEmpty(),
                )
        return WeekFixWords(strings.get(R.string.week_food_swap, source), fix.says.orEmpty())
    }

    private fun fermented(
        fix: MacroWeekFix,
        strings: Strings,
        locale: Locale,
    ): WeekFixWords {
        val food =
            fix.food
                ?: return WeekFixWords(
                    strings.get(R.string.week_food_fermented),
                    strings.get(R.string.week_food_fermented_any),
                )
        return WeekFixWords(
            strings.get(R.string.week_food_fermented_today),
            strings.get(R.string.week_food_counts, name(food, strings), portion(food, strings, locale)),
        )
    }

    /** "Pumpkin seeds", or "Your Pumpkin seeds" for one the person already eats. */
    private fun name(
        food: MacroFixFood,
        strings: Strings,
    ): String = if (food.yours) strings.get(R.string.week_food_yours, food.name) else food.name

    /** "1½ cups". */
    private fun portion(
        food: MacroFixFood,
        strings: Strings,
        locale: Locale,
    ): String =
        strings.get(R.string.number_with_unit, MacroNumbers.marked(food.portion.text, locale), food.portion.unit)

    /** The Log button for a screen reader: "Log 1 oz of Pumpkin seeds". */
    fun log(
        food: MacroFixFood,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.week_food_log_spoken, portion(food, strings, locale), food.name)
}
