import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// "64% done" at 38 minutes of 48: how far along a session is goes by its time, not its sets.
@Suite("How far along a session is")
struct SessionProgressTests {
    static let start = DockSupport.start

    /// Does every set as it comes, resting each rest out, and returns the percent beside the share of
    /// the session's clock gone, after each.
    func walk(_ live: inout LiveSession) -> [(percent: Int, time: Double)] {
        var now = Self.start
        var steps: [(percent: Int, at: Date)] = []
        var setUp = Set<UUID>()
        while let current = live.current, !live.items[current.item].plan.block.isOptionalExtra {
            let item = live.items[current.item]
            if let conditioning = item.plan.conditioning {
                now += TimeInterval(conditioning.minutes * 60)
                live.logConditioning(item: current.item, minutes: conditioning.minutes, averageHeartRate: nil, zoneMinutes: [:], now: now)
            } else {
                let paired = live.items.contains { $0.id != item.id && $0.plan.supersetGroup == item.plan.supersetGroup && setUp.contains($0.id) }
                if setUp.insert(item.id).inserted, item.plan.supersetGroup == nil || !paired { now += TimeInterval(PlannedItem.setupSeconds) }
                let set = item.sets[current.set].prescription
                now += TimeInterval(set.kind == .warmup ? 30 : item.plan.estimatedSeconds(of: set).work)
                live.log(
                    item: current.item, set: current.set, reps: set.targetReps, loadKg: set.loadKg ?? 40, rating: set.kind == .warmup ? nil : .orange,
                    environment: DockSupport.environment, now: now)
                now = max(now, live.rest?.endsAt ?? now)
            }
            steps.append((live.percentDone, now))
        }
        let whole = now.timeIntervalSince(Self.start)
        return steps.map { ($0.percent, $0.at.timeIntervalSince(Self.start) / whole) }
    }

    func plan(minutes: Int, goals: [OutcomeGoal] = [.biggerAndStronger], day: Int = 0) -> SessionPlan {
        let profile = Fixture.profile(days: 3, minutes: minutes, goals: goals)
        let m = ProgramGenerator.generate(Fixture.input(profile))
        let context = PlanningContext(
            catalog: Fixture.catalog, gym: Gym.preset(.fullGym, unit: .kg), profile: profile, settings: LiftSettings(),
            trust: TrustState(experience: profile.experience), phase: .assumedMaintenance, life: LifeModeEffects(), history: [:], bodyweightKg: 80,
            enduranceScore: nil, sessionIndexInWeek: 0)
        return SessionPlanner.plan(m.days[day], of: m, on: Fixture.start, context: context)
    }

    @Test("The percent keeps with the clock, never goes back, and is 100 only once the work is done", arguments: [30, 45, 60])
    func keepsWithTheClock(minutes: Int) {
        for day in 0..<3 {
            var live = LiveSession(plan: plan(minutes: minutes, day: day), device: "Test", now: Self.start)
            #expect(live.percentDone == 0)
            let steps = walk(&live)
            for step in steps.dropLast() {
                #expect(abs(Double(step.percent) - step.time * 100) <= 6, "\(minutes) min, day \(day): \(step)")
                #expect(step.percent < 100)
            }
            #expect(zip(steps, steps.dropFirst()).allSatisfy { $0.percent <= $1.percent }, "\(steps.map(\.percent))")
            #expect(live.percentDone == 100 && live.progress == 1)
            // The optional extras are still there, and don't hold it back.
            if minutes == 60 { #expect(!live.isComplete) }
        }
    }

    @Test("Twenty minutes of cardio still to do is twenty minutes, not one set in ten")
    func cardioCountsItsMinutes() throws {
        var live = LiveSession(plan: plan(minutes: 60, goals: [.fitter]), device: "Test", now: Self.start)
        let cardio = try #require(live.items.firstIndex { $0.plan.conditioning != nil })
        let minutes = try #require(live.items[cardio].plan.conditioning?.minutes)
        for index in live.items.indices where live.items[index].plan.isStrength {
            for set in live.items[index].sets.indices { live.skipSet(item: index, set: set, now: Self.start) }
        }
        let left = 1 - Double(minutes) / Double(live.plan.estimatedMinutes)
        #expect(abs(live.progress - left) < 0.02)
    }

    @Test("A rating that changes the sets to come, a styled set's included, never takes the percent back")
    func ratingsDontMoveIt() {
        for rating in SetRating.allCases {
            var live = DockSupport.session([DockSupport.curl(), DockSupport.pulldown()])
            var last = 0.0
            var now = Self.start
            while let current = live.current {
                now += 120
                let set = live.items[current.item].sets[current.set].prescription
                live.log(
                    item: current.item, set: current.set, reps: rating == .red ? 5 : set.targetReps, loadKg: set.loadKg,
                    rating: set.kind == .warmup ? nil : rating, environment: DockSupport.environment, now: now)
                #expect(live.progress > last)
                last = live.progress
            }
            #expect(last == 1)
        }
    }

    @Test("A last short set left is 99%, not a rounded 100; a skipped exercise counts as done")
    func neverEarly() {
        let long = DockSupport.item("leg-press", Array(repeating: DockSupport.set(.working, 100, 10), count: 60))
        var live = DockSupport.session([long, DockSupport.item("cable-curl", [DockSupport.set(.warmup, 10, 10)])])
        live.items[0].skipped = true
        #expect(live.percentDone == 99 && live.progress < 1)
        live.skipSet(item: 1, set: 0, now: Self.start)
        #expect(live.percentDone == 100)
        #expect(DockSupport.session([]).progress == 1)
    }
}
