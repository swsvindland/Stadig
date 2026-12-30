import Foundation
import SystemCore

/// When in the day a dose is taken. Each has a time of its own, for reminders and for doses marked
/// on a day being caught up.
public enum DoseTime: String, Codable, Sendable, CaseIterable, Comparable, Identifiable {
    case morning, midday, afternoon, evening, bedtime

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .morning: "Morning"
        case .midday: "Midday"
        case .afternoon: "Afternoon"
        case .evening: "Evening"
        case .bedtime: "Bedtime"
        }
    }

    public var symbol: String {
        switch self {
        case .morning: "sunrise"
        case .midday: "sun.max"
        case .afternoon: "sun.min"
        case .evening: "sunset"
        case .bedtime: "moon.zzz"
        }
    }

    /// Minutes after midnight, until the person sets their own.
    public var defaultMinutes: Int {
        switch self {
        case .morning: 8 * 60
        case .midday: 12 * 60 + 30
        case .afternoon: 15 * 60
        case .evening: 19 * 60
        case .bedtime: 22 * 60 + 30
        }
    }

    /// Whether a bedtime, in minutes after midnight, is past the end of its day: before noon it's still that night.
    static func isPastMidnight(bedtime minutes: Int) -> Bool { minutes < 12 * 60 }

    /// The time of day it's nearest to now: what "take it now" means for an extra dose. A bedtime past midnight is both that night's and the
    /// one the day began with, so ten to twelve is nearer to a bedtime of half past than to the evening.
    public static func nearest(minutes: Int, times: [DoseTime: Int] = [:]) -> DoseTime {
        func away(_ time: DoseTime) -> Int {
            let at = times[time] ?? time.defaultMinutes
            guard time == .bedtime, isPastMidnight(bedtime: at) else { return abs(at - minutes) }
            return min(abs(at - minutes), abs(at + 24 * 60 - minutes))
        }
        return allCases.min { away($0) < away($1) } ?? .morning
    }

    /// The time of day it is at `now`, by the person's own times.
    public static func at(_ now: Date, settings: MacroSettings, calendar: Calendar) -> DoseTime {
        nearest(minutes: SupplementPlan.minutes(now, calendar: calendar), times: settings.doseTimes ?? [:])
    }

    /// When it's another time of day than it is at `now` (`at`), if that's before the day is over. Looked for a minute at a time, as the
    /// clock goes: on the days the clocks change an hour of them isn't there, or is there twice.
    public static func change(after now: Date, settings: MacroSettings, calendar: Calendar) -> Date? {
        let times = settings.doseTimes ?? [:]
        let present = at(now, settings: settings, calendar: calendar)
        let midnight = Day(now, calendar: calendar).adding(days: 1).date(calendar: calendar)
        var clock = WallClock(calendar.timeZone)
        var minute = Date(timeIntervalSinceReferenceDate: ((now.timeIntervalSinceReferenceDate / 60).rounded(.down) + 1) * 60)
        while minute < midnight {
            if nearest(minutes: Int(whole: clock.hour(of: minute) * 60), times: times) != present { return minute }
            minute += 60
        }
        return nil
    }

    private var order: Int { DoseTime.allCases.firstIndex(of: self) ?? 0 }
    public static func < (a: DoseTime, b: DoseTime) -> Bool { a.order < b.order }
}

extension DoseTime: CodingKeyRepresentable {}

/// The days a dose is due.
public enum DoseDays: Hashable, Codable, Sendable {
    case everyDay
    case weekdays([Weekday])
    case everyOtherDay(from: Day)
    /// Training days: the ones the shared schedule plans, and any day with a session logged.
    case trainingDays
    /// Rest days: the others.
    case restDays

    public func isDue(on day: Day, training: Bool) -> Bool {
        switch self {
        case .everyDay: true
        case .weekdays(let days): days.contains(day.weekday)
        case .everyOtherDay(let start): start.days(until: day) % 2 == 0
        case .trainingDays: training
        case .restDays: !training
        }
    }

    public var label: String {
        switch self {
        case .everyDay: "Every day"
        case .weekdays(let days):
            days.count == 7 ? "Every day" : days.sorted().map(\.short).joined(separator: ", ")
        case .everyOtherDay: "Every other day"
        case .trainingDays: "Training days"
        case .restDays: "Rest days"
        }
    }
}

