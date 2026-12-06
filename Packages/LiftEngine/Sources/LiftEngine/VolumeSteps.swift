import Foundation
import SystemCore

/// What a finished week says about adding sets.
public enum WeekReading: String, Sendable {
    /// Recovering well: a step more.
    case good
    /// Answered, but not clearly either way: no change.
    case hold
    /// Not recovering: a step back.
    case poor
    /// Nothing said about recovering: no change, since there's no telling how the week felt.
    case unknown
}

/// Sets that climb across a block while the person says they're recovering, and come back down when
/// they say they aren't. Rebuilt from the week's answers every time, as trust is from the sessions,
/// so every device agrees and an answer changed later re-decides the weeks after it.
///
/// A step is one more work set in each session, on a lift of its own: two steps are two lifts with a
/// set more each. The phase caps the steps: a cut recovers less, so it climbs less.
public enum VolumeSteps {
    /// A main lift never goes over this many work sets, an accessory over `accessoryCap`.
    static let mainCap = 5
    static let accessoryCap = 4

    /// How a finished week reads, from its answers and the "How was it?" of its sessions.
    /// - Poor: "Not really", a session rated Too much, or half or more of the week's sessions (two at
    ///   least) left the person beat up.
    /// - Good: "Yes", or "Mostly" with no session rated Hard; in a cut only "Yes" with none Hard. Joint
    ///   pain that week holds it instead.
    /// - Unknown without an answer to recovering, or without a session to recover from.
    public static func reading(_ answers: WeekAnswers?, sessions: [SessionRecord], deficit: Bool) -> WeekReading {
        guard let answers, let recovered = answers.recovered, !sessions.isEmpty else { return .unknown }
        let efforts = sessions.compactMap { answers.effort(for: $0.id) }
        let feedback = sessions.compactMap(\.feedback)
        if recovered == .notReally || efforts.contains(.tooMuch) { return .poor }
        if feedback.count >= 2, 2 * feedback.filter(\.beatUp).count >= feedback.count { return .poor }
        if feedback.contains(where: { !$0.jointPain.isEmpty }) { return .hold }
        let hard = efforts.contains(.hard)
        switch recovered {
        case .yes: return deficit && hard ? .hold : .good
        case .mostly: return deficit || hard ? .hold : .good
        case .notReally: return .poor
        }
    }

    /// The most steps a block climbs in a phase: one in a cut, two at maintenance, three in a surplus.
    public static func cap(for phase: NutritionPhase) -> Int {
        switch phase.kind.energy {
        case .deficit: 1
        case .maintenance: 2
        case .surplus: 3
        }
    }

    /// The steps for today's week: each finished week of the block's loading, from the first Monday
    /// on or after its start up to the week before today's, read in turn. Good adds a step and poor
    /// takes one back, between none and `cap`.
    public static func steps(in block: TrainingBlock, today: Day, cap: Int, reading: (Day) -> WeekReading) -> Int {
        guard cap > 0 else { return 0 }
        let thisWeek = today.startOfWeek
        var monday = block.start.startOfWeek
        if monday < block.start { monday = monday.adding(days: 7) }
        var steps = 0
        while monday < thisWeek, monday < block.effectiveDeloadStart {
            switch reading(monday) {
            case .good: steps = min(cap, steps + 1)
            case .poor: steps = max(0, steps - 1)
            case .hold, .unknown: break
            }
            monday = monday.adding(days: 7)
        }
        return steps
    }

    /// A lift in today's session that could take a set more.
    public struct Candidate: Hashable, Sendable {
        public var slotID: UUID
        public var exerciseID: String
        public var role: SlotRole
        public var sets: Int

        public init(slotID: UUID, exerciseID: String, role: SlotRole, sets: Int) {
            self.slotID = slotID
            self.exerciseID = exerciseID
            self.role = role
            self.sets = sets
        }
    }

    /// Which lifts get a set more, best first, one each, `steps` at most: outside a cut, lifts that
    /// have stalled first; then the main lifts (in a cut the accessories, since a cut protects the
    /// heavy compounds and trims elsewhere); then the rest, in session order. A lift already at its
    /// cap is passed over.
    public static func chosen(_ candidates: [Candidate], steps: Int, stalled: Set<String>, deficit: Bool) -> [UUID] {
        guard steps > 0 else { return [] }
        let open = candidates.enumerated().filter { _, candidate in
            switch candidate.role {
            case .main: candidate.sets >= 1 && candidate.sets < mainCap
            case .accessory: candidate.sets >= 1 && candidate.sets < accessoryCap
            default: false
            }
        }
        let ranked = open.sorted { a, b in
            func rank(_ candidate: Candidate) -> Int {
                let stall = !deficit && stalled.contains(candidate.exerciseID) ? 0 : 2
                let first: SlotRole = deficit ? .accessory : .main
                return stall + (candidate.role == first ? 0 : 1)
            }
            return (rank(a.element), a.offset) < (rank(b.element), b.offset)
        }
        return ranked.prefix(steps).map(\.element.slotID)
    }
}
