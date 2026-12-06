import Foundation
import SystemCore

/// What no longer matches a block planned earlier: the schedule changed in Settings since, or
/// Stadig Macro's plan moved under it.
public enum PlanDrift: Hashable, Sendable {
    /// Planned with `planned` days (a week's, but for seven days a week, which go round six); the
    /// schedule now says `now` a week.
    case days(planned: Int, now: Int)
    /// Planned for sessions of `planned` minutes; the schedule now says `now`.
    case minutes(planned: Int, now: Int)
    /// Planned for `planned` (nil: a general block, while Stadig Macro was still learning), where
    /// Stadig Macro's plan now has `now`.
    case phase(planned: PhaseKind?, now: PhaseKind)
    /// Stadig Macro's `phase` ends in week `week` of the block's `weeks`, with a week or more of
    /// loading still to come (`BlockScheduler.phaseChange`).
    case phaseEnds(phase: PhaseKind, week: Int, weeks: Int)
    /// The block pairs lifts as supersets on its `minutes`-minute days, and the setting is off now.
    case supersets(minutes: Int)

    /// One line for Plan.
    public var text: String {
        switch self {
        case .days(let planned, let now):
            "Planned for \(planned) day\(planned == 1 ? "" : "s") a week; you now train \(now)."
        case .minutes(let planned, let now):
            "Planned for \(planned)-minute sessions; you now have \(now) minutes."
        case .phase(nil, let now):
            "Planned as a general block while Stadig Macro was still learning; it has you on \(Self.phrase(now)) now."
        case .phase(let planned?, let now):
            "Planned for \(Self.phrase(planned)); Stadig Macro has you on \(Self.phrase(now)) now."
        case .phaseEnds(let phase, let week, let weeks):
            "Stadig Macro's \(phase.label.lowercased()) ends in week \(week) of this block's \(weeks), with loading still to go."
        case .supersets(let minutes):
            "Your \(minutes)-minute days pair lifts as supersets, and supersets are now off."
        }
    }

    private static func phrase(_ kind: PhaseKind) -> String {
        kind == .maintenance ? "maintenance" : "a \(kind.label.lowercased())"
    }
}

/// The block a replan rebuilds, from when, and why it might want one.
public struct ReplanTarget: Hashable, Sendable {
    /// The stored block it rebuilds: the one waiting for its start, or else the one running now.
    public var mesocycle: Mesocycle
    /// The rebuilt block's first day: the waiting block's own start; for the block running now,
    /// today, or tomorrow once today's session in it is done.
    public var start: Day
    /// Whether it's the block waiting for its start.
    public var waiting: Bool
    /// What no longer fits. Empty when nothing has changed that Stadig Lift can tell; a replan is
    /// still there for what it can't (goals, the gym, Focus).
    public var drift: [PlanDrift]

    public init(mesocycle: Mesocycle, start: Day, waiting: Bool, drift: [PlanDrift]) {
        self.mesocycle = mesocycle
        self.start = start
        self.waiting = waiting
        self.drift = drift
    }

    /// Whether the rebuilt block takes the old one's place outright, starting the same day: the
    /// waiting block, or one that started today with nothing done in it. Otherwise the old block is
    /// cut short the day before.
    public var inPlace: Bool { start == mesocycle.block.start }
}

