import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// A cut never goes under resting burn, and the scale is held to the pace the plan asked for.
struct RestingFloorTests {
    let monday = Day(year: 2026, month: 12, day: 7)

    @Test("Resting burn comes from the profile, with the formula's fallbacks")
    func restingBurn() {
        #expect(Energy.restingEnergy(profile: profile(goals: [.leaner]), kg: 100, on: monday) == 1_955)
        var unknown = profile(goals: [.leaner])
        unknown.heightCm = nil
        unknown.birthYear = nil
        #expect(Energy.restingEnergy(profile: unknown, kg: 100, on: monday) == 1_936.25)
        unknown.sex = .female
        #expect(Energy.restingEnergy(profile: unknown, kg: 100, on: monday) == 1_695.25)
    }

    @Test("A cut stops at resting burn, and says the pace it delivers")
    func cutFloor() {
        let cut = PlannedPhase(kind: .cut, ratePerWeek: -0.01, weeks: 10, start: monday)
        #expect(Targets.calories(maintenance: 2_800, phase: cut, weightKg: 100, restingKcal: 1_955) == 1_960)
        #expect(abs(Targets.deliveredRate(kcal: 1_960, maintenance: 2_800, weightKg: 100) - -0.007636) < 0.00001)
        #expect(Targets.floor(.cut, restingKcal: 1_955) == 1_955)
        #expect(Targets.floor(.leanBulk, restingKcal: 1_955) == nil)
    }

    @Test("A mini-cut stops at 80% of resting burn")
    func miniCutFloor() {
        let mini = PlannedPhase(kind: .miniCut, ratePerWeek: -0.015, weeks: 3, start: monday)
        #expect(Targets.calories(maintenance: 2_800, phase: mini, weightKg: 100, restingKcal: 1_955) == 1_570)
    }

    @Test("A 1% cut the old 25% cap held at 2,400 gets its 2,100")
    func noQuarterCap() {
        let cut = PlannedPhase(kind: .cut, ratePerWeek: -0.01, weeks: 10, start: monday)
        #expect(Targets.calories(maintenance: 3_200, phase: cut, weightKg: 100, restingKcal: 1_955) == 2_100)
    }

    @Test("A gentle cut and a lean bulk are as before")
    func untouched() {
        let cut = PlannedPhase(kind: .cut, ratePerWeek: -0.005, weeks: 10, start: monday)
        #expect(Targets.calories(maintenance: 2_800, phase: cut, weightKg: 100, restingKcal: 1_955) == 2_250)
        let bulk = PlannedPhase(kind: .leanBulk, ratePerWeek: 0.0025, weeks: 10, start: monday)
        #expect(Targets.calories(maintenance: 2_800, phase: bulk, weightKg: 100, restingKcal: 1_955) == 3_080)
    }

    /// Three weeks of weigh-ins falling `weeklyKg` a week from 100 kg and 1,700 kcal logged a day, reviewed on `monday`.
    private func review(
        weeklyKg: Double, phase: PlannedPhase, maintenance: Double = 2_500, kcal: Double = 1_700, previous: CheckIn? = nil,
        restingKcal: Double = 1_955
    ) -> CheckIn {
        let weighIns = (0..<21).map { i in
            WeighIn(date: monday.adding(days: i - 21).date().addingTimeInterval(7 * 3600), kg: 100 - weeklyKg / 7 * Double(i))
        }
        let trend = Weight.trend(weighIns, through: monday.adding(days: -1))
        let usable = Dictionary(uniqueKeysWithValues: (1...21).map { (monday.adding(days: -$0), kcal) })
        return CheckIns.review(
            previous: previous, trend: trend, usable: usable, today: monday, phase: phase, weightKg: 100, referenceKg: 100,
            fallbackExpenditure: maintenance, restingKcal: restingKcal)
    }

    @Test("A planned 1% cut losing 1.2% a week isn't held as water; 1.6% is, and maintenance at 1.2% still is")
    func waterHoldFollowsThePlan() {
        let cut = PlannedPhase(kind: .cut, ratePerWeek: -0.01, weeks: 10, start: monday.adding(days: -21))
        #expect(review(weeklyKg: 1.2, phase: cut).status == .updated)

        let faster = review(weeklyKg: 1.6, phase: cut)
        #expect(faster.status == .holding)
        #expect(
            faster.reason
                == "Weight is falling more than half a percent a week faster than planned, which is mostly water. Holding until it settles.")

