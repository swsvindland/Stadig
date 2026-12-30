import Foundation

// Stadig Lift's live session as Kotlin receives it: `BridgeJSON` of these values. Internal, so jextract makes no Java for
// them; the golden files `session-request.json`, `live-session-*.json`, `finish-request.json`, `finish-result.json` and
// `summary-screen.json` in `Android/bridge/Contract` hold the two sides to one shape (ContractTests says how to change it).
// The rules are AppContract's: no field has a default value, an optional is nullable (a nil one is left out, and Kotlin reads a
// missing key as null), ids are UUID strings, times are epoch milliseconds, days are `Day.iso`, and an enum crosses as its raw
// value. Every fact is LiftEngine's (`SetListFacts`, `LoggerHeader`, `NextSetFacts`, `SummaryFacts` and the rest): what is said
// in words is Kotlin's `strings.xml` or an engine sentence that crosses as a string, and nothing here decides what to show.
//
// A cardio piece's dock carries its plan, how far through it is and its numbers (`ConditioningView`), the sauna's its thermometer
// and timer (`HeatView`), and a correction that is open is `LiveSessionScreen.edit`: Swift holds its numbers, so a recreated
// screen finds them as they were.

/// What Kotlin asks of the session.
struct SessionRequest: Codable, Equatable {
    /// show, look, start, load, reps, typeLoad, typeReps, startTimer, log, logTimed, undo, restLess, restMore, restSkip, mobilityDo,
    /// mobilitySkip, discard; partReps, partLoad, typePartReps, typePartLoad, addBurst, removeBurst; editOpen, editRating, editSave,
    /// editCancel; missedClose; skipItem, doNow, addSet, split, straighten, swap; conditioningStart, conditioningDone,
    /// cardioKeepGoing, cardioStep, cardioType, cardioRate, cardioBack, cardioLog; heatCooler, heatHotter, heatType, heatStart, heatDone,
    /// heatRate; testRate, testHurt, testStart, testStop, testSave or retakeTest.
    var action: String
    var itemID: String?
    /// The set the request is about. A request about a set that isn't in front changes nothing.
    var setID: String?
    /// discard: the session to throw away, which it has to name. Another one that's running is left alone.
    var sessionID: String?
    /// start: Short on time's pick; nil is the block's own length.
    var minutes: Int?
    /// log, editRating, cardioRate and heatRate: a `SetRating` raw value.
    var rating: String?
    /// log: a missed set's reps, picked from `LoggerView.missed`.
    var reps: Int?
    /// load, reps, partReps, partLoad and cardioStep: -1 or 1.
    var step: Int?
    /// typeLoad, typeReps, typePartReps, typePartLoad and heatType: what was typed, read whole by `TypedNumber`. cardioType: the same,
    /// read by `CardioDraft`, as a pace is minutes and seconds.
    var text: String?
    /// load, reps, typeLoad, typeReps, cardioStep, cardioType, the part actions and addBurst, removeBurst: "dock" (or none) for the set in
    /// front, "edit" for the open correction.
    var draft: String?
    /// The part actions: which burst or drop, from 0.
    var part: Int?
    /// swap: the exercise to swap to.
    var exerciseID: String?
    /// cardioStep and cardioType: which number (`CardioFieldView.field`).
    var field: String?
    /// testRate: the place in the test's ratings (`MobilityTestView.ratings`), from 0. None takes the rating back.
    var place: Int?
    /// testHurt: whether it hurt.
    var painful: Bool?
    /// Any action: the exercise the page shows in place of the one in front of you (an `OtherRow.itemID`), opened by the first request
    /// that names it, and again by each `look`. None, or one that isn't in the session, follows the session. Never saved:
    /// `LiveView.look` answers whether it still shows.
    var look: String?
    /// What logs or corrects something (log, logTimed, editSave, cardioRate, cardioLog, heatRate and testSave), editCancel and discard:
    /// when it was tapped, by the clock `nowMillis` comes from. One that couldn't be saved is sent again later, and was still done then.
    var tappedMillis: Int64?
}