/// One time a supplement is taken: when, how much, and on which days.
public struct Dose: Hashable, Codable, Sendable, Identifiable {
    public var id: UUID
    public var time: DoseTime
    /// In the label's unit: 2 softgels, 1 scoop.
    public var count: Double
    public var days: DoseDays

    public init(id: UUID = UUID(), time: DoseTime = .morning, count: Double = 1, days: DoseDays = .everyDay) {
        self.id = id
        self.time = time
        self.count = count
        self.days = days
    }
}

extension Dose {
    /// As it was written, within a million of the label's units and no less than none: the rest is from a damaged backup.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        time = try c.decode(DoseTime.self, forKey: .time)
        count = max(0, Nutrients.heldAmount(try c.decode(Double.self, forKey: .count)))
        days = try c.decode(DoseDays.self, forKey: .days)
    }
}

/// As many at some times of day, on the same days: "1 tablet, morning and evening".
public struct SupplementSchedule: Hashable, Sendable {
    public var count: Double
    public var days: DoseDays
    /// Morning first, and never none.
    public var times: [DoseTime]
}

/// A supplement in the person's stack: its label, and when and how much they take of it.
public struct Supplement: Hashable, Codable, Sendable, Identifiable {
    public var id: UUID
    public var facts: SupplementFacts
    public var doses: [Dose]
    /// Kept with its history but not being taken: no doses are due.
    public var paused: Bool
    public var updatedAt: Date

    public init(id: UUID = UUID(), facts: SupplementFacts, doses: [Dose] = [], paused: Bool = false, updatedAt: Date = Date()) {
        self.id = id
        self.facts = facts
        self.doses = doses.isEmpty ? [Dose(count: facts.servingCount)] : doses
        self.paused = paused
        self.updatedAt = updatedAt
    }

    public var name: String { facts.name }

    /// What `count` units hold, by nutrient key: the label's serving scaled to the dose.
    public func amounts(count: Double) -> [String: Double] {
        let factor = count / facts.servingCount
        return facts.amounts.mapValues { $0 * factor }
    }

    public func nutrients(count: Double) -> Nutrients? { facts.nutrients?.scaled(count / facts.servingCount) }

    /// Its doses as they're said: those of as many on the same days together, morning first.
    public var schedule: [SupplementSchedule] {
        var groups: [SupplementSchedule] = []
        for dose in doses.sorted(by: { $0.time < $1.time }) {
            if let i = groups.firstIndex(where: { $0.count == dose.count && $0.days == dose.days }) {
                groups[i].times.append(dose.time)
            } else {
                groups.append(SupplementSchedule(count: dose.count, days: dose.days, times: [dose.time]))
            }
        }
        return groups
    }

    /// "2 softgels · morning", "1 tablet · morning and evening", "1 scoop · afternoon, training days".
    public var scheduleLabel: String {
        guard !paused else { return "Paused" }
        return schedule.map { group in
            let times = group.times.map { $0.label.lowercased() }
            let when = times.count > 1 ? times.dropLast().joined(separator: ", ") + " and " + times.last! : times[0]
            return "\(facts.amountLabel(group.count)) · \(when)\(group.days == .everyDay ? "" : ", \(group.days.label.lowercased())")"
        }.joined(separator: "; ")
    }
}

/// A dose taken, or deliberately skipped. A dose not marked either way is unknown, never a miss,
/// and counts for nothing.
public struct SupplementLog: Hashable, Codable, Sendable, Identifiable {
    public var id: UUID
    public var supplementID: UUID
    /// The planned dose it was; nil for an extra one.
    public var doseID: UUID?
    public var day: Day
    public var date: Date
    public var name: String
    public var count: Double
    public var unit: String
    public var taken: Bool
    /// What it held, by nutrient key, as logged: kept if the label is edited later.
    public var amounts: [String: Double]
    public var nutrients: Nutrients?
    public var updatedAt: Date

