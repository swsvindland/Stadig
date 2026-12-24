import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// The Log tab's line for a day: what's left of its calories and protein, or the day's own.
@Suite("A day's line")
struct DaySummaryTests {
    /// A Wednesday.
    let today = Day(year: 2026, month: 12, day: 16)
    var yesterday: Day { today.adding(days: -1) }
    var tomorrow: Day { today.adding(days: 1) }

    func targets(kcal: Double? = 2_200, protein: Double? = 180) -> DailyTargets {
        DailyTargets(mode: .phase, kcal: kcal, protein: protein, carbs: 220, fat: 60, note: "")
    }

    func intake(_ kcal: Double, _ protein: Double = 0, later: Double = 0, laterProtein: Double = 0) -> DayIntake {
        DayIntake(
            eaten: Nutrients(kcal: kcal, protein: protein, carbs: 0, fat: 0), later: Nutrients(kcal: later, protein: laterProtein, carbs: 0, fat: 0))
    }

    func summary(_ intake: DayIntake, _ targets: DailyTargets?, on day: Day? = nil) -> DaySummary {
        DaySummary(intake, targets: targets, day: day ?? today, today: today)
    }

    @Test func whatsLeftOfBoth() throws {
        let left = summary(intake(599, 78), targets())
        #expect(left.kcal == 1_601 && left.reading == .left)
        #expect(left.protein == 102 && !left.proteinOver)
        #expect(left.planned == nil)
        #expect(abs(try #require(left.fraction) - 599.0 / 2_200) < 1e-12)
        #expect(summary(intake(2_200, 180), targets()).reading == .left, "nothing left isn't over")
    }

    @Test func overEitherIsSaid() {
        let over = summary(intake(2_250, 200), targets())
        #expect(over.kcal == 50 && over.reading == .over)
        #expect(over.protein == 20 && over.proteinOver)
        #expect(over.fraction == 1)
        // Over by less than rounds to a calorie is over still.
        let barely = summary(intake(2_200.4, 180.4), targets())
        #expect(barely.kcal == 0 && barely.reading == .over && barely.protein == 0 && barely.proteinOver)
    }

    @Test func withoutAProteinTargetThereIsNone() {
        let left = summary(intake(599, 78), targets(protein: nil))
        #expect(left.protein == nil && !left.proteinOver)
        #expect(left.kcal == 1_601 && left.reading == .left)
    }

    @Test func withoutACalorieTargetItsTheDaysOwn() {
        #expect(summary(intake(1_240), nil).reading == .eaten)
        #expect(summary(intake(1_240, 95), targets(kcal: nil)).protein == 85)
        let logged = summary(intake(1_240, later: 624), nil)
        #expect(logged.kcal == 1_864 && logged.reading == .logged && logged.planned == 624)
        let ahead = summary(intake(0, later: 700), nil, on: tomorrow)
        #expect(ahead.kcal == 700 && ahead.reading == .planned)
        #expect(summary(DayIntake(eaten: .zero, later: .zero), nil, on: tomorrow).reading == .planned)
        #expect(summary(intake(1_240), nil, on: yesterday).reading == .eaten)
        for facts in [logged, ahead] { #expect(facts.fraction == nil) }
        #expect(summary(intake(1_240), targets(), on: tomorrow).reading == .left, "a target is measured against on any day")
    }

    /// Counted already, and said beside the rest on today alone: on a day to come it's all for later.
    @Test func foodForLaterIsTodaysToSay() {
        let day = intake(1_240, 95, later: 624, laterProtein: 45)
        let now = summary(day, targets())
        #expect(now.kcal == 336 && now.protein == 40 && now.planned == 624)
        #expect(summary(day, targets(), on: tomorrow).planned == nil)
        #expect(summary(intake(1_240, later: 0.5), targets()).planned == 1)
        #expect(summary(intake(1_240, later: 0.4), targets()).planned == nil)
        #expect(summary(intake(1_240, later: 0.4), nil).reading == .eaten)
    }

    @Test func aTargetOfNothingHasNoRuler() {
        let none = summary(intake(12, 3), targets(kcal: 0, protein: 0))
        #expect(none.kcal == 12 && none.reading == .over && none.protein == 3 && none.proteinOver)
        #expect(none.fraction == nil)
    }

    /// Today's hero and the Log tab's line are one rule: they never disagree about a day.
    @Test(arguments: [0, 0.4, 0.5, 599, 1_239.5, 2_199.6, 2_200, 2_200.4, 9_000])
    func theHeroAndTheLineAgree(kcal: Double) {
        for later in [0, 0.4, 0.5, 624] {
            for targets in [nil, targets(), targets(kcal: nil), targets(kcal: 0)] {
                let intake = intake(kcal, kcal / 12, later: later)
                let line = summary(intake, targets)
                let hero = TodayHeroFacts(targets: targets, intake: intake, showAllMacros: false)
                #expect(line.kcal == hero.calories && line.reading.rawValue == hero.reading.rawValue)
                #expect(line.planned == hero.planned && line.fraction == hero.fraction)
                if targets != nil { #expect(line.protein == hero.macros[0].grams && line.proteinOver == (hero.macros[0].reading == .over)) }
            }
        }
    }
}
