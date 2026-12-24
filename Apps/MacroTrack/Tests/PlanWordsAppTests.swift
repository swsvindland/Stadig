import Foundation
import NutritionEngine
import SystemCore
import Testing

@testable import MacroTrack

/// The words Plan and Up next put to NutritionEngine's facts (`PlanFactsTests`, `CheckInNoteTests`), as
/// the iPhone says them.
@MainActor
struct PlanWordsAppTests {
    /// A Monday.
    let monday = WeekCheckInAppTests.monday

    @Test("Next week's numbers, by its weekday, as they're shown and as VoiceOver says them")
    func nextWeek() throws {
        let environment = TestEnvironment()
        let model = try ManagedPlanAppTests().cutting(environment, managed: true, on: ManagedPlanAppTests.thursday)
        var targets = try #require(model.analysis?.targets)
        func words(_ day: Day, allMacros: Bool) -> TargetsCard.NextWeekWords? {
            TargetsCard.nextWeek(MacroAnalysis.NextWeek(day: day, targets: targets, phase: nil), allMacros: allMacros)
        }
        targets.kcal = 2_300.4
        targets.protein = 180
        targets.carbs = 230
        targets.fat = 59.6
        #expect(
            words(monday, allMacros: true)
                == .init(
                    from: "From Monday", numbers: "2,300 kcal · 180 P · 230 C · 60 F",
                    spoken: "From Monday: 2,300 kcal, 180 g protein, 230 g carbs, 60 g fat"))
        #expect(
            words(monday.adding(days: 3), allMacros: false)
                == .init(from: "From Thursday", numbers: "2,300 kcal · 180 P", spoken: "From Thursday: 2,300 kcal, 180 g protein"))
        targets.kcal = nil
        #expect(words(monday, allMacros: false)?.numbers == "180 P", "a crunch's protein alone")
        targets.protein = nil
        #expect(words(monday, allMacros: false) == nil && words(monday, allMacros: true)?.numbers == "230 C · 60 F")
        targets.carbs = nil
        targets.fat = nil
        #expect(words(monday, allMacros: true) == nil, "a trip's")
        #expect(PhaseCard.nextPhase(PlannedPhase(kind: .leanBulk, weeks: 8, start: monday), on: monday) == "Lean bulk from Monday")
    }

    @Test("Over the title Plan says the phase's dates, then how far the assessment is, else whose plan it is")
    func eyebrow() {
        #expect(PlanView.eyebrow(.phase(start: monday, end: monday.adding(days: 27))) == "Dec 14 – Jan 10")
        #expect(PlanView.eyebrow(.assessment(day: 9, of: 21)) == "Assessment · day 9 of 21")
        #expect(PlanView.eyebrow(.plan) == "Your plan" && PlanView.eyebrow(nil) == "Your plan")
    }

    @Test("Your year says now with its weeks, a date within 45 days, and the month after that")
    func year() {
        func phase(_ kind: PhaseKind, weeks: Int, after days: Int) -> PlannedPhase {
            PlannedPhase(kind: kind, weeks: weeks, start: monday.adding(days: days))
        }
        let phases = [phase(.cut, weeks: 4, after: 0), phase(.leanBulk, weeks: 6, after: 28), phase(.maintenance, weeks: 8, after: 70)]
        let plan = PhasePlan(phases: phases, headline: "", reasons: [], confidence: nil, arc: "")
        func said(_ days: Int) -> [String] {
            let today = monday.adding(days: days)
            return YearFacts(plan, today: today).parts.map(YearCard(plan: plan, today: today).when)
        }
        #expect(said(0) == ["Now · 4 weeks", "Jan 11", "February"])
        #expect(said(25) == ["Now · 4 weeks", "Jan 11", "Feb 22"], "45 days off")
        #expect(said(28) == ["Now · 6 weeks", "Feb 22"])
    }

    @Test("The trend says how the weight is changing, then how that sits against the phase, or what the person's own targets aim for")
    func trend() {
        func said(_ line: TrendLine, in unit: WeightUnit = .kg) -> [String?] {
            let words = TargetsCard.trendWords(line, unit: unit)
            return [words.change, words.rest]
        }
        #expect(said(.none) == [nil, "Trend: weigh in each morning and it shows here."])
        #expect(said(.change(-1.09, nil, own: false)) == ["−1.09 kg a week", nil])
        #expect(said(.change(0.2, .onPace, own: false), in: .lb) == ["+0.44 lb a week", "On pace."])
        #expect(said(.change(-1.09, .faster, own: false)) == ["−1.09 kg a week", "Faster than planned."])
        #expect(said(.change(-1.09, .faster, own: true)) == ["−1.09 kg a week", "Faster than your targets aim for."])
        #expect(said(.aims(-0.62, 0)) == ["−0.62 kg a week", "Yours aim to hold steady."])
        #expect(said(.aims(0, -0.5)) == ["0.00 kg a week", "Yours aim for −0.50 kg a week."])
    }

    @Test("A weekly change has a sign once it reads as one, to two decimals, on Plan, Week and Progress alike")
    func signs() {
        #expect(Format.weeklyChange(-1.09, unit: .kg) == "−1.09 kg a week" && Format.signed(-1.09) == "−1.09")
        #expect(Format.weeklyChange(0.2, unit: .lb) == "+0.44 lb a week" && Format.signed(0.44) == "+0.44")
        // In the unit it's said in: 0.004 kg comes to nothing, and is 0.009 lb.
        #expect(Format.weeklyChange(0.004, unit: .kg) == "0.00 kg a week" && Format.weeklyChange(0.004, unit: .lb) == "+0.01 lb a week")
        #expect([0.006, 0.005, 0, -0.005, -0.006].map(Format.signed) == ["+0.01", "0.00", "0.00", "0.00", "−0.01"])
    }

    @Test("Under the person's own targets Plan says what the plan would set, or in the assessment, maintenance so far")
    func ownTargets() throws {
        let environment = TestEnvironment()
        let model = try ManagedPlanAppTests().cutting(environment, managed: true, on: ManagedPlanAppTests.thursday)
        var analysis = try #require(model.analysis)
        analysis.planNumbers = MacroTargets(kcal: 2_150.4, protein: 164.6, carbs: 230, fat: 60)
        analysis.maintenance.kcal = 2_612.6
        let set = OwnTargets.record(MacroTargets.grams(protein: 180, carbs: 210, fat: 60), on: monday, expenditure: 2_600, plan: nil)
        let own = try #require(OwnTargets.inForce([set], due: nil, on: monday))
        analysis.planSource = .plan
        #expect(
            TargetsCard.ownWords(own, analysis, today: monday.adding(days: 3))
                == "Since Dec 14. The plan would set 2,150 kcal and 165 g protein.")
        for source in [OwnTargets.Source.maintenance, .startingPoint] {
            analysis.planSource = source
            #expect(
                TargetsCard.ownWords(own, analysis, today: monday)
                    == "From today. The assessment sets no calories; your maintenance is about 2,613 kcal so far.")
        }
    }

    @Test("The next check-in is today, a weekday up to a week on, and a date after that")
    func nextCheckIn() {
        func said(_ days: Int) -> String { NextCheckInRow.day(monday.adding(days: days), today: monday) }
        #expect([-1, 0].map(said) == ["today", "today"])
        #expect([1, 6, 7].map(said) == ["Tuesday", "Sunday", "Monday"])
        #expect(said(8) == Format.day(monday.adding(days: 8)) && said(8).hasPrefix("Tue, "))
    }

    @Test("The check-in's note says whose week it is and what it did to the calories")
    func checkInNote() throws {
        let environment = TestEnvironment()
        let model = try ManagedPlanAppTests().cutting(environment, managed: false, on: ManagedPlanAppTests.thursday, checkIns: [10, 3])
        let previous = try #require(model.checkIns.first)
        var checkIn = try #require(model.checkIns.last)
        #expect(checkIn.day.weekday == .monday)
        #expect(checkIn.eyebrow(today: checkIn.day.adding(days: -1)) == "Next week")
        #expect(checkIn.eyebrow(today: checkIn.day) == "Weekly check-in")
        #expect(checkIn.eyebrow(today: checkIn.day.adding(days: 2)) == "Weekly check-in · Monday")

        func change(_ kcal: Double, from previous: CheckIn?) -> [String] {
            checkIn.kcal = (previous?.kcal ?? 2_000) + kcal
            let said = checkIn.change(from: previous)
            return [said.shown, said.spoken]
        }
        #expect(change(-100, from: previous) == ["−100", "100 less"])
        #expect(change(1_250.4, from: previous) == ["+1,250", "1,250 more"])
        #expect(change(5, from: previous) == ["+5", "5 more"] && change(-4.9, from: previous) == ["holds", "holding"])
        #expect(change(300, from: nil) == ["holds", "holding"])
    }
}
