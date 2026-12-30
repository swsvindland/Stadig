import Foundation
import SystemCore

/// A cut-back being set up: what's had a day now, and the goal. It opens on the week's average, once there is one.
public struct CutBackDraft: Hashable, Sendable {
    public var from: Double
    public var goal: Double

    /// The least and the most a day that a cut-back starts from.
    public static let fromRange = 50.0...1000
    public static let fromStep = 10.0
    public static let goalStep = 25.0

    /// From the average to the nearest ten, toward half of it and 200 mg at the most; without one, from 400 mg to 200.
    public init(average: Double?) {
        guard let average else {
            (from, goal) = (400, 200)
            return
        }
        from = max(50, (average / 10).rounded() * 10)
        goal = max(0, min(200, ((from * 0.5) / 25).rounded() * 25))
    }

    /// The highest goal there is: a step under what's had now.
    public var highestGoal: Double { max(0, from - Self.goalStep) }

    public var nextFrom: Double? {
        StepControl.next(after: from, by: Self.fromStep, from: Self.fromRange.lowerBound, to: Self.fromRange.upperBound)
    }
    public var previousFrom: Double? {
        StepControl.next(before: from, by: Self.fromStep, from: Self.fromRange.lowerBound, to: Self.fromRange.upperBound)
    }
    public var nextGoal: Double? { StepControl.next(after: goal, by: Self.goalStep, from: 0, to: highestGoal) }
    public var previousGoal: Double? { StepControl.next(before: goal, by: Self.goalStep, from: 0, to: highestGoal) }

    /// A goal is under where it starts. It can be left at or over it by lowering what's had now.
    public var canStart: Bool { goal < from }

    /// The plan a week at a time from `start`: each week's first day, and the most a day in it.
    public func weeks(from start: Day) -> [(first: Day, limit: Double)] {
        let plan = CaffeineCutBack(start: start, from: from, goal: goal)
        return (0..<plan.weeks).map { week in
            let first = start.adding(weeks: week)
            return (first, plan.limit(on: first))
        }
    }
}

extension MacroSettings {
    /// With a cut-back begun, from the week's average to a goal, a step a week. The daily limit is left as it is: the report takes the
    /// lower of it and this week's step, so the steps apply. As they are when one is running already, or the goal isn't under where it
    /// starts: a page that asks may have been open since before either.
    public func startingCutBack(from: Double, goal: Double, today: Day) -> MacroSettings {
        guard caffeineCutBack == nil, goal < from else { return self }
        var settings = self
        settings.caffeineCutBack = CaffeineCutBack(start: today, from: from, goal: goal)
        return settings
    }

    /// With the cut-back stopped. Once the goal's been reached it stays as the daily limit, unless the limit there was is lower: Today held
    /// to the lower of the two all along, and stopping never allows more. Stopped before then, the limit is what it was.
    public func endingCutBack(today: Day) -> MacroSettings {
        var settings = self
        if let cut = caffeineCutBack, today >= cut.reachesGoal { settings.caffeineLimit = min(cut.goal, caffeineLimit ?? Caffeine.defaultLimit) }
        settings.caffeineCutBack = nil
        return settings
    }

    /// With bedtime at `minutes` after midnight, and the other times of day as they are.
    public func withBedtime(_ minutes: Int) -> MacroSettings { with(.bedtime, at: minutes) }

    /// With one time of day at `minutes` after midnight, and the others as they are.
    public func with(_ time: DoseTime, at minutes: Int) -> MacroSettings {
        var settings = self
        var times = doseTimes ?? [:]
        times[time] = minutes
        settings.doseTimes = times
        return settings
    }

    /// Whether nothing but what's tracked, its limits, its times and its reminders sets these apart from `old`, stamps aside: what a switch or a
    /// stepper of Tracking changes. Compared by making those the same in a copy, so a setting added later counts as something else until
    /// it's named here.
    public func differsOnlyInTracking(from old: MacroSettings) -> Bool {
        var settings = self
        settings.tracksDrinks = old.tracksDrinks
        settings.caffeineLimit = old.caffeineLimit
        settings.caffeineCutBack = old.caffeineCutBack
        settings.waterTarget = old.waterTarget
        settings.doseTimes = old.doseTimes
        settings.supplementReminders = old.supplementReminders
        settings.fastAlerts = old.fastAlerts
        settings.tracksMealTiming = old.tracksMealTiming
        settings.tracksSupplements = old.tracksSupplements
        settings.fastingScreenSeen = old.fastingScreenSeen
        settings.updatedAt = old.updatedAt
        return settings == old
    }

    /// Whether nothing but what the pages show sets these apart from `old`, stamps aside: carbs and fat, and the Log tab's first and last
    /// hours. No target, score or check-in goes by any of them, nor what's offered to log, so nothing has to be worked out again. Compared as
    /// above, for the same reason.
    public func differsOnlyInWhatsShown(from old: MacroSettings) -> Bool {
        var settings = self
        settings.showAllMacros = old.showAllMacros
        settings.logFirstHour = old.logFirstHour
        settings.logLastHour = old.logLastHour
        settings.updatedAt = old.updatedAt
        return settings == old
    }
}
