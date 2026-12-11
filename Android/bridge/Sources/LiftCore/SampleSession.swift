import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

/// What can go wrong at the bridge: a word from the other side that LiftEngine has no meaning for.
public enum LiftCoreError: Error, Equatable {
    /// Not one of SetRating's raw values ("green", "orange", "red").
    case unknownRating(String)
    /// Not a time zone identifier Foundation knows ("Europe/Oslo").
    case unknownTimeZone(String)
}

/// One set as the person sees it before doing it.
public struct SetPrompt: Equatable, Sendable {
    public var exerciseName: String
    /// 1-based, counted apart for warm-ups and work as the Watch counts them: "Warm-up 1 of 2", "Set 2 of 3".
    public var setNumber: Int32
    public var setCount: Int32
    public var targetReps: Int32
    /// Nil when the set has no load to show: a bodyweight set, or a weight still to be found.
    public var loadKg: Double?
    public var isWarmup: Bool
}

extension SetPrompt {
    init(item: LiveItem, set index: Int, catalog: ExerciseCatalog) {
        let prescription = item.sets[index].prescription
        let warmup = prescription.kind == .warmup
        let group = item.sets.indices.filter { (item.sets[$0].prescription.kind == .warmup) == warmup }
        self.init(
            exerciseName: catalog.resolve(item.exerciseID).name, setNumber: Int32(clamping: (group.firstIndex(of: index) ?? 0) + 1),
            setCount: Int32(clamping: group.count), targetReps: Int32(clamping: prescription.targetReps), loadKg: prescription.loadKg,
            isWarmup: warmup)
    }
}

/// A novice's first assessment day, built as LiftEngineTests' `liveSessionAdaptsAndRecords` builds one, and
/// run set by set: Stadig Lift on Android shows it before it has a store of its own. Times cross as
/// milliseconds since 1970, as Java keeps them. Not safe to share between threads: one caller at a time.
public final class SampleSession {
    private var live: LiveSession
    private let environment: SessionEnvironment

    public init(startMillis: Int64, timeZoneID: String) throws(LiftCoreError) {
        guard let zone = TimeZone(identifier: timeZoneID) else { throw .unknownTimeZone(timeZoneID) }
        let now = Self.date(startMillis)
        let day = Day(now, timeZone: zone)
        let catalog = ExerciseCatalog(exercises: SampleData.library)
        let program = ProgramGenerator.generate(SampleData.input(catalog: catalog, start: day))
        let context = SampleData.context(catalog: catalog)
        guard let first = program.days.first else { preconditionFailure("The sample program has no days") }
        live = LiveSession(plan: SessionPlanner.plan(first, of: program, on: day, context: context), device: "Android", now: now)
        environment = SampleData.environment(context)
    }

    public var title: String { live.plan.title }

    public var isComplete: Bool { live.isComplete }

    /// Every set the session walks through, warm-ups included, so the two meet once it's complete.
    public var setsDone: Int32 { Int32(clamping: live.items.reduce(0) { $0 + $1.sets.count { !$0.isOpen } }) }

    public var setsTotal: Int32 { Int32(clamping: live.items.reduce(0) { $0 + $1.sets.count }) }

    /// The next open set, warm-ups included; nil once complete.
    public func current() -> SetPrompt? {
        guard let (item, set) = live.current else { return nil }
        return SetPrompt(item: live.items[item], set: set, catalog: environment.catalog)
    }

    /// Logs the current set at its prescribed reps and load. Returns the next prompt.
    public func log(rating: String, nowMillis: Int64) throws(LiftCoreError) -> SetPrompt? {
        guard let rated = SetRating(rawValue: rating) else { throw .unknownRating(rating) }
        guard let (item, set) = live.current else { return nil }
        let prescription = live.items[item].sets[set].prescription
        live.log(
            item: item, set: set, reps: prescription.targetReps, loadKg: prescription.loadKg, rating: rated, seconds: prescription.seconds,
            environment: environment, now: Self.date(nowMillis))
        return current()
    }

    private static func date(_ millis: Int64) -> Date { Date(timeIntervalSince1970: TimeInterval(millis) / 1000) }
}
