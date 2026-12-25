package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/** What's said about the week's check-in, in iOS's words (PlanView.swift, WeekQuestions.swift). What it found is Swift's to say. */
object CheckInText {
    /** "Check-in today", "Check-in Sunday", or "Check-in Mon, Dec 28" for one further off. */
    fun next(
        next: MacroNextCheckIn,
        strings: Strings,
        patterns: DayPatterns,
        words: Locale,
    ): String =
        when (next.on) {
            MacroNextCheckIns.TODAY -> strings.get(R.string.check_in_today)
            MacroNextCheckIns.WEEK -> strings.get(R.string.check_in_on, DayText.weekday(next.day, words))
            else -> strings.get(R.string.check_in_on, DayText.weekdayAndDay(next.day, patterns, words))
        }

    /** What it does with what it finds. */
    fun does(
        next: MacroNextCheckIn,
        strings: Strings,
    ): String = strings.get(if (next.keepsYours) R.string.check_in_learns else R.string.check_in_adjusts)

    /** "The last 8", over a list that leaves out older ones. */
    fun howMany(
        screen: MacroCheckInsScreen,
        strings: Strings,
    ): String? = if (screen.more) strings.get(R.string.check_ins_last, screen.rows.size) else null

    /** An answer's chip, for a screen reader: "How hungry: A lot". */
    fun spoken(
        question: MacroWeekQuestion,
        choice: MacroChoice,
        strings: Strings,
    ): String = strings.get(R.string.check_in_answer_spoken, question.spoken, choice.label)
}
