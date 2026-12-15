import ExerciseLibrary
import Foundation
import SystemCore

// A cardio piece on the Watch: its clock, what the wrist is tapped for while it runs, the entry after it and what's logged of
// it. The Watch draws it and keeps the two in `WatchModel`; what they mean is here, with tests.

/// A countdown or stopwatch the Watch is running for one item: a timed drill or a cardio piece. Stored with the Watch's
/// session, so it goes on with the app closed.
public struct ItemTimer: Codable, Hashable, Sendable {
    public var item: UUID
    public var set: Int
    public var started: Date
    /// When Done was tapped on a cardio piece still to be rated, so one relaunched at "How did it go?" hasn't gone on
    /// meanwhile. A drill is logged with its Done and never has one.
    public var ended: Date?

    public init(item: UUID, set: Int, started: Date, ended: Date? = nil) {
        self.item = item
        self.set = set
        self.started = started
        self.ended = ended
    }

    /// Whether it goes on when the phone sends its session again, which doesn't know of this clock: not once its set is
    /// logged, skipped or gone, nor on another exercise.
    public func goesOn(from before: LiveSession, to after: LiveSession) -> Bool {
        guard let was = before.items.first(where: { $0.id == item }), let now = after.items.first(where: { $0.id == item }) else { return false }
        return now.exerciseID == was.exerciseID && !now.skipped && now.sets.indices.contains(set) && now.sets[set].isOpen
    }
}

/// The cardio piece being entered on the Watch. Its clock is the Watch's `ItemTimer`, or the phone's while the Watch has none
/// for it, so an entry can always be made again from the clock; only the numbers put right since Done are kept here. The phone
/// can log, skip or swap the piece at any moment, so an entry is only gone on with for the item, the exercise and the clock it
/// was made for.
public struct CardioEntry: Hashable, Sendable {
    public var draft: CardioDraft
    private let item: UUID
    private let exerciseID: String

    /// The entry for an item: `held` while it's still for it, or a new one as far as the clock has got. Not told apart by the
    /// set, which is a new one after a swap there and back on the phone while they never left the machine. Nil when there's no
    /// cardio there to do.
    public init?(for item: LiveItem, clock: ItemTimer?, held: CardioEntry?, exercise: Exercise, distance: DistanceUnit) {
        guard let plan = item.cardioPlan, let next = item.nextSet else { return nil }
        let own = clock?.item == item.id ? clock : nil
        // Started on the phone, it's timed from there; a Done here, or going on after one there, makes a clock of its own.
        let started = own?.started ?? item.cardioStarted
        let ended = own == nil ? item.cardioEnded : own?.ended
        if let held, held.item == item.id, held.exerciseID == item.exerciseID, held.draft.started == started, held.draft.finished == ended {
            self = held
            return
        }
        var draft = CardioDraft(setID: item.sets[next].id, plan: plan, exercise: exercise, distance: distance)
        if let started { draft.start(now: started) }
        if let ended { draft.finish(now: ended) }
        self.draft = draft
        self.item = item.id
        exerciseID = item.exerciseID
    }

    /// Half a second, as `CardioDraft` gives its ratings: the button a tap brings up is under the finger that tapped, and
    /// Double Tap presses it too. With the clock set back since, it doesn't wait for it to come round.
    private static func isMeant(_ now: Date, since: Date) -> Bool {
        let seconds = now.timeIntervalSince(since)
        return seconds < 0 || seconds >= 0.5
    }

    /// Done: the Watch's timer, stopped. Nil when it isn't running, or hardly is.
    public func done(now: Date) -> ItemTimer? {
        guard draft.stage == .running, let started = draft.started, Self.isMeant(now, since: started) else { return nil }
        return ItemTimer(item: item, set: 0, started: started, ended: now)
    }

    /// Whether Done can be taken back: there was a clock, and there's still all of it to confirm.
    public var canKeepGoing: Bool { draft.stage == .confirming && draft.started != nil }

    /// A Done pressed by mistake taken back: the timer as it was, the time since counted with the rest. Nil when it can't be,
    /// or in the moment the same tap could have pressed both.
    public func keptGoing(now: Date) -> ItemTimer? {
        guard canKeepGoing, let started = draft.started, let finished = draft.finished, Self.isMeant(now, since: finished) else { return nil }
        return ItemTimer(item: item, set: 0, started: started)
    }
}

