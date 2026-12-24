package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.time.LocalDate
import java.time.format.TextStyle
import java.util.Locale

/**
 * The sentences Today builds from what Swift sends, in iOS's words (TodayModel.swift, TodayHero.swift and ThisWeekCard.swift).
 * Which one a day gets, and every number in it, is Swift's. `locale` is the phone's, for numbers; `words` is the text's own, for
 * the names of days.
 */
object MacroTodayText {
    /** "Wed, Nov 11 · Cut, week 1 of 4": [date], and where the plan is, or whose targets the day has. */
    fun eyebrow(
        date: String,
        place: MacroTodayPlace,
        strings: Strings,
    ): String {
        val said = place(place, strings) ?: return date
        return strings.get(R.string.today_eyebrow, date, said)
    }

    private fun place(
        place: MacroTodayPlace,
        strings: Strings,
    ): String? {
        val number = place.number
        val of = place.of
        return when (place.kind) {
            MacroTodayPlaces.OWN_TARGETS -> {
                strings.get(R.string.today_own_targets)
            }

            MacroTodayPlaces.ASSESSMENT if number != null && of != null -> {
                strings.get(R.string.today_assessment_day, number, of)
            }

            MacroTodayPlaces.ASSESSING -> {
                strings.get(R.string.today_assessment)
            }

            MacroTodayPlaces.PHASE if number != null && of != null -> {
                strings.get(R.string.today_phase, place.label.orEmpty(), number, of)
            }

            MacroTodayPlaces.MINI_CUT_MAINTENANCE -> {
                strings.get(R.string.today_mini_cut_maintenance)
            }

            MacroTodayPlaces.DIET_BREAK -> {
                strings.get(R.string.today_diet_break)
            }

            MacroTodayPlaces.DELOAD_WEEK -> {
                strings.get(R.string.today_deload_week)
            }

            MacroTodayPlaces.CRUNCH -> {
                strings.get(R.string.today_crunch)
            }

            MacroTodayPlaces.ILL -> {
                strings.get(R.string.today_ill)
            }

            MacroTodayPlaces.VACATION -> {
                strings.get(R.string.today_vacation)
            }

            else -> {
                null
            }
        }
    }

    /** "1,601 kcal left": the hero as one phrase, for a screen reader. */
    fun calories(
        hero: MacroTodayHero,
        strings: Strings,
        locale: Locale,
    ): String =
        strings.get(
            R.string.number_with_unit,
            MacroNumbers.whole(hero.calories, locale),
            caloriesUnit(hero.reading, strings),
        )

    /** Beside the hero's number: "kcal left". */
    fun caloriesUnit(
        reading: String,
        strings: Strings,
    ): String =
        strings.get(
            when (reading) {
                MacroReadings.LEFT -> R.string.today_kcal_left
                MacroReadings.OVER -> R.string.today_kcal_over
                MacroReadings.LOGGED -> R.string.today_kcal_logged
                else -> R.string.today_kcal_eaten
            },
        )

    /** "1,240 eaten", or "1,240 eaten · 624 planned" with food logged for later: the ruler's parts. */
    fun eatenAndPlanned(
        hero: MacroTodayHero,
        strings: Strings,
        locale: Locale,
    ): String {
        val eaten = MacroNumbers.whole(hero.eaten, locale)
        val planned = hero.planned ?: return strings.get(R.string.today_eaten, eaten)
        return strings.get(R.string.today_eaten_planned, eaten, MacroNumbers.whole(planned, locale))
    }

    /** "2,200 target", across from what's eaten. */
    fun target(
        kcal: Int,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.today_target, MacroNumbers.whole(kcal, locale))

    /** The two under the ruler as one phrase, for a screen reader. */
    fun underTheRuler(
        hero: MacroTodayHero,
        target: Int,
        strings: Strings,
        locale: Locale,
    ): String = joined(listOf(eatenAndPlanned(hero, strings, locale), target(target, strings, locale)), strings)

    /** "Protein". */
    fun macro(
        kind: String,
        strings: Strings,
    ): String =
        strings.get(
            when (kind) {
                MacroKinds.CARBS -> R.string.macro_carbs
                MacroKinds.FAT -> R.string.macro_fat
                else -> R.string.macro_protein
            },
        )

