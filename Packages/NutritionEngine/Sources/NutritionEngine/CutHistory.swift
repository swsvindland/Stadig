import Foundation
import SystemCore

/// What a deload week's review decided about a managed cut, kept on the plan so the next screen
/// can say it and the person can answer it.
public struct PlanDecision: Hashable, Codable, Sendable {
    public enum Outcome: String, Codable, Sendable, CaseIterable { case carryOn, slowGain, cutAgain, finish }
    public enum Cause: String, Codable, Sendable, CaseIterable {
        case none, keepGoing, hunger, tiredness, strength, calories, logging, length, finishLine
    }

    /// The week it was made for.
    public var deload: DayRange
    public var outcome: Outcome
    public var cause: Cause
    public var reason: String
    public var keptCutting: Bool
    /// Optional so it can be added to later without a migration.
    public var offerDeclined: Bool?

    public init(
        deload: DayRange, outcome: Outcome, cause: Cause, reason: String, keptCutting: Bool = false, offerDeclined: Bool? = nil
    ) {
        self.deload = deload
        self.outcome = outcome
        self.cause = cause
        self.reason = reason
        self.keptCutting = keptCutting
        self.offerDeclined = offerDeclined
    }

    /// Whether the person can be offered more weeks of cutting: the cause is one they can act on
    /// and they haven't already kept going.
    public var offersKeepCutting: Bool {
        switch cause {
        case .strength, .calories, .logging: !keptCutting
        default: false
        }
    }
}

extension CheckIn {
    /// Whether the plan's calories (under the person's own, when those are on) sit at least 5% under
    /// maintenance.
    var isDeficit: Bool {
        let plan = planned ?? self
        return plan.kcal <= expenditure * 0.95
    }
}

/// The unbroken run of weeks in a deficit, however far apart the check-ins and whichever plans
/// they came from.
public struct CutRun: Hashable, Sendable {
    public var start: Day

    /// The run of deficit check-ins back from the latest on or before `day`; a check-in that isn't
    /// in deficit ends it. Nil when the latest isn't one.
    public static func current(_ checkIns: [CheckIn], through day: Day) -> CutRun? {
        let past = checkIns.filter { $0.day <= day }.sorted { $0.day < $1.day }
        var start: Day?
        for checkIn in past.reversed() {
            guard checkIn.isDeficit else { break }
            start = checkIn.day
        }
        return start.map { CutRun(start: $0) }
    }

    /// Blocks of `blockWeeks` the run spans from its start to `end`, rounded; can be 0.
    public func blocks(through end: Day, blockWeeks: Int) -> Int {
        guard blockWeeks > 0 else { return 0 }
        let weeks = Double(max(0, start.days(until: end))) / 7
        return Int((weeks / Double(blockWeeks)).rounded())
    }
}

extension DietHistory {
    /// What the check-ins say about recent dieting once there are 8 weeks of them: each of the last
    /// 16 weeks is a deficit week when the check-in in force at its end was one. Until then, what
    /// the person said at setup.
    public static func learned(from checkIns: [CheckIn], today: Day, setup: DietHistory) -> DietHistory {
        let past = checkIns.filter { $0.day <= today }.sorted { $0.day < $1.day }
        guard let first = past.first, first.day <= today.adding(days: -56) else { return setup }
        func deficit(at end: Day) -> Bool { past.last { $0.day <= end }?.isDeficit ?? false }
        let weeks = (0..<16).map { deficit(at: today.adding(days: -7 * $0)) }
        if weeks.filter({ $0 }).count >= 12 { return .longCut }
        if weeks.prefix(8).filter({ $0 }).count >= 4 { return .recentCut }
        return .none
    }
}