    public init(
        id: UUID = UUID(), supplement: Supplement, doseID: UUID?, date: Date, day: Day? = nil, count: Double, taken: Bool = true,
        updatedAt: Date = Date()
    ) {
        self.id = id
        supplementID = supplement.id
        self.doseID = doseID
        self.day = day ?? Day(date)
        self.date = date
        name = supplement.name
        self.count = count
        unit = supplement.facts.unit
        self.taken = taken
        amounts = taken ? supplement.amounts(count: count) : [:]
        nutrients = taken ? supplement.nutrients(count: count) : nil
        self.updatedAt = updatedAt
    }

    /// "2 softgels".
    public var amountLabel: String { SupplementServing.label(count, unit) }
}

extension SupplementLog {
    /// As it was written, within a million of the label's units and no less than none, as a dose is, and what it held with it: five scoops
    /// fewer than none took their iron away from the day.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        supplementID = try c.decode(UUID.self, forKey: .supplementID)
        doseID = try c.decodeIfPresent(UUID.self, forKey: .doseID)
        day = try c.decode(Day.self, forKey: .day)
        date = try c.decode(Date.self, forKey: .date)
        name = try c.decode(String.self, forKey: .name)
        count = max(0, Nutrients.heldAmount(try c.decode(Double.self, forKey: .count)))
        unit = try c.decode(String.self, forKey: .unit)
        taken = try c.decode(Bool.self, forKey: .taken)
        amounts = try c.decode([String: Double].self, forKey: .amounts).mapValues { max(0, $0) }
        nutrients = try c.decodeIfPresent(Nutrients.self, forKey: .nutrients)?.orNone
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
    }
}

extension Nutrients {
    /// Nothing of what there's less than nothing of.
    fileprivate var orNone: Nutrients {
        Nutrients(
            kcal: max(0, kcal), protein: max(0, protein), carbs: max(0, carbs), fat: max(0, fat), fiber: fiber.map { max(0, $0) },
            sugar: sugar.map { max(0, $0) }, saturatedFat: saturatedFat.map { max(0, $0) }, sodium: sodium.map { max(0, $0) })
    }
}

/// A planned dose on a day, and whether it's been marked.
public struct DueDose: Hashable, Sendable, Identifiable {
    public var supplement: Supplement
    public var dose: Dose
    public var log: SupplementLog?

    public var id: String { "\(supplement.id.uuidString)-\(dose.id.uuidString)" }
    public var taken: Bool { log?.taken == true }
    public var skipped: Bool { log?.taken == false }
    public var open: Bool { log == nil }
}

/// A day's doses added up: how many are left to take, taken and skipped, and each time of day's
/// share marked either way.
public struct DoseSummary: Hashable, Sendable {
    public struct Time: Hashable, Sendable, Identifiable {
        public var time: DoseTime
        /// Taken or skipped: marked, so no longer asking.
        public var done: Int
        public var total: Int

        public var id: DoseTime { time }
    }

    public var open: Int
    public var taken: Int
    public var skipped: Int
    /// The times of day that have doses, morning first.
    public var times: [Time]
}

extension DoseSummary {
    public var total: Int { open + taken + skipped }

    /// With nothing left to take, folded into a line: "All 3 taken", or "3 taken, 1 skipped".
    public var markedLabel: String { skipped == 0 ? "All \(taken) taken" : "\(taken) taken, \(skipped) skipped" }

    /// Whether the day's doses are all marked, so the hero counts what was taken rather than a 0 left.
    public var allMarked: Bool { total > 0 && open == 0 }

    /// The hero's number: what's left to take, and once that's none, what was taken.
    public var heroCount: Int { allMarked ? taken : open }

    /// What the hero's number counts, before "today".
    public var heroUnit: String { allMarked ? "taken" : "to take" }

    /// Beside the number: "1 of 3 taken" while some are left; then "All done", or what was skipped,
    /// since the number says what was taken (and Today's line under it says both).
    public var progressLabel: String {
        if total == 0 { return "None due" }
        if open > 0 { return "\(taken) of \(total) taken" }
        return skipped == 0 ? "All done" : "\(skipped) skipped"
    }

