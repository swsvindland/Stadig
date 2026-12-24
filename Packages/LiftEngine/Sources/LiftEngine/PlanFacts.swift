import Foundation
import SystemCore

// What Plan decides before any words: the block's week and its bars, what it favours, life around it,
// the prompts under it and what each slot asks for. Each platform words and draws them.

/// The facts behind Plan's cards about a block.
public enum PlanFacts {
    /// The block's week `today` is in, counted from 1 and kept within the block.
    public static func week(of block: TrainingBlock, today: Day) -> Int {
        min(block.weeksTotal, max(1, block.start.days(until: today) / 7 + 1))
    }

    /// The phase a standard block is for; nil for any other kind, which says its own name.
    public static func focus(of block: TrainingBlock, phase: NutritionPhase) -> PhaseKind? { block.kind == .standard ? phase.kind : nil }

    // MARK: The weeks

    /// One of the block's weeks as a bar of its load.
    public struct WeekBar: Hashable, Sendable {
        /// The one thing a week says under its name.
        public enum State: String, Sendable { case away, now, done, heaviest }

        /// The week's number, from 1. A loading week that goes on past the ones planned, when a vacation pushed
        /// the deload back, keeps the last one's.
        public var number: Int
        /// The deload goes by its name, not its number.
        public var deload: Bool
        /// Its share of the block's heaviest load, 0 to 1.
        public var height: Double
        public var state: State?
        public var current: Bool
        public var done: Bool
        public var away: Bool
    }

    /// The block's weeks: rising through the loading weeks, short for the deload.
    public static func weekBars(_ block: TrainingBlock, today: Day, vacations: [DayRange]) -> [WeekBar] {
        (0..<max(1, block.weeksTotal)).map { index in
            let start = block.start.adding(weeks: index)
            let range = DayRange(start, start.adding(days: 6))
            let week = block.week(of: start)
            let current = range.contains(today)
            let done = range.end < today
            let away = vacations.contains { $0.overlaps(range) }
            return WeekBar(
                number: number(week, index: index), deload: week.isDeload, height: height(week, of: block),
                state: state(week, of: block, current: current, done: done, away: away), current: current, done: done, away: away)
        }
    }

    /// How tall a week's bar is: its share of the block's heaviest load.
    private static func height(_ week: BlockWeek, of block: TrainingBlock) -> Double {
        switch week {
        case .deload: 0.46
        case .loading(let i): 0.55 + 0.45 * Double(i + 1) / Double(max(1, block.loadingWeeks))
        default: 0.5
        }
    }

    private static func number(_ week: BlockWeek, index: Int) -> Int {
        if case .loading(let i) = week { i + 1 } else { index + 1 }
    }

    private static func state(_ week: BlockWeek, of block: TrainingBlock, current: Bool, done: Bool, away: Bool) -> WeekBar.State? {
        if away { return .away }
        if current { return .now }
        if done { return .done }
        if case .loading(let i) = week, i + 1 == block.loadingWeeks, block.loadingWeeks > 1 { return .heaviest }
        return nil
    }

    // MARK: Life

    /// The vacations the weeks are drawn round; one with no end runs to today.
    public static func vacations(_ lifeModes: [LifeModePeriod], today: Day) -> [DayRange] {
        lifeModes.compactMap { period in
            if case .vacation = period.kind { return period.range(openUntil: today) }
            return nil
        }
    }

    /// The life modes under way or to come, in the order given.
    public static func lifeRows(_ lifeModes: [LifeModePeriod], today: Day) -> [LifeModePeriod] {
        lifeModes.filter { $0.end.map { $0 >= today } ?? true }
    }

    // MARK: Priorities

    /// Whether Plan has a card for what the block favours: a standard block says it favours nothing, too.
    public static func showsPriorities(_ mesocycle: Mesocycle) -> Bool { !mesocycle.priorities.isEmpty || mesocycle.block.kind == .standard }

    /// Something the block does more or less of.
    public struct Priority: Hashable, Sendable {
        public var label: String
        /// As it's said: its first letter lowercased when `less`, to follow "Less of it: ".
        public var reason: String
        public var less: Bool
        /// The score it moves, when there is one.
        public var score: Int?
    }

