package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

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

    /** iOS's `.number` writes six decimals at most. */
    private const val VALUE_DIGITS = 6

    /** The benchmark's metres or floors, as iOS's `.number` has them: "5,400.5"; nothing for none. */
    fun value(
        value: Double?,
        locale: Locale,
    ): String = value?.let { formatNumber(it, VALUE_DIGITS, locale) }.orEmpty()

    /** The same in a field that's being typed in, "5400.5": a mark between the thousands would be in the way of the next digit. */
    fun typing(
        value: Double?,
        locale: Locale,
    ): String = value?.let { numberFormat(locale, VALUE_DIGITS, grouped = false).format(it) }.orEmpty()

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
