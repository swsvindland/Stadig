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
