package dev.svindland.stadig.lift.activities

import dev.svindland.stadig.lift.R

/** The mark beside an activity's name, by its id: one of our own (P49) for each symbol iOS has (`ActivityType.symbol`). */
internal fun activityMark(id: String): Int =
    when (id) {
        "running" -> R.drawable.ic_activity_running
        "cycling", "spin" -> R.drawable.ic_activity_cycling
        "swimming" -> R.drawable.ic_activity_swimming
        "rowing" -> R.drawable.ic_activity_rowing
        "walking" -> R.drawable.ic_activity_walking
        "hiking" -> R.drawable.ic_activity_hiking
        "stairs" -> R.drawable.ic_activity_stairs
        "bjj", "judo", "wrestling" -> R.drawable.ic_activity_wrestling
        "muayThai", "mma" -> R.drawable.ic_activity_kickboxing
        "boxing" -> R.drawable.ic_activity_boxing
        "yoga", "hotYoga" -> R.drawable.ic_activity_yoga
        "pilates" -> R.drawable.ic_activity_pilates
        "mobility" -> R.drawable.ic_activity_flexibility
        "hiit" -> R.drawable.ic_activity_intervals
        "climbing" -> R.drawable.ic_activity_climbing
        "teamSport" -> R.drawable.ic_activity_team
        "racquet" -> R.drawable.ic_activity_racquet
        "dance" -> R.drawable.ic_activity_dance
        "strength" -> R.drawable.ic_activity_strength
        else -> R.drawable.ic_activity_other
    }
