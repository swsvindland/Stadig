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
    /// today, or tomorrow once today's session in it is done. After a deload, where the next block
    /// starts (`Replan.nextStart`).
    public var start: Day
    /// Whether it's the block waiting for its start.
    public var waiting: Bool
    /// What no longer fits. Empty when nothing has changed that Stadig Lift can tell; a replan is
    /// still there for what it can't (goals, the gym, Focus).
    public var drift: [PlanDrift]
    /// The block running now when it's in its deload and the rebuilt block is the one after it:
    /// the deload ends the day before `start`. Nil when it's the block running now that's rebuilt,
    /// or the waiting one keeps its start.
    public var deload: Mesocycle?

    public init(mesocycle: Mesocycle, start: Day, waiting: Bool, drift: [PlanDrift], deload: Mesocycle? = nil) {
        self.mesocycle = mesocycle
        self.start = start
        self.waiting = waiting
        self.drift = drift
        self.deload = deload
    }

    /// Whether the rebuilt block takes the old one's place outright, under its id: the waiting
    /// block, or one that started today with nothing done in it. Otherwise it's a block of its own,
    /// and the old one is cut short the day before.
    public var inPlace: Bool { waiting || start == mesocycle.block.start }

    /// Whether it's the next block that's planned, after the deload running now, not one already
    /// planned that's rebuilt.
    public var plansNext: Bool { deload != nil && !waiting }

    /// Whether the plan is out of step: something Stadig Lift can tell has moved since. Plan's card and
    /// Today's row are there only then.
    public var outOfStep: Bool { !drift.isEmpty }

    /// Whether the rebuilt block starts today, not on a later day.
    public func startsToday(_ today: Day) -> Bool { start == today }

    /// What a replan is offered as, wherever it's named: a menu, or its sheet's title.
    public enum Offer: String, Sendable {
        /// The next block, already planned, rebuilt.
        case waiting
        /// The next block, planned to start before the deload running now would end.
        case startNext
        /// The block running now, rebuilt.
        case thisBlock
    }

    public var offer: Offer {
        if waiting { return .waiting }
        return plansNext ? .startNext : .thisBlock
    }

    /// What a replan does to the plan: which sentence its sheet says, in this order.
    public enum Effect: String, Sendable {
        /// The next block from `start`, the deload ending the day before.
        case afterDeload
        /// The waiting block, rebuilt for its start.
        case waiting
        /// Rebuilt from today, in the old one's place.
        case inPlace
        /// Rebuilt from `start`, the block running now stopping there.
        case cutShort
    }

    public var effect: Effect {
        if deload != nil { return .afterDeload }
        if waiting { return .waiting }
        return inPlace ? .inPlace : .cutShort
    }
}

/// Rebuilding a block already planned, from the settings and Stadig Macro's plan as they are now.
/// The block waiting for its start is rebuilt for that start. The block running now is rebuilt
/// from today while it's still loading: what's done stays with the old block, which ends the day
/// before. In a deload it's the next block that's planned, from the coming Monday: the deload ends
/// the Sunday before, however many of its sessions were done, and a block waiting for a later
/// start comes forward to it. An assessment isn't replanned: the next block is planned from
/// what's set when it comes.
public enum Replan {
    /// What a replan would rebuild today: the waiting block, the one running now while it's
    /// loading, or in its deload the next one. Nil in an assessment, or with no block.
    /// - Parameters:
    ///   - block: the current block as the analysis shows it, after vacations.
    ///   - phases: Stadig Macro's plan (`NutritionSummary.plan`).
    public static func target(
        current: Mesocycle?, block: TrainingBlock?, upcoming: Mesocycle?, sessions: [SessionRecord], schedule: TrainingSchedule,
        phases: [NutritionPhase], settings: LiftSettings, today: Day
    ) -> ReplanTarget? {
        // A session done today keeps today: what's rebuilt starts tomorrow.
        let trainedToday = trained(current, sessions: sessions, today: today)
        // In the block running now's deload, the next block starts where `nextStart` says.
        let deloading = current?.block.kind != .assessment && block?.week(of: today) == .deload
        let afterDeload = deloading ? nextStart(after: block, today: today, trainedToday: trainedToday) : nil
        if let upcoming {
            let drift = drift(upcoming, block: upcoming.block, schedule: schedule, phases: phases, settings: settings)
            if let current, let afterDeload, afterDeload < upcoming.block.start {
                return ReplanTarget(mesocycle: upcoming, start: afterDeload, waiting: true, drift: drift, deload: current)
            }
            return ReplanTarget(mesocycle: upcoming, start: upcoming.block.start, waiting: true, drift: drift)
        }
        guard let current, let block, current.block.kind != .assessment else { return nil }
        if let afterDeload {
            // What the block running now was planned for no longer matters: the next is planned afresh.
            return ReplanTarget(mesocycle: current, start: afterDeload, waiting: false, drift: [], deload: current)
        }
        let start = trainedToday ? today.adding(days: 1) : today
        guard case .loading = block.week(of: today), case .loading = block.week(of: start) else { return nil }
        return ReplanTarget(
            mesocycle: current, start: start, waiting: false,
            drift: drift(current, block: block, schedule: schedule, phases: phases, settings: settings))
    }

