import Foundation
import SystemCore

/// A running fast from now until it's over, if nobody says anything more: for a phone that shows it, and says its hours, with the app
/// closed, where nobody works it out again. Food that's logged for later is in it: at its time dessert moves the fast's start, as the meal
/// it began from goes on, and a meal ends it. ``Fasting/runs(_:entries:now:)`` says the same when it's asked then.
///
/// The iPhone asks again only when it's opened, and until then says the hours of the start it knew.
public struct FastOutlook: Hashable, Sendable {
    /// The fast as it is from a moment on.
    public struct Part: Hashable, Sendable {
        public var from: Date
        public var fast: Fast
    }

    /// The fast as it is now, then one for each food logged for later that moves its start. Never empty.
    public let parts: [Part]
    /// When it's over (``Fasting/overAt(_:nextMeal:)``).
    public let over: Date
    /// The fast as the last of `parts` has it.
    private let last: Fast

    /// The fast's own.
    public var id: UUID { last.id }

    /// `fast` is as it's stored, and `log` split at `now`, or before it with no food's time come since. Nil when it isn't running then.
    public init?(_ fast: Fast, log: FoodLog, now: Date) {
        // A day back is further than a run of food goes, and spares looking through years of it again for each food.
        let recent = log.eaten.filter { $0.date > fast.start.addingTimeInterval(-86_400) }
        let later = log.upcoming.sorted { $0.date < $1.date }
        func running(at now: Date, _ entries: [FoodEntry]) -> Fast? { Fasting.active(Fasting.runs([fast], entries: entries, now: now))?.fast }
        guard var last = running(at: now, recent) else { return nil }
        var parts = [Part(from: now, fast: last)]
        for (index, food) in later.enumerated() {
            guard let then = running(at: food.date, recent + later[...index]) else { break }
            if then != last { parts.append(Part(from: food.date, fast: then)) }
            last = then
        }
        self.parts = parts
        self.last = last
        over = Fasting.overAt(last, nextMeal: log.nextMeal(since: last.start))
    }

    /// Its face now, and from each moment that it's another: a phase begins, or its start moves.
    public var faces: [(from: Date, face: FastFace)] {
        parts.enumerated().flatMap { index, part in
            let until = index + 1 < parts.count ? parts[index + 1].from : over
            let phases = FastPhase.allCases.map { part.fast.start.addingTimeInterval($0.startHours * 3600) }
            return ([part.from] + phases.filter { $0 > part.from && $0 < until }).map {
                ($0, FastFace(Fasting.status(part.fast, now: $0.justPast)))
            }
        }
    }

    /// A reminder still to come, on a phone that has to know by itself whether it's been given and whether it's worth giving late.
    public struct Reminder: Hashable, Sendable {
        public var reminder: FastReminder
        public var fast: UUID
        /// Which of the fast's hours it is, whatever time that comes to: "phase-12", "goal-16". The reminder's id has its time in it and is
        /// another once the start has moved, and nobody is told twice that they're twelve hours in.
        public var hour: String
        /// Only the newest of a fast's hours is worth giving, and none once it's over.
        public var until: Date
    }

    /// The reminders still to come, soonest first: those of the start as the last dessert leaves it, before which none of them comes.
    public var reminders: [Reminder] {
        guard let now = parts.first?.from else { return [] }
        // Up to when it's over, which is an end that's ahead of the clock too, and not only the next meal.
        let reminders = Fasting.reminders(last, nextMeal: over, now: now)
        return zip(reminders, reminders.dropFirst().map(\.milestone.at) + [over]).map { reminder, until in
            Reminder(reminder: reminder, fast: id, hour: reminder.milestone.kind.hour(goalHours: last.goalHours), until: until)
        }
    }
}

extension FastMilestone.Kind {
    fileprivate func hour(goalHours: Double) -> String {
        switch self {
        case .phase(let phase): "phase-\(Int(whole: phase.startHours))"
        // With its hours: a goal that's raised once it's been reached is reached again.
        case .goal: "goal-\(Int(whole: goalHours))"
        }
    }
}

extension FastReading {
    /// All that a widget says from now on with nothing more logged: a reading now, and one from each moment that it changes by itself but
    /// for its clock and its ruler. `snapshot` is as it was written, with the food for later as far ahead as there is any, and `outlook` the
    /// running fast's. `until` is when there's nothing to count from any more, as after a fast that's forgotten with no meal before it: nil
    /// while the next one takes over, or the last goes on. Empty with nothing to count from.
    public static func ahead(from now: Date, snapshot: MacroSnapshot, outlook: FastOutlook?) -> [(from: Date, until: Date?, reading: FastReading)] {
        let over = outlook?.over
        // Each part with the snapshot as it'll be then: when the start has moved, it's to the end of the meal the fast began from.
        let parts: [(from: Date, snapshot: MacroSnapshot)] =
            outlook?.parts.enumerated().map { index, part in
                var shown = snapshot
                (shown.fastStart, shown.fastGoalHours) = (part.fast.start, part.fast.goalHours)
                if index > 0 { shown.lastMealEnd = part.fast.start }
                return (part.from, shown)
            } ?? [(now, snapshot)]
        let end = ([now, over].compactMap { $0 } + (snapshot.later ?? []).map(\.date)).max() ?? now
        let dates = parts.flatMap { moments(from: now, horizon: end.timeIntervalSince(now) + 1, snapshot: $0.snapshot, over: over) }

        var readings: [(from: Date, until: Date?, reading: FastReading)] = []
        for date in Set(dates).sorted() {
            guard let shown = parts.last(where: { $0.from <= date })?.snapshot else { continue }
            guard let reading = at(date.justPast, snapshot: shown, over: over) else {
                if let last = readings.indices.last, readings[last].until == nil { readings[last].until = date }
                continue
            }
            if let last = readings.last, last.until == nil, last.reading.saysTheSame(as: reading) { continue }
            readings.append((date, nil, reading))
        }
        return readings
    }

    /// Whether two readings are of one thing in one phase, however long it's been.
    private func saysTheSame(as other: FastReading) -> Bool {
        (kind, from, goalHours) == (other.kind, other.from, other.goalHours) && phase == other.phase
    }
}

extension Date {
    /// A thousandth of a second on. A phase begins at the start and so many hours, and that sum less the start can come to a hair under them.
    fileprivate var justPast: Date { addingTimeInterval(0.001) }
}