/// The session screen after a request: whether there's a session and everything the page and the dock show.
struct LiveSessionScreen: Codable, Equatable {
    var status: AppStatus
    /// Nil when no session is running.
    var live: LiveView?
    /// The id of the kept session this call closed because it was left past the window, or found finished already: its summary is ready.
    var ended: String?
    /// The correction that is open, with its numbers as they stand.
    var edit: EditView?
    /// Whether what the request logs or corrects is in; nil for one that does neither. One that isn't has been answered all the same: its
    /// set isn't in front, a refused number holds it, or Missed asks how many.
    var saved: Bool?
}

/// A logged set being corrected (`SessionDraft.correcting`), or a finished cardio piece (`CardioDraft.correcting`): the exercise it was
/// done on (a swap since may have replaced it), and the numbers as they stand.
struct EditView: Codable, Equatable {
    var itemID: String
    var setID: String
    var name: String
    /// The corrected weight; nil for an exercise loaded by nothing.
    var load: LoadView?
    /// added, assistance, eachHand or weight; nil with no load.
    var loadTitle: String?
    var reps: Int
    /// A `SetRating` raw value, as it stands.
    var rating: String?
    /// warmup, fast, repOut or rated (`SetKind.isRated`): only a rated set has its rating corrected.
    var kind: String
    var parts: PartsView?
    /// A cardio piece's numbers, in order, which are then all there is to correct but the rating: it has no load, reps or parts.
    var cardio: [CardioFieldView]?
    /// The numbers typed as something they can't be, each until it's stepped or typed again. The number that shows is the one it was.
    /// While there are any, the first Save saves nothing (`LiftApp.Refusals`). The last is the one to say.
    var refused: [RefusedNumber]
    /// Moves each time there is something to say of them: one was refused, or held a Save.
    var refusedNews: Int
}

/// A number of the dock's or a correction's that was refused.
struct RefusedNumber: Codable, Hashable {
    /// load or reps, a cardio piece's: intensity, amount, setting or minutes (`CardioFieldView.field`), or the sauna's temperature.
    var number: String
    /// The burst or drop it's of, from 0; nil for the set's own and a cardio piece's.
    var part: Int?
}

struct LiveView: Codable, Equatable {
    var id: String
    var title: String
    var startedMillis: Int64
    /// `LiveSession.progress`.
    var progress: Double
    /// "exercise 3 of 7": 1-based, nil once every set is done.
    var exercise: Int?
    var exercises: Int
    /// One ruler for each exercise, up to `StripFacts.rulersUpTo`; nil past it, where the bar is `progress`.
    var strip: [StripRuler]?
    /// The exercise the page shows: the one in front of you (the last once every set is done), or the one looked at.
    var focus: FocusView?
    /// What comes after the exercise in front of you; nil while another shows.
    var next: NextExerciseView?
    /// What's said over and under another exercise that shows in place of the one in front of you; nil while the page follows the session.
    var look: LookView?
    var others: [OtherRow]
    /// The plan's notes for the day.
    var notes: [String]
    var dock: DockView
    /// The menu of the exercise that shows; nil once every set is done and none is looked at.
    var options: ItemOptionsView?
    /// The feedback sheet's joints: `Joint.allCases`, raw value and label.
    var joints: [ChoiceOption]
    /// What the session's notification says, whatever the page shows.
    var glance: SessionGlanceView
}

/// What a session says outside the app's window (`SessionGlance`): what's in front of the person. The rest, its message, the title and the
/// progress are `LiveView`'s own. With an `exercise` it's one of three: a set, a cardio piece or a mobility test.
struct SessionGlanceView: Codable, Equatable {
    /// The name of the exercise in front, not of one that's looked at; nil once every set is done, as all that's up is then.
    var exercise: String?
    /// Which set it is, with its `target`.
    var position: PositionView?
    /// The set's `SetStyle` raw value.
    var style: String?
    /// The set's first set alone, as it's set large: its style is said beside it, and its parts aren't.
    var target: SetLineView?
    /// What a cardio piece asks for: the engine's sentence.
    var words: String?
    /// The same in a word or two, where there's no room for more.
    var short: String?
    var mobilityTest: Bool
    /// When the session is left for good, if nothing more is done in it.
    var openUntilMillis: Int64
}

struct StripRuler: Codable, Equatable {
    var done: Double
    var skipped: Bool
}

