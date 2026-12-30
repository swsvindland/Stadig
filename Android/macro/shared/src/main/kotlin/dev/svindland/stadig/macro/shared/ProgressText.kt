package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/**
 * The sentences Progress builds from what Swift sends, in iOS's words (ProgressTab.swift). Which there are, and every number in them, is Swift's.
 * `locale` is the one for numbers (`numberLocale()`), and `words` the text's (`textLocale()`), for days.
 */
object ProgressText {
    /** Over the title: "Cut, week 1 of 4", "Assessment, day 9 of 21" or "Your trend". */
    fun eyebrow(
        place: MacroProgressPlace?,
        strings: Strings,
    ): String {
        val label = place?.label
        val n = place?.n
        val of = place?.of
        return when (place?.kind) {
            MacroProgressPlaces.PHASE if label != null && n != null && of != null -> {
                strings.get(R.string.progress_phase_place, label, n, of)
            }

            MacroProgressPlaces.ASSESSMENT if n != null && of != null -> {
                strings.get(R.string.progress_assessment_place, n, of)
            }

            else -> {
                strings.get(R.string.progress_trend_place)
            }
        }
    }

    // The weight

    /** Under a week's change: "kg a week". */
    fun aWeek(
        change: MacroWeight,
        strings: Strings,
    ): String = strings.get(R.string.progress_a_week, change.unit)

    /** The change and what's under it as one, for a screen reader: "−0.40 kg a week". */
    fun weekly(
        change: MacroWeight,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.progress_weekly, PlanText.weekly(change, locale), change.unit)

    /** What the week's change means. Null for a sentence this version doesn't know, or one that lacks what it names. */
    fun sentence(
        sentence: MacroPaceSentence,
        strings: Strings,
        patterns: DayPatterns,
        words: Locale,
        locale: Locale,
    ): String? =
        alone(sentence.kind)?.let { strings.get(it) }
            ?: sentence.rate?.let { rate ->
                atARate(sentence.kind)?.let { strings.get(it, weekly(rate, strings, locale)) }
            }
            ?: aimed(sentence, strings, patterns, words, locale)

    /** The sentences that name nothing. */
    private fun alone(kind: String): Int? =
        when (kind) {
            MacroPaceSentences.OWN_HOLDING_SO_FAR -> R.string.progress_own_holding_so_far
            MacroPaceSentences.OWN_HOLDING -> R.string.progress_own_holding
            MacroPaceSentences.OWN_DRIFTING -> R.string.progress_own_drifting
            MacroPaceSentences.SWINGS -> R.string.progress_swings
            MacroPaceSentences.HOLDING -> R.string.progress_holding
            MacroPaceSentences.DRIFTING -> R.string.progress_drifting
            else -> null
        }

    /** Those of the person's own targets, which name the change they aim for. */
    private fun atARate(kind: String): Int? =
        when (kind) {
            MacroPaceSentences.OWN_SO_FAR -> R.string.progress_own_so_far
            MacroPaceSentences.OWN_ON_PACE -> R.string.progress_own_on_pace
            MacroPaceSentences.OWN_FASTER -> R.string.progress_own_faster
            MacroPaceSentences.OWN_SLOWER -> R.string.progress_own_slower
            MacroPaceSentences.OWN_OFF_COURSE -> R.string.progress_own_off_course
            else -> null
        }

    /** Those of a phase, which name where it takes the weight and by when: "80.5 kg by Jan 17". */
    private fun aimed(
        sentence: MacroPaceSentence,
        strings: Strings,
        patterns: DayPatterns,
        words: Locale,
        locale: Locale,
    ): String? {
        val weight = TodayMoreText.weight(sentence.target ?: return null, strings, locale)
        val day = DayText.dayAndMonth(sentence.day ?: return null, patterns, words)
        return when (sentence.kind) {
            MacroPaceSentences.ON_PACE -> {
                strings.get(R.string.progress_on_pace, weight, day)
            }

            MacroPaceSentences.FASTER -> {
                strings.get(R.string.progress_faster, weight, day)
            }

            MacroPaceSentences.SLOWER -> {
                strings.get(R.string.progress_slower, weight, day)
            }

            MacroPaceSentences.OFF_COURSE -> {
                sentence.phase?.let { strings.get(R.string.progress_off_course, it, weight, day) }
            }

            else -> {
                null
            }
        }
    }

    /** "2 readings far from the days around them left out as likely misreads." Null with none. */
    fun misreads(
        count: Int,
        strings: Strings,
    ): String? = if (count > 0) strings.plural(R.plurals.progress_misreads, count, count) else null

