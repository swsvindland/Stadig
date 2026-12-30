package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.time.LocalDate
import java.util.Locale

/**
 * What Your shape says, in iOS's words (YourShape.swift, and `ScoreChange` in SystemCore's ScoreHistory.swift). The scores and the changes are
 * Swift's. `words` is the text's locale (`textLocale()`), for months.
 */
object ShapeText {
    /** Under its name where the figure is small: "Vitality 92 · Discipline 28", or what it is before there's a score. */
    fun line(
        row: MacroShapeRow,
        strings: Strings,
    ): String =
        row.known
            .map { strings.get(R.string.shape_known, it.label, it.score) }
            .reduceOrNull { all, next -> strings.get(R.string.shape_beside, all, next) }
            ?: strings.get(R.string.shape_empty)

    /** The same card for a screen reader: "Your shape. Vitality 92 · Discipline 28". */
    fun rowSpoken(
        row: MacroShapeRow,
        strings: Strings,
    ): String = strings.get(R.string.shape_row_spoken, line(row, strings))

    /** Over the figure: "2 scores from your food. Stadig Lift measures the rest." */
    fun summary(
        screen: MacroShapeScreen,
        strings: Strings,
    ): String =
        when (val known = screen.known) {
            null -> strings.get(R.string.shape_whole)
            1 -> strings.get(R.string.shape_one_score)
            else -> strings.plural(R.plurals.shape_scores, known, known)
        }

    /** "57", or "–" before it's measured. */
    fun score(
        score: Int?,
        strings: Strings,
    ): String = score?.let { strings.get(R.string.shape_score, it) } ?: strings.get(R.string.shape_none)

    /** Which app measures it, in a word: "Macro". */
    fun app(
        app: String,
        strings: Strings,
    ): String = strings.get(if (app == MacroStatApps.MACRO) R.string.shape_macro else R.string.shape_lift)

    /** The same for a screen reader: "Measured by Stadig Macro". */
    fun appSpoken(
        app: String,
        strings: Strings,
    ): String = strings.get(if (app == MacroStatApps.MACRO) R.string.shape_macro_spoken else R.string.shape_lift_spoken)

    /** Under a score's name: what it's made of, or that Stadig Lift measures it. */
    fun says(
        line: MacroShapeLine,
        strings: Strings,
    ): String = if (line.lifts) strings.get(R.string.shape_lifts) else line.says

    /**
     * A score's whole row for a screen reader, in the order VoiceOver has it: "92, Vitality, Measured by Stadig Macro, Logged 96% of days, up
     * 2 this month". One that isn't measured has a dash there for its number, and here the words the figure has for it. One that Stadig Lift
     * would measure says so once: iOS says it twice, for its chip and for its line.
     */
    fun lineSpoken(
        line: MacroShapeLine,
        strings: Strings,
        words: Locale,
    ): String {
        val score = line.score
        return listOfNotNull(
            score?.let { strings.get(R.string.shape_score, it) },
            if (score == null) strings.get(R.string.shape_not_measured, line.label) else line.label,
            if (line.lifts) null else appSpoken(line.app, strings),
            says(line, strings),
            line.change?.let { changeSpoken(it, strings, words) },
        ).joinToString()
    }

    /** A change beside its score: "+2", "−1" or "steady". */
    fun change(
        change: MacroScoreChange,
        strings: Strings,
    ): String =
        when {
            change.points > 0 -> strings.get(R.string.shape_up, change.points)
            change.points < 0 -> strings.get(R.string.shape_down, -change.points)
            else -> strings.get(R.string.shape_steady)
        }

    /** The same for a screen reader: "up 2 this month", "down 1 since August", "steady this month". */
    fun changeSpoken(
        change: MacroScoreChange,
        strings: Strings,
        words: Locale,
    ): String {
        val period =
            change.since?.let { strings.get(R.string.shape_since, month(it, strings, words)) }
                ?: strings.get(R.string.shape_this_month)
        return when {
            change.points > 0 -> strings.get(R.string.shape_up_spoken, change.points, period)
            change.points < 0 -> strings.get(R.string.shape_down_spoken, -change.points, period)
            else -> strings.get(R.string.shape_steady_spoken, period)
        }
    }

    /** When the outline is from: "August", and "August 2025" from a year back. */
    fun month(
        since: MacroSince,
        strings: Strings,
        words: Locale,
    ): String {
        val name = DayText.month(since.month, words)
        return if (since.withYear) {
            strings.get(R.string.shape_month_and_year, name, LocalDate.parse(since.month).year)
        } else {
            name
        }
    }
}
