import ExerciseLibrary
import Foundation
import SystemCore

// A cardio piece on the Watch: its clock, what the wrist is tapped for while it runs, the entry after it and what's logged of
// it. The Watch draws it and keeps the two in `WatchModel`; what they mean is here, with tests.

/// A countdown or stopwatch the Watch is running for one item: a timed drill or a cardio piece. Stored with a session of the
/// Watch's own, so it goes on with the app closed. A session the phone runs isn't stored here, so there a relaunch of the
/// Watch app loses it, and what's left is the phone's clock, if it was started there.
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

    /// As it was written, its dates within the ages a session's are (`LiveSession.ages`): the seconds since are a whole number. It's read
    /// with the session at every launch of the Watch app, and which of them is damaged only the session can say (`held`).
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func date(_ date: Date) -> Date { clamp(date, LiveSession.ages.lowerBound, LiveSession.ages.upperBound) }
        item = try c.decode(UUID.self, forKey: .item)
        set = try c.decode(Int.self, forKey: .set)
        started = date(try c.decode(Date.self, forKey: .started))
        ended = try c.decodeIfPresent(Date.self, forKey: .ended).map(date)
    }

    /// The clock as the session it was stored with has it: a date from another age is the session's start or its last change, as its own
    /// pieces' are (`LiveSession.held`).
    public func held(in session: LiveSession) -> ItemTimer {
        ItemTimer(item: item, set: set, started: session.held(started), ended: ended.map(session.held))
    }

    /// Whether it goes on after a change to the session, made here or on the phone: not once its set is logged, skipped or
    /// gone, nor on another exercise. A running cardio clock is stopped by a set of anything else, as the phone's is
    /// (`LiveSession.stopRunningCardio`), and one that's done stays for its numbers. A drill's countdown goes on only in front:
    /// it would go off behind the next exercise, and show again on the way back.
    public func goesOn(from before: LiveSession, to after: LiveSession) -> Bool {
        guard let was = before.items.first(where: { $0.id == item }), let now = after.items.first(where: { $0.id == item }) else { return false }
        guard now.exerciseID == was.exerciseID, !now.skipped, now.sets.indices.contains(set), now.sets[set].isOpen else { return false }
        if now.cardioPlan == nil { return after.current.map { after.items[$0.item].id } == item }
        return ended != nil || !after.hasLogged(besides: item, since: started, beyond: before)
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
        let (started, ended) = item.cardioClock(clock)
        if let held, held.item == item.id, held.exerciseID == item.exerciseID, held.draft.started == started, held.draft.finished == ended {
            self = held
            return
        }
        var draft = CardioDraft(setID: item.sets[next].id, plan: plan, exercise: exercise, distance: distance)
        draft.setClock(from: started, to: ended)
        self.draft = draft
        self.item = item.id
        exerciseID = item.exerciseID
    }

    /// Done: the Watch's timer, stopped. Nil when it isn't running, or hardly is (`CardioDraft.finish`): Double Tap presses the
    /// button a tap brought up, too.
    public func done(now: Date) -> ItemTimer? {
        var draft = draft
        guard draft.stage == .running, let started = draft.started else { return nil }
        draft.finish(now: now)
        return draft.finished.map { ItemTimer(item: item, set: 0, started: started, ended: $0) }
    }

    /// Whether Done can be taken back (`LiveSession.offersKeepGoing`).
    public func offersKeepGoing(in live: LiveSession) -> Bool {
        live.items.firstIndex { $0.id == item }.map { live.offersKeepGoing(draft, item: $0) } ?? false
    }

    /// A Done pressed by mistake taken back (`CardioDraft.keepGoing`): the timer as it was. Nil when it can't be.
    public func keptGoing(in live: LiveSession, now: Date) -> ItemTimer? {
        var draft = draft
        guard offersKeepGoing(in: live), draft.keepGoing(now: now) else { return nil }
        return draft.started.map { ItemTimer(item: item, set: 0, started: $0) }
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

    /// A cardio piece's clock as the Watch goes by it, for its face and its taps alike: the Watch's own when it's for this
    /// piece, else the phone's, for one started there. A Done here, or going on after one there, makes it the Watch's own.
    public func cardioClock(_ timer: ItemTimer?) -> (started: Date?, ended: Date?) {
        if let timer, timer.item == id { return (timer.started, timer.ended) }
        return (cardioStarted, cardioEnded)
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

    /// What it asks for while it runs. An interval's pattern and its minutes are on the face by then with the clock, where
    /// there's no room for both: "Level 10 for 8 rounds".
    public var runningSummary: String {
        guard style == .intervals, target != nil, let end = summary.range(of: " · ") else { return summary }
        return String(summary[..<end.lowerBound])
    }

    /// The next tap after `now`, for a piece started at `started`; nil once its minutes are up, and always for one that runs
    /// until an amount. No round begins as the minutes end.
    public func nextCue(started: Date, after now: Date) -> (date: Date, cue: CardioCue)? {
        let end = started.addingTimeInterval(TimeInterval(minutes * 60))
        // Started on a phone whose time is a little ahead, it hasn't begun here yet.
        let now = max(now, started)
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
    /// The next tap on the wrist for the cardio piece in front, by the clock its face shows (`LiveItem.cardioClock`). Nil when
    /// that isn't running, or it's something else in front: a clock left running behind another exercise taps for nothing.
    public func nextCardioCue(_ timer: ItemTimer?, after now: Date) -> (date: Date, cue: CardioCue)? {
        guard let current, let plan = items[current.item].cardioPlan else { return nil }
        let clock = items[current.item].cardioClock(timer)
        guard let started = clock.started, clock.ended == nil else { return nil }
        return plan.nextCue(started: started, after: now)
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

    /// The same for each piece done and not rated (`logUnrated`), to send before the iPhone is asked to finish its session: the
    /// phone doesn't know of a Done tapped on the Watch until the piece is logged.
    public func loggingUnrated(_ timer: ItemTimer?, zones: HeartRateZones) -> [SessionChange.Kind] {
        items.indices.compactMap { index in
            CardioDraft.unrated(items[index], timer: timer).flatMap { logging($0, item: index, zones: zones) }
        }
    }
}

/// Which of a cardio piece's numbers the Watch's crown may turn while they're confirmed: only one that's on the screen. The
/// ratings are under them, and a crown turned to get there mustn't change a number nobody can see, so a number scrolled away
/// can't be given the crown either, by a tap or by the system.
public struct CrownNumbers: Hashable, Sendable {
    /// The one it begins with: what's still to fill in, or else the amount, the likeliest to have come out differently. None
    /// with only the time, which the clock has right, so there the crown scrolls.
    public private(set) var first: CardioDraft.Field?
    private var onScreen: Set<CardioDraft.Field> = []

    public init(_ draft: CardioDraft) {
        let numbers = draft.fields.filter { $0 == .intensity || $0 == .amount }
        first = draft.stage == .howFar ? .amount : numbers.first { draft.value($0) == nil } ?? numbers.last
    }

    /// Whether the crown can be given to it. The first one can before it's known to be on the screen, as the screen opens.
    public func takes(_ field: CardioDraft.Field) -> Bool { onScreen.contains(field) || first == field }

    /// A number came on the screen, or left it. One that never was on it is never heard of.
    public mutating func show(_ field: CardioDraft.Field, _ visible: Bool) {
        if visible {
            onScreen.insert(field)
        } else {
            onScreen.remove(field)
            if first == field { first = nil }
        }
    }

    /// The steps a turn of the crown makes of a number. Nil, changing nothing, when it isn't on the screen: the crown is to be
    /// let go of, and then scrolls.
    public mutating func turn(_ field: CardioDraft.Field, from old: Double, to new: Double) -> Int? {
        guard onScreen.contains(field) else {
            if first == field { first = nil }
            return nil
        }
        return Int(new.rounded()) - Int(old.rounded())
    }
}
