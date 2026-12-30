package dev.svindland.stadig.health

import org.junit.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull

class HealthKindTest {
    /** Every one of these is a line on the sheet, and one Play has to agree to. */
    @Test
    fun theseAndNoOthersAreAskedFor() {
        assertEquals(
            listOf(
                "weight" to "android.permission.health.READ_WEIGHT",
                "bodyFat" to "android.permission.health.READ_BODY_FAT",
                "sleep" to "android.permission.health.READ_SLEEP",
                "hrv" to "android.permission.health.READ_HEART_RATE_VARIABILITY",
                "restingHeartRate" to "android.permission.health.READ_RESTING_HEART_RATE",
                "vo2Max" to "android.permission.health.READ_VO2_MAX",
                "steps" to "android.permission.health.READ_STEPS",
                "workouts" to "android.permission.health.READ_EXERCISE",
                "heartRate" to "android.permission.health.READ_HEART_RATE",
                "distance" to "android.permission.health.READ_DISTANCE",
                "saveWorkouts" to "android.permission.health.WRITE_EXERCISE",
                "saveBodyFat" to "android.permission.health.WRITE_BODY_FAT",
            ),
            HealthKind.entries.map { it.key to it.permission },
        )
    }

    /** A line in a log, or a crash's message, may have one of these in it by mistake. */
    @Test
    fun whatHoldsAValueDoesntSayIt() {
        val reading =
            HealthReading(
                wholeFromMillis = mapOf(HealthKind.SLEEP to 1_111),
                weight = HealthSample(1_111, 1_111.0),
                sleep = listOf(HealthSleep(1_111, 1_111, "x1111")),
                steps = listOf(HealthSteps(java.time.LocalDate.of(1111, 1, 1), 1_111)),
                workouts =
                    listOf(
                        HealthWorkout(
                            "x1111",
                            "x1111",
                            1_111,
                            1_111,
                            listOf(HealthSpan(1_111, 1_111)),
                            1_111.0,
                            1_111.0,
                            "x1111",
                            "x1111",
                        ),
                    ),
            )
        val said =
            "$reading ${reading.weight} ${reading.sleep} ${reading.steps} ${reading.workouts}" +
                HealthWrite(
                    1,
                    HealthWrite.Kind.SAVE_SESSION,
                    "x1111",
                    1_111,
                    1_111,
                    1_111,
                    1_111,
                    1_111,
                    "x1111",
                    1_111.0,
                ) +
                HealthSpan(1_111, 1_111) + HealthPlan(emptySet(), 1_111, 1_111, 1_111, null, setOf("x1111"))
        assertFalse("1111" in said, "It says a value")
    }

    @Test
    fun theLibrarysThreeAnswers() {
        assertEquals(HealthAvailability.UNAVAILABLE, HealthConnectGateway.availabilityOf(1))
        assertEquals(HealthAvailability.MISSING, HealthConnectGateway.availabilityOf(2))
        assertEquals(HealthAvailability.AVAILABLE, HealthConnectGateway.availabilityOf(3))
    }

    /** Not that the phone can't have it, which would take Health out of the app. */
    @Test
    fun aLookThatThrowsSaysNothing() {
        assertNull(HealthConnectGateway.availability { throw IllegalStateException() })
        assertEquals(HealthAvailability.UNAVAILABLE, HealthConnectGateway.availability { 1 })
    }
}