    /// The rulers for VoiceOver: "Morning done, Evening 1 of 2 done, Bedtime to take".
    public var timesLabel: String {
        times.map { time in
            switch time.done {
            case time.total: "\(time.time.label) done"
            case 0: "\(time.time.label) to take"
            default: "\(time.time.label) \(time.done) of \(time.total) done"
            }
        }
        .joined(separator: ", ")
    }
}

public enum SupplementPlan {
    /// The doses due on a day, by time of day then name, each with its log when marked. Two bottles of one name go by their ids, as
    /// they do in the stack (``MacroReading/supplements(_:)``), and one bottle's doses by their place in its plan.
    public static func due(
        on day: Day, stack: [Supplement], logs: [SupplementLog], training: Bool, calendar: Calendar = .current
    ) -> [DueDose] {
        let marked = Dictionary(
            logs.filter { $0.day == day && $0.doseID != nil }.map { ("\($0.supplementID)-\($0.doseID!)", $0) },
            uniquingKeysWith: { a, b in a.updatedAt >= b.updatedAt ? a : b })
        var due: [DueDose] = []
        for supplement in stack where !supplement.paused {
            for dose in supplement.doses where dose.days.isDue(on: day, training: training) {
                due.append(DueDose(supplement: supplement, dose: dose, log: marked["\(supplement.id)-\(dose.id)"]))
            }
        }
        // A dose marked and then taken off the plan still shows on the day it was marked, after the plan's own. In the order they were
        // marked: a dictionary's changes from one launch to the next.
        let off = marked.values.filter { log in !due.contains { $0.log?.id == log.id } }
        for log in off.sorted(by: { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }) {
            guard let supplement = stack.first(where: { $0.id == log.supplementID }) else { continue }
            let time = DoseTime.nearest(minutes: minutes(log.date, calendar: calendar))
            due.append(DueDose(supplement: supplement, dose: Dose(id: log.doseID!, time: time, count: log.count, days: .everyDay), log: log))
        }
        // A stable sort: one bottle's doses stay in the order they went in.
        return due.sorted { a, b in
            if a.dose.time != b.dose.time { return a.dose.time < b.dose.time }
            if a.supplement.name != b.supplement.name { return a.supplement.name < b.supplement.name }
            return a.supplement.id.uuidString < b.supplement.id.uuidString
        }
    }

    /// The names of the supplements still to take, each supplement once, in the doses' order.
    public static func openNames(_ doses: [DueDose]) -> [String] {
        var seen = Set<UUID>()
        return doses.filter { $0.open && seen.insert($0.supplement.id).inserted }.map(\.supplement.name)
    }

    /// Every name among the doses once, by name.
    public static func names(_ doses: [DueDose]) -> [String] { Set(doses.map(\.supplement.name)).sorted() }

    /// The day's doses (`due`) added up, for the Supplements tab's hero.
    public static func summary(_ doses: [DueDose]) -> DoseSummary {
        let times = DoseTime.allCases.compactMap { time -> DoseSummary.Time? in
            let group = doses.filter { $0.dose.time == time }
            guard !group.isEmpty else { return nil }
            return DoseSummary.Time(time: time, done: group.count { !$0.open }, total: group.count)
        }
        return DoseSummary(
            open: doses.count(where: \.open), taken: doses.count(where: \.taken), skipped: doses.count(where: \.skipped), times: times)
    }

    /// Doses taken outside the plan on a day.
    public static func extras(on day: Day, logs: [SupplementLog]) -> [SupplementLog] {
        logs.filter { $0.day == day && $0.doseID == nil && $0.taken }.sorted { $0.date < $1.date }
    }

    /// Whether a day is a training day: planned in the shared schedule, or a session was logged.
    public static func isTrainingDay(_ day: Day, profile: SharedProfile, lift: AppSummary?) -> Bool {
        profile.schedule.trainingDays.contains(day.weekday)
            || (lift?.sessions.contains { $0.day == day && $0.kind == .strength } ?? false)
    }

    /// What taken doses held, added up by nutrient key.
    public static func amounts(_ logs: [SupplementLog]) -> [String: Double] {
        var total: [String: Double] = [:]
        for log in logs where log.taken {
            for (key, value) in log.amounts { total[key, default: 0] += value }
        }
        return total
    }

    static func minutes(_ date: Date, calendar: Calendar = .current) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
}
