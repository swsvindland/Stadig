import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// Mini-cuts: 1.5% a week, two to six weeks, or until a trip.
@Suite("Mini-cuts")
struct MiniCutTests {
    let today = Day(year: 2026, month: 12, day: 7)

    func vacation(from start: Day, deleted: Bool = false) -> LifeModePeriod {
        LifeModePeriod(
            kind: .vacation, start: start, end: start.adding(days: 6), createdBy: .macroTrack,
            deletedAt: deleted ? Date(timeIntervalSince1970: 0) : nil)
    }

    @Test("A mini-cut runs at 1.5% a week")
    func typicalRate() {
        #expect(PhaseKind.miniCut.typicalRate == -0.015)
    }

    @Test("Until your trip: a vacation 20 days out gives a mini-cut ending the day before it")
    func untilTheTrip() throws {
        let range = try #require(MiniCuts.trip([vacation(from: today.adding(days: 20))], today: today))
        #expect(range == DayRange(today, today.adding(days: 19)))
        let phase = MiniCuts.phase(range)
        #expect(phase.kind == .miniCut && phase.weeks == 3 && phase.end == today.adding(days: 19) && phase.ratePerWeek == -0.015)
        #expect(phase.start == today)
    }

    @Test("A trip a whole number of weeks out needs no early end")
    func wholeWeeks() throws {
        let range = try #require(MiniCuts.trip([vacation(from: today.adding(days: 21))], today: today))
        let phase = MiniCuts.phase(range)
        #expect(phase.weeks == 3 && phase.endedEarly == nil && phase.end == today.adding(days: 20))
    }

    @Test("A trip under two weeks or over six away isn't offered")
    func tripsOutOfReach() {
        #expect(MiniCuts.trip([vacation(from: today.adding(days: 13))], today: today) == nil)
        #expect(MiniCuts.trip([vacation(from: today.adding(days: 43))], today: today) == nil)
        #expect(MiniCuts.trip([vacation(from: today.adding(days: 20), deleted: true)], today: today) == nil)
        #expect(MiniCuts.trip([vacation(from: today.adding(days: 14))], today: today) != nil)
        #expect(MiniCuts.trip([vacation(from: today.adding(days: 42))], today: today) != nil)
    }

    @Test("Only a vacation counts, and the first one in reach wins")
    func firstVacation() throws {
        let illness = LifeModePeriod(kind: .illness(.systemic), start: today.adding(days: 16), end: today.adding(days: 20), createdBy: .macroTrack)
        let later = vacation(from: today.adding(days: 30))
        let sooner = vacation(from: today.adding(days: 25))
        let range = try #require(MiniCuts.trip([illness, later, sooner], today: today))
        #expect(range.end == today.adding(days: 24))
    }

    @Test("A bulk whose waist grows past its target gets three weeks at mini-cut pace")
    func bulkMiniCut() throws {
        let profile = SharedProfile(sex: .male, heightCm: 180, createdBy: .macroTrack)
        let input = PlannerInput(
            profile: profile, history: .none, today: today, weightKg: 85, weeklyChange: nil,
            maintenance: MaintenanceEstimate(kcal: 2600, low: 2450, high: 2750, basis: .data, days: 21, formula: 2600), waistCm: 100)
        #expect(input.leanness == .higher)
        let bulk = PlannedPhase(kind: .leanBulk, weeks: 12, start: today.adding(days: -14))
        let plan = PhasePlan(phases: [bulk], headline: "", reasons: [], confidence: nil, arc: "")
        let changed = try #require(PhasePlanner.check(plan, input: input, from: input.today.mondayOnOrAfter))
        let mini = try #require(changed.phases.last)
        #expect(mini.kind == .miniCut && mini.weeks == 3 && mini.ratePerWeek == -0.015)
    }

    @Test("Mini-cut length from what's left")
    func miniCutWeeks() {
        #expect(MiniCuts.weeks(toLoseKg: 3, ratePerWeek: -0.01118, weightKg: 100) == 3)
        #expect(MiniCuts.weeks(toLoseKg: 0.5, ratePerWeek: -0.015, weightKg: 100) == 2)
        #expect(MiniCuts.weeks(toLoseKg: 20, ratePerWeek: -0.015, weightKg: 100) == 6)
        #expect(MiniCuts.weeks(toLoseKg: 3, ratePerWeek: 0, weightKg: 100) == 6)
        // A managed plan's ends with a week at maintenance, which loses nothing.
        #expect(MiniCuts.losingWeeks(2, endsAtMaintenance: true) == 1 && MiniCuts.losingWeeks(4, endsAtMaintenance: true) == 3)
        #expect(MiniCuts.losingWeeks(6, endsAtMaintenance: false) == 6)
        #expect(MiniCuts.weeks(toLoseKg: 1, ratePerWeek: -0.01118, weightKg: 100, endsAtMaintenance: true) == 2)
        #expect(MiniCuts.weeks(toLoseKg: 3, ratePerWeek: -0.01118, weightKg: 100, endsAtMaintenance: true) == 4)
        #expect(MiniCuts.weeks(toLoseKg: 5, ratePerWeek: -0.01118, weightKg: 100, endsAtMaintenance: true) == 6)
        #expect(MiniCuts.weeks(toLoseKg: 6, ratePerWeek: -0.01118, weightKg: 100, endsAtMaintenance: true) == 6)
    }
}
