import ExerciseLibrary
import Foundation
import SystemCore

extension StartingLoad {
    /// Where the logger's load starts for a set: the prescription; else this exercise's last set in
    /// this session (not one logged before a swap: that was another exercise's load); else its last
    /// set ever; else a guess from the strength standards for someone like this, so a 400 lb leg
    /// press isn't fifty taps away; else a light default for the equipment.
    public static func forSet(
        _ set: LiveSet, at setIndex: Int, of item: LiveItem, exercise: Exercise, increments: GymIncrements,
        lastLoadKg: Double?, bodyweightKg: Double?, profile: SharedProfile?, gymUnit: WeightUnit
    ) -> Double {
        if let prescribed = set.prescription.loadKg { return prescribed }
        if let earlier = item.sets[..<min(setIndex, item.sets.count)].last(where: { $0.logged?.exerciseID == exercise.id })?.logged?.loadKg {
            return earlier
        }
        if let lastLoadKg { return lastLoadKg }
        if let profile,
            let guess = StartingLoad.estimate(
                exercise, reps: set.prescription.targetReps, bodyweightKg: bodyweightKg,
                sex: profile.sex, experience: profile.experience)
        {
            return increments.round(guess, down: true)
        }
        return switch exercise.loadBasis {
        case .bodyweightPlus, .assisted, .none: 0
        case .perHand: increments.round(gymUnit == .kg ? 8 : 8.5, down: false)
        case .external:
            exercise.equipment.platePaired
                ? increments.round(increments.gym.unit.toKilograms(increments.gym.barWeight) * 1.5, down: false)
                : increments.round(20, down: false)
        }
    }
}

public enum LastTime {
    /// The same set the last time this exercise was done: the first set then for set 1, the second
    /// for set 2, or that session's last set when this one has more. Read from the end of the history,
    /// so it costs a session's worth of sets, not the whole history. Days are read in `timeZone`.
    public static func set(_ history: [LoggedSet], setNumber: Int, today: Day, timeZone: TimeZone) -> LoggedSet? {
        var sets: [LoggedSet] = []
        var day: Day?
        for set in history.reversed() where set.kind != .warmup {
            let setDay = Day(set.date, timeZone: timeZone)
            guard setDay < today else { continue }
            if let day, setDay != day { break }
            day = setDay
            sets.append(set)
        }
        let session = Array(sets.reversed())
        guard !session.isEmpty else { return nil }
        return session[min(max(0, setNumber - 1), session.count - 1)]
    }
}

extension SetKind {
    /// Whether the set is rated when logged: a warm-up and a rep-out aren't.
    public var isRated: Bool { self != .warmup && self != .repOut }
}

/// The chip a set's row wears when it isn't the one in front of you. A fact: the screens say it in words.
public enum SetChip: Equatable, Sendable {
    case style(SetStyle)
    case toFormBreakdown
    case asManyAsYouCan
    case findWeight
    case easy

    /// The style, else what a rep-out, a weight-finding set or a deload set is; nil for the rest.
    public static func of(_ prescription: SetPrescription) -> SetChip? {
        if let style = prescription.style { return .style(style) }
        return switch prescription.kind {
        case .repOut: prescription.stopAtFormBreakdown ? .toFormBreakdown : .asManyAsYouCan
        case .findingWeight: .findWeight
        case .deload: .easy
        default: nil
        }
    }
}

/// What the dock's header says about the set in front of you.
public struct LoggerHeader: Equatable, Sendable {
    public enum Label: Equatable, Sendable {
        case warmup(number: Int, count: Int)
        case repOut(stopAtFormBreakdown: Bool)
        case pickWeight(reps: Int)
        case findingWeight(number: Int, count: Int)
        case work(number: Int, count: Int, style: SetStyle?)
    }

    public var label: Label
    /// Nil for a warm-up.
    public var lastTime: LoggedSet?
    /// Plate-paired strength work, at the draft's load.
    public var platesPerSide: [Double]?

