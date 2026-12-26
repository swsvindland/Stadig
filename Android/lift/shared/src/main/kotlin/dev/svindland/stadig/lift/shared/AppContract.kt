package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

// Stadig Lift's app model as Swift sends it: the mirror of LiftCore's AppContract.swift, field for field, decoded
// strictly with BridgeJson. app-status.json, onboarding-request.json and onboarding-screen.json in
// Android/bridge/Contract hold the two to one shape (ContractTests in Swift, ContractTest here, which also checks that
// these field names are the files' keys); to change it, change Swift's types first, then these to match. No field has a
// default value: an optional is nullable, and a key Swift leaves out reads as null. Kotlin proposes answers and Swift
// normalizes them; nothing here is calculated on this side.

/** Whether the person has set up, and which write and day the answer is for. */
@Serializable
data class AppStatus(
    val onboarded: Boolean,
    /** The writes the Swift handle has made, from 0, and its moves to another zone: screens read again when it moves. */
    val revision: Long,
    /**
     * The finished session whose summary is waiting to be read, when one is: a session left open for hours that Swift saved
     * on this launch, or one the app was closed on as it was finished. Null once its summary has been read.
     */
    val summary: String?,
    /** Today in the zone the call named, as "2026-12-12". */
    val today: String,
)

/** What onboarding's ViewModel asks for: the step it is on, how far to move, and the answers as they stand. */
@Serializable
data class OnboardingRequest(
    /** An `OnboardingStep` raw value. */
    val step: String,
    /** 1 forward, -1 back, 0 stay. */
    val move: Int,
    /** Null on the first request: Swift starts from fresh answers. */
    val answers: OnboardingAnswers?,
    /** One field the person just typed in, which Swift reads whole: decimal digits in any script and one decimal mark, '.', ',' or '٫'. */
    val typed: TypedText?,
    val healthAvailable: Boolean,
    /** A language tag ("nb-NO"): its region picks the first units. What is typed reads the same in every locale. */
    val localeID: String,
)

/** What the person typed in one field, as they typed it: height, bodyweight, waist, shoulders or birthYear. */
@Serializable
data class TypedText(
    val field: String,
    val text: String,
)

/** Every answer onboarding collects. Measurements are in centimetres and kilograms whatever the units shown. */
@Serializable
data class OnboardingAnswers(
    /** `OutcomeGoal` raw values, in the order picked. */
    val goals: List<String>,
    /** `PhysiqueRegion` raw values, in tap order. */
    val focus: List<String>,
    val daysPerWeek: Int,
    val minutesPerSession: Int,
    /** Weekday numbers, 1 is Monday. */
    val preferredDays: List<Int>,
    val equipment: String,
    /** "kg" or "lb". */
    val weightUnit: String,
    /** "cm" or "inch". */
    val lengthUnit: String,
    val rooms: List<String>,
    val experience: String,
    val recurring: List<RecurringAnswer>,
    val sex: String,
    val birthYear: Int?,
    val heightCm: Double?,
    val bodyweightKg: Double?,
    val waistCm: Double?,
    val shouldersCm: Double?,
    val phase: String?,
)

/** One class or sport outside the gym. */
@Serializable
data class RecurringAnswer(
    val id: String,
    val activity: String,
    val weekdays: List<Int>,
    val minutes: Int,
    val intensity: Int,
    val timeOfDay: String,
)

/** One card or chip: what Swift sends back and Kotlin sends again as [id]. */
@Serializable
data class ChoiceOption(
    val id: String,
    val label: String,
    val detail: String?,
)

@Serializable
data class Bounds(
    val lower: Int,
    val upper: Int,
    val step: Int,
)

/** The measurements as the person's units show them, to one decimal. */
@Serializable
data class ShownMeasures(
    val height: Double?,
    val bodyweight: Double?,
    val waist: Double?,
    val shoulders: Double?,
)

/** Onboarding's screen: the answers as Swift normalized them and everything the step shows. */
@Serializable
data class OnboardingScreen(
    val step: String,
    val position: Int,
    val count: Int,
    val canContinue: Boolean,
    val isLast: Boolean,
    val reusedProfile: Boolean,
    val answers: OnboardingAnswers,
    val goals: List<ChoiceOption>,
    val pickedGoalLabels: List<String>,
    val focus: List<ChoiceOption>,
    val focusFull: Boolean,
    val dayOptions: List<Int>,
    val minuteOptions: List<Int>,
    val sessionLength: String,
    val equipment: List<ChoiceOption>,
    val rooms: List<ChoiceOption>,
    val experience: List<ChoiceOption>,
    val phases: List<ChoiceOption>,
    val sexes: List<ChoiceOption>,
    val activities: List<ChoiceOption>,
    val timesOfDay: List<ChoiceOption>,
    /** What "add" starts a new recurring activity from. */
    val newActivity: RecurringAnswer,
    val activityMinutes: Bounds,
    val intensity: Bounds,
    val birthYears: Bounds,
    /** The heights the field takes, in the person's length unit. */
    val heights: Bounds,
    /** The text just typed was refused. */
    val typedInvalid: Boolean,
    val shown: ShownMeasures,
    val assessmentWeeks: Int,
)
