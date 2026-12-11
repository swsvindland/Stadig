package dev.svindland.stadig.lift.shared

import java.text.NumberFormat
import java.util.Locale

/**
 * A load as the person reads it: the locale's digits and separator, at most one decimal place ("62.5", "20").
 * Presentation only: the number is Swift's.
 */
fun formatLoad(
    kg: Double,
    locale: Locale,
): String =
    NumberFormat
        .getNumberInstance(locale)
        .apply {
            minimumFractionDigits = 0
            maximumFractionDigits = 1
        }.format(kg)

/** The string resource that names a rating, for both Stadig Lift screens. */
fun Rating.labelRes(): Int =
    when (this) {
        Rating.Easy -> R.string.rating_easy
        Rating.JustRight -> R.string.rating_just_right
        Rating.Missed -> R.string.rating_missed
    }

/** The string resource that says how that rating felt ("0–2 reps left"). */
fun Rating.detailRes(): Int =
    when (this) {
        Rating.Easy -> R.string.rating_easy_detail
        Rating.JustRight -> R.string.rating_just_right_detail
        Rating.Missed -> R.string.rating_missed_detail
    }

/** The string resource that says a problem in the person's words. */
fun SessionProblem.messageRes(): Int =
    when (this) {
        SessionProblem.CouldNotStart -> R.string.error_could_not_start
        SessionProblem.CouldNotLog -> R.string.error_could_not_log
    }
