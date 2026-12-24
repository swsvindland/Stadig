package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings

/** The check-in's words that depend on what Swift sent, iOS's (CheckInView.swift). */
object CheckInText {
    /** What a rated test's menu picks: how far down the toe touch got, and how the others went. */
    fun rating(
        test: String,
        strings: Strings,
    ): String = strings.get(if (test == "toeTouch") R.string.check_in_reach else R.string.check_in_result)

    /** The benchmark's result, by [CheckInScreen.benchmarkMeasure]: "Time", "Metres" or "Floors". */
    fun measure(
        measure: String,
        strings: Strings,
    ): String =
        strings.get(
            when (measure) {
                "timeSeconds" -> R.string.check_in_time
                "floors" -> R.string.check_in_floors
                else -> R.string.check_in_metres
            },
        )

    /** "8 min". */
    fun minutes(
        minutes: Int,
        strings: Strings,
    ): String = strings.get(R.string.check_in_minutes, minutes)

    /** "32 s". */
    fun seconds(
        seconds: Int,
        strings: Strings,
    ): String = strings.get(R.string.check_in_seconds, seconds)
}
