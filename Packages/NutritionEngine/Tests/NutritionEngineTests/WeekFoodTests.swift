import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What the week's food calls for, and the numbers Today shows of it.
@Suite("This week's food")
struct WeekFoodTests {
    let days = (1...7).map { Day(year: 2026, month: 12, day: $0) }
    let today = Day(year: 2026, month: 12, day: 8)

    /// An analysis of a week with this food in it.
    func analysis(ultra: Double = 0.4, fermentedDays: Int = 1, days: Int = 7, _ readings: [NutrientReading]) -> MacroAnalysis {
        var analysis = PlanStartTests().analysis()
        let read = Array(self.days.prefix(days))
        analysis.quality = QualityReport(
            days: read, shares: [.whole: 1 - ultra, .ultraProcessed: ultra], coverage: 1, ultraSources: [], fermentedDays: fermentedDays,
            fermentedFoods: [])
        analysis.micros = MicroReport(days: read, readings: readings)
        return analysis
    }

    /// Calcium the shortest, then iron.
    func short() throws -> [NutrientReading] {
        try [NutrientFactsTests.reading("iron", .low, daily: 60), NutrientFactsTests.reading("calcium", .low, daily: 30)]
    }

    func eaten(_ name: String, id: String? = nil, fermented: Bool? = nil) -> FoodEntry {
        FoodEntry(
            date: today.at(hour: 8, minute: 0), name: name, foodID: id, amountLabel: "1",
            nutrients: Nutrients(kcal: 100, protein: 5, carbs: 10, fat: 3),
            fermented: fermented, source: .search, updatedAt: today.at(hour: 8, minute: 0))
    }

    func week(
        _ analysis: MacroAnalysis, todays: [FoodEntry] = [], fix: (nutrient: String, food: String)? = nil, away: Set<String> = []
    ) -> [String] {
        FoodAction.week(analysis, todays: todays, fix: fix, isHidden: away.contains).map(\.id)
    }

    @Test func ultraComesFirstThenTheNutrientThenFermented() throws {
        #expect(week(analysis(try short())) == ["quality.ultra", "calcium", "quality.fermented"])
        // At the limit, not over it; and two days a week, not under.
        #expect(week(analysis(ultra: 0.3, fermentedDays: 2, try short())) == ["calcium"])
        #expect(week(analysis(ultra: 0.1, fermentedDays: 7, [])).isEmpty)
        #expect(week(analysis(days: 2, try short())).isEmpty, "nothing from two days")
    }

    @Test func aNutrientPutAwayGivesTheNextOneItsPlace() throws {
        let analysis = analysis(try short())
        #expect(week(analysis, away: ["calcium"]) == ["quality.ultra", "iron", "quality.fermented"])
        #expect(week(analysis, away: ["calcium", "iron"]) == ["quality.ultra", "quality.fermented"])
        #expect(week(analysis, away: ["quality.ultra", "quality.fermented"]) == ["calcium"])
    }

    @Test func onceItsFoodIsLoggedTheNutrientIsDone() throws {
        let analysis = analysis(ultra: 0.1, fermentedDays: 7, try short())
        let tofu = (nutrient: "calcium", food: "usda:tofu")
        #expect(week(analysis, todays: [eaten("Tofu", id: "usda:tofu")], fix: tofu).isEmpty, "the next one waits for tomorrow's numbers")
        #expect(week(analysis, todays: [eaten("Milk", id: "usda:milk")], fix: tofu) == ["calcium"])
        #expect(week(analysis, todays: [eaten("Tofu", id: "usda:tofu")]) == ["calcium"], "no food was found for it")
        #expect(week(analysis, todays: [eaten("Tofu", id: "usda:tofu")], fix: tofu, away: ["calcium"]) == ["iron"], "it was calcium's food")
    }

    @Test func somethingFermentedTodayIsEnough() throws {
        let analysis = analysis(ultra: 0.1, [])
        #expect(week(analysis) == ["quality.fermented"])
        #expect(week(analysis, todays: [eaten("Kefir")]).isEmpty, "by its name")
        #expect(week(analysis, todays: [eaten("Labneh", fermented: true)]).isEmpty, "by what the food says")
        #expect(week(analysis, todays: [eaten("Kefir", fermented: false)]) == ["quality.fermented"])
    }

