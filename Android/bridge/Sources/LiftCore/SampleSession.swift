import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

/// What can go wrong at the bridge: a word from the other side that LiftEngine has no meaning for, or a store that
/// couldn't be read or written. Kotlin maps each case to a `BridgeProblem` (`Bridge.kt`'s `problem()`).
public enum LiftCoreError: Error, Equatable {
    /// Not one of SetRating's raw values ("green", "orange", "red").
    case unknownRating(String)
    /// Not a time zone identifier Foundation knows ("Europe/Oslo").
    case unknownTimeZone(String)
    /// The store's file couldn't be opened, read or written: SQLite's or the file system's words, for the log.
    case storage(String)
    /// The store's file was written by a newer version of the app. It isn't opened or changed.
    case newerData
    /// A request that isn't what the bridge sends: JSON that doesn't decode, or a step or name LiftEngine has no
    /// meaning for. The words are the decoder's or the name's, for the log.
    case invalidRequest(String)
}

/// A novice's first assessment day, built as LiftEngineTests' `liveSessionAdaptsAndRecords` builds one, and
/// run set by set: Stadig Lift on Android shows it before it has programs of its own, and keeps it once finished
/// (`finish(into:nowMillis:)`). Times cross as milliseconds since 1970, as Java keeps them. Not safe to share
/// between threads: one caller at a time.
public final class SampleSession {
    // Internal, not public, so jextract gives Java none of them; `finish` (SampleSession+Store.swift) reads the live
    // session and the zone.
    var live: LiveSession
    let environment: SessionEnvironment
    /// The sample lifter's, so every load on the screen is in kilograms.
    let unit = SampleData.profile.units.weight
    /// The zone the session started in, which its record keeps, so its day stays put when the phone travels.
    let zone: TimeZone

    public init(startMillis: Int64, timeZoneID: String) throws(LiftCoreError) {
        guard let zone = TimeZone(identifier: timeZoneID) else { throw .unknownTimeZone(timeZoneID) }
        self.zone = zone
        let now = Self.date(startMillis)
        let day = Day(now, timeZone: zone)
        let catalog = ExerciseCatalog()
        let program = ProgramGenerator.generate(SampleData.input(catalog: catalog, start: day))
        let context = SampleData.context(catalog: catalog)
        guard let first = program.days.first else { preconditionFailure("The sample program has no days") }
        live = LiveSession(plan: SessionPlanner.plan(first, of: program, on: day, context: context), device: "Android", now: now)
        environment = SampleData.environment(context)
    }

    /// The screen as it stands, as `BridgeJSON` of a `SessionScreen`: what Kotlin decodes.
    public func screen() -> String { BridgeJSON.string(state) }

    /// Logs the current set at its prescribed reps and load, and returns the screen after it. Once the session is
    /// complete there is nothing to log, and the screen comes back as it was.
    public func log(rating: String, nowMillis: Int64) throws(LiftCoreError) -> String {
        guard let rated = SetRating(rawValue: rating) else { throw .unknownRating(rating) }
        if let (item, set) = live.current {
            let prescription = live.items[item].sets[set].prescription
            live.log(
                item: item, set: set, reps: prescription.targetReps, loadKg: prescription.loadKg, rating: rated,
                seconds: prescription.seconds, environment: environment, now: Self.date(nowMillis))
        }
        return screen()
    }

    /// The screen as a value; `screen()` is its JSON.
    var state: SessionScreen {
        let prompt: SetView?
        do {
            prompt = try live.current.map { try SetView(item: live.items[$0.item], set: $0.set, catalog: environment.catalog, unit: unit) }
        } catch {
            // The sample lifter's loads are fixed and finite: a failure here is a programmer error.
            preconditionFailure("The sample session has a load that isn't a number: \(error)")
        }
        return SessionScreen(
            title: live.plan.title, prompt: prompt, done: live.items.reduce(0) { $0 + $1.sets.count { !$0.isOpen } },
            total: live.items.reduce(0) { $0 + $1.sets.count }, isComplete: live.isComplete)
    }

    static func date(_ millis: Int64) -> Date { Date(timeIntervalSince1970: TimeInterval(millis) / 1000) }
}
