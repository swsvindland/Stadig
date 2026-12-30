import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore

// The fast's sheet for Kotlin, from the records as they are at the call's moment. The hours, the phases, the steps of a goal and every
// sentence are NutritionEngine's (`Fasting`, `FastPhase`, `FastSafety`); here is when each of them is said.

extension MacroFastDraft {
    /// What the sheet opens on.
    static let new = MacroFastDraft(goalHours: 16, fromLastMeal: true, read: false)

    /// When a fast set up like this begins, before it's held to what it can be: at the end of the last meal while that's chosen, else when it
    /// was picked, else now. `week` has the food eaten in the last one.
    func start(after week: [FoodEntry], at now: Date) -> Date {
        let suggested = Fasting.suggestedStart(entries: week, now: now)
        if fromLastMeal, Self.hasMeal(suggested, at: now) { return suggested }
        return startMillis.map { Date(wholeMilliseconds: $0) } ?? now
    }

    /// Whether what a new fast would begin from is a meal that ended a while ago: without one it's now (`Fasting.suggestedStart`).
    static func hasMeal(_ suggested: Date, at now: Date) -> Bool { suggested < now.addingTimeInterval(-mealIsOver) }

    /// How long after a meal it's one to start from, in seconds.
    static let mealIsOver: TimeInterval = 60
}

extension MacroFastScreen {
    /// How many of the past fasts are shown.
    private static let pastShown = 10

    /// With meal timing off, or before setup: neither a fast nor one to start.
    init(status: MacroAppStatus, moment: MacroApp.Moment) {
        self.init(
            today: moment.today.iso, revision: status.revision, analysis: status.analysis,
            phases: FastPhase.allCases.map { MacroFastPhase($0, in: nil) }, caveat: FastPhase.caveat, past: [])
    }

    /// `phase` is the plan's, which a long fast can work against.
    init(
        draft: MacroFastDraft?, records: MacroRecords, phase: PhaseKind?, limits: FastLimits, status: MacroAppStatus, moment: MacroApp.Moment
    ) {
        self.init(status: status, moment: moment)
        let (now, week) = (moment.now, records.lastWeek(moment))
        let runs = records.fastRuns(at: now)
        // A start is said with its weekday from midnight on. Food that's been logged for later ends a fast, or moves its start, at its time.
        var changes = [moment.today.adding(days: 1).date(calendar: moment.calendar)]
        if let next = records.foodLog.nextChange { changes.append(next) }
        if let run = Fasting.active(runs) {
            let minutes = max(0, now.wholeMilliseconds - run.fast.start.wholeMilliseconds) / 60_000
            // At the last whole minute of the fast, as the iPhone's page reads it: how long it's been and how long it has to go are the goal
            // between them.
            let fast = Fasting.status(run.fast, now: run.fast.start.addingTimeInterval(Double(minutes) * 60))
            running = MacroRunningFast(fast, limits: limits, earliest: Fasting.earliestStart(entries: week, now: now), moment)
            phases = FastPhase.allCases.map { MacroFastPhase($0, in: fast.phase) }
            if limits.hasNotes { safety = .notes }
            changes += [run.fast.start.addingTimeInterval(Double(minutes + 1) * 60)] + run.fast.overUnwritten
        } else {
            let new = MacroNewFast(draft ?? .new, week: week, phase: phase, limits: limits, moment)
            self.new = new
            if limits.needsNotes(Double(new.draft.goalHours)) { safety = .notes }
            // There's a meal to start from a minute after it, and for a day. Its foods leave that day one at a time.
            if let meal = MealTiming.lastMeal(before: now, entries: week, lookback: Fasting.longHours * 3600) {
                changes.append(meal.end.addingTimeInterval(MacroFastDraft.mealIsOver).justAfter)
                changes += meal.entries.map { $0.date.addingTimeInterval(Fasting.longHours * 3600).justAfter }
            }
        }
        block = limits.block?.reason(locale: MacroApp.plain)
        past = MacroPastFast.last(Self.pastShown, of: runs, moment)
        asksAgainMillis = moment.asksAgain(at: changes)
    }
}

extension MacroApp.Moment {
    /// When a page asks again that reads differently at each of `changes`: at the first still to come, and never under a second from now, so
    /// that nothing asks again and again.
    func asksAgain(at changes: [Date]) -> Int64? {
        changes.filter { $0 > now }.min().map { max($0, now.addingTimeInterval(1)).wholeMilliseconds }
    }
}