    /// What the block favours, in its order, less what it asks for neither more nor less of.
    public static func priorities(_ mesocycle: Mesocycle, analysis: LiftAnalysis) -> [Priority] {
        mesocycle.weighedPriorities.map { priority in
            let less = priority.emphasis < 0
            return Priority(
                label: priority.label, reason: less ? priority.reason.prefix(1).lowercased() + priority.reason.dropFirst() : priority.reason,
                less: less, score: score(of: priority, analysis: analysis))
        }
    }

    private static func score(of priority: TrainingPriority, analysis: LiftAnalysis) -> Int? {
        let value: Double? =
            switch priority.target {
            case .category(let category): analysis.strength[category]?.score
            case .conditioning: analysis.endurance.score
            case .physique: analysis.physique.score
            default: nil
            }
        return value.map { Int($0.rounded()) }
    }

    // MARK: What's offered

    /// Whether Plan's menu has Replan. In a deload a replan plans the next block, which "Plan the next block"
    /// does once it's offered.
    public static func offersReplan(_ target: ReplanTarget?, nextBlockOffered: Bool) -> Bool {
        guard let target else { return false }
        return !(target.plansNext && nextBlockOffered)
    }

    // MARK: A day

    /// What a day's card names under its lifts: not main, accessory or mobility.
    public static func extras(_ day: PlannedDay) -> [SessionBlockPlan] {
        day.blocks.filter { $0.kind != .main && $0.kind != .accessory && $0.kind != .cooldown }
    }

    /// The parts of a day that have a card on its page. Mobility is optional and after the hour, so with no
    /// minutes there's no card.
    public static func cards(_ day: PlannedDay) -> [SessionBlockPlan] {
        day.blocks.filter { $0.kind != .cooldown || $0.minutes > 0 }
    }
}

extension Mesocycle {
    /// The priorities that ask for more or less of something, in the block's order.
    public var weighedPriorities: [TrainingPriority] { priorities.filter { $0.emphasis != 0 } }
}

extension SlotPlan {
    /// Whether it's lifted, so it's counted in sets and can be swapped for the rest of the block.
    public var isLift: Bool { role == .main || role == .accessory }

    /// What a slot asks for.
    public enum Amount: Hashable, Sendable {
        /// The conditioning's own summary.
        case conditioning(String)
        /// A lift's sets, the fewest and the most in a week, and its reps.
        case sets(low: Int, high: Int, reps: String)
        /// A timed slot's length.
        case seconds(Int)
    }

    /// Nil for a slot that asks for nothing but doing it.
    public var amount: Amount? {
        if let conditioning { return .conditioning(conditioning.summary) }
        if isLift {
            let low = sets.min() ?? sets(week: 0)
            let high = sets.max() ?? low
            return .sets(low: low, high: high, reps: repRange.label)
        }
        return seconds.map { .seconds($0) }
    }

    /// The sets in each week, when they change.
    public var setsWhenTheyChange: [Int]? { Set(sets).count > 1 ? sets : nil }
}

/// The card about the next block on Plan.
public enum NextBlockPrompt: Hashable, Sendable {
    /// Already planned: it waits for its start, so the block running now keeps its deload and check-in.
    case waiting(Mesocycle)
    /// It can be planned now, and why: the assessment is done or can finish early, or the block is wrapping up.
    case assessmentDone, assessmentEarly, wrappingUp
}

extension LiftAnalysis {
    /// Where a block planned now starts (`Replan.nextStart`): the day after the current block while it's still
    /// running, so its deload and check-in stay; in a deload that runs past the coming Monday, that Monday.
    /// Today when it's over, and an assessment gives way today.
    public func nextBlockStart(sessions: [SessionRecord], today: Day) -> Day {
        Replan.nextStart(current: mesocycle, block: block, sessions: sessions, today: today)
    }

    /// The card about the next block: one waiting, or one offered and why. Nil when there's neither.
    public func nextBlockPrompt(today: Day) -> NextBlockPrompt? {
        if let upcoming { return .waiting(upcoming) }
        guard nextBlockOffered(today: today) else { return nil }
        return assessment.map { $0.complete ? .assessmentDone : .assessmentEarly } ?? .wrappingUp
    }
}