/// Another exercise than the one in front of you, opened from "The whole session" (`SessionLook`).
struct LookView: Codable, Equatable {
    /// The exercise that shows, which is `LiveView.focus`: what the next request names to keep it.
    var itemID: String
    var doNow: DoNowView?
    var back: BackView
}

/// "Do this now" for the exercise looked at (`DoNowOffer`).
struct DoNowView: Codable, Equatable {
    /// Whether the button shows. Without it the words say why.
    var offered: Bool
    /// `DoNowOffer.words`: what waits for it, or why it isn't offered.
    var words: String
    /// "Take it again", for a mobility test that's saved (`LiveSession.canRetakeMobility`).
    var retake: Bool
}

/// The way back to the exercise in front of you, or to the last one once every set is done.
struct BackView: Codable, Equatable {
    var name: String
    /// now, upNext (while a rest runs) or done (every set is).
    var state: String
}

/// The exercise the page shows: what it is, how to do it today and its sets.
struct FocusView: Codable, Equatable {
    var itemID: String
    /// The exercise whose page About and the still open.
    var exerciseID: String
    var name: String
    /// A `SetStyle` raw value of an open styled set.
    var style: String?
    var superset: Bool
    /// `SessionBlockKind.singular`.
    var block: String
    var muscle: String?
    var insteadOf: String?
    /// `LiveSession.supersetWarmupLine`: how a superset goes, while it's warming up; its own line over the advice.
    var supersetWarmup: String?
    var advice: String?
    /// `ConditioningPlan.summary` of a conditioning exercise, which has no set list.
    var conditioning: String?
    /// What a conditioning exercise logged.
    var conditioningDone: ConditioningDoneView?
    /// How a mobility test is done, which has no set list either (`MobilityTest.instructions`).
    var instructions: String?
    /// The drawing beside the name of a drill that has steps, which opens its page (`FocusFacts.still`); nil while a rest runs.
    var howTo: String?
    /// The warm-ups folded into one line; nil when they aren't folded.
    var warmups: WarmupsView?
    /// The rows to draw: none for a conditioning exercise or a mobility test.
    var sets: [SetRowView]
}

struct ConditioningDoneView: Codable, Equatable {
    /// `LiveItem.cardioLine`: "Level 8 · 120 floors · 15 min", or the minutes alone without numbers.
    var summary: String
    var minutes: Int
    /// Whole beats a minute, when something measured them.
    var averageHeartRate: Int?
    /// "Correct it" (`LiveSession.canCorrectConditioning`).
    var canCorrect: Bool
}

struct WarmupsView: Codable, Equatable {
    var sets: [ShortView]
    var done: Bool
}

/// A folded warm-up: its reps, and its load in the gym's unit when there is one.
struct ShortView: Codable, Equatable {
    var amount: Double?
    var reps: Int
}

struct SetRowView: Codable, Equatable {
    var setID: String
    var warmup: Bool
    /// One of a strength block's fast sets: light, unrated, after the work.
    var fast: Bool
    /// Counted apart for warm-ups, work and fast sets.
    var number: Int
    /// logged, skipped, now, upNext or open.
    var state: String
    var line: SetLineView
    /// A `SetRating` raw value, and its label.
    var rating: String?
    var ratingLabel: String?
    /// A set logged on the exercise swapped out: its name.
    var doneOn: String?
    /// A `SetStyle` raw value.
    var style: String?
    var note: String?
    /// A logged set of strength opens for a correction.
    var editable: Bool
    /// What an open set that isn't now wears: a `SetStyle` raw value, or toFormBreakdown, asManyAsYouCan, findWeight, easy or fast.
    var chip: String?
}

/// A set's value (`SetLineFacts`): duration, reps alone or a load with reps, and the parts after a styled set's first set.
struct SetLineView: Codable, Equatable {
    /// duration, reps or load.
    var kind: String
    var seconds: Int?
    var reps: Int
    var load: LoadView?
    var parts: [PartView]
    /// A rep-out's target: its reps read "8+".
    var plus: Bool
}

