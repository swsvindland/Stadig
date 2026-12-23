import ExerciseLibrary
import SystemCore

/// What today's mobility block is picked from: where each area stands, and when each drill was last done.
public struct MobilityHistory: Hashable, Sendable {
    public var agility: AgilityAnalysis
    /// The day each drill, stretch and light move was last done, by exercise id.
    public var lastDone: [String: Day]
    /// Whether the session has a test in it. Off where the session screens can't take one yet (Android).
    public var offersTest = true

    public init(agility: AgilityAnalysis, lastDone: [String: Day]) {
        self.agility = agility
        self.lastDone = lastDone
    }
}

extension LiftAnalysis {
    public var mobilityHistory: MobilityHistory { MobilityHistory(agility: agility, lastDone: drillsDone) }

    /// The day each of the sessions' drills was last done, by exercise id.
    static func drillsDone(in sessions: [SessionRecord]) -> [String: Day] {
        var last: [String: Day] = [:]
        for session in sessions {
            for id in session.mobility { last[id] = max(last[id] ?? session.day, session.day) }
        }
        return last
    }
}

extension MobilityBlock {
    /// A day's block worked out now rather than when the program was built, so the test and the drills
    /// follow each session's results, in a program already running too. Nil without a history to go by:
    /// the program's own stays.
    ///
    /// The area is the weak one, or the one measured longest ago when nothing is weak. One whose test
    /// an injury or the avoid list rules out gives way to the next. On a sick day there's no test: a
    /// result from one says nothing.
    static func slots(for day: PlannedDay, context: PlanningContext) -> [SlotPlan]? {
        guard let mobility = context.mobility else { return nil }
        let allowed = { (exercise: Exercise) in
            !context.life.excludes(exercise) && !context.settings.avoid.contains(exercise.id)
        }
        let next = mobility.agility.testOrder.first { allowed($0.exercise) }
        let area = next?.target
        let moreMobile = context.profile.goals.contains(.moreMobile)
        let weak = area != nil && area == mobility.agility.limiter
        let slots = slots(
            area: area, test: mobility.offersTest && !context.life.lightOnly ? next : nil, drills: moreMobile ? 3 : 2,
            lifts: day.strengthSlots.map { context.catalog.resolve($0.exerciseID) }, lastDone: mobility.lastDone,
            catalog: context.catalog.all.filter(allowed), availability: context.todaysGym.availability,
            testReason: next.map { testReason($0, weak: weak, agility: mobility.agility) },
            drillReason: area.map { weak ? weakestReason($0) : "For the area tested: \($0.label.lowercased())." })
        // More mobile's block is inside the session's time, so it keeps to what the program set aside.
        let kept = day.blocks.filter { $0.kind == .cooldown || $0.kind == .limiter }.map(\.minutes).reduce(0, +)
        return Builder.stableIDs(trimmed(slots, to: moreMobile ? kept : nil), in: day, block: .cooldown)
    }

    static func weakestReason(_ area: MobilityTarget) -> String { "Your weakest mobility test: \(area.label.lowercased())." }

    private static func testReason(_ test: MobilityTest, weak: Bool, agility: AgilityAnalysis) -> String {
        let area = test.target.label.lowercased()
        if weak { return "Your weakest area: \(area). A test each session shows it moving." }
        let measured = agility.counted.keys.contains { $0.target == test.target }
        return measured ? "Nothing's weak, so sessions go round the areas. This time: \(area)." : "Not tested yet: \(area)."
    }
}

extension PlannedDay {
    /// This day as a session of `minutes` planned now would run it (`inSessionOrder(minutes:settings:goals:)`),
    /// its mobility block worked out from what's known now. What the planner runs, and what every screen
    /// showing a stored day shows.
    public func inSessionOrder(minutes: Int, context: PlanningContext) -> PlannedDay {
        var day = inSessionOrder(minutes: minutes, settings: context.settings, goals: context.profile.goals)
        guard let index = day.blocks.firstIndex(where: { $0.kind == .cooldown }), let slots = MobilityBlock.slots(for: self, context: context)
        else { return day }
        guard !slots.isEmpty else {
            day.blocks.remove(at: index)
            return day
        }
        day.blocks[index] = SessionBlockPlan(kind: .cooldown, minutes: MobilityBlock.minutes(of: slots), slots: slots)
        return day
    }
}
