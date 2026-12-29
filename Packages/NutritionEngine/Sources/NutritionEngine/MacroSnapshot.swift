import Foundation
import SystemCore

/// What a phone's widgets show, as of when it was written, so they render without opening the
/// database. ``current(now:calendar:)`` is what it says at a moment, with the app closed since.
///
/// The iPhone keeps it in a file that the last version of the app may have written: its keys don't change.
public struct MacroSnapshot: Codable, Hashable, Sendable {
    /// The day the numbers are for (ISO), so a widget past midnight shows a fresh day.
    public var day: String
    public var kcal: Double = 0
    public var kcalTarget: Double?
    public var protein: Double = 0
    public var proteinTarget: Double?
    public var carbs: Double = 0
    public var carbsTarget: Double?
    public var fat: Double = 0
    public var fatTarget: Double?
    /// "Day 5 of 21", "Diet break", "Vacation".
    public var badge: String?
    public var weighedToday = false
    /// Meal timing on, the running fast, and when the last meal ended, for the fasting widget. Older
    /// snapshots don't have them.
    public var tracksMealTiming: Bool?
    public var fastStart: Date?
    public var fastGoalHours: Double?
    public var lastMealEnd: Date?
    /// Food logged for later, through tomorrow, apart from the numbers above (what's been eaten):
    /// each counts on its day, and a meal's time ends the fast on the widgets' timelines, with the
    /// app closed. Older snapshots don't have it.
    public var later: [LaterFood]?
    public var updated: Date

    public init(
        day: String, kcal: Double = 0, kcalTarget: Double? = nil, protein: Double = 0, proteinTarget: Double? = nil, carbs: Double = 0,
        carbsTarget: Double? = nil, fat: Double = 0, fatTarget: Double? = nil, badge: String? = nil, weighedToday: Bool = false,
        tracksMealTiming: Bool? = nil, fastStart: Date? = nil, fastGoalHours: Double? = nil, lastMealEnd: Date? = nil, later: [LaterFood]? = nil,
        updated: Date = .distantPast
    ) {
        self.day = day
        self.kcal = kcal
        self.kcalTarget = kcalTarget
        self.protein = protein
        self.proteinTarget = proteinTarget
        self.carbs = carbs
        self.carbsTarget = carbsTarget
        self.fat = fat
        self.fatTarget = fatTarget
        self.badge = badge
        self.weighedToday = weighedToday
        self.tracksMealTiming = tracksMealTiming
        self.fastStart = fastStart
        self.fastGoalHours = fastGoalHours
        self.lastMealEnd = lastMealEnd
        self.later = later
        self.updated = updated
    }

    /// Today as the app has it: what's eaten, with the later food apart, since a widget adds each day's, tomorrow's included.
    public init(
        _ analysis: MacroAnalysis, today: Day, weighIns: [WeighIn], log: FoodLog, tracksMealTiming: Bool, calendar: Calendar, updated: Date
    ) {
        let t = analysis.targets
        let eaten = analysis.intakeByDay[today] ?? .zero
        let later = log.later(through: today.adding(days: 1), since: analysis.fast?.fast.start)
        self.init(
            day: today.iso, kcal: eaten.kcal, kcalTarget: t.kcal, protein: eaten.protein, proteinTarget: t.protein, carbs: eaten.carbs,
            carbsTarget: t.carbs, fat: eaten.fat, fatTarget: t.fat,
            // The Watch's word for the day, so the two say the same.
            badge: WristToday.badge(t, assessment: analysis.assessment, phase: analysis.phase),
            weighedToday: weighIns.contains { Day($0.date, calendar: calendar) == today }, later: later.isEmpty ? nil : later, updated: updated)
        if tracksMealTiming {
            self.tracksMealTiming = true
            fastStart = analysis.fast?.fast.start
            fastGoalHours = analysis.fast?.fast.goalHours
            lastMealEnd = analysis.lastMeal?.end
        }
    }

    /// Before the app has written one: nothing eaten, no targets.
    public static let empty = MacroSnapshot(day: "")

    /// For the widget gallery.
    public static func sample(on day: Day, updated: Date) -> MacroSnapshot {
        MacroSnapshot(
            day: day.iso, kcal: 1240, kcalTarget: 2300, protein: 96, proteinTarget: 170, carbs: 130, carbsTarget: 240, fat: 42, fatTarget: 70,
            badge: nil, weighedToday: true, updated: updated)
    }

    /// Fourteen hours into a sixteen-hour fast, for the widget gallery.
    public static func fastSample(now: Date, calendar: Calendar) -> MacroSnapshot {
        MacroSnapshot(
            day: isoDay(now, calendar: calendar), tracksMealTiming: true, fastStart: now.addingTimeInterval(-14 * 3600), fastGoalHours: 16,
            updated: now)
    }

    /// Today's view of the snapshot as written: eaten resets to nothing once the day it was written
    /// for has passed, all of the day's food logged for later counts, its time come or not, as the
    /// app counts it, and a meal among what's happened ends the fast.
    public func current(now: Date, calendar: Calendar) -> MacroSnapshot {
        var fresh = fastShown(at: now)
        let today = Self.isoDay(now, calendar: calendar)
        if day != today {
            fresh.day = today
            fresh.kcal = 0
            fresh.protein = 0
            fresh.carbs = 0
            fresh.fat = 0
            fresh.weighedToday = false
        }
        guard let later else { return fresh }
        for food in later where Self.isoDay(food.date, calendar: calendar) == today {
            fresh.kcal += food.nutrients.kcal
            fresh.protein += food.nutrients.protein
            fresh.carbs += food.nutrients.carbs
            fresh.fat += food.nutrients.fat
        }
        fresh.later = later.filter { $0.date > now }
        return fresh
    }

    /// The fast alone as it is at a moment, whatever the day: a meal logged for later has ended it at its time, and the clock runs from
    /// that meal. With no clock running it starts none.
    func fastShown(at now: Date) -> MacroSnapshot {
        let meals = (later ?? []).filter { $0.isMeal && $0.date <= now }.map(\.date)
        guard let meal = meals.max(), fastStart != nil || lastMealEnd != nil else { return self }
        var ended = self
        ended.fastStart = nil
        ended.fastGoalHours = nil
        ended.lastMealEnd = meal
        return ended
    }

    /// Whether some of the day's numbers are food still to come, on a snapshot as `current` gives it:
    /// then they're logged, not all eaten.
    public func hasPlanned(calendar: Calendar) -> Bool {
        (later ?? []).contains { Self.isoDay($0.date, calendar: calendar) == day }
    }

    /// When the widgets change next: a date for each food still to come, up to `end`. The numbers
    /// count it already; its time can end a fast, and once the last is past the day reads as eaten.
    public func laterDates(after now: Date, before end: Date) -> [Date] {
        (later ?? []).map(\.date).filter { $0 > now && $0 < end }
    }

    public var kcalLeft: Double? { kcalTarget.map { $0 - kcal } }

    /// The same day the app writes (`Day.iso`): a Gregorian date, whatever calendar the phone shows.
    public static func isoDay(_ date: Date, calendar: Calendar) -> String { Day(date, calendar: calendar).iso }
}