    /** A range on the picker: "2M". */
    fun range(
        range: MacroRange,
        strings: Strings,
    ): String =
        strings.get(
            when (range) {
                MacroRange.MONTH -> R.string.progress_range_month
                MacroRange.TWO_MONTHS -> R.string.progress_range_two_months
                MacroRange.HALF -> R.string.progress_range_half
                MacroRange.YEAR -> R.string.progress_range_year
            },
        )

    /** A range on the picker for a screen reader, which would spell "2M": "2 months". */
    fun rangeName(
        range: MacroRange,
        strings: Strings,
    ): String =
        when (range) {
            MacroRange.MONTH -> strings.get(R.string.progress_range_month_name)
            MacroRange.YEAR -> strings.get(R.string.progress_range_year_name)
            else -> rangeSpoken(range, strings)
        }

    /**
     * In the weight's card when the range that was [picked] couldn't be read: the numbers are still the last one's, which the picker doesn't
     * say any more. "Still showing the last 2 months." Null while it does, and while the answer is on its way.
     */
    fun stillShows(
        state: MacroPageState<MacroProgressScreen>,
        picked: MacroRange,
        strings: Strings,
    ): String? {
        val shown = MacroRange.entries.find { it.days == state.screen?.range } ?: return null
        if (state.problem == null || shown == picked) return null
        return strings.get(R.string.progress_still_shows, rangeSpoken(shown, strings))
    }

    /** A range after "the last": "2 months", and "month" for one. */
    fun rangeSpoken(
        range: MacroRange,
        strings: Strings,
    ): String =
        strings.get(
            when (range) {
                MacroRange.MONTH -> R.string.progress_range_month_spoken
                MacroRange.TWO_MONTHS -> R.string.progress_range_two_months_spoken
                MacroRange.HALF -> R.string.progress_range_half_spoken
                MacroRange.YEAR -> R.string.progress_range_year_spoken
            },
        )

    /**
     * The weight's chart for a screen reader: "Weight over the last 2 months, from 84.1 to 82.3 kg". The range is the [screen]'s own, which isn't
     * the picker's until that one is answered. Null without a chart.
     */
    fun chart(
        screen: MacroProgressScreen,
        strings: Strings,
        locale: Locale,
    ): String? {
        val chart = screen.weight?.chart ?: return null
        val range = MacroRange.entries.find { it.days == screen.range } ?: return null
        return strings.get(
            R.string.progress_chart_spoken,
            rangeSpoken(range, strings),
            MacroNumbers.marked(chart.from.text, locale),
            MacroNumbers.marked(chart.to.text, locale),
            chart.to.unit,
        )
    }

    // The calories

    /** Across from "Calories": "Cut began Monday", or how far back the bars go. */
    fun calories(
        card: MacroCaloriesCard,
        strings: Strings,
        patterns: DayPatterns,
        words: Locale,
    ): String {
        val began = card.began ?: return strings.get(R.string.progress_four_weeks)
        return when (began.kind) {
            MacroBegan.TODAY -> strings.get(R.string.progress_began_today, began.phase)
            MacroBegan.YESTERDAY -> strings.get(R.string.progress_began_yesterday, began.phase)
            MacroBegan.WEEKDAY -> strings.get(R.string.progress_began, began.phase, DayText.weekday(began.day, words))
            else -> strings.get(R.string.progress_began, began.phase, DayText.dayAndMonth(began.day, patterns, words))
        }
    }

    /** The bars for a screen reader: "Daily calories, last 4 weeks: 24 days logged in full, 2 in part". */
    fun bars(
        card: MacroCaloriesCard,
        strings: Strings,
    ): String = strings.plural(R.plurals.progress_bars_spoken, card.full, card.full, card.partial)

    /** Beside the dashed line: "Maintenance 2,540". */
    fun maintenance(
        card: MacroCaloriesCard,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.progress_maintenance, MacroNumbers.whole(card.maintenance, locale))

    /** Beside the other: "Target 2,040". Null on a day with none. */
    fun target(
        card: MacroCaloriesCard,
        strings: Strings,
        locale: Locale,
    ): String? = card.target?.let { strings.get(R.string.progress_target, MacroNumbers.whole(it, locale)) }

    // Discipline

    /** "92", or "–" with nothing planned. */
    fun discipline(
        card: MacroDisciplineCard,
        strings: Strings,
        locale: Locale,
    ): String = card.percent?.let { MacroNumbers.whole(it, locale) } ?: strings.get(R.string.shape_none)

    /** "In the zone. Right on plan.", or the note alone with nothing planned. */
    fun band(
        card: MacroDisciplineCard,
        strings: Strings,
    ): String = card.band?.let { strings.get(R.string.progress_band, it, card.note) } ?: card.note

    /** How many days are logged at all. Null before there's a day to count. */
    fun logged(
        card: MacroDisciplineCard,
        strings: Strings,
    ): String? = card.logged?.let { strings.get(R.string.progress_logged, it) }
}