extension Fast {
    /// When a fast that runs is over with nothing written and no meal: just past the twelve hours after its goal, up to which it still runs,
    /// or at an end that's ahead since the clock was set back.
    var overUnwritten: [Date] { [goalEnd.addingTimeInterval(Fasting.forgottenAfterGoal).justAfter] + (end.map { [max(start, $0)] } ?? []) }
}

extension Date {
    /// The first moment there is past this one, for what still holds at a limit and no longer after it.
    var justAfter: Date { addingTimeInterval(0.001) }
}

extension MacroNewFast {
    init(_ asked: MacroFastDraft, week: [FoodEntry], phase: PhaseKind?, limits: FastLimits, _ moment: MacroApp.Moment) {
        let now = moment.now
        let earliest = Fasting.earliestStart(entries: week, now: now)
        // Made as a tap on Start would make it, but for the notes: they're to be read once the goal is picked.
        let fast = FastEdits.started(
            id: UUID(), goalHours: limits.picked(asked.goalHours), from: asked.start(after: week, at: now), entries: week, longest: limits.offered,
            now: now)
        let goal = fast.goalHours
        var draft = asked
        draft.goalHours = Int(whole: goal)
        let picked = asked.startMillis.map { Date(wholeMilliseconds: $0) } ?? now
        draft.startMillis = min(max(picked, earliest), now).wholeMilliseconds
        let needsNotes = limits.needsNotes(goal)
        self.init(
            draft: draft, goal: MacroGoal(hours: goal), chips: Fasting.presets.filter { $0 <= limits.offered }.map { MacroGoal(hours: $0) },
            less: Fasting.goal(before: goal, longest: limits.offered).map { Int(whole: $0) },
            more: Fasting.goal(after: goal, longest: limits.offered).map { Int(whole: $0) },
            hasMeal: MacroFastDraft.hasMeal(Fasting.suggestedStart(entries: week, now: now), at: now), start: MacroMoment(fast.start, moment),
            earliestMillis: earliest.wholeMilliseconds, notes: FastSafety.notes(goalHours: goal, phase: phase),
            salt: FastSafety.electrolytes(hours: goal), caution: needsNotes ? nil : FastSafety.caution, canStart: !needsNotes || asked.read)
    }
}

extension MacroRunningFast {
    init(_ status: FastStatus, limits: FastLimits, earliest: Date, _ moment: MacroApp.Moment) {
        let goal = status.fast.goalHours
        self.init(
            id: status.fast.id.uuidString, lasted: MacroDuration(status.elapsed), fraction: onRuler(status.hours / max(1, goal)),
            goal: MacroGoal(hours: goal), toGo: status.goalReached ? nil : MacroDuration(status.remaining),
            less: Fasting.goal(before: goal, longest: limits.lowered).map { Int(whole: $0) },
            more: Fasting.goal(after: goal, longest: limits.longest).map { Int(whole: $0) }, start: MacroMoment(status.fast.start, moment),
            earliestMillis: earliest.wholeMilliseconds, breaking: FastSafety.refeed(hours: max(status.hours, goal)),
            salt: FastSafety.electrolytes(hours: status.hours))
    }
}

extension MacroFastSafety {
    static let notes = MacroFastSafety(whoShouldnt: FastSafety.whoShouldnt, stop: FastSafety.stopSentence)
}

extension MacroFastPhase {
    /// `present` is the one a fast is in, nil before it starts.
    init(_ phase: FastPhase, in present: FastPhase?) {
        let state: MacroPhaseState = present.map { phase == $0 ? .now : phase < $0 ? .passed : .ahead } ?? .ahead
        self.init(phase: phase.rawValue, title: phase.title, hours: phase.hoursLabel, detail: phase.detail, state: state.rawValue)
    }
}

extension MacroPastFast {
    /// The last `count` of the fasts that are over, the latest first. `runs` has them earliest first.
    static func last(_ count: Int, of runs: [FastRun], _ moment: MacroApp.Moment) -> [MacroPastFast] {
        runs.filter { !$0.isRunning }.suffix(count).reversed().map { MacroPastFast($0, moment) }
    }

    init(_ run: FastRun, _ moment: MacroApp.Moment) {
        let start = run.fast.start
        self.init(
            id: run.id.uuidString, lasted: MacroDuration(run.duration(at: moment.now)), goal: MacroGoal(hours: run.fast.goalHours),
            start: MacroMoment(start, moment), day: Day(start, calendar: moment.calendar).iso,
            reached: run.end.map { $0 >= run.fast.goalEnd } ?? false)
    }
}

extension MacroMoment {
    init(_ date: Date, _ moment: MacroApp.Moment) {
        self.init(millis: date.wholeMilliseconds, onToday: Day(date, calendar: moment.calendar) == moment.today)
    }
}