    public static func of(
        _ item: LiveItem, set index: Int, exercise: Exercise, draftLoadKg: Double, increments: GymIncrements,
        lastTime: (_ setNumber: Int) -> LoggedSet?
    ) -> LoggerHeader {
        let set = item.sets[index]
        let work = item.sets.filter { $0.prescription.kind != .warmup }
        let position = item.sets[...index].filter {
            $0.prescription.kind == set.prescription.kind || set.prescription.kind != .warmup && $0.prescription.kind != .warmup
        }.count
        let label: Label =
            switch set.prescription.kind {
            case .warmup:
                .warmup(
                    number: item.sets[...index].filter { $0.prescription.kind == .warmup }.count,
                    count: item.sets.filter { $0.prescription.kind == .warmup }.count)
            case .repOut:
                .repOut(stopAtFormBreakdown: set.prescription.stopAtFormBreakdown)
            case .findingWeight:
                set.prescription.loadKg == nil
                    ? .pickWeight(reps: set.prescription.targetReps) : .findingWeight(number: position, count: work.count)
            default: .work(number: position, count: work.count, style: set.prescription.style)
            }
        let last = set.prescription.kind == .warmup ? nil : lastTime(position)
        let plates = exercise.equipment.platePaired && item.plan.isStrength ? increments.platesPerSide(draftLoadKg) : nil
        return LoggerHeader(label: label, lastTime: last, platesPerSide: plates)
    }
}

/// The set after a rest, as the rest's dock and Floor mode name it.
public struct NextSetFacts: Equatable, Sendable {
    public var warmup: Bool
    /// Work sets counted from 1, this one included.
    public var number: Int
    public var count: Int
    public var style: SetStyle?
    public var exerciseID: String
    /// Named when it isn't the rest's exercise: a superset's partner, the next exercise.
    public var otherExercise: Bool
    public var repOut: Bool
    public var stopAtFormBreakdown: Bool
    /// Its prescription as the first set alone: a rest-pause or drop set's parts are left off.
    public var target: SetPrescription
    public var platesPerSide: [Double]?
    public var plateUnit: WeightUnit
    /// The empty bar the plates go on, in `plateUnit`.
    public var barWeight: Double?

    /// The set that comes after a rest, or nil when there's none or it's a conditioning piece or a mobility test.
    public static func after(
        _ rest: RestState, in live: LiveSession, catalog: ExerciseCatalog, increments: (Exercise) -> GymIncrements
    ) -> NextSetFacts? {
        guard let position = live.current else { return nil }
        let item = live.items[position.item]
        guard item.sets.indices.contains(position.set), item.plan.conditioning == nil, item.mobilityTest == nil else { return nil }
        let set = item.sets[position.set]
        let exercise = catalog.resolve(item.exerciseID)
        let increments = increments(exercise)
        let work = item.sets.filter { $0.prescription.kind != .warmup }
        let number = item.sets[...position.set].filter { $0.prescription.kind != .warmup }.count
        var first = set.prescription
        first.parts = nil
        return NextSetFacts(
            warmup: set.prescription.kind == .warmup, number: number, count: work.count, style: set.prescription.style,
            exerciseID: item.exerciseID, otherExercise: item.id != rest.itemID, repOut: set.prescription.kind == .repOut,
            stopAtFormBreakdown: set.prescription.stopAtFormBreakdown, target: first,
            platesPerSide: exercise.equipment.platePaired ? increments.platesPerSide(set.prescription.loadKg ?? 0) : nil,
            plateUnit: increments.gym.unit,
            barWeight: exercise.equipment.platePaired ? increments.gym.unit.fromKilograms(increments.barKg) : nil)
    }
}

/// The set a rest follows, and whether Undo takes it back.
public struct JustLoggedFacts: Equatable, Sendable {
    public var warmup: Bool
    /// Work sets counted from 1.
    public var number: Int
    public var rating: SetRating?
    /// A rep-out's reps.
    public var repOutReps: Int?
    public var undoable: Bool

