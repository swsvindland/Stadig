package dev.svindland.stadig.health

import android.content.Intent
import androidx.activity.result.contract.ActivityResultContract
import java.time.LocalDate

/**
 * Health Connect as the apps see it. It hands over what's there as it's there, every stage, every type and every source by its name, and
 * it's Swift that says what counts. Nothing of the library comes out of it, so a test or a debug build can put another in its place.
 *
 * It throws nothing. What waits for Health Connect does so off the caller's thread.
 *
 * All of it is somebody's health, so none of it goes to a log or a crash's message: the types that hold a value say only their own name.
 */
interface HealthGateway {
    /** Null when that couldn't be told, which isn't the same as a phone that can't have it. */
    suspend fun availability(): HealthAvailability?

    /** What the person allows, or null when that couldn't be told, which isn't the same as nothing. */
    suspend fun granted(): Set<HealthKind>?

    /** What to launch [sheet] with to be asked for [kinds]. */
    fun permissions(kinds: Set<HealthKind>): Set<String>

    /**
     * Health Connect's own sheet. It answers at once with nothing where the person has cancelled it twice, and [manage] is the way then.
     * What it answers with isn't all that's allowed: [granted] says that.
     */
    fun sheet(): ActivityResultContract<Set<String>, Set<String>>

    /** Reads what [plan] says, as far as it's allowed. */
    suspend fun read(plan: HealthPlan): HealthReading

    /**
     * Does [writes] in their order, and stops at one that has to wait, since a later one can be about the same record. Many of them take a
     * while, and the person can say no meanwhile: before each call to Health Connect it asks [mayGo] of the kind that's next, and leaves out
     * what may not, which is neither done nor refused then.
     */
    suspend fun write(
        writes: List<HealthWrite>,
        mayGo: (HealthWrite.Kind) -> Boolean = { true },
    ): HealthWritten

    /** Where the person chooses what the app may use, best first: a phone can keep the first to itself, so the first one that opens is it. */
    fun manage(): List<Intent>

    /** Health Connect's page in the Play Store, for a phone that hasn't got it or has one that's too old. A phone may have no Play Store. */
    fun install(): Intent
}

enum class HealthAvailability(
    val key: String,
) {
    AVAILABLE("available"),

    /** Not installed, or too old. Only up to Android 13, where it's an app of its own. */
    MISSING("missing"),

    /** This phone can't have it, or not in this profile. */
    UNAVAILABLE("unavailable"),
}

/** What to read. What has no time isn't read, and what isn't allowed isn't either, whatever this says. */
data class HealthPlan(
    /** The newest one of each, whenever it was: weight, body fat, VO₂ max and resting heart rate can be here. */
    val newest: Set<HealthKind>,
    val sleepFromMillis: Long?,
    /** Heart rate variability's, and the resting heart rate's a day. */
    val daysFromMillis: Long?,
    val workoutsFromMillis: Long?,
    val stepsFrom: LocalDate?,
    /** Ids of workouts that are known already: they're handed over without a heart rate and a distance, which cost a question each. */
    val known: Set<String>,
) {
    internal val kinds: Set<HealthKind>
        get() =
            buildSet {
                addAll(newest)
                if (sleepFromMillis != null) add(HealthKind.SLEEP)
                if (daysFromMillis != null) addAll(listOf(HealthKind.HRV, HealthKind.RESTING_HEART_RATE))
                if (stepsFrom != null) add(HealthKind.STEPS)
                if (workoutsFromMillis != null) addAll(OF_WORKOUTS)
            }

    override fun toString() = "HealthPlan"

    private companion object {
        val OF_WORKOUTS = listOf(HealthKind.WORKOUTS, HealthKind.HEART_RATE, HealthKind.DISTANCE)
    }
}

