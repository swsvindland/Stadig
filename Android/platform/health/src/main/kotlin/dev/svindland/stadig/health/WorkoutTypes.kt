package dev.svindland.stadig.health

import androidx.health.connect.client.records.ExerciseSessionRecord as Session
import androidx.health.connect.client.records.SleepSessionRecord as Sleep

/**
 * The library's numbers by the names of its constants, which are what Swift's table goes by. A test holds this to the library's own list,
 * so an update that brings a type doesn't go by unseen.
 */
object WorkoutTypes {
    /** A type that a newer Health Connect has and this library doesn't. */
    const val UNKNOWN = "unknown"

    fun name(type: Int): String =
        when (type) {
            Session.EXERCISE_TYPE_OTHER_WORKOUT -> "other_workout"
            Session.EXERCISE_TYPE_BADMINTON -> "badminton"
            Session.EXERCISE_TYPE_BASEBALL -> "baseball"
            Session.EXERCISE_TYPE_BASKETBALL -> "basketball"
            Session.EXERCISE_TYPE_BIKING -> "biking"
            Session.EXERCISE_TYPE_BIKING_STATIONARY -> "biking_stationary"
            Session.EXERCISE_TYPE_BOOT_CAMP -> "boot_camp"
            Session.EXERCISE_TYPE_BOXING -> "boxing"
            Session.EXERCISE_TYPE_CALISTHENICS -> "calisthenics"
            Session.EXERCISE_TYPE_CRICKET -> "cricket"
            Session.EXERCISE_TYPE_DANCING -> "dancing"
            Session.EXERCISE_TYPE_ELLIPTICAL -> "elliptical"
            Session.EXERCISE_TYPE_EXERCISE_CLASS -> "exercise_class"
            Session.EXERCISE_TYPE_FENCING -> "fencing"
            Session.EXERCISE_TYPE_FOOTBALL_AMERICAN -> "football_american"
            Session.EXERCISE_TYPE_FOOTBALL_AUSTRALIAN -> "football_australian"
            Session.EXERCISE_TYPE_FRISBEE_DISC -> "frisbee_disc"
            Session.EXERCISE_TYPE_GOLF -> "golf"
            Session.EXERCISE_TYPE_GUIDED_BREATHING -> "guided_breathing"
            Session.EXERCISE_TYPE_GYMNASTICS -> "gymnastics"
            Session.EXERCISE_TYPE_HANDBALL -> "handball"
            Session.EXERCISE_TYPE_HIGH_INTENSITY_INTERVAL_TRAINING -> "high_intensity_interval_training"
            Session.EXERCISE_TYPE_HIKING -> "hiking"
            Session.EXERCISE_TYPE_ICE_HOCKEY -> "ice_hockey"
            Session.EXERCISE_TYPE_ICE_SKATING -> "ice_skating"
            Session.EXERCISE_TYPE_MARTIAL_ARTS -> "martial_arts"
            Session.EXERCISE_TYPE_PADDLING -> "paddling"
            Session.EXERCISE_TYPE_PARAGLIDING -> "paragliding"
            Session.EXERCISE_TYPE_PILATES -> "pilates"
            Session.EXERCISE_TYPE_RACQUETBALL -> "racquetball"
            Session.EXERCISE_TYPE_ROCK_CLIMBING -> "rock_climbing"
            Session.EXERCISE_TYPE_ROLLER_HOCKEY -> "roller_hockey"
            Session.EXERCISE_TYPE_ROWING -> "rowing"
            Session.EXERCISE_TYPE_ROWING_MACHINE -> "rowing_machine"
            Session.EXERCISE_TYPE_RUGBY -> "rugby"
            Session.EXERCISE_TYPE_RUNNING -> "running"
            Session.EXERCISE_TYPE_RUNNING_TREADMILL -> "running_treadmill"
            Session.EXERCISE_TYPE_SAILING -> "sailing"
            Session.EXERCISE_TYPE_SCUBA_DIVING -> "scuba_diving"
            Session.EXERCISE_TYPE_SKATING -> "skating"
            Session.EXERCISE_TYPE_SKIING -> "skiing"
            Session.EXERCISE_TYPE_SNOWBOARDING -> "snowboarding"
            Session.EXERCISE_TYPE_SNOWSHOEING -> "snowshoeing"
            Session.EXERCISE_TYPE_SOCCER -> "soccer"
            Session.EXERCISE_TYPE_SOFTBALL -> "softball"
            Session.EXERCISE_TYPE_SQUASH -> "squash"
            Session.EXERCISE_TYPE_STAIR_CLIMBING -> "stair_climbing"
            Session.EXERCISE_TYPE_STAIR_CLIMBING_MACHINE -> "stair_climbing_machine"
            Session.EXERCISE_TYPE_STRENGTH_TRAINING -> "strength_training"
            Session.EXERCISE_TYPE_STRETCHING -> "stretching"
            Session.EXERCISE_TYPE_SURFING -> "surfing"
            Session.EXERCISE_TYPE_SWIMMING_OPEN_WATER -> "swimming_open_water"
            Session.EXERCISE_TYPE_SWIMMING_POOL -> "swimming_pool"
            Session.EXERCISE_TYPE_TABLE_TENNIS -> "table_tennis"
            Session.EXERCISE_TYPE_TENNIS -> "tennis"
            Session.EXERCISE_TYPE_VOLLEYBALL -> "volleyball"
            Session.EXERCISE_TYPE_WALKING -> "walking"
            Session.EXERCISE_TYPE_WATER_POLO -> "water_polo"
            Session.EXERCISE_TYPE_WEIGHTLIFTING -> "weightlifting"
            Session.EXERCISE_TYPE_WHEELCHAIR -> "wheelchair"
            Session.EXERCISE_TYPE_YOGA -> "yoga"
            else -> UNKNOWN
        }
}

/** A night's stages, named the same way. */
internal object SleepStages {
    fun name(stage: Int): String =
        when (stage) {
            Sleep.STAGE_TYPE_AWAKE -> "awake"
            Sleep.STAGE_TYPE_SLEEPING -> "sleeping"
            Sleep.STAGE_TYPE_OUT_OF_BED -> "out_of_bed"
            Sleep.STAGE_TYPE_LIGHT -> "light"
            Sleep.STAGE_TYPE_DEEP -> "deep"
            Sleep.STAGE_TYPE_REM -> "rem"
            Sleep.STAGE_TYPE_AWAKE_IN_BED -> "awake_in_bed"
            else -> WorkoutTypes.UNKNOWN
        }
}
