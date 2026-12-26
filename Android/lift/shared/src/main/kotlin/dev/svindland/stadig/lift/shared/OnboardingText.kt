package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.text.NumberFormat
import java.time.DayOfWeek
import java.time.format.TextStyle
import java.util.Locale

/**
 * The sentences onboarding's screens assemble from facts Swift decides, in iOS's words (OnboardingView.swift): the
 * facts are labels Swift sent and how many were picked, so there is nothing to calculate here, only words to put in
 * order.
 */
object OnboardingText {
    /**
     * "Stronger and leaner." and " Your plan will balance both.", as iOS's goalsSummary: the first is the names (the
     * first as Swift labels it, the rest in lower case), the second what the plan will do with them, led by the space
     * that joins them. Null with none picked.
     */
    fun goalsSummary(
        labels: List<String>,
        strings: Strings,
        locale: Locale,
    ): Pair<String, String>? {
        val first = labels.firstOrNull() ?: return null
        val rest = labels.drop(1).map { it.lowercase(locale) }
        val names =
            if (rest.isEmpty()) {
                first
            } else {
                val lead =
                    (listOf(first) + rest.dropLast(1)).reduce {
                        all,
                        next,
                        ->
                        strings.get(R.string.onboarding_names_comma, all, next)
                    }
                strings.get(R.string.onboarding_names_and, lead, rest.last())
            }
        val plan =
            when (labels.size) {
                1 -> R.string.onboarding_plan_one
                2 -> R.string.onboarding_plan_two
                else -> R.string.onboarding_plan_many
            }
        return strings.get(R.string.onboarding_goals_lead, names) to " " + strings.get(plan)
    }

    /** iOS's `identifierSuffix`: a raw value with its first letter capitalised, for a test tag ("fullGym" is "FullGym"). */
    fun identifierSuffix(raw: String): String = raw.replaceFirstChar { it.uppercase() }

    /** iOS's birth-year message, with the years Swift says are plausible: "Enter the full year, 1926 to 2016." */
    fun birthYearRange(
        years: Bounds,
        strings: Strings,
    ): String = strings.get(R.string.onboarding_birth_year_range, years.lower.toString(), years.upper.toString())

    /** iOS's message for a height nobody could be, with the ones Swift takes: "Enter your height in centimetres, 50 to 300." */
    fun heightRange(
        heights: Bounds,
        lengthUnit: String,
        strings: Strings,
    ): String {
        val inches = lengthUnit == "inch"
        val words = if (inches) R.string.onboarding_height_range_in else R.string.onboarding_height_range_cm
        return strings.get(words, heights.lower.toString(), heights.upper.toString())
    }

    /**
     * A measurement as the field shows it when it isn't being typed in: Swift's value (already to one decimal, in the
     * person's units) in the locale's own digits and mark, with no grouping and no ".0". Empty when there is none.
     */
    fun measurement(
        value: Double?,
        locale: Locale,
    ): String {
        if (value == null) return ""
        val format = NumberFormat.getNumberInstance(locale)
        format.isGroupingUsed = false
        format.minimumFractionDigits = 0
        format.maximumFractionDigits = 1
        return format.format(value)
    }

    /**
     * A recurring activity's line, as iOS writes it: its days short, its minutes and the time of day in lower case,
     * joined by " · " ("Mon, Wed · 60 min · evening"). [weekdays] are Swift's numbers, 1 for Monday.
     */
    fun recurringCaption(
        weekdays: List<Int>,
        minutes: Int,
        timeOfDay: String,
        strings: Strings,
        locale: Locale,
    ): String {
        val days = weekdays.joinToString(", ") { DayOfWeek.of(it).getDisplayName(TextStyle.SHORT, locale) }
        return strings.get(
            R.string.onboarding_recurring_caption,
            days,
            strings.get(R.string.onboarding_minutes_short, minutes),
            timeOfDay.lowercase(locale),
        )
    }
}
