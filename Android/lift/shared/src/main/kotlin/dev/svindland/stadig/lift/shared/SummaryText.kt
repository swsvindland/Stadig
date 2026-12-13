package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.time.LocalDate
import java.time.chrono.IsoChronology
import java.time.format.DateTimeFormatter
import java.time.format.DateTimeFormatterBuilder
import java.time.format.FormatStyle
import java.time.format.TextStyle
import java.util.Locale

/**
 * What a finished session says from the facts Swift sends, in iOS's words (SessionSummaryView.swift): each function is a
 * piece of iOS's English, and SummaryTextTest holds each to the string iOS makes for the same facts. The numbers (what was
 * lifted, how it compares, the points) are SessionTally's and SummaryFacts', worked out in Swift; this puts them in order.
 * Dates and day names are in the locale it is given, the app's text language with the device's region.
 */
object SummaryText {
    /** "Upper A · done · Wed 10 Dec": the session's name, and the day it was done, which is a day in the zone it was done in. */
    fun eyebrow(
        title: String,
        day: String,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.summary_eyebrow, title, dayText(day, locale))

    /** Under the minutes: "3 under plan", "2 over plan", "on plan", or with no plan to measure against, "minute" or "minutes". */
    fun minutesLine(
        screen: SummaryScreen,
        strings: Strings,
    ): String {
        val under = screen.underPlan ?: return strings.plural(R.plurals.summary_minutes, screen.minutes)
        return when {
            under == 0 -> strings.get(R.string.summary_on_plan)
            under > 0 -> strings.plural(R.plurals.summary_under_plan, under, under)
            else -> strings.plural(R.plurals.summary_over_plan, -under, -under)
        }
    }

    /** Under the sets: "sets · all 18 done", "sets · 14 of 18", or with no plan, "set" or "sets". */
    fun setsLine(
        screen: SummaryScreen,
        strings: Strings,
    ): String {
        val planned = screen.plannedSets
        if (planned == null || planned <= 0) return strings.plural(R.plurals.summary_sets, screen.sets)
        return if (screen.sets >= planned) {
            strings.plural(R.plurals.summary_sets_all_done, planned, planned)
        } else {
            strings.get(R.string.summary_sets_of_planned, screen.sets, planned)
        }
    }

    /** Under what was lifted: "lifted · +4%", "lifted · −3%", "lifted · same as last time", and "lifted" with nothing to compare. */
    fun liftedLine(
        change: Int?,
        strings: Strings,
    ): String =
        when {
            change == null -> strings.get(R.string.summary_lifted)
            change == 0 -> strings.get(R.string.summary_lifted_same)
            change > 0 -> strings.get(R.string.summary_lifted_up, change)
            else -> strings.get(R.string.summary_lifted_down, -change)
        }

    /** What was lifted, the number alone ("6.9"), to the digits Swift chose; [liftedUnit] says what it is in. */
    fun lifted(
        view: LiftedView,
        locale: Locale,
    ): String = formatNumber(view.amount, view.digits, locale)

    /** The unit beside what was lifted: "t", "kg", "k lb", "lb". */
    fun liftedUnit(
        view: LiftedView,
        strings: Strings,
    ): String =
        when (view.unit) {
            LiftedUnit.Tonnes -> strings.get(R.string.summary_unit_tonnes)
            LiftedUnit.Kilograms -> strings.get(R.string.unit_kg)
            LiftedUnit.ThousandPounds -> strings.get(R.string.summary_unit_thousand_pounds)
            LiftedUnit.Pounds -> strings.get(R.string.unit_lb)
        }

    /** What stands in for what was lifted when nothing was: the share of the plan that was done, "73%". */
    fun discipline(
        rate: Double,
        locale: Locale,
    ): String = formatPercent(rate, locale)

    /** An estimate as the moved rows show it, to one decimal: "98.4". */
    fun estimate(
        value: Double,
        locale: Locale,
    ): String = formatNumber(value, ESTIMATE_DIGITS, locale)

    /** What is behind a lift's estimate: "Est. 1RM · 70 × 9 best set", or "Est. 1RM · 9 best set" for a bare bar, and "Est. 1RM" with no set. */
    fun bestCaption(
        view: MovedView,
        strings: Strings,
        locale: Locale,
    ): String {
        val reps = view.bestReps ?: return strings.get(R.string.summary_best_none)
        val set =
            view.bestAmount?.let { strings.get(R.string.summary_best_set, formatLoadNumber(it, locale), reps) }
                ?: reps.toString()
        return strings.get(R.string.summary_best, set)
    }

    /** What is behind Strength's score: "Intermediate · 19 points to Advanced", "Intermediate · 1 point to Advanced". */
    fun strengthCaption(
        view: StrengthMoveView,
        strings: Strings,
    ): String = strings.plural(R.plurals.summary_strength_caption, view.points, view.level, view.points, view.nextLevel)

    /** Today's gain on Strength's ruler: "+4 today". */
    fun strengthGain(
        view: StrengthMoveView,
        strings: Strings,
    ): String = strings.plural(R.plurals.summary_strength_gain, view.gain, view.gain)

    /** A level's name and its score, at an end of Strength's ruler: "Lower 62". */
    fun score(
        name: String,
        score: Int,
        strings: Strings,
    ): String = strings.get(R.string.summary_score, name, score)

    /** The unit beside a lift's estimate: the gym's own, "kg" or "lb". */
    fun unit(
        unit: WeightUnit,
        strings: Strings,
    ): String = strings.get(unit.symbolRes())

    /** What a figure was before the session, with the arrow to what it is now: "98.4 →". */
    fun movedBefore(
        before: String,
        strings: Strings,
    ): String = strings.get(R.string.summary_moved_before, before)

    /** The line under Done: "Next: Lower B on Friday", or "Next: Lower B" with no day. */
    fun next(
        name: String,
        day: String?,
        strings: Strings,
        locale: Locale,
    ): String =
        if (day == null) {
            strings.get(R.string.summary_next, name)
        } else {
            strings.get(
                R.string.summary_next_on,
                name,
                LocalDate.parse(day).dayOfWeek.getDisplayName(TextStyle.FULL, locale),
            )
        }

    /**
     * "Wed 10 Dec": the weekday, day and month, abbreviated, as iOS writes them with its "EEE d MMM" skeleton. Java has no
     * skeletons before 19, so this takes the locale's own medium date, drops its year, spells the month and puts the weekday
     * in front (after a comma where the month comes first, as it does for American English).
     */
    private fun dayText(
        day: String,
        locale: Locale,
    ): String {
        val medium =
            DateTimeFormatterBuilder.getLocalizedDateTimePattern(
                FormatStyle.MEDIUM,
                null,
                IsoChronology.INSTANCE,
                locale,
            )
        val dayAndMonth = medium.replace(YEAR, "").replace(NUMERIC_MONTH, "MMM").trim()
        val pattern =
            when {
                'd' !in dayAndMonth || 'M' !in dayAndMonth -> "EEE d MMM"
                dayAndMonth.startsWith("M") -> "EEE, $dayAndMonth"
                else -> "EEE $dayAndMonth"
            }
        return DateTimeFormatter.ofPattern(pattern, locale).format(LocalDate.parse(day))
    }

    private val YEAR = Regex("[,.]?\\s*[yu]+[.]?")
    private val NUMERIC_MONTH = Regex("(?<!M)M{1,2}(?!M)")
    private const val ESTIMATE_DIGITS = 1
}
