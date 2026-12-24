package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings

/** The activity sheet's words that depend on what Swift sent, iOS's (ActivityViews.swift's ActivityLogSheet). */
object ActivityText {
    /** Under the title, what logging it does: "Counts against the same recovery budget as lifting, and toward Endurance." */
    fun counts(
        credits: List<String>,
        strings: Strings,
    ): String {
        if (credits.isEmpty()) return strings.get(R.string.activity_counts)
        val toward = credits.reduce { all, next -> strings.get(R.string.activity_counts_and, all, next) }
        return strings.get(R.string.activity_counts_toward, toward)
    }

    /** "60 minutes". */
    fun minutes(
        minutes: Int,
        strings: Strings,
    ): String = strings.plural(R.plurals.activity_minutes, minutes, minutes)

    /** The word beside the effort's number, by [ActivityScreen.effort]. */
    fun effort(
        effort: String,
        strings: Strings,
    ): String =
        strings.get(
            when (effort) {
                "easy" -> R.string.activity_effort_easy
                "moderate" -> R.string.activity_effort_moderate
                "hard" -> R.string.activity_effort_hard
                else -> R.string.activity_effort_all_out
            },
        )

    /** The effort to a screen reader: "8 of 10". */
    fun effortSpoken(
        intensity: Int,
        strings: Strings,
    ): String = strings.get(R.string.activity_effort_spoken, intensity)

    /** "5 sparring rounds". */
    fun rounds(
        rounds: Int,
        strings: Strings,
    ): String = strings.plural(R.plurals.activity_rounds, rounds, rounds)

    /** A choice of "Gassed after": "Round 3", or "Never". */
    fun gassed(
        round: Int?,
        strings: Strings,
    ): String =
        if (round ==
            null
        ) {
            strings.get(R.string.activity_gassed_never)
        } else {
            strings.get(R.string.activity_gassed_round, round)
        }
}
