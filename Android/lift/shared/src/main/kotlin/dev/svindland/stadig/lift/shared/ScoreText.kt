package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.time.LocalDate
import java.time.format.TextStyle
import java.util.Locale

/**
 * How a score stands and how far it has moved, in iOS's words (`ScoreChange` in SystemCore's ScoreHistory.swift, and `TrendWord`). Today's
 * card, Progress and Your shape all say it so.
 */
object ScoreText {
    /** "57", or "–" before there's enough to go on. */
    fun score(
        score: Int?,
        strings: Strings,
    ): String = score?.let { strings.get(R.string.today_number, it) } ?: strings.get(R.string.score_none)

    /** The same to a screen reader, after the score's name, and how far it has moved: "57, up 12 this year". */
    fun spoken(
        score: Int?,
        change: ScoreChangeView?,
        strings: Strings,
        locale: Locale,
    ): String {
        val said = strings.get(R.string.today_number, score ?: return strings.get(R.string.score_none_spoken))
        if (change == null) return said
        return strings.get(R.string.onboarding_names_comma, said, changeSpoken(change, strings, locale))
    }

    /** The same with its name, for a card of several that's one button: "Endurance: 57, up 12 this year". */
    fun named(
        label: String,
        score: Int?,
        change: ScoreChangeView?,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.score_named, label, spoken(score, change, strings, locale))

    /** All of them in turn: "Endurance: 57, up 12 this year. Agility: 65". */
    fun together(
        named: List<String>,
        strings: Strings,
    ): String = named.reduceOrNull { all, next -> strings.get(R.string.shape_row_spoken, all, next) }.orEmpty()

    /** Where a score is heading, in a word; null until there's enough to say. */
    fun trend(
        trend: String,
        strings: Strings,
    ): String? =
        when (trend) {
            "ahead" -> strings.get(R.string.score_trend_rising)
            "onPace" -> strings.get(R.string.score_trend_on_pace)
            "stalled" -> strings.get(R.string.score_trend_steady)
            "regressing" -> strings.get(R.string.score_trend_slipping)
            else -> null
        }

    /** The same alone in a chip: "Rising". */
    fun trendChip(
        trend: String,
        strings: Strings,
        locale: Locale,
    ): String? = trend(trend, strings)?.replaceFirstChar { it.titlecase(locale) }

    /** A change beside its score: "+2", "−1" or "steady". */
    fun change(
        change: ScoreChangeView,
        strings: Strings,
    ): String =
        when {
            change.points > 0 -> strings.get(R.string.score_up, change.points)
            change.points < 0 -> strings.get(R.string.score_down, -change.points)
            else -> strings.get(R.string.score_steady)
        }

    /** The chip beside a large score, with how long it took: "+2 this month", "Steady since August". */
    fun chip(
        change: ScoreChangeView,
        strings: Strings,
        locale: Locale,
    ): String {
        val period = period(change, strings, locale)
        return if (change.points == 0) {
            strings.get(R.string.score_chip_steady, period)
        } else {
            strings.get(R.string.score_chip, change(change, strings), period)
        }
    }

    /** Either of them to a screen reader: "up 2 this month", "down 1 since August", "steady this month". */
    fun changeSpoken(
        change: ScoreChangeView,
        strings: Strings,
        locale: Locale,
    ): String {
        val period = period(change, strings, locale)
        return when {
            change.points > 0 -> strings.get(R.string.score_up_spoken, change.points, period)
            change.points < 0 -> strings.get(R.string.score_down_spoken, -change.points, period)
            else -> strings.get(R.string.score_steady_spoken, period)
        }
    }

    /** When the figure behind Your shape is from: "August", and "August 2025" from a year back. */
    fun month(
        earlier: EarlierView,
        locale: Locale,
    ): String = earlier.since?.let { month(it, earlier.withYear, locale) }.orEmpty()

    private fun period(
        change: ScoreChangeView,
        strings: Strings,
        locale: Locale,
    ): String {
        val since = change.since
        return when {
            change.period == "thisMonth" -> strings.get(R.string.score_this_month)
            change.period == "thisYear" -> strings.get(R.string.score_this_year)
            since != null -> strings.get(R.string.score_since, month(since, change.withYear, locale))
            else -> strings.get(R.string.score_since_check_in)
        }
    }

    /** The month by itself, which some languages write another way than in a date. */
    private fun month(
        firstDay: String,
        withYear: Boolean,
        locale: Locale,
    ): String {
        val day = LocalDate.parse(firstDay)
        val name = day.month.getDisplayName(TextStyle.FULL_STANDALONE, locale)
        return if (withYear) "$name ${day.year}" else name
    }
}
