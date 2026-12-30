import Foundation
import LiftEngine
import SystemCore

// What goes to and fro about Health Connect: `BridgeJSON` of these values, decoded into `:lift:shared`'s `HealthContract.kt`, which mirrors
// them field for field. Internal, so jextract makes no Java for them; the files named `health-*.json` in `Android/bridge/Contract` hold the two
// sides to one shape (ContractTests says how to change it). The rules are AppContract's. A kind crosses as its `HealthStanding.Kind`, and
// `health-kinds.json` has them all; a type of workout as Health Connect's library names it, and `health-workout-types.json` has those.
//
// Kotlin reads and Swift decides: what's read comes over as it was read, every stage of a night and every app's workouts, and it's here that
// it's settled what counts. All of it is somebody's health. None of it goes to the log or into an error's words, only a kind and how many.

/// A look at how things stand with Health Connect, and what the person has just chosen about it.
struct HealthRequest: Codable, Equatable {
    /// look, asked (Health Connect's sheet has been answered), disconnect or saves.
    var kind: String
    /// saves: whether sessions are saved from this phone.
    var on: Bool?
    /// Whether to read now, however lately it was done: for a pull, and just after the sheet.
    var force: Bool
    /// A `HealthStanding.Availability`; nil when the phone didn't say.
    var availability: String?
    /// The kinds that are allowed; nil when that couldn't be told, which isn't the same as none.
    var granted: [String]?
    /// What the last answer said to keep; nil when nothing has been kept yet.
    var kept: String?
}

struct HealthAnswer: Codable, Equatable {
    var status: AppStatus
    /// Nil until it has once been told.
    var link: HealthLinkView?
    /// The person's choice, a line of Swift's own for Kotlin to keep as it is before it does anything else, and to send with the next look.
    var keep: String
    /// What to read now; nil when nothing is due or allowed.
    var read: HealthPlan?
}

/// How things stand, for Settings, setup and the pages that say where a number is from.
struct HealthLinkView: Codable, Equatable {
    /// A `HealthStanding.State`.
    var state: String
    /// The switch: whether sessions are saved from this phone, where that's allowed.
    var saves: Bool
    /// The kinds that would be read, or saved as body fat is, and aren't allowed, in their order.
    var notAllowed: [String]
}

/// What to read, and from when. What's nil isn't read.
struct HealthPlan: Codable, Equatable {
    /// Which reading this is, for `HealthReading` to say again.
    var ticket: Int
    /// The kinds of which only the newest is wanted.
    var newest: [String]
    var sleepFromMillis: Int64?
    /// Heart rate variability's, and the resting heart rate's by the day.
    var daysFromMillis: Int64?
    var workoutsFromMillis: Int64?
    /// A day, "2026-10-19".
    var stepsFrom: String?
    /// The workouts whose heart rate and distance needn't be asked for: they're here, or were and are deleted, or aren't wanted.
    var known: [String]
}

/// What was read, as it was read.
struct HealthReading: Codable, Equatable {
    /// The plan's.
    var ticket: Int
    /// The kinds that couldn't be read, whatever else is said of them here: what's known of them stands.
    var failed: [String]
    /// By kind, for one that was cut short: the moment from which on it's whole. Nothing that began before it is here, and that isn't news.
    var wholeFromMillis: [String: Int64]
    /// The newest, in kilograms, percent, ml/kg/min and beats a minute.
    var weight: HealthSample?
    var bodyFat: HealthSample?
    var vo2Max: HealthSample?
    var restingHeartRate: HealthSample?
    var sleep: [HealthSleep]
    /// In milliseconds, as many as there are.
    var hrv: [HealthSample]
    /// One a day.
    var restingDays: [HealthSample]
    var steps: [HealthSteps]
    /// Not all there are, where there are many new ones: one that isn't here isn't gone.
    var workouts: [HealthWorkout]
}

struct HealthSample: Codable, Equatable {
    var atMillis: Int64
    var value: Double
}

/// A stretch of a night.
struct HealthSleep: Codable, Equatable {
    var fromMillis: Int64
    var toMillis: Int64
    /// A `SleepStage`, or a name it doesn't have; "whole" for a night saved without stages.
    var stage: String
}

struct HealthSteps: Codable, Equatable {
    /// "2026-10-19".
    var day: String
    var count: Int64
}

struct HealthWorkout: Codable, Equatable {
    var id: String
    /// A `HealthWorkoutType`, or a name it doesn't have.
    var type: String
    var fromMillis: Int64
    var toMillis: Int64
    var pauses: [HealthSpan]
    var averageHeartRate: Double?
    var meters: Double?
    /// The app that saved it, by its package.
    var source: String
    /// What the phone calls that app; nil when it doesn't say.
    var app: String?
}

struct HealthSpan: Codable, Equatable {
    var fromMillis: Int64
    var toMillis: Int64
}

/// The steps on Today and their own page (`StepAim`).
struct StepsView: Codable, Equatable {
    /// So far today.
    var today: Int
    /// This week's aim, a day, and the one it's on the way to.
    var aim: Int
    var target: Int
    /// The last seven whole days, oldest first; none for a day nothing is known of.
    var week: [HealthSteps]
    /// Their average, to the hundred; nil with too few days to judge by, and then so is `onTrack`.
    var recent: Int?
    /// How far that's under the aim, to the hundred; nil unless it's behind.
    var short: Int?
    var onTrack: Bool?
    /// Why the aim is what it is, in the engine's words.
    var reason: String
}

extension StepsView {
    init(_ steps: StepAim) {
        self.init(
            today: steps.today ?? 0, aim: steps.aim, target: steps.target,
            week: steps.week.map { HealthSteps(day: $0.day.iso, count: Int64($0.steps)) },
            recent: steps.recent.map { Steps.round($0, to: 100) }, short: steps.onTrack == false ? Steps.round(steps.gap, to: 100) : nil,
            onTrack: steps.onTrack, reason: steps.reason)
    }
}

/// Why there's no aim for the steps, where there's something to say about it.
enum StepsWaiting: String, CaseIterable {
    /// They're read, and there's no week of them yet to know the usual count from.
    case week
    /// Health Connect isn't connected.
    case connect
    /// It is, or was asked for, and steps aren't allowed.
    case notAllowed
}

/// What became of the writes in the last answer, by their numbers: nothing of anything the first time, and on a return.
struct HealthWritesRequest: Codable, Equatable {
    var done: [Int]
    /// No record it takes.
    var refused: [Int]
    /// Didn't get in, though another did in the same round, and for a save another save: a try, of which one has so many
    /// (`HealthWriting.mostRounds`).
    var failed: [Int]
    /// Didn't get in, and nor did anything else, which can be Health Connect being away: no try, but the others go before it the next time.
    var putOff: [Int]
}

struct HealthWrites: Codable, Equatable {
    /// To be done in this order. Empty when there's nothing, or before a look has told what's allowed.
    var writes: [HealthWrite]
}

/// One thing to save or to delete. The same id is the same record: a higher version takes the place of what's there.
struct HealthWrite: Codable, Equatable {
    var number: Int
    /// saveSession, deleteSession, saveBodyFat or deleteBodyFat.
    var kind: String
    var id: String
    /// 0 for a deletion.
    var version: Int64
    /// A deletion has no times, and a body fat only the first.
    var fromMillis: Int64?
    var toMillis: Int64?
    /// The zone's at each of them, which differ across a change of the clocks.
    var fromOffsetSeconds: Int?
    var toOffsetSeconds: Int?
    var title: String?
    var percent: Double?
}
