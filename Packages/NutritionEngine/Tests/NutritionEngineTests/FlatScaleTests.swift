import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// A flat scale in a lean bulk waits while strength climbs, twice at most.
struct FlatScaleTests {
    let monday = Day(year: 2026, month: 12, day: 7)

    private func review(weeklyKg: Double = 0, strength: Trajectory, graceWeeks: Int? = nil, previous own: CheckIn? = nil) -> CheckIn {
        let bulk = PlannedPhase(kind: .leanBulk, ratePerWeek: 0.0025, weeks: 12, start: monday.adding(days: -21))
        let weighIns = (0..<21).map { i in
            WeighIn(date: monday.adding(days: i - 21).date().addingTimeInterval(7 * 3600), kg: 80 + weeklyKg / 7 * Double(i))
        }
        let trend = Weight.trend(weighIns, through: monday.adding(days: -1))
        let usable = Dictionary(uniqueKeysWithValues: (1...21).map { (monday.adding(days: -$0), 3_000.0) })
        let previous = CheckIn(
            day: monday.adding(days: -7), expenditure: 2_700, kcal: 3_000, protein: 160, carbs: 380, fat: 80, status: .updated,
            reason: "", graceWeeks: graceWeeks)
        return CheckIns.review(
            previous: own ?? previous, trend: trend, usable: usable, today: monday, phase: bulk, weightKg: 80, referenceKg: 80,
            fallbackExpenditure: 2_700, restingKcal: 1_800, strengthTrend: strength)
    }

    @Test("A flat scale in a lean bulk holds calories twice while strength climbs, then moves")
    func flatScaleGrace() {
        let first = review(strength: .ahead)
        #expect(first.status == .holding)
        #expect(first.reason == "Weight held, strength is climbing: calories hold.")
        #expect(first.expenditure == 2_700)
        #expect(first.graceWeeks == 1)

        let second = review(strength: .onPace, graceWeeks: 1)
        #expect(second.status == .holding && second.graceWeeks == 2)

        let third = review(strength: .ahead, graceWeeks: 2)
        #expect(third.status == .updated)
        #expect(third.graceWeeks == nil)
        #expect(third.expenditure > 2_700)
    }

    @Test("No grace with strength stalled, or with the scale falling")
    func noGrace() {
        let stalled = review(strength: .stalled)
        #expect(stalled.status == .updated && stalled.graceWeeks == nil)
        let falling = review(weeklyKg: -0.3, strength: .ahead)
        #expect(falling.status == .updated && falling.graceWeeks == nil)
    }

    /// A damaged backup's maintenance and calories are held to none or a million: nobody's, and stepped from they'd take months to leave.
    @Test("A check-in with numbers nobody worked out isn't stepped from", arguments: [0, 1_000_000])
    func aDamagedCheckInIsNoPlaceToStart(held: Double) {
        let usual = review(strength: .stalled)
        let damaged = CheckIn(
            day: monday.adding(days: -7), expenditure: held, kcal: held, protein: 160, carbs: 380, fat: 80, status: .updated, reason: "")
        let next = review(strength: .stalled, previous: damaged)
        #expect(next.expenditure == usual.expenditure, "from the estimate, as a first check-in's is")
        #expect((2_500...3_500).contains(next.kcal))
        // Under the person's own targets, it's the plan's underneath that would be stepped from.
        let own = CheckIn(
            day: monday.adding(days: -7), expenditure: held, kcal: 2_500, protein: 160, carbs: 300, fat: 70, status: .manual,
            reason: "", plan: MacroTargets(kcal: held, protein: 160, carbs: 380, fat: 80))
        let kept = review(strength: .stalled, previous: own)
        #expect(kept.kcal == 2_500 && kept.plan.map { (2_500...3_500).contains($0.kcal) } == true)
    }

    @Test("On the person's own targets the grace still counts weeks, and the plan's numbers move after it")
    func graceUnderOwnTargets() {
        let own = CheckIn(
            day: monday.adding(days: -7), expenditure: 2_700, kcal: 2_500, protein: 160, carbs: 300, fat: 70, status: .manual,
            reason: "", plan: MacroTargets(kcal: 3_000, protein: 160, carbs: 380, fat: 80))
        let first = review(strength: .ahead, previous: own)
        let second = review(strength: .ahead, previous: first)
        let third = review(strength: .ahead, previous: second)
        #expect([first, second, third].map(\.graceWeeks) == [1, 2, nil])
        #expect(third.status == .manual && third.kcal == 2_500)
        #expect(first.expenditure == 2_700 && third.expenditure > 2_700)
        #expect((third.plan?.kcal ?? 0) > 3_000)
    }
}
