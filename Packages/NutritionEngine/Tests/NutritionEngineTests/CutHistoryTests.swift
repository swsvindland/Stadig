import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// How long someone has been cutting, counted from what their check-ins say rather than from the
/// plans that happened to be saved.
@Suite("Counting a cut from the check-ins")
struct CutHistoryTests {
    /// A Monday.
    let start = Day(year: 2026, month: 3, day: 2)

    func checkIn(week: Int, deficit: Bool, own: Double? = nil, plan: Double? = nil) -> CheckIn {
        let day = start.adding(weeks: week)
        let kcal = deficit ? 2_300.0 : 2_780.0
        return CheckIn(
            id: CheckIn.id(for: day), day: day, expenditure: 2_800, kcal: own ?? kcal, protein: 170, carbs: 220, fat: 70,
            status: own == nil ? .updated : .manual, reason: "",
            plan: plan.map { MacroTargets(kcal: $0, protein: 170, carbs: 220, fat: 70) }, updatedAt: day.date())
    }

    @Test("A plan saved before managed plans decodes as manual")
    func olderPlansAreManual() throws {
        let json = """
            {"id":"3B9F6E2C-8A41-4D7E-B5C0-1E6A9D4F2C87","phases":[],"headline":"h","reasons":[],"arc":"a","created":0,"updatedAt":0}
            """
        let plan = try JSONDecoder().decode(PhasePlan.self, from: Data(json.utf8))
        #expect(!plan.isManaged)
        #expect(plan.managed == nil && plan.goals == nil && plan.decision == nil && plan.breakWeek == nil)
    }

    @Test("A decision offers more cutting only for causes the person can act on, and once")
    func offersKeepCutting() {
        let week = DayRange(start, start.adding(days: 6))
        func decision(_ cause: PlanDecision.Cause, kept: Bool = false) -> PlanDecision {
            PlanDecision(deload: week, outcome: .carryOn, cause: cause, reason: "", keptCutting: kept)
        }
        #expect(decision(.strength).offersKeepCutting)
        #expect(decision(.calories).offersKeepCutting)
        #expect(decision(.logging).offersKeepCutting)
        #expect(!decision(.strength, kept: true).offersKeepCutting)
        #expect(!decision(.hunger).offersKeepCutting)
        #expect(!decision(.finishLine).offersKeepCutting)
    }

    @Test("Diet history is learned after 8 weeks of check-ins")
    func dietHistoryLearned() {
        let today = start.adding(weeks: 15)
        let long = (0...15).map { checkIn(week: $0, deficit: true) }
        #expect(DietHistory.learned(from: long, today: today, setup: .none) == .longCut)

        // Five deficit weeks among the last eight, none before.
        let recent = (0...15).map { checkIn(week: $0, deficit: $0 >= 11) }
        #expect(DietHistory.learned(from: recent, today: today, setup: .none) == .recentCut)

        // Seven weeks of check-ins aren't enough to learn from.
        let short = (0...6).map { checkIn(week: $0, deficit: true) }
        #expect(DietHistory.learned(from: short, today: start.adding(weeks: 7).adding(days: -1), setup: .none) == .none)
        #expect(DietHistory.learned(from: short, today: start.adding(weeks: 7).adding(days: -1), setup: .recentCut) == .recentCut)

        // Eight weeks, none in deficit: what they said at setup no longer holds.
        let none = (0...8).map { checkIn(week: $0, deficit: false) }
        #expect(DietHistory.learned(from: none, today: start.adding(weeks: 8), setup: .longCut) == .none)
    }

    @Test("Two hand-chosen mini-cuts and a replan count as one run, in its second block at the deload")
    func theStopgapCountsAsOneRun() throws {
        // Two 5-week mini-cuts back to back, then a managed cut started in week 7: the check-ins are
        // weekly and all in deficit, whatever plan each belongs to.
        let checkIns = (0...9).map { checkIn(week: $0, deficit: true) }
        let run = try #require(CutRun.current(checkIns, through: start.adding(weeks: 9).adding(days: 6)))
        #expect(run.start == start)
        #expect(run.blocks(through: start.adding(days: 69), blockWeeks: 5) == 2)
        #expect(run.blocks(through: start, blockWeeks: 5) == 0)
    }

    @Test("A maintenance check-in ends the run")
    func maintenanceEndsTheRun() throws {
        let checkIns = [
            checkIn(week: 0, deficit: true), checkIn(week: 1, deficit: true),
            checkIn(week: 2, deficit: false), checkIn(week: 3, deficit: true),
        ]
        let run = try #require(CutRun.current(checkIns, through: start.adding(weeks: 3)))
        #expect(run.start == start.adding(weeks: 3))
        #expect(CutRun.current(checkIns, through: start.adding(weeks: 2)) == nil)
        #expect(CutRun.current(checkIns, through: start.adding(days: -1)) == nil)
    }

    @Test("Weeks on the person's own targets count from the plan's numbers under them")
    func ownTargetsCount() {
        #expect(checkIn(week: 0, deficit: false, own: 2_600, plan: 2_050).isDeficit)
        #expect(!checkIn(week: 0, deficit: false, own: 2_600, plan: 2_750).isDeficit)
        // With no plan underneath (the assessment), the person's own numbers are all there is.
        #expect(!checkIn(week: 0, deficit: false, own: 2_700).isDeficit)
    }
}
