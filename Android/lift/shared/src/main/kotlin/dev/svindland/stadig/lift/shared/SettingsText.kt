package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.time.DayOfWeek
import java.time.format.TextStyle
import java.util.Locale

/** What Settings' rows say is set, assembled from the facts Swift answers, in iOS's words (SettingsView.swift). */
object SettingsText {
    /** "Stronger, leaner · 4 days · 60 min". Swift's labels are English, and so is making them lower case. */
    fun profile(
        facts: ProfileFactsView,
        strings: Strings,
    ): String {
        val goals =
            facts.goals
                .mapIndexed { index, goal -> if (index == 0) goal else goal.lowercase(Locale.ENGLISH) }
                .joinToString(", ")
                .ifEmpty { strings.get(R.string.settings_no_goals) }
        val days = strings.plural(R.plurals.settings_days, facts.daysPerWeek, facts.daysPerWeek)
        return strings.get(R.string.settings_profile_line, goals, days, facts.minutes)
    }

    /** "BJJ Tue, Thu · Yoga Sat", or that there's none, and what brings some in where the phone [canHaveHealth] Connect. */
    fun outside(
        facts: ProfileFactsView,
        strings: Strings,
        locale: Locale,
        canHaveHealth: Boolean,
    ): String =
        facts.outside
            .joinToString(" · ") { activity ->
                val days =
                    activity.weekdays.joinToString(
                        ", ",
                    ) { DayOfWeek.of(it).getDisplayName(TextStyle.SHORT, locale) }
                "${activity.activity} $days".trim()
            }.ifEmpty {
                strings.get(
                    if (canHaveHealth) R.string.settings_outside_none_health else R.string.settings_outside_none,
                )
            }

    /** "Home gym · 9 kinds of equipment · plates in kg". */
    fun gym(
        facts: GymFactsView,
        strings: Strings,
    ): String {
        val equipment = strings.plural(R.plurals.settings_equipment, facts.equipment, facts.equipment)
        return strings.get(R.string.settings_gym_line, facts.name, equipment, facts.unit)
    }

    /** "Shoulders, Back", or "None". [areas] are labels. */
    fun focus(
        areas: List<String>,
        strings: Strings,
    ): String = areas.joinToString(", ").ifEmpty { strings.get(R.string.settings_focus_none) }

    /** Over the areas: "1 of 2". */
    fun picked(
        screen: SettingsScreen,
        strings: Strings,
    ): String = strings.get(R.string.settings_focus_picked, screen.focus.size, screen.focusLimit)
}
