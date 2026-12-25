package dev.svindland.stadig.lift.shared

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

// What a finished session taught, as Swift sends it: the mirror of LiftCore's SessionContract.swift (SummaryScreen and the
// types under it), field for field, decoded strictly with BridgeJson. summary-screen.json in Android/bridge/Contract holds
// the two to one shape (ContractTests in Swift, ContractTest here); to change it, change Swift's types first, then these to
// match. No field has a default value: an optional is nullable, and a key Swift leaves out reads as null. The numbers are
// SessionTally's and SummaryFacts', and the lessons SessionLessons' (the engine's sentences); SummaryText only puts them in
// words.

/** What a finished session taught. */
@Serializable
data class SummaryScreen(
    val id: String,
    val title: String,
    /** The day it was done in the zone it was done in, as "2026-12-10". */
    val day: String,
    val minutes: Int,
    /** The plan's minutes less what it took; null without this handle's baseline. */
    val underPlan: Int?,
    val sets: Int,
    val plannedSets: Int?,
    /** How many exercises [sets] were across. */
    val exercises: Int,
    /** Whether there's a row to every set, which opens the session's detail. */
    val everySet: Boolean,
    val lifted: LiftedView?,
    /** A whole percent against the last time. */
    val liftedChange: Int?,
    /** Shown when nothing was lifted: 0 to 1. */
    val disciplineRate: Double?,
    val moved: List<MovedView>,
    val strength: StrengthMoveView?,
    val lessons: List<LessonView>,
    /** The unit every weight is in. */
    val unit: WeightUnit,
    val nextDay: String?,
    val nextName: String?,
)

/** What was lifted, in the unit and to the digits Swift chose ("6.9 t", pounds in thousands). */
@Serializable
data class LiftedView(
    val amount: Double,
    val unit: LiftedUnit,
    val digits: Int,
)

/** A lift whose estimated one-rep max moved, with the set that made it. */
@Serializable
data class MovedView(
    val name: String,
    val before: Double,
    val after: Double,
    /** The best set's weight in the gym's unit, when there is one. */
    val bestAmount: Double?,
    val bestReps: Int?,
)

/** Strength's move: its level, the one after, and where both sit between them. */
@Serializable
data class StrengthMoveView(
    val before: Int,
    val after: Int,
    /** `after - before`: today's gain, worked out in Swift. */
    val gain: Int,
    val level: String,
    val points: Int,
    val nextLevel: String,
    val lowerName: String,
    val lowerScore: Int,
    val upperName: String,
    val upperScore: Int,
    val fromFraction: Double,
    val toFraction: Double,
)

@Serializable
data class LessonView(
    /** What the lesson is about, by name; the screen doesn't choose by it. */
    val kind: String,
    val tone: LessonTone,
    val title: String,
    val detail: String?,
)

/** The unit of what was lifted: tonnes, kilograms, thousands of pounds or pounds. */
@Serializable
enum class LiftedUnit {
    @SerialName("t")
    Tonnes,

    @SerialName("kg")
    Kilograms,

    @SerialName("k lb")
    ThousandPounds,

    @SerialName("lb")
    Pounds,
}

/** A lesson's dot: green for a load going up or a weight found, amber held, red a miss, the accent rest. */
@Serializable
enum class LessonTone {
    @SerialName("good")
    Good,

    @SerialName("ok")
    Ok,

    @SerialName("bad")
    Bad,

    @SerialName("accent")
    Accent,
}