data class HealthReading(
    /** What couldn't be read. What it gave before still stands: this isn't news about the person. */
    val failed: Set<HealthKind> = emptySet(),
    /**
     * The kinds that were cut short, and from what moment on each of them is whole. None of a record that started before it is here, a night's
     * stages among it, so what's known from then still stands: it's neither news nor gone. One that's in [failed] isn't here.
     */
    val wholeFromMillis: Map<HealthKind, Long> = emptyMap(),
    val weight: HealthSample? = null,
    val bodyFat: HealthSample? = null,
    val vo2Max: HealthSample? = null,
    val restingHeartRate: HealthSample? = null,
    val sleep: List<HealthSleep> = emptyList(),
    val hrv: List<HealthSample> = emptyList(),
    /** One a day, at the day's start on this phone: the average of what the day has. */
    val restingDays: List<HealthSample> = emptyList(),
    /** The days that have any, each source's counted once. */
    val steps: List<HealthSteps> = emptyList(),
    /**
     * The newest first. New ones beyond a hundred, and all that come after two whose totals couldn't be read, aren't here, and [wholeFromMillis]
     * doesn't say so: one that's absent is never one that's gone.
     */
    val workouts: List<HealthWorkout> = emptyList(),
) {
    override fun toString() = "HealthReading"
}

/** A weight in kilograms, a share of fat in percent, a VO₂ max in ml/kg/min, a variability in milliseconds or a rate a minute. */
data class HealthSample(
    val atMillis: Long,
    val value: Double,
) {
    override fun toString() = "HealthSample"
}

data class HealthSleep(
    val fromMillis: Long,
    val toMillis: Long,
    /** The library's name for it, or [WHOLE] for a night that has no stages. */
    val stage: String,
) {
    override fun toString() = "HealthSleep"

    companion object {
        const val WHOLE = "whole"
    }
}

data class HealthSteps(
    val day: LocalDate,
    val count: Long,
) {
    override fun toString() = "HealthSteps"
}

data class HealthWorkout(
    val id: String,
    /** The library's name for it, or [WorkoutTypes.UNKNOWN] for one that's newer than the library. */
    val type: String,
    val fromMillis: Long,
    val toMillis: Long,
    val pauses: List<HealthSpan>,
    val averageHeartRate: Double?,
    val meters: Double?,
    /** Who saved it. */
    val source: String,
    /** What the phone calls that app, if it says. */
    val app: String?,
) {
    override fun toString() = "HealthWorkout"
}

data class HealthSpan(
    val fromMillis: Long,
    val toMillis: Long,
) {
    override fun toString() = "HealthSpan"
}

/** One thing to save or delete. The same [id] is the same record: a higher [version] takes the place of what's there. */
data class HealthWrite(
    /** Which one it is, for [HealthWritten]. */
    val number: Int,
    val kind: Kind,
    val id: String,
    val version: Long,
    /** A deletion has no times, and a share of fat only the first. */
    val fromMillis: Long? = null,
    val toMillis: Long? = null,
    val fromOffsetSeconds: Int? = null,
    val toOffsetSeconds: Int? = null,
    val title: String? = null,
    val percent: Double? = null,
) {
    override fun toString() = "HealthWrite($number, $kind)"

    enum class Kind(
        val key: String,
        /** Puts something there, for which there has to be room. */
        val saves: Boolean,
    ) {
        SAVE_SESSION("saveSession", saves = true),
        DELETE_SESSION("deleteSession", saves = false),
        SAVE_BODY_FAT("saveBodyFat", saves = true),
        DELETE_BODY_FAT("deleteBodyFat", saves = false),
    }
}

/** What became of the writes, by their numbers. One that's in none of these wasn't sent, or not by itself, and is to be tried again. */
data class HealthWritten(
    val done: List<Int>,
    /** Not a record Health Connect takes, however often it's tried. */
    val refused: List<Int>,
    /**
     * Each was sent by itself and isn't in, though something else got in in the same round, and for a save another save: that's neither
     * Health Connect being away nor the phone being full.
     */
    val failed: List<Int> = emptyList(),
    /** Each was sent by itself and isn't in, and nor is anything that says it could have been, so it can be Health Connect's doing. */
    val putOff: List<Int> = emptyList(),
    /** Whether it stopped at one that isn't allowed, which a look finds out about. */
    val isNotAllowed: Boolean = false,
)
