import Foundation
import SystemCore

/// What the widgets show, written by the app to the App Group so they render without opening the
/// database.
nonisolated struct MacroSnapshot: Codable, Hashable, Sendable {
    /// The day the numbers are for (ISO), so a widget past midnight shows a fresh day.
    var day: String
    var kcal: Double = 0
    var kcalTarget: Double?
    var protein: Double = 0
    var proteinTarget: Double?
    var carbs: Double = 0
    var carbsTarget: Double?
    var fat: Double = 0
    var fatTarget: Double?
    /// "Day 5 of 21", "Diet break", "Vacation".
    var badge: String?
    var weighedToday = false
    /// Meal timing on, the running fast, and when the last meal ended, for the fasting widget. Older
    /// snapshots don't have them.
    var tracksMealTiming: Bool?
    var fastStart: Date?
    var fastGoalHours: Double?
    var lastMealEnd: Date?
    /// Food logged for later, through tomorrow, apart from the numbers above (what's been eaten):
    /// each counts on its day, and a meal's time ends the fast on the widgets' timelines, with the
    /// app closed. Older snapshots don't have it.
    var later: [LaterFood]?
    var updated = Date()

    static let groupID = "group.dev.svindland.stadig"
    static let empty = MacroSnapshot(day: "")
    static let sample = MacroSnapshot(
        day: isoDay(Date()), kcal: 1240, kcalTarget: 2300, protein: 96, proteinTarget: 170, carbs: 130,
        carbsTarget: 240, fat: 42, fatTarget: 70, badge: nil, weighedToday: true)
    /// Fourteen hours into a sixteen-hour fast, for the widget gallery.
    static var fastSample: MacroSnapshot {
        var sample = MacroSnapshot(day: isoDay(Date()))
        sample.tracksMealTiming = true
        sample.fastStart = Date().addingTimeInterval(-14 * 3600)
        sample.fastGoalHours = 16
        return sample
    }

    /// Today's view of the snapshot as written: eaten resets to nothing once the day it was written
    /// for has passed, all of the day's food logged for later counts, its time come or not, as the
    /// app counts it, and a meal among what's happened ends the fast.
    func current(now: Date = Date()) -> MacroSnapshot {
        var fresh = self
        let today = Self.isoDay(now)
        if day != today {
            fresh.day = today
            fresh.kcal = 0
            fresh.protein = 0
            fresh.carbs = 0
            fresh.fat = 0
            fresh.weighedToday = false
        }
        guard let later else { return fresh }
        for food in later where Self.isoDay(food.date) == today {
            fresh.kcal += food.nutrients.kcal
            fresh.protein += food.nutrients.protein
            fresh.carbs += food.nutrients.carbs
            fresh.fat += food.nutrients.fat
        }
        let happened = later.filter { $0.date <= now }
        if let meal = happened.filter(\.isMeal).map(\.date).max(), fastStart != nil || lastMealEnd != nil {
            fresh.fastStart = nil
            fresh.fastGoalHours = nil
            fresh.lastMealEnd = meal
        }
        fresh.later = later.filter { $0.date > now }
        return fresh
    }

    /// Whether some of the day's numbers are food still to come, on a snapshot as `current(now:)`
    /// gives it: then they're logged, not all eaten.
    var hasPlanned: Bool { (later ?? []).contains { Self.isoDay($0.date) == day } }

    /// The word for the day's numbers on their own: "eaten", or "logged" with some still to come.
    var countedWord: String { hasPlanned ? "logged" : "eaten" }

    /// When the widgets change next: a date for each food still to come, up to `end`. The numbers
    /// count it already; its time can end a fast, and once the last is past the day reads as eaten.
    func laterDates(after now: Date, before end: Date) -> [Date] {
        (later ?? []).map(\.date).filter { $0 > now && $0 < end }
    }

    var kcalLeft: Double? { kcalTarget.map { $0 - kcal } }
    var proteinLeft: Double? { proteinTarget.map { $0 - protein } }

    /// The same day the app writes (`Day.iso`): a Gregorian date, whatever calendar the phone shows.
    static func isoDay(_ date: Date) -> String { Day(date).iso }

    /// Where the app writes it and the widgets read it, in the App Group.
    static var appGroupURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appending(path: "MacroTrack", directoryHint: .isDirectory).appending(path: "widget.json")
    }

    /// The snapshot at `url` (the App Group's by default); empty when there's none or it can't be read.
    static func load(from url: URL? = appGroupURL) -> MacroSnapshot {
        guard let url, let data = try? Data(contentsOf: url),
            let snapshot = try? JSONDecoder().decode(MacroSnapshot.self, from: data)
        else { return .empty }
        return snapshot
    }

    /// Writes it to `url` unless what's there says the same (apart from when it was written).
    /// Returns whether it wrote, so callers reload timelines only then.
    @discardableResult
    func save(to url: URL? = appGroupURL) -> Bool {
        guard let url else { return false }
        var mine = self
        mine.updated = .distantPast
        var old = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(MacroSnapshot.self, from: $0) }
        old?.updated = .distantPast
        guard old != mine else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(self).write(to: url, options: .atomic)
            return true
        } catch {
            // The widgets keep the last snapshot; the next change tries again.
            return false
        }
    }
}