/// A burst or a drop after the first set; a drop's `amount` is its weight in the gym's unit.
struct PartView: Codable, Equatable {
    var reps: Int
    var amount: Double?
    /// A drop's weight read as the exercise's basis words it (assisted, added, each hand), as the logger's own load is. Set for a drop
    /// in the dock's or a correction's parts, where the drop's weight is shown and changed; nil for a burst and in a set's value line,
    /// which says a drop's weight as a bare number.
    var load: LoadView?
    /// "about 8": the logger's guess, until it's changed.
    var guess: Bool
}

/// The Next line: `ItemLine`'s one case, filled and the rest nil.
struct NextExerciseView: Codable, Equatable {
    var name: String
    var conditioning: String?
    /// `SessionBlockKind.label`, for an exercise with no work sets.
    var block: String?
    var sets: Int?
    var reps: Int?
    var styled: String?
    var load: LoadView?
    var timed: SetLineView?
}

/// One exercise's row in "The whole session": `ItemProgress`'s one case, filled and the rest nil or false.
struct OtherRow: Codable, Equatable {
    var itemID: String
    /// The exercise whose page the row's About opens.
    var exerciseID: String
    var name: String
    var current: Bool
    /// The one the page shows: the current one, unless another is looked at.
    var shown: Bool
    /// Every set done, and not skipped.
    var done: Bool
    var skipped: Bool
    var conditioning: String?
    var block: String?
    var setsDone: Int?
    var setsCount: Int?
    var options: ItemOptionsView
}

struct ItemOptionsView: Codable, Equatable {
    var doNow: Bool
    var swap: Bool
    var addSet: Bool
    var weightSteps: Bool
    var split: Bool
    var straighten: Bool
    var skip: Bool
}

/// What fills the bottom of the screen.
struct DockView: Codable, Equatable {
    /// logger, rest, mobility or done.
    var kind: String
    var logger: LoggerView?
    var rest: RestView?
    /// The question before mobility, in the engine's words as of now.
    var mobility: String?
    /// Done: what Undo takes back.
    var undo: JustLoggedView?
    /// The set last logged here, by its id, or in a session that was opened again the one Undo takes back, while it still is: when it
    /// changes, a set has just been logged. Nil once it's taken back.
    var logged: String?
}

/// The set in front of you.
struct LoggerView: Codable, Equatable {
    var itemID: String
    var setID: String
    /// strength, timed, conditioning, heat or test (`LoggerControls`).
    var controls: String
    var header: HeaderView
    var platesPerSide: [Double]?
    var plateUnit: String
    /// The draft's load; nil for an exercise loaded by nothing.
    var load: LoadView?
    /// added, assistance, eachHand or weight; nil with no load.
    var loadTitle: String?
    var reps: Int
    /// warmup, fast, repOut or rated (`SetKind.isRated`).
    var kind: String
    /// Whether the compact logger titles the load stepper (`LoggerControls.compactShowsLoadTitle`); false with no load.
    var compactLoadTitle: Bool
    /// Whether the compact logger titles the reps stepper (`LoggerControls.compactShowsRepsTitle`).
    var compactRepsTitle: Bool
    var styled: Bool
    var parts: PartsView?
    /// "How many did you get?": the target less one, down to six fewer, none under 0.
    var missed: [Int]
    /// The question is up: Missed was tapped with the reps at the target or over it (`SessionDraft.missedOpensSheet`), and it's neither
    /// answered (a log with its reps) nor closed (missedClose).
    var asksMissed: Bool
    var seconds: Int?
    /// A timed set's clock, or a cardio piece's, which the session keeps (`LiveItem.cardioStarted`).
    var timerStartedMillis: Int64?
    var unilateral: Bool
    /// With the controls conditioning.
    var conditioning: ConditioningView?
    /// With the controls heat.
    var heat: HeatView?
    /// With the controls test.
    var test: MobilityTestView?
    /// The test's result that counts in Agility today, in its words ("35 s"); nil when none does.
    var testBest: String?
    /// The numbers typed as something they can't be, as a correction's (`EditView.refused`): while there are any, the first tap that
    /// would log the set logs nothing.
    var refused: [RefusedNumber]
    /// As a correction's (`EditView.refusedNews`).
    var refusedNews: Int
}

