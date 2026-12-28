package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

// What goes to and fro about Health Connect: the mirror of LiftCore's HealthContract.swift, field for field, decoded strictly with
// BridgeJson. The files named health-*.json in Android/bridge/Contract hold the two to one shape (ContractTests in Swift, ContractTest here);
// to change it, change Swift's types first, then these to match. No field has a default value: an optional is nullable, and a key left out
// reads as null.
//
// :health reads, and Swift decides: what's read goes over as it was read. All of it is somebody's health, so none of it goes to a log or a
// crash's message: what holds a value says only its own name, as :health's types do.

/** A look at how things stand with Health Connect, and what the person has just chosen about it. */
@Serializable
data class HealthRequest(
    /** "look", "asked" (Health Connect's sheet has been answered), "disconnect" or "saves". */
    val kind: String,
    /** "saves": whether sessions are saved from this phone. */
    val on: Boolean?,
    /** Whether to read now, however lately it was done: for a pull, and just after the sheet. */
    val force: Boolean,
    /** "available", "missing" or "unavailable"; null when the phone didn't say. */
    val availability: String?,
    /** The kinds that are allowed, as health-kinds.json names them; null when that couldn't be told, which isn't the same as none. */
    val granted: List<String>?,
    /** What the last answer said to keep; null when nothing has been kept yet. */
    val kept: String?,
)

@Serializable
data class HealthAnswer(
    val status: AppStatus,
    /** Null until it has once been told. */
    val link: HealthLinkView?,
    /** The person's choice, a line of Swift's own: to keep as it is before anything else is done, and to send with the next look. */
    val keep: String,
    /** What to read now; null when nothing is due or allowed. */
    val read: HealthPlan?,
)

/** How things stand, for Settings, setup and the pages that say where a number is from. */
@Serializable
data class HealthLinkView(
    /** "unavailable", "missing", "disconnected", "notAsked", "refused", "connected" or "savingOff". */
    val state: String,
    /** The switch: whether sessions are saved from this phone, where that's allowed. */
    val saves: Boolean,
    /** The kinds that would be read and aren't allowed, in their order. */
    val notAllowed: List<String>,
)

/** What to read, and from when. What's null isn't read. */
@Serializable
data class HealthPlan(
    /** Which reading this is, for [HealthReading] to say again. */
    val ticket: Int,
    /** The kinds of which only the newest is wanted. */
    val newest: List<String>,
    val sleepFromMillis: Long?,
    /** Heart rate variability's, and the resting heart rate's by the day. */
    val daysFromMillis: Long?,
    val workoutsFromMillis: Long?,
    /** A day, "2026-10-19". */
    val stepsFrom: String?,
    /** The workouts whose heart rate and distance needn't be asked for. */
    val known: List<String>,
) {
    override fun toString() = "HealthPlan"
}

/** What was read, as it was read. */
@Serializable
data class HealthReading(
    /** The plan's. */
    val ticket: Int,
    /** The kinds that couldn't be read. */
    val failed: List<String>,
    /** By kind, for one that was cut short: the moment from which on it's whole. */
    val wholeFromMillis: Map<String, Long>,
    val weight: HealthSample?,
    val bodyFat: HealthSample?,
    val vo2Max: HealthSample?,
    val restingHeartRate: HealthSample?,
    val sleep: List<HealthSleep>,
    val hrv: List<HealthSample>,
    /** One a day. */
    val restingDays: List<HealthSample>,
    val steps: List<HealthSteps>,
    /** Not all there are, where there are many new ones: one that isn't here isn't gone. */
    val workouts: List<HealthWorkout>,
) {
    override fun toString() = "HealthReading"
}

@Serializable
data class HealthSample(
    val atMillis: Long,
    val value: Double,
) {
    override fun toString() = "HealthSample"
}

/** A stretch of a night. */
@Serializable
data class HealthSleep(
    val fromMillis: Long,
    val toMillis: Long,
    /** As Health Connect's library names it, or "whole" for a night saved without stages. */
    val stage: String,
) {
    override fun toString() = "HealthSleep"
}

@Serializable
data class HealthSteps(
    /** "2026-10-19". */
    val day: String,
    val count: Long,
) {
    override fun toString() = "HealthSteps"
}

@Serializable
data class HealthWorkout(
    val id: String,
    /** As Health Connect's library names it. */
    val type: String,
    val fromMillis: Long,
    val toMillis: Long,
    val pauses: List<HealthSpan>,
    val averageHeartRate: Double?,
    val meters: Double?,
    /** The app that saved it, by its package. */
    val source: String,
    /** What the phone calls that app; null when it doesn't say. */
    val app: String?,
) {
    override fun toString() = "HealthWorkout"
}

@Serializable
data class HealthSpan(
    val fromMillis: Long,
    val toMillis: Long,
) {
    override fun toString() = "HealthSpan"
}

/** What became of the writes in the last answer, by their numbers: nothing of anything the first time, and on a return. */
@Serializable
data class HealthWritesRequest(
    /** Those that were handed to Health Connect. */
    val tried: List<Int>,
    val done: List<Int>,
    /** Not allowed, or no record it takes. The first that was tried and is in neither had to wait, and those after it weren't looked at. */
    val refused: List<Int>,
)

@Serializable
data class HealthWrites(
    /** To be done in this order. Empty when there's nothing, or before a look has told what's allowed. */
    val writes: List<HealthWrite>,
)

/** One thing to save or to delete. The same id is the same record: a higher version takes the place of what's there. */
@Serializable
data class HealthWrite(
    val number: Int,
    /** "saveSession", "deleteSession", "saveBodyFat" or "deleteBodyFat". */
    val kind: String,
    val id: String,
    /** 0 for a deletion. */
    val version: Long,
    /** A deletion has no times, and a body fat only the first. */
    val fromMillis: Long?,
    val toMillis: Long?,
    /** The zone's at each of them, which differ across a change of the clocks. */
    val fromOffsetSeconds: Int?,
    val toOffsetSeconds: Int?,
    val title: String?,
    val percent: Double?,
) {
    override fun toString() = "HealthWrite"
}

/** The steps on Today and their own page. */
@Serializable
data class StepsView(
    /** So far today. */
    val today: Int,
    /** This week's aim, a day, and the one it's on the way to. */
    val aim: Int,
    val target: Int,
    /** The last seven whole days, oldest first; none for a day nothing is known of. */
    val week: List<HealthSteps>,
    /** Their average, to the hundred; null with too few days to judge by, and then so is [onTrack]. */
    val recent: Int?,
    /** How far that's under the aim, to the hundred; null unless it's behind. */
    val short: Int?,
    val onTrack: Boolean?,
    /** Why the aim is what it is, in the engine's words. */
    val reason: String,
) {
    override fun toString() = "StepsView"
}