/// Rebuilding a block already planned, from the settings and Stadig Macro's plan as they are now.
/// The block waiting for its start is rebuilt for that start. The block running now is rebuilt
/// from today while it's still loading: what's done stays with the old block, which ends the day
/// before. An assessment and a deload aren't replanned: the next block is planned from what's set
/// when it comes.
public enum Replan {
    /// What a replan would rebuild today: the waiting block, or the one running now while it's
    /// loading. Nil when neither: an assessment, a deload, or no block.
    /// - Parameters:
    ///   - block: the current block as the analysis shows it, after vacations.
    ///   - phases: Stadig Macro's plan (`NutritionSummary.plan`).
    public static func target(
        current: Mesocycle?, block: TrainingBlock?, upcoming: Mesocycle?, sessions: [SessionRecord], schedule: TrainingSchedule,
        phases: [NutritionPhase], settings: LiftSettings, today: Day
    ) -> ReplanTarget? {
        if let upcoming {
            return ReplanTarget(
                mesocycle: upcoming, start: upcoming.block.start, waiting: true,
                drift: drift(upcoming, block: upcoming.block, schedule: schedule, phases: phases, settings: settings))
        }
        guard let current, let block, current.block.kind != .assessment else { return nil }
        // A session done today keeps today: the rebuilt block starts tomorrow.
        let trainedToday = sessions.contains { $0.mesocycleID == current.id && $0.planned && $0.day == today }
        let start = trainedToday ? today.adding(days: 1) : today
        guard case .loading = block.week(of: today), case .loading = block.week(of: start) else { return nil }
        return ReplanTarget(
            mesocycle: current, start: start, waiting: false,
            drift: drift(current, block: block, schedule: schedule, phases: phases, settings: settings))
    }

    /// What no longer matches `mesocycle` (its block as shown, `block`): the days a week and minutes
    /// it was planned for, the phase it was planned for against Stadig Macro's for the block, and a
    /// phase of Stadig Macro's ending partway through its loading, and pairs of lifts the setting
    /// now rules out.
    public static func drift(
        _ mesocycle: Mesocycle, block: TrainingBlock, schedule: TrainingSchedule, phases: [NutritionPhase], settings: LiftSettings
    ) -> [PlanDrift] {
        var drift: [PlanDrift] = []
        // Seven days a week go round six, so a block of six days is right for six or seven.
        if !mesocycle.days.isEmpty, mesocycle.days.count != ProgramGenerator.dayCount(for: schedule) {
            drift.append(.days(planned: mesocycle.days.count, now: schedule.daysPerWeek))
        }
        if mesocycle.minutesPerSession != schedule.minutesPerSession {
            drift.append(.minutes(planned: mesocycle.minutesPerSession, now: schedule.minutesPerSession))
        }
        if !settings.pairsSupersets, mesocycle.days.contains(where: { $0.strengthSlots.contains { $0.supersetGroup != nil } }) {
            drift.append(.supersets(minutes: mesocycle.minutesPerSession))
        }
        // The phase the block is for: the one four weeks in, as `fit` plans a block starting in the
        // last four weeks of a phase for the one after it.
        let day = block.start.adding(days: BlockScheduler.shortestRemainder - 1)
        if let now = BlockScheduler.plannedPhase(on: day, phases: phases) {
            switch mesocycle.block.kind {
            case .neutral: drift.append(.phase(planned: nil, now: now.kind))
            case .standard where mesocycle.phase.kind != now.kind: drift.append(.phase(planned: mesocycle.phase.kind, now: now.kind))
            default: break
            }
        }
        if let change = BlockScheduler.phaseChange(in: block, phases: phases) {
            drift.append(.phaseEnds(phase: change.phase.kind, week: block.start.days(until: change.end) / 7 + 1, weeks: block.weeksTotal))
        }
        return drift
    }

    /// Said in the rebuilt block's Why?.
    public static let reason = "Replanned to fit your settings as they are now, and Stadig Macro's plan where there is one."

    /// What a replan saves: the rebuilt block (`rebuilt`, generated to start on `target.start`) in
    /// the old one's place, under its id when it starts the same day; otherwise the old block cut
    /// short the day before as well, keeping the sessions done in it.
    public static func records(replacing target: ReplanTarget, with rebuilt: Mesocycle) -> [Mesocycle] {
        var new = rebuilt
        new.rationale.reasons.insert(reason, at: 0)
        if target.inPlace {
            new.id = target.mesocycle.id
            return [new]
        }
        var old = target.mesocycle
        old.block.endOverride = target.start.adding(days: -1)
        return [old, new]
    }
}