/// A cardio piece in front, as far as it's got (`CardioDraft`): what it asks for and its clock, then its numbers and how it went.
struct ConditioningView: Codable, Equatable {
    /// `ConditioningPlan.summary`.
    var summary: String
    /// The plan's minutes: what it's logged with when no clock ran and nobody says otherwise.
    var minutes: Int
    /// ready, running, confirming or howFar (`CardioDraft.Stage`).
    var stage: String
    /// The numbers to enter, in order; at howFar the amount alone.
    var fields: [CardioFieldView]
    /// The intensity or the amount is blank, so no rating is the usual one yet.
    var needsNumbers: Bool
    /// Until Done on a first time on a machine: what to read off it at the end.
    var noteForTheEnd: String?
    /// At confirming: what is still blank.
    var missingNumbers: String?
    /// Done can be taken back, to the clock that hasn't stopped (`LiveSession.offersKeepGoing`).
    var offersKeepGoing: Bool
}

/// One of a cardio piece's numbers, in the person's units and the engine's words.
struct CardioFieldView: Codable, Equatable {
    /// A `CardioDraft.Field` raw value: intensity, amount, setting or minutes.
    var field: String
    /// "Level", "Floors", "Incline", "Easy pace", "Time".
    var label: String
    /// As it's shown: "–" when it's blank.
    var number: String
    var blank: Bool
    /// "floors", "/500 m", "%", "min"; nil for a level.
    var symbol: String?
    /// The label says the unit already, "Floors" over 120, so the symbol needn't be shown (`CardioDraft.caption`).
    var labelSaysUnit: Bool
    /// What typing a new number starts from; empty when it's blank.
    var typedText: String
    /// What can be typed, said of one that was refused: "Between 10 and 500 floors."
    var accepts: String
}

/// The sauna or steam room's thermometer and timer.
struct HeatView: Codable, Equatable {
    /// The reading in whole degrees of the unit shown (`HeatEntry.shown`), read or not.
    var shown: Int
    var fahrenheit: Bool
    /// The minutes aimed for at this reading (`HeatDose.Plan.minutes`).
    var minutes: Int
    var explanation: HeatExplanationView
    var startedMillis: Int64?
    /// While the timer runs, when its countdown ends: its start plus `minutes` (as iOS's countdown ends). Nil before it starts and
    /// once Done is tapped (`finished`). A reading changed after the start moves it, as iOS's does.
    var endsAtMillis: Int64?
    /// Done was tapped: the thermometer gives way to how it felt.
    var finished: Bool
}

/// Where today's minutes come from (`HeatEntry.Explanation`): the first time, or what the last time said.
struct HeatExplanationView: Codable, Equatable {
    var first: Bool
    var minutes: Int
    /// The reading the first time assumed, or the last time's, in whole degrees of the unit shown; nil when the last time read none.
    var shown: Int?
    /// more, same or less: what the last time's rating changed. Nil the first time.
    var change: String?
    /// hotter or cooler, when today's reading is 2 °C or more from the last time's.
    var today: String?
}

struct HeaderView: Codable, Equatable {
    /// warmup, fast, repOut, pickWeight, findingWeight or work.
    var label: String
    var number: Int?
    var count: Int?
    var reps: Int?
    var stopAtFormBreakdown: Bool
    /// A `SetStyle` raw value, with work.
    var style: String?
    var lastTime: SetLineView?
}

struct PartsView: Codable, Equatable {
    var style: String
    var parts: [PartView]
    var canAddBurst: Bool
    var canRemoveBurst: Bool
    /// noBursts, noDrops or nothingLighter, when there are no parts.
    var empty: String?
}

struct RestView: Codable, Equatable {
    var startedMillis: Int64
    var endsAtMillis: Int64
    /// The drill to use the rest, by name.
    var filler: String?
    /// The same drill, whose page the line opens.
    var fillerID: String?
    var logged: JustLoggedView?
    /// What the last rating changed.
    var message: String?
    var next: NextSetView?
    /// The exercise the rest's alarm says is next.
    var upNext: String?
}

struct JustLoggedView: Codable, Equatable {
    var warmup: Bool
    var fast: Bool
    var number: Int
    var rating: String?
    var ratingLabel: String?
    var repOutReps: Int?
    /// The set Undo would take back, by its id; nil when it would take none.
    var undoes: String?
}