extension CardioDraft {
    /// A number's name with its unit, where the name doesn't say it already: "Floors", "Pace · /500 m". For the Watch, with no
    /// room for the unit beside the number.
    public func caption(_ field: Field) -> String {
        let name = label(field)
        guard let symbol = symbol(field), let word = name.lowercased().split(separator: " ").first, !symbol.hasPrefix(word) else { return name }
        return "\(name) · \(symbol)"
    }
}

extension LiveItem {
    /// A cardio item's plan; its minutes alone for one kept from before they had one. Nil for anything else.
    public var cardioPlan: ConditioningPlan? {
        if let plan = plan.conditioning { return plan }
        guard plan.role == .conditioning else { return nil }
        return ConditioningPlan(minutes: max(1, (plan.seconds ?? 600) / 60), zones: 2...3, style: .steady)
    }

    /// Whether the Watch offers another exercise for it: a lift or a cardio piece with something left to do.
    public var offersSwap: Bool { !isDone && (plan.isStrength || plan.conditioning != nil) }
}

/// What the wrist is tapped for while a cardio piece runs.
public enum CardioCue: Hashable, Sendable {
    /// Its minutes are up.
    case timeUp
    /// An interval's hard part begins, or its easy one.
    case work, easy
}

extension ConditioningPlan {
    /// Whether it's for a time: intervals, a steady first time on a machine, one held to the minutes the day has, and a plan
    /// from before there were targets. One that runs until an amount isn't: the machine says when that's reached.
    public var isTimed: Bool {
        guard style != .intervals, let target else { return true }
        return target.kind == .baseline || target.kind == .held || target.amount == nil
    }

    /// The next tap after `now`, for a piece started at `started`; nil once its minutes are up, and always for one that runs
    /// until an amount. No round begins as the minutes end.
    public func nextCue(started: Date, after now: Date) -> (date: Date, cue: CardioCue)? {
        let end = started.addingTimeInterval(TimeInterval(minutes * 60))
        guard isTimed, end > now else { return nil }
        if let (work, easy) = interval {
            let cycle = Double(work + easy)
            let round = started.addingTimeInterval((now.timeIntervalSince(started) / cycle).rounded(.down) * cycle)
            let workEnds = round.addingTimeInterval(Double(work))
            let next: (date: Date, cue: CardioCue) = workEnds > now ? (workEnds, .easy) : (round.addingTimeInterval(cycle), .work)
            if next.date < end { return next }
        }
        return (end, .timeUp)
    }

    /// Which part of an interval it's in and the seconds left of it; nil for a steady piece.
    public func phase(elapsed: TimeInterval) -> (work: Bool, left: Int)? {
        guard let (work, easy) = interval else { return nil }
        let into = Int(max(0, elapsed)) % (work + easy)
        return into < work ? (true, work - into) : (false, work + easy - into)
    }

    private var interval: (work: Int, easy: Int)? {
        guard style == .intervals, let workSeconds, let restSeconds, workSeconds > 0, restSeconds > 0 else { return nil }
        return (workSeconds, restSeconds)
    }
}

extension LiveSession {
    /// The clock the phone started on the cardio piece in front, for the Watch to tap by while it has none of its own.
    public var phonesCardioClock: ItemTimer? {
        guard let current, let started = items[current.item].cardioStarted else { return nil }
        return ItemTimer(item: items[current.item].id, set: current.set, started: started, ended: items[current.item].cardioEnded)
    }

    /// What the Watch logs a cardio piece with: the time and the numbers confirmed, the exercise they're for, in case the phone
    /// has swapped it by the time they get there, the heart rate while its clock ran, and when Done was tapped.
    public func logging(_ logged: CardioDraft.Logged, item index: Int, zones: HeartRateZones) -> SessionChange.Kind? {
        guard items.indices.contains(index) else { return nil }
        return .logConditioning(
            item: items[index].id, minutes: logged.minutes, averageHeartRate: averageHeartRate(from: logged.from, to: logged.to),
            zoneMinutes: zoneMinutes(from: logged.from, to: logged.to, zones: zones), result: logged.result,
            exerciseID: items[index].exerciseID, doneAt: logged.to)
    }
}
