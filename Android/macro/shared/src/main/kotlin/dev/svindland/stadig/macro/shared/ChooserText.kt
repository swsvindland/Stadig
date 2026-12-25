package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/**
 * What's said about choosing a phase over what's recommended, in iOS's words (PlanView.swift's `PhaseChooser`, MiniCutLength.swift).
 * Which phases and lengths there are is Swift's.
 */
object ChooserText {
    /** What a phase is, under its name. [kind] is a [MacroPhaseKind.id]; null for one these words don't have. */
    fun explanation(
        kind: String,
        strings: Strings,
    ): String? =
        when (kind) {
            "cut" -> R.string.chooser_cut
            "miniCut" -> R.string.chooser_mini_cut
            "maintenance" -> R.string.chooser_maintenance
            "dietBreak" -> R.string.chooser_diet_break
            "reverseDiet" -> R.string.chooser_reverse_diet
            "recomp" -> R.string.chooser_recomp
            "leanBulk" -> R.string.chooser_lean_bulk
            else -> null
        }?.let { strings.get(it) }

    /** Under "Choose a phase": what comes of the person's targets, which a plan's take over from when they're their own. */
    fun detail(
        screen: MacroChooserScreen,
        strings: Strings,
    ): String = strings.get(if (screen.own) R.string.chooser_detail_own else R.string.chooser_detail)

    /** "From today to Fri, Jan 1.", or for the trip, "From today to Thu, Dec 24, the day before your trip." */
    fun dates(
        length: MacroCutLength,
        strings: Strings,
        patterns: DayPatterns,
        words: Locale,
    ): String =
        strings.get(
            if (length.trip) R.string.chooser_dates_trip else R.string.chooser_dates,
            DayText.weekdayAndDay(length.end, patterns, words),
        )
}
