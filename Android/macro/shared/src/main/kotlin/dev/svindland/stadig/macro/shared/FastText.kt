package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings

/** How long something lasted and how long a fast is to be, in iOS's words. Which parts there are is Swift's. */
object FastText {
    /** "45 m", "3 h 10 m", "31 h", "2 d 4 h". */
    fun duration(
        lasted: MacroDuration,
        strings: Strings,
    ): String =
        listOfNotNull(
            lasted.days?.let { strings.get(R.string.duration_days, it) },
            lasted.hours?.let { strings.get(R.string.duration_hours, it) },
            lasted.minutes?.let { strings.get(R.string.duration_minutes, it) },
        ).reduceOrNull { said, part -> strings.get(R.string.duration_parts, said, part) }.orEmpty()

    /** "16 h", "3 days". */
    fun goal(
        goal: MacroGoal,
        strings: Strings,
    ): String =
        goal.days?.let { strings.plural(R.plurals.fast_goal_days, it, it) }
            ?: strings.get(R.string.duration_hours, goal.hours)
}
