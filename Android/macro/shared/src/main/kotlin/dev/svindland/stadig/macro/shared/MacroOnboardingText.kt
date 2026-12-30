package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.text.NumberFormat
import java.util.Locale

/**
 * The sentences setup's screens build from the numbers Swift sends, in iOS's words (OnboardingView.swift). The numbers are
 * Swift's, rounded there; here they only get the digits and separators of `locale` (`numberLocale()`).
 */
object MacroOnboardingText {
    /** "4 days a week". */
    fun daysAWeek(
        days: Int,
        strings: Strings,
    ): String = strings.plural(R.plurals.onboarding_days_a_week, days, days)

    /** What stands under a height Swift refused: the ones it takes, in the unit it was read in ([MacroOnboardingScreen.lengthSymbol]). */
    fun heightRefused(
        unit: String,
        shortest: Int,
        tallest: Int,
        strings: Strings,
    ): String {
        val words = if (unit == "in") R.string.onboarding_height_refused_in else R.string.onboarding_height_refused_cm
        return strings.get(words, shortest.toString(), tallest.toString())
    }

    /** What stands under a weight Swift refused, with the unit it was read in ("kg"). */
    fun weightRefused(
        unit: String,
        strings: Strings,
    ): String = strings.get(R.string.onboarding_weight_refused, unit)

    /** "Calories split: 22% protein, 51% carbs, 27% fat": the bar, for a screen reader. */
    fun split(
        start: MacroStart,
        strings: Strings,
        locale: Locale,
    ): String = split(start.protein.percent, start.carbs.percent, start.fat.percent, strings, locale)

    /** The same of the targets sheet's bar, each in whole percent. */
    fun split(
        protein: Int,
        carbs: Int,
        fat: Int,
        strings: Strings,
        locale: Locale,
    ): String =
        strings.get(
            R.string.onboarding_split,
            percent(protein, locale),
            percent(carbs, locale),
            percent(fat, locale),
        )

    /** "An early estimate." and what follows it, led by the space that joins them: iOS shows the first in bold. */
    fun estimate(
        days: Int,
        strings: Strings,
    ): Pair<String, String> =
        strings.get(R.string.onboarding_estimate_lead) to
            " " + strings.plural(R.plurals.onboarding_estimate, days, days)

    /** A whole percent as the locale writes it, "22%": iOS's `Format.percent`. */
    fun percent(
        percent: Int,
        locale: Locale,
    ): String = NumberFormat.getPercentInstance(locale).format(percent / 100.0)
}
