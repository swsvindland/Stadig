import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// What Today's "This week's food" calls for, as the app asks NutritionEngine (`WeekFoodTests`): with today's log, the food it found
/// for the shortest nutrient, and what "Not now" put away.
@MainActor
struct WeekFoodAppTests {
    let today = Day(year: 2026, month: 12, day: 16)

    /// Someone whose week had little fibre in it, analysed on `today`.
    func shortOfFiber() throws -> (AppModel, MacroAnalysis) {
        let environment = TestEnvironment()
        environment.seedSteadyEater(since: today.adding(days: -28), today: today)
        for entry in environment.store.all(FoodEntry.self) {
            var entry = entry
            entry.nutrients.fiber = 9
            entry.processing = .whole
            environment.store.save(entry)
        }
        let model = environment.model(on: today)
        return (model, try #require(model.analysis))
    }

    func week(_ analysis: MacroAnalysis, _ model: AppModel) -> [String] {
        FoodAction.week(
            analysis, todays: model.entries(on: model.today), fix: model.microFix.map { ($0.nutrient.key, $0.food.id) },
            isHidden: { model.isNutrientHidden($0) }
        ).map(\.id)
    }

    @Test("Ultra-processed food first, then the most pressing nutrient, then something fermented, each until it's put away")
    func order() throws {
        var (model, analysis) = try shortOfFiber()
        #expect(week(analysis, model) == ["fiber", "quality.fermented"])
        #expect(model.weekFood?.fix?.id == "fiber", "the first of them is Today's")
        analysis.quality.shares = [.whole: 0.6, .ultraProcessed: 0.4]
        #expect(week(analysis, model) == ["quality.ultra", "fiber", "quality.fermented"])
        model.hideNutrient("quality.ultra")
        #expect(week(analysis, model) == ["fiber", "quality.fermented"])
        #expect(model.weekFood?.fix?.id == "fiber")
        model.hideNutrient("fiber")
        #expect(week(analysis, model) == ["quality.fermented"])
        #expect(model.weekFood?.fix?.id == "quality.fermented", "Today goes on to the next")
        model.hideNutrient("quality.fermented")
        #expect(week(analysis, model).isEmpty)
        #expect(model.weekFood != nil && model.weekFood?.fix == nil, "Today keeps its numbers")
    }

    @Test("Once today has the food found for the nutrient, it's done, and so are fermented foods once today has one")
    func done() async throws {
        let (model, analysis) = try shortOfFiber()
        #expect(await waitUntil { model.microFix != nil })
        let fix = try #require(model.microFix)
        #expect(fix.nutrient.key == "fiber" && !fix.yours)
        #expect(week(analysis, model).first == "fiber" && model.weekFood?.fix?.id == "fiber")
        let morning = today.at(hour: 8, minute: 0)
        model.log([model.entry(for: fix.food, count: fix.count, unit: fix.unit, source: .search, date: morning)])
        #expect(week(analysis, model) == ["quality.fermented"])
        #expect(model.weekFood?.fix?.id == "quality.fermented", "nor does Today go on saying it's low")
        let kefir = FoodEntry(
            date: morning, name: "Kefir", amountLabel: "1 cup", nutrients: Nutrients(kcal: 150, protein: 8, carbs: 11, fat: 8), source: .search,
            updatedAt: morning)
        model.log([kefir])
        #expect(week(analysis, model).isEmpty)
        #expect(model.weekFood != nil && model.weekFood?.fix == nil)
    }

    @Test("Not now lasts three days")
    func putAway() throws {
        let (model, _) = try shortOfFiber()
        let now = today.at(hour: 9, minute: 0)
        #expect(!model.isNutrientHidden("fiber", now: now))
        model.hideNutrient("fiber", now: now)
        #expect(model.isNutrientHidden("fiber", now: now.addingTimeInterval(3 * 86_400 - 1)))
        #expect(!model.isNutrientHidden("fiber", now: now.addingTimeInterval(3 * 86_400)))
    }
}
