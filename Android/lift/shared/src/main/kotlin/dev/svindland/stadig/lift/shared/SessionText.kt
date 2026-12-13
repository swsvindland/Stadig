package dev.svindland.stadig.lift.shared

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

/** The few words the phone's rating buttons have room for ("0–2 left"); a miss has no shorter one than "Fell short". */
fun Rating.shortDetailRes(): Int =
    when (this) {
        Rating.Easy -> R.string.rating_easy_short
        Rating.JustRight -> R.string.rating_just_right_short
        Rating.Missed -> R.string.rating_missed_detail
    }

/** The string resource that says a problem in the person's words. */
fun SessionProblem.messageRes(): Int =
    when (this) {
        SessionProblem.CouldNotStart -> R.string.error_could_not_start
        SessionProblem.CouldNotLog -> R.string.error_could_not_log
    }
