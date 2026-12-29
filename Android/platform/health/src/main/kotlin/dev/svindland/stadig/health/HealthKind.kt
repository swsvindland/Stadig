package dev.svindland.stadig.health

import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.BodyFatRecord
import androidx.health.connect.client.records.DistanceRecord
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.HeartRateRecord
import androidx.health.connect.client.records.HeartRateVariabilityRmssdRecord
import androidx.health.connect.client.records.RestingHeartRateRecord
import androidx.health.connect.client.records.SleepSessionRecord
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.records.Vo2MaxRecord
import androidx.health.connect.client.records.WeightRecord

/**
 * What the apps ask Health Connect for, by the name Swift has for it ([key]) and the permission it takes, in the order Swift lists them.
 * Each is a line on the sheet that asks, and one more for Play to say yes to, so a kind is here only if something uses it. None of them
 * reaches what's older than thirty days before the person first allowed one: that would be a permission of its own.
 */
enum class HealthKind(
    val key: String,
    val permission: String,
    /** Put there by the app, not read. */
    val isSaved: Boolean = false,
) {
    WEIGHT("weight", HealthPermission.getReadPermission(WeightRecord::class)),
    BODY_FAT("bodyFat", HealthPermission.getReadPermission(BodyFatRecord::class)),
    SLEEP("sleep", HealthPermission.getReadPermission(SleepSessionRecord::class)),
    HRV("hrv", HealthPermission.getReadPermission(HeartRateVariabilityRmssdRecord::class)),
    RESTING_HEART_RATE("restingHeartRate", HealthPermission.getReadPermission(RestingHeartRateRecord::class)),
    VO2_MAX("vo2Max", HealthPermission.getReadPermission(Vo2MaxRecord::class)),
    STEPS("steps", HealthPermission.getReadPermission(StepsRecord::class)),
    WORKOUTS("workouts", HealthPermission.getReadPermission(ExerciseSessionRecord::class)),
    HEART_RATE("heartRate", HealthPermission.getReadPermission(HeartRateRecord::class)),
    DISTANCE("distance", HealthPermission.getReadPermission(DistanceRecord::class)),
    SAVE_WORKOUTS("saveWorkouts", HealthPermission.getWritePermission(ExerciseSessionRecord::class), isSaved = true),
    SAVE_BODY_FAT("saveBodyFat", HealthPermission.getWritePermission(BodyFatRecord::class), isSaved = true),
}
