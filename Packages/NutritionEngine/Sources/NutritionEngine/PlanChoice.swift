import Foundation
import SystemCore

extension PhasePlan {
    /// The person's own choice of phase over the recommendation, from "Choose a different phase":
    /// a plan they run, so `managed` stays nil and Stadig Macro's rules leave it be, made for their
    /// goals, so Plan can say when those change. Every phase chosen, a mini-cut by its length too,
    /// is built here. `created` and `updatedAt` are the device's clock, as any new plan's are: a caller
    /// starting it at another moment sets them (`PlanStart` stamps `updatedAt` alone).
    public static func chosen(_ phase: PlannedPhase, over recommended: PhasePlan?, goals: [OutcomeGoal]?) -> PhasePlan {
        let over = recommended.map { "You picked this over the recommendation: \(Self.lowercasingFirst($0.headline))" }
        return PhasePlan(
            phases: [phase], headline: "\(phase.kind.label), your choice.",
            reasons: [over ?? "You picked this over the recommendation."] + [phase.weeksNote].compactMap { $0 }
                + ["Targets still adapt each week from your logs and weigh-ins."],
            confidence: nil, arc: "Revisited when the phase ends or the data says to.", goals: goals)
    }

    /// The same for a phase of `kind` from `today`, for the weeks one runs when nobody says, ended on a
    /// Sunday (`PlannedPhase.snapped`). A mini-cut's length is theirs to choose too (`MiniCutChoice`).
    public static func chosen(_ kind: PhaseKind, over recommended: PhasePlan?, goals: [OutcomeGoal]?, today: Day) -> PhasePlan {
        let weeks =
            switch kind {
            case .miniCut: MiniCutChoice.standardWeeks
            case .reverseDiet: 6
            default: 8
            }
        return chosen(.snapped(kind, weeks: weeks, start: today), over: recommended, goals: goals)
    }

    /// A headline inside a sentence: its first letter only, so "Stadig Lift" in it keeps its capitals.
    private static func lowercasingFirst(_ headline: String) -> String {
        let sentence = headline.prefix(1).lowercased() + headline.dropFirst()
        return sentence.hasSuffix(".") ? sentence : sentence + "."
    }

    /// The line under Replan's headline: the goals the plan is for, so someone who has just changed
    /// them sees what changed. "For Leaner and Bigger and stronger, from today."
    public var replanLine: String {
        guard let goals, !goals.isEmpty else { return "From today, before any goals are chosen." }
        return "For \(GoalsChange.listed(goals)), from today."
    }

    /// The same but for its ids and its moments: phases, rates, lengths, words and goals. A plan worked
    /// out again from the same day's numbers is this, though it's a new plan, so a screen can go on
    /// showing the one it has.
    public func saysTheSame(as other: PhasePlan) -> Bool {
        guard phases.count == other.phases.count else { return false }
        var other = other
        other.id = id
        other.created = created
        other.updatedAt = updatedAt
        for index in phases.indices { other.phases[index].id = phases[index].id }
        return self == other
    }
}

/// A phase on "Choose a different phase".
public struct PhaseChoice: Identifiable, Hashable, Sendable {
    public let kind: PhaseKind
    /// The recommendation it's chosen over starts with one.
    public let isRecommended: Bool

    public var id: PhaseKind { kind }

    /// Whether it's started by choosing how long it runs (`MiniCutChoice`), where the others start at once.
    public var asksLength: Bool { kind == .miniCut }

    /// Every phase but a diet break, which comes inside a cut and isn't one to start on.
    public static func all(over recommended: PhasePlan) -> [PhaseChoice] {
        PhaseKind.allCases.filter { $0 != .dietBreak }.map { PhaseChoice(kind: $0, isRecommended: recommended.phases.first?.kind == $0) }
    }
}

/// A mini-cut's length on "Choose a different phase": until the person's trip, or two to six
/// weeks, each from today.
public struct MiniCutChoice: Identifiable, Hashable, Sendable {
    /// `trip` (`tripID`), or `weeks.4`: the end of its chip's identifier (`phaseChooser.miniCut.<id>`).
    public let id: String
    public let weeks: Int
    /// "Until your trip · 3 weeks", or "4 weeks".
    public let label: String
    public let range: DayRange
    public let isTrip: Bool

    /// A mini-cut's weeks when no trip sets them: the middle of its two to six.
    public static let standardWeeks = 4

    /// The id of the length that runs until the trip, which is only one to choose from two to six weeks before it.
    public static let tripID = "trip"

    /// Until the trip first, when one starts two to six weeks out (`MiniCuts.trip`, which ends it the
    /// day before), then two to six weeks, `n` of them running today through the Sunday nearest today + 7n − 1.
    public static func all(today: Day, trip: DayRange?) -> [MiniCutChoice] {
        let untilTrip = trip.map { range in
            let weeks = MiniCuts.phase(range).weeks
            return MiniCutChoice(id: tripID, weeks: weeks, label: "Until your trip · \(weeks) weeks", range: range, isTrip: true)
        }
        let lengths = MiniCuts.weeks.map { weeks in
            MiniCutChoice(
                id: "weeks.\(weeks)", weeks: weeks, label: "\(weeks) weeks", range: DayRange(today, today.adding(days: weeks * 7 - 1).nearestSunday),
                isTrip: false)
        }
        return [untilTrip].compactMap { $0 } + lengths
    }

    /// The one chosen to begin with: until the trip, else four weeks.
    public static func standard(in choices: [MiniCutChoice]) -> MiniCutChoice? {
        choices.first(where: \.isTrip) ?? choices.first { $0.weeks == standardWeeks }
    }
}

/// What Up next's row for a deload's decision offers: Keep cutting over a decision the data made,
/// Change goal (with Not now beside it) at the finish line until it's declined, else a look at the
/// plan.
public enum DecisionOffer: Equatable, Sendable {
    case keepCutting, changeGoal, seePlan

    public init(_ decision: PlanDecision) {
        if decision.offersKeepCutting {
            self = .keepCutting
        } else if decision.outcome == .finish, decision.offerDeclined != true {
            self = .changeGoal
        } else {
            self = .seePlan
        }
    }
}
