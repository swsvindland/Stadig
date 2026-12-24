package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

// An exercise's page as Swift has it: the mirror of LiftCore's ExerciseContract.swift, field for field, decoded strictly with
// BridgeJson. The exercise-screen*.json files in Android/bridge/Contract hold the two to one shape (ContractTests in Swift,
// ContractTest here); to change it, change Swift's types first, then these to match.
//
// What a package names (a muscle, a joint, a kind of equipment) and what the engine writes (how the estimate moved, an injury)
// comes as text; the sentences made of the facts are this app's. A fact with nothing to show is null, or an empty list.

/** An exercise in full: what it is and how to do it, the person's record with it, what could replace it and where it stands. */
@Serializable
data class ExerciseScreen(
    val exerciseID: String,
    val name: String,
    /** "main" or "accessory": its part in the block, said ahead of [equipment]. Null when it isn't in it, and [what] is said there. */
    val role: String?,
    /** What it is, "Squat" or "Mobility drills". */
    val what: String,
    val equipment: String,
    /** How to do it in a line, for one with no [steps]. */
    val cue: String?,
    /** Heaviest share first. */
    val muscles: List<WorkedView>,
    /** How to do it, a drawing at a time. */
    val steps: List<GuideStepView>,
    /** What the bar's button does, as a [PlanAnswer.action]: "setAside" or "allowBack". Null: no button. */
    val action: String?,
    /** Its place in the plan. Null: nothing to say of it. */
    val standing: StandingView?,
    /** Whether that comes before the numbers: it's set aside, or an injury has a say. */
    val standingFirst: Boolean,
    /** False: "Not done yet." stands in for [estimate] and [best]. */
    val done: Boolean,
    /**
     * Null without one: it hasn't been done, or nothing it was done with weighs anything, as with a hold or a stretch. A
     * loaded carry is timed and has one.
     */
    val estimate: EstimateView?,
    val best: BestSetsView?,
    /** What could replace it in the person's gym, at most eight. Empty: nothing else there trains the same thing. */
    val substitutes: List<SubstituteView>,
    val facts: ExerciseFactsView,
)

@Serializable
data class WorkedView(
    val label: String,
    /** One of the main ones. */
    val primary: Boolean,
)

@Serializable
data class GuideStepView(
    /** The drawing's name, "wall-slides-1". */
    val drawing: String,
    val text: String,
)

@Serializable
data class StandingView(
    /** The block's days that have it, by name. */
    val days: List<String>,
    /** Set aside: no block uses it. */
    val aside: Boolean,
    val injuries: List<InjurySayView>,
)

/** What an injury in force says of it. */
@Serializable
data class InjurySayView(
    /** What a [PlanAnswer] that rules it out or allows it names, as its [PlanAnswer.periodID]. */
    val periodID: String,
    /** "Knee, severe". */
    val summary: String,
    /** Ruled out for now; else allowed despite it. */
    val out: Boolean,
)

/** The estimated one-rep max and how it has moved. */
@Serializable
data class EstimateView(
    /** In [unit], as it was worked out: the page shows it whole, and says it as a weight. */
    val amount: Double,
    /** "kg" or "lb". */
    val unit: String,
    /** How it has moved, "Up 10 kg in 7 days". */
    val sentence: String?,
    /** How that reads: "good", "caution" or "quiet". */
    val tone: String,
    /** Whether [sentence] sits beside the number: there is a move to tell. Else it goes under it. */
    val beside: Boolean,
    /** The estimate over bodyweight, where that means something. */
    val ratio: Double?,
    /** The estimate at each session that has one, oldest first; empty for fewer than two, which are no line. */
    val line: List<EstimatePointView>,
    /** The days under the line: the first, the middle and the last. */
    val scale: List<String>,
    /** Whether the last of them is today, and is said so. */
    val endsToday: Boolean,
    val score: EstimateScoreView?,
)

/** A point of the line in its box. */
@Serializable
data class EstimatePointView(
    /** Along the days, 0 at the first session and 1 at the last. */
    val x: Double,
    /** Up the range the line is drawn over, 0 at its foot and 1 at its top. The range leaves room, so no point is at either. */
    val y: Double,
)

@Serializable
data class EstimateScoreView(
    /** Of 100. */
    val score: Int,
    /** The same along its ruler, 0 to 1, unrounded. */
    val fraction: Double,
    val level: String,
    /** "7 to Intermediate"; null at the top level. */
    val points: Int?,
    val nextLevel: String?,
)

@Serializable
data class BestSetsView(
    /** Sessions it was done in. */
    val sessions: Int,
    /** The day of the last. */
    val last: String?,
    /** The best set of each of its best sessions, best first, at most three. */
    val sets: List<BestSetView>,
)

@Serializable
data class BestSetView(
    val line: SetLineView,
    val day: String,
)

@Serializable
data class SubstituteView(
    val exerciseID: String,
    val name: String,
    /** "Barbell · Squat", said after the name. */
    val kindLine: String,
)

/** What the library knows about it, under everything else. */
@Serializable
data class ExerciseFactsView(
    /** The joints it loads, the most stressed first. */
    val joints: List<JointLoadView>,
    /** How far it may be pushed, what it costs and the stimulus it gives, each in a word. A lift's alone, as are its reps and rest. */
    val failure: String?,
    val wholeBody: String?,
    val local: String?,
    val stimulus: String?,
    val repsForSize: String?,
    val repsForStrength: String?,
    val restSeconds: Int?,
    /** Between heavy sets, when it's another. */
    val heavyRestSeconds: Int?,
    /** How long a set is held, for anything but a lift. */
    val eachSetSeconds: Int?,
    /** One side at a time. */
    val oneSide: Boolean,
    val aliases: List<String>,
    /** What it also loosens. */
    val helps: List<String>,
)

@Serializable
data class JointLoadView(
    /** "Knee". */
    val joint: String,
    /** "low", "moderate" or "high": how it is coloured. */
    val stress: String,
    /** The same in words, as it's said after the joint: "Knee · high". */
    val stressLabel: String,
)