    @Test func whatIsUrgentIsUpNextsAlone() throws {
        let zinc = try NutrientFactsTests.reading("zinc", .high, daily: 50, supplemented: 45, upper: 40)
        let analysis = analysis(ultra: 0.1, fermentedDays: 7, try short() + [zinc])
        let list = FoodAction.week(analysis, todays: [], fix: nil, isHidden: { _ in false })
        #expect(list.map(\.id) == ["zinc"] && list.map(\.isUrgent) == [true], "past a safe limit is the most pressing")
        #expect(WeekFoodFacts(analysis, todays: [], fix: nil, isHidden: { _ in false })?.fix == nil)
        #expect(WeekFoodFacts(analysis, todays: [], fix: nil, isHidden: { $0 == "zinc" })?.fix?.id == "calcium")
        let sodium = try NutrientFactsTests.reading("sodium", .high, measured: 150)
        #expect(!FoodAction.nutrient(sodium).isUrgent && !FoodAction.quality(.ultra).isUrgent)
    }

    /// On the iPhone too, the food is looked for the shortest nutrient whether or not it's put away. The one in its place has none to
    /// log, and isn't done for the day whatever is eaten, until the first is no longer the shortest. The owner has this one to look at.
    @Test func theFoodIsForTheShortestEvenPutAway() throws {
        let analysis = analysis(ultra: 0.1, fermentedDays: 7, try short())
        #expect(analysis.micros.shortest?.id == "calcium")
        #expect(week(analysis, fix: ("calcium", "usda:tofu"), away: ["calcium"]) == ["iron"])
        let lentils = eaten("Lentils", id: "usda:lentils")
        #expect(week(analysis, todays: [lentils], fix: ("calcium", "usda:tofu"), away: ["calcium"]) == ["iron"])
        // Calcium back, it's calcium's place again.
        #expect(week(analysis, fix: ("calcium", "usda:tofu")) == ["calcium"])
    }

    @Test func theNumbersWaitForThreeDaysAndAFixDoesnt() throws {
        let fiber = try NutrientFactsTests.reading("fiber", .low, daily: 20, target: 38)
        func facts(_ analysis: MacroAnalysis) -> WeekFoodFacts? { WeekFoodFacts(analysis, todays: [], fix: nil, isHidden: { _ in false }) }
        let numbers = try #require(facts(analysis(ultra: 0.22, fermentedDays: 3, [fiber]))?.numbers)
        #expect(numbers.days == 7 && numbers.ultra == 0.22 && numbers.ultraStatus == .fair)
        #expect(numbers.fermentedDays == 3 && numbers.fermentedStatus == .fair && numbers.fermentedShare == 3.0 / 7)
        #expect(numbers.fiber == .init(reading: fiber, amount: 20, target: 38))
        #expect(facts(analysis(days: 2, [fiber])) == nil, "nothing to show, and so no card")

        var unknown = analysis(ultra: 0.4, fermentedDays: 7, [try NutrientFactsTests.reading("fiber", .unknown)])
        unknown.quality.coverage = 0.4
        let partly = try #require(facts(unknown))
        #expect(partly.numbers?.ultra == nil && partly.numbers?.fiber == nil && partly.fix == nil)
    }

    @Test func whatPutsEachAway() throws {
        #expect(FoodAction.quality(.ultra).hideKey == "quality.ultra" && FoodAction.quality(.fermented).hideKey == "quality.fermented")
        #expect(FoodAction.nutrient(try NutrientFactsTests.reading("calcium", .low)).hideKey == "calcium")
    }

    @Test func threeDaysAndNoLonger() {
        // Over the end of summer time in New York, where three days are 73 hours: it's 72, as ever.
        let now = Date(timeIntervalSince1970: 1_793_455_200)
        let until = PutAway.until(now: now)
        #expect(until.timeIntervalSince(now) == 72 * 3_600)
        #expect(PutAway.isHidden(until: until, now: now) && PutAway.isHidden(until: until, now: until.addingTimeInterval(-1)))
        #expect(!PutAway.isHidden(until: until, now: until) && !PutAway.isHidden(until: nil, now: now))
    }

    @Test func aClockSetBackKeepsItAwayUntilThatMoment() {
        let now = Date(timeIntervalSince1970: 1_793_455_200)
        let until = PutAway.until(now: now)
        #expect(PutAway.isHidden(until: until, now: now.addingTimeInterval(-86_400)), "four days by the clock, for one set back a day")
        #expect(!PutAway.isHidden(until: until, now: until))
    }
}