struct NextSetView: Codable, Equatable {
    var warmup: Bool
    var fast: Bool
    var number: Int
    var count: Int
    var style: String?
    /// Named when it isn't the rest's exercise.
    var exercise: String?
    var repOut: Bool
    var stopAtFormBreakdown: Bool
    /// Its first set alone, a rep-out's with `plus`.
    var target: SetLineView
    var platesPerSide: [Double]?
    var plateUnit: String
    var bar: Double?
}

/// An exercise's swaps: what it can be swapped for in this gym.
struct SwapRequest: Codable, Equatable {
    var itemID: String
    /// Empty for the best fits; else searched for by name among the strength exercises the gym allows.
    var query: String
}

struct SwapScreen: Codable, Equatable {
    var options: [SwapOption]
}

struct SwapOption: Codable, Equatable {
    var exerciseID: String
    var name: String
    /// `SwapReason.line`: why it fits.
    var reason: String?
}

/// The debug entry: what `-seedSampleData`, `-outOfStep`, `-strengthBlock`, `-forgotClass`, `-askRecovery`, `-startSession`, `-sessionAt`,
/// `-gymSauna`, `-macro` and `-sharedProfile` ask for.
struct DebugSession: Codable, Equatable {
    var seedSampleData: Bool
    /// The two blocks that take the assessment's place: one whose schedule has moved on since, and one for strength alone.
    var outOfStep: Bool
    var strengthBlock: Bool
    var forgotClass: Bool
    var askRecovery: Bool
    var startSession: Bool
    /// A `SampleLifter.Point` raw value; one that isn't is `set`.
    var sessionAt: String?
    var gymSauna: Bool
    /// What Stadig Macro has shared, a `LiftApp.MacroSeed` raw value; one that isn't is nothing.
    var macro: String?
    var sharedProfile: Bool
}

/// Finish, with how the session felt.
struct FinishRequest: Codable, Equatable {
    var sessionID: String
    /// 1 drained to 5 great.
    var energy: Int
    /// 0 none to 3 very sore.
    var soreness: Int
    /// `Joint` raw values.
    var joints: [String]
    /// When Finish was tapped, by the clock `nowMillis` comes from: the session ended then, however much later it's saved.
    var tappedMillis: Int64
}

struct FinishResult: Codable, Equatable {
    var status: AppStatus
    /// Nil when nothing was in the session, so it kept nothing and has no summary.
    var summaryID: String?
}

/// What a finished session taught.
struct SummaryScreen: Codable, Equatable {
    var id: String
    var title: String
    var day: String
    var minutes: Int
    /// The plan's minutes less what it took; nil without this handle's baseline.
    var underPlan: Int?
    var sets: Int
    var plannedSets: Int?
    /// How many exercises `sets` were across.
    var exercises: Int
    /// Whether there's a row to every set (`SessionDetailFacts.offersEverySet`), which opens the session's detail.
    var everySet: Bool
    var lifted: LiftedView?
    /// A whole percent against the last time.
    var liftedChange: Int?
    /// Shown when nothing was lifted.
    var disciplineRate: Double?
    var moved: [MovedView]
    var strength: StrengthMoveView?
    var lessons: [LessonView]
    /// `WeightUnit`'s raw value.
    var unit: String
    var nextDay: String?
    var nextName: String?
}

struct LiftedView: Codable, Equatable {
    var amount: Double
    /// `SummaryFacts.LiftedUnit`'s raw value: t, kg, k lb or lb.
    var unit: String
    var digits: Int
}

struct MovedView: Codable, Equatable {
    var name: String
    var before: Double
    var after: Double
    var bestAmount: Double?
    var bestReps: Int?
}

struct StrengthMoveView: Codable, Equatable {
    var before: Int
    var after: Int
    /// `after - before`: today's gain.
    var gain: Int
    var level: String
    var points: Int
    var nextLevel: String
    var lowerName: String
    var lowerScore: Int
    var upperName: String
    var upperScore: Int
    var fromFraction: Double
    var toFraction: Double
}

struct LessonView: Codable, Equatable {
    /// A `SessionLesson.Kind` raw value.
    var kind: String
    /// A `SessionLesson.Tone` raw value: good, ok, bad or accent.
    var tone: String
    var title: String
    var detail: String?
}