    /// What the replan row offers: `target` as the last analysis found it, and nothing while a session is under
    /// way: it's saved to the block it started in, and a replan after it starts tomorrow.
    public static func offered(_ found: ReplanTarget?, sessionRunning: Bool) -> ReplanTarget? { sessionRunning ? nil : found }

    /// Where the next block starts, planned today: the day after the block running now, so its
    /// deload and check-in stay. In its deload, the coming Monday, the deload ending the Sunday
    /// before, or today when the deload ends sooner: a deload is cut short to start afresh with the
    /// week, never lengthened. After a session done today, tomorrow at the earliest. Today when
    /// there's no block, it's over, or it's an assessment, which gives way.
    /// - Parameter block: the block running now as the analysis shows it, after vacations.
    public static func nextStart(after block: TrainingBlock?, today: Day, trainedToday: Bool) -> Day {
        guard let block, block.kind != .assessment, today <= block.end else { return today }
        let dayAfter = block.end.adding(days: 1)
        guard block.week(of: today) == .deload else { return dayAfter }
        let earliest = trainedToday ? today.adding(days: 1) : today
        let monday = earliest.mondayOnOrAfter
        return monday <= dayAfter ? monday : earliest
    }

    /// `nextStart` after the analysis's block, reading whether today's session in `current` is done.
    public static func nextStart(current: Mesocycle?, block: TrainingBlock?, sessions: [SessionRecord], today: Day) -> Day {
        nextStart(after: block, today: today, trainedToday: trained(current, sessions: sessions, today: today))
    }

    private static func trained(_ current: Mesocycle?, sessions: [SessionRecord], today: Day) -> Bool {
        guard let current else { return false }
        return sessions.contains { $0.mesocycleID == current.id && $0.planned && $0.day == today }
    }

    /// What planning the next block saves: it, and the block running now (the stored one) cut short
    /// the day before when the next starts sooner: an assessment finished early, or a deload ended
    /// on the Sunday.
    public static func records(next: Mesocycle, current: Mesocycle?) -> [Mesocycle] {
        guard var current, current.id != next.id, current.block.end >= next.block.start else { return [next] }
        current.block.endOverride = next.block.start.adding(days: -1)
        return [current, next]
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
    /// the old one's place, under its id, when it takes it outright; otherwise as a block of its
    /// own, the block running now cut short the day before, keeping the sessions done in it. A
    /// deload that would end before the next block starts is left as it is.
    public static func records(replacing target: ReplanTarget, with rebuilt: Mesocycle) -> [Mesocycle] {
        var new = rebuilt
        new.rationale.reasons.insert(reason, at: 0)
        if target.inPlace { new.id = target.mesocycle.id }
        guard var old = target.deload ?? (target.inPlace ? nil : target.mesocycle), old.block.end >= target.start else { return [new] }
        old.block.endOverride = target.start.adding(days: -1)
        return [old, new]
    }

    /// Records as they're saved: each with `now` as its time.
    public static func stamped(_ records: [Mesocycle], now: Date) -> [Mesocycle] {
        records.map { m in
            var m = m
            m.updatedAt = now
            return m
        }
    }
}