    public static func of(item index: Int, set: Int, in live: LiveSession) -> JustLoggedFacts? {
        guard live.items.indices.contains(index), live.items[index].sets.indices.contains(set),
            let logged = live.items[index].sets[set].logged
        else { return nil }
        let sets = live.items[index].sets
        let undoable = live.undoableSet.map { $0.item == index && $0.set == set } ?? false
        if logged.kind == .warmup { return JustLoggedFacts(warmup: true, number: 0, rating: nil, repOutReps: nil, undoable: undoable) }
        let number = sets[...set].filter { $0.prescription.kind != .warmup }.count
        return JustLoggedFacts(
            warmup: false, number: number, rating: logged.rating, repOutReps: logged.kind == .repOut ? logged.reps : nil, undoable: undoable)
    }

    /// The set last logged in an exercise (the one a rest follows), or nil when none is.
    public static func after(_ rest: RestState, in live: LiveSession) -> JustLoggedFacts? {
        guard let index = live.item(rest.itemID) else { return nil }
        let sets = live.items[index].sets
        let logged = sets.indices.filter { sets[$0].logged != nil }
        guard let set = logged.max(by: { (sets[$0].logged?.date ?? .distantPast) < (sets[$1].logged?.date ?? .distantPast) }) else { return nil }
        return of(item: index, set: set, in: live)
    }

    /// The set Undo would take back, when there's one: what the dock shows once every set is done.
    public static func undoable(in live: LiveSession) -> JustLoggedFacts? {
        guard let (item, set, _) = live.undoableSet else { return nil }
        return of(item: item, set: set, in: live)
    }
}

/// When each session reached mobility and whether Do it was said here. Kept on this device alone and
/// not persisted.
public struct MobilityQuestion: Equatable, Sendable {
    /// Live sessions whose mobility prompt was answered "Do it".
    public private(set) var accepted: Set<UUID> = []
    /// When the session running reached its mobility block, by its id (`LiveSession.mobilityReached(since:)`):
    /// the moment the question before it is settled.
    public private(set) var reached: [UUID: Date] = [:]

    public init() {}

    /// Notes when the session reached mobility, on the change that brought it there (a set logged or
    /// skipped, Skip, a copy from the Watch, the session started or picked up after a relaunch), and
    /// forgets it once the session moves on.
    public mutating func note(_ live: LiveSession?) {
        var next: [UUID: Date] = [:]
        if let live, let at = live.mobilityReached(since: reached[live.id]) { next[live.id] = at }
        if next != reached { reached = next }
    }

    /// "Do it", remembered for this session so it isn't asked again.
    public mutating func accept(_ live: LiveSession?) {
        guard let id = live?.id else { return }
        accepted.insert(id)
    }

    /// Whether the session screens ask before mobility: asked as of the moment the session reached it,
    /// so a block reached with time for it runs like any other, and the hour passing partway through a
    /// drill never interrupts it. Not once answered "Do it" here.
    public func asks(_ live: LiveSession?) -> Bool {
        guard let live, let reached = reached[live.id], !accepted.contains(live.id) else { return false }
        return live.mobilityAsks(now: reached)
    }

    /// The question's words, the time in them as of `now` ("You're at 0:55"); nil when it isn't asked.
    public func text(_ live: LiveSession?, now: Date) -> String? {
        asks(live) ? live?.mobilityPromptText(now: now) : nil
    }
}

/// What a typed number in the dock is taken as.
public enum SessionEntry {
    /// A typed load in kg, from a number in `unit`: as typed to a hundredth of the unit, not rounded to
    /// the gym's steps (the person knows what they lifted; − and + carry on from it onto the steps).
    /// Nil when negative or past `GymIncrements.maximumLoadKg`.
    public static func load(_ value: Double, unit: WeightUnit) -> Double? {
        guard value >= 0, unit.toKilograms(value) <= GymIncrements.maximumLoadKg else { return nil }
        return unit.toKilograms((value * 100).rounded() / 100)
    }

    /// Typed reps: a whole number from 0, at most 100; nil when negative.
    public static func reps(_ value: Int) -> Int? {
        guard value >= 0 else { return nil }
        return min(value, 100)
    }

    /// The thermometer's typed reading, in °C: from °F when `fahrenheit`, then held within 30...120.
    public static func temperature(_ value: Double, fahrenheit: Bool) -> Double {
        min(120, max(30, fahrenheit ? (value - 32) * 5 / 9 : value))
    }
}
