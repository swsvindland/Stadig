import Foundation

// An exercise's page as Kotlin receives it: `BridgeJSON` of these values, decoded into `:lift:shared`'s `ExerciseContract.kt`, which
// mirrors them field for field. Internal, so jextract makes no Java for them; `exercise-screen.json`, `exercise-screen-drill.json` and
// `exercise-screen-injured.json` in `Android/bridge/Contract` hold the two sides to one shape (ContractTests says how to change it).
// The facts are LiftEngine's (`ExercisePage`, `ExerciseStanding`) and ExerciseLibrary's (`ExerciseGuide`, `LibraryFacts`), and the
// sentences made of them are Kotlin's, as `ExerciseDetailView` words them on iOS. What a package names (a muscle, a joint, a kind of
// equipment) and what the engine writes (how the estimate moved, an injury) cross as they are. A fact with nothing to show is left
// out, so Kotlin repeats no test of its own.

/// An exercise in full: what it is and how to do it, the person's record with it, what could replace it and where it stands.
struct ExerciseScreen: Codable, Equatable {
    var exerciseID: String
    var name: String
    /// "main" or "accessory": its part in the block, said ahead of `equipment`. Nil when it isn't in it, and `what` is said there.
    var role: String?
    /// What it is, "Squat" or "Mobility drills".
    var what: String
    var equipment: String
    /// How to do it in a line, for one with no `steps`.
    var cue: String?
    /// Heaviest share first.
    var muscles: [WorkedView]
    /// How to do it, a drawing at a time.
    var steps: [GuideStepView]
    /// What the bar's button does (a `PlanAnswer`'s action): setAside or allowBack. Nil: no button.
    var action: String?
    /// Its place in the plan. Nil: nothing to say of it.
    var standing: StandingView?
    /// Whether that comes before the numbers: it's set aside, or an injury has a say.
    var standingFirst: Bool
    /// False: "Not done yet." stands in for the estimate and the best sets.
    var done: Bool
    /// Nil without one: it hasn't been done, or nothing it was done with weighs anything, as with a hold or a stretch. A loaded carry is
    /// timed and has one.
    var estimate: EstimateView?
    var best: BestSetsView?
    /// What could replace it in the person's gym, at most eight. Empty: nothing else there trains the same thing.
    var substitutes: [SubstituteView]
    var facts: ExerciseFactsView
}

struct WorkedView: Codable, Equatable {
    var label: String
    /// One of the main ones.
    var primary: Bool
}

struct GuideStepView: Codable, Equatable {
    /// The drawing's name, "wall-slides-1".
    var drawing: String
    var text: String
}

struct StandingView: Codable, Equatable {
    /// The block's days that have it, by name.
    var days: [String]
    /// Set aside: no block uses it.
    var aside: Bool
    var injuries: [InjurySayView]
}

/// What an injury in force says of it.
struct InjurySayView: Codable, Equatable {
    /// The life mode a `PlanAnswer` that rules it out or allows it names.
    var periodID: String
    /// "Knee, severe".
    var summary: String
    /// Ruled out for now; else allowed despite it.
    var out: Bool
}

/// The estimated one-rep max and how it has moved.
struct EstimateView: Codable, Equatable {
    /// In `unit`, as it was worked out: the page shows it whole, and says it as a weight.
    var amount: Double
    /// "kg" or "lb".
    var unit: String
    /// How it has moved, "Up 10 kg in 7 days".
    var sentence: String?
    /// How that reads: good, caution or quiet.
    var tone: String
    /// Whether the sentence sits beside the number: there is a move to tell. Else it goes under it.
    var beside: Bool
    /// The estimate over bodyweight, where that means something.
    var ratio: Double?
    /// The estimate at each session that has one, oldest first; empty for fewer than two, which are no line.
    var line: [EstimatePointView]
    /// The days under the line: the first, the middle and the last.
    var scale: [String]
    /// Whether the last of them is today, and is said so.
    var endsToday: Bool
    var score: EstimateScoreView?
}

/// A point of the line in its box.
struct EstimatePointView: Codable, Equatable {
    /// Along the days, 0 at the first session and 1 at the last.
    var x: Double
    /// Up the range the line is drawn over, 0 at its foot and 1 at its top. The range leaves room, so no point is at either.
    var y: Double
}

struct EstimateScoreView: Codable, Equatable {
    /// Of 100.
    var score: Int
    /// The same along its ruler, 0 to 1, unrounded.
    var fraction: Double
    var level: String
    /// "7 to Intermediate"; nil at the top level.
    var points: Int?
    var nextLevel: String?
}

struct BestSetsView: Codable, Equatable {
    /// Sessions it was done in.
    var sessions: Int
    /// The day of the last.
    var last: String?
    /// The best set of each of its best sessions, best first, at most three.
    var sets: [BestSetView]
}

struct BestSetView: Codable, Equatable {
    var line: SetLineView
    var day: String
}

struct SubstituteView: Codable, Equatable {
    var exerciseID: String
    var name: String
    /// "Barbell · Squat", said after the name.
    var kindLine: String
}

/// What the library knows about it, under everything else.
struct ExerciseFactsView: Codable, Equatable {
    /// The joints it loads, the most stressed first.
    var joints: [JointLoadView]
    /// How far it may be pushed, what it costs and the stimulus it gives, each in a word. A lift's alone, as are its reps and rest.
    var failure: String?
    var wholeBody: String?
    var local: String?
    var stimulus: String?
    var repsForSize: String?
    var repsForStrength: String?
    var restSeconds: Int?
    /// Between heavy sets, when it's another.
    var heavyRestSeconds: Int?
    /// How long a set is held, for anything but a lift.
    var eachSetSeconds: Int?
    /// One side at a time.
    var oneSide: Bool
    var aliases: [String]
    /// What it also loosens.
    var helps: [String]
}

struct JointLoadView: Codable, Equatable {
    /// "Knee".
    var joint: String
    /// low, moderate or high: how it is coloured.
    var stress: String
    /// The same in words, as it's said after the joint: "Knee · high".
    var stressLabel: String
}
