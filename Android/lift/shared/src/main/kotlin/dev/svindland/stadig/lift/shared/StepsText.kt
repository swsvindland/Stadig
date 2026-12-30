package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.util.Locale

/** What Today's row and the Steps page say of the steps, in iOS's words (StepsLine and StepsCard in Today/TodayView.swift). */
object StepsText {
    /** "3,000 of 6,500". */
    fun soFar(
        steps: StepsView,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.steps_so_far, count(steps.today, locale), count(steps.aim, locale))

    /** "Aim 6,500 a day". */
    fun aim(
        steps: StepsView,
        strings: Strings,
        locale: Locale,
    ): String = strings.get(R.string.steps_aim, count(steps.aim, locale))

    /** "3,500 to go", or that the day's aim is reached. */
    fun left(
        steps: StepsView,
        strings: Strings,
        locale: Locale,
    ): String =
        if (steps.isReached) {
            strings.get(R.string.steps_reached)
        } else {
            strings.get(R.string.steps_to_go, count(steps.aim - steps.today, locale))
        }

    /** How the week went against the aim, or that there are too few days of it to say. */
    fun week(
        steps: StepsView,
        strings: Strings,
        locale: Locale,
    ): String {
        val average = steps.recent?.let { count(it, locale) }
        return when {
            average == null || steps.onTrack == null -> strings.get(R.string.steps_too_few)
            steps.onTrack -> strings.get(R.string.steps_on_track, average)
            else -> strings.get(R.string.steps_short, average, count(steps.short ?: 0, locale))
        }
    }

    /** "Heading for 8,000 a day.", or null once that's the aim. */
    fun heading(
        steps: StepsView,
        strings: Strings,
        locale: Locale,
    ): String? =
        count(steps.target, locale).takeIf { steps.target > steps.aim }?.let { strings.get(R.string.steps_heading, it) }

    /** Why there's no aim yet, by Swift's word for it. */
    fun waiting(
        why: String,
        strings: Strings,
    ): String =
        strings.get(
            when (why) {
                "connect" -> R.string.steps_wait_connect
                "notAllowed" -> R.string.steps_wait_not_allowed
                else -> R.string.steps_wait_week
            },
        )

    /** What there is to do about it: to connect, or to allow them there. Null where it's only a matter of days. */
    fun way(
        why: String,
        strings: Strings,
    ): String? =
        when (why) {
            "connect" -> R.string.health_connect
            "notAllowed" -> R.string.health_manage
            else -> null
        }?.let(strings::get)

    /** "6,500", whole and as the phone's region parts the thousands. */
    fun count(
        steps: Int,
        locale: Locale,
    ): String = formatNumber(steps.toDouble(), 0, locale)
}

/** Whether the day's aim is walked. */
val StepsView.isReached: Boolean get() = today >= aim

/** How much of the day's aim is walked, 0 to 1 and on past it. */
val StepsView.share: Float get() = today.toFloat() / aim.coerceAtLeast(1)