        let maintenance = PlannedPhase(kind: .maintenance, ratePerWeek: 0, weeks: 10, start: monday.adding(days: -21))
        let held = review(weeklyKg: 1.2, phase: maintenance)
        #expect(held.status == .holding)
        #expect(held.reason == "Weight moved more than 1% a week, which is mostly water. Holding until it settles.")
    }

    @Test("A check-in whose deficit stopped at the floor says the pace it delivers")
    func floorIsSaid() {
        let cut = PlannedPhase(kind: .cut, ratePerWeek: -0.01, weeks: 10, start: monday.adding(days: -21))
        let checkIn = review(weeklyKg: 0, phase: cut, kcal: 2_200)
        #expect(checkIn.status == .updated)
        #expect(checkIn.kcal == 1_960)
        #expect(checkIn.reason.hasSuffix("Cutting at 0.4% a week, as fast as your resting burn allows."), "\(checkIn.reason)")
    }

    private func earlier(kcal: Double) -> CheckIn {
        CheckIn(
            day: monday.adding(days: -7), expenditure: 2_500, kcal: kcal, protein: 200, carbs: 200, fat: 60, status: .updated, reason: "Start")
    }

    @Test("When the weekly step stops the calories above the floor, the floor isn't blamed")
    func stepAboveFloor() {
        let cut = PlannedPhase(kind: .cut, ratePerWeek: -0.01, weeks: 10, start: monday.adding(days: -21))
        let checkIn = review(weeklyKg: 0, phase: cut, kcal: 2_200, previous: earlier(kcal: 2_400))
        #expect(checkIn.kcal == 2_250)
        #expect(!checkIn.reason.contains("resting burn"), "\(checkIn.reason)")
    }

    @Test("When the weekly step lands on the floor, it's said")
    func stepOntoFloor() {
        let cut = PlannedPhase(kind: .cut, ratePerWeek: -0.01, weeks: 10, start: monday.adding(days: -21))
        let checkIn = review(weeklyKg: 0, phase: cut, kcal: 2_200, previous: earlier(kcal: 2_110))
        #expect(checkIn.kcal == 1_960)
        #expect(checkIn.reason.hasSuffix("Cutting at 0.4% a week, as fast as your resting burn allows."), "\(checkIn.reason)")
    }

    @Test("A floor over maintenance isn't called a cut: the check-in says there's no deficit yet")
    func floorOverMaintenance() {
        // Maintenance measured at 2,800 under a resting burn of 2,900: calories hold at 2,900.
        let cut = PlannedPhase(kind: .cut, ratePerWeek: -0.01, weeks: 10, start: monday.adding(days: -21))
        let checkIn = review(weeklyKg: 0, phase: cut, maintenance: 2_800, kcal: 2_800, restingKcal: 2_900)
        #expect(checkIn.status == .updated && checkIn.expenditure == 2_800)
        #expect(checkIn.kcal == 2_900)
        #expect(!checkIn.reason.contains("Cutting at"), "\(checkIn.reason)")
        #expect(
            checkIn.reason.hasSuffix(
                "Your maintenance is at or under your resting burn, so calories hold at it: there's no deficit to cut with yet."),
            "\(checkIn.reason)")
    }

    @Test("A check-in from under the floor rises to it at once, not 150 kcal a week")
    func riseToTheFloor() {
        // Set under the old 25% cap at 1,500, with resting burn now the floor at 1,955.
        let cut = PlannedPhase(kind: .cut, ratePerWeek: -0.01, weeks: 10, start: monday.adding(days: -21))
        let checkIn = review(weeklyKg: 0, phase: cut, kcal: 2_200, previous: earlier(kcal: 1_500))
        #expect(checkIn.kcal == 1_960)
        #expect(checkIn.reason.hasSuffix("as fast as your resting burn allows."), "\(checkIn.reason)")
        // A lean bulk has no floor: its steps are as they were.
        let bulk = PlannedPhase(kind: .leanBulk, ratePerWeek: 0.0025, weeks: 10, start: monday.adding(days: -21))
        #expect(review(weeklyKg: 0, phase: bulk, kcal: 2_200, previous: earlier(kcal: 1_500)).kcal == 1_612.5)
    }
}