    /** Beside a macro's number: "g left", "g over", or without a target "g". */
    fun gramsUnit(
        reading: String,
        strings: Strings,
    ): String =
        strings.get(
            when (reading) {
                MacroReadings.LEFT -> R.string.today_grams_left
                MacroReadings.OVER -> R.string.today_grams_over
                else -> R.string.today_grams
            },
        )

    /** "40 g left of 180 g", or without a target "130 g logged", for a screen reader. */
    fun grams(
        macro: MacroTodayGrams,
        strings: Strings,
    ): String {
        val left = macro.leftToSay
        val target = macro.target
        return if (left != null && target != null) {
            strings.get(R.string.today_grams_left_of, left, target)
        } else {
            strings.get(R.string.today_grams_logged, macro.grams)
        }
    }

    /** "Protein, 40 g left of 180 g": a macro as one phrase, for a screen reader. */
    fun spokenGrams(
        macro: MacroTodayGrams,
        strings: Strings,
    ): String = joined(listOf(macro(macro.kind, strings), grams(macro, strings)), strings)

    /** What the week's lines are, "Line is 2,200 target"; null with none to explain. */
    fun lineNote(
        line: MacroWeekLine,
        strings: Strings,
        locale: Locale,
    ): String? {
        val kcal = line.kcal
        return when (line.kind) {
            MacroWeekLines.ONE if kcal != null -> {
                strings.get(R.string.today_week_line, MacroNumbers.whole(kcal, locale))
            }

            MacroWeekLines.EACH_DAY -> {
                strings.get(R.string.today_week_lines)
            }

            else -> {
                null
            }
        }
    }

    /**
     * A day of the week for a screen reader: "Monday, 2,180 kcal, target 2,200", "Today, 599 kcal so far, 640 planned",
     * "Friday, nothing yet".
     */
    fun day(
        day: MacroWeekDay,
        strings: Strings,
        words: Locale,
        locale: Locale,
    ): String {
        val name =
            if (day.timing == MacroTimings.TODAY) {
                strings.get(R.string.today_week_today)
            } else {
                LocalDate.parse(day.day).dayOfWeek.getDisplayName(TextStyle.FULL_STANDALONE, words)
            }
        val eaten = MacroNumbers.whole(day.eaten, locale)
        val planned = day.planned?.let { MacroNumbers.whole(it, locale) }
        val food =
            when (day.timing) {
                MacroTimings.PAST -> {
                    listOf(
                        if (day.eatenShare > 0) {
                            strings.get(R.string.today_week_eaten, eaten)
                        } else {
                            strings.get(R.string.today_week_nothing_logged)
                        },
                    )
                }

                MacroTimings.TODAY -> {
                    listOfNotNull(
                        strings.get(R.string.today_week_so_far, eaten),
                        planned?.let { strings.get(R.string.today_week_and_planned, it) },
                    )
                }

                else -> {
                    listOf(
                        planned?.let { strings.get(R.string.today_week_planned, it) }
                            ?: strings.get(R.string.today_week_nothing_yet),
                    )
                }
            }
        val target =
            day.target?.let { strings.get(R.string.today_week_target, MacroNumbers.whole(it, locale)) }
        return joined(listOf(name) + food + listOfNotNull(target), strings)
    }

    /** "a day · 2 logged, 5 planned": the days the average is over. */
    fun averageNote(
        average: MacroWeekAverage,
        strings: Strings,
    ): String {
        val days =
            listOfNotNull(
                average.logged.takeIf { it > 0 }?.let { strings.plural(R.plurals.today_week_days_logged, it, it) },
                average.planned.takeIf { it > 0 }?.let { strings.plural(R.plurals.today_week_days_planned, it, it) },
            )
        return strings.get(R.string.today_week_a_day, joined(days, strings))
    }

    private fun joined(
        parts: List<String>,
        strings: Strings,
    ): String = parts.reduceOrNull { said, part -> strings.get(R.string.list_joined, said, part) }.orEmpty()

    /** "a day, of 150 g": the same days' protein target. */
    fun proteinNote(
        target: Int,
        strings: Strings,
    ): String = strings.get(R.string.today_week_a_day_of, target)
}
