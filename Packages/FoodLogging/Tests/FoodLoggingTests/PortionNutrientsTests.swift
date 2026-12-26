import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

/// The vitamins and minerals a portion adds to the day.
@Suite("A portion's vitamins and minerals")
struct PortionNutrientsTests {
    /// 200 g of a food that lists fibre, potassium, sodium and saturated fat, for a man of 35 on 2,500 kcal.
    func portion(_ food: Food, sex: BiologicalSex? = .male, kcal: Double = 2_500) throws -> PortionNutrients {
        PortionNutrients(food, count: 200, unit: try Foods.unit("g", of: food), sex: sex, age: 35, kcal: kcal)
    }

    let beans = Food(
        id: "own:beans", name: "Beans", basis: .g,
        nutrients: Nutrients(kcal: 120, protein: 8, carbs: 20, fat: 1, fiber: 7, sugar: 2, saturatedFat: 0.5, sodium: 90),
        extras: ["potassium": 340, "lutein": 1],
        source: .custom)

    @Test func aPortionsShareOfTheDay() throws {
        let beans = try portion(beans)
        #expect(
            beans.rows.map(\.info.key) == ["fiber", "potassium", "sodium", "saturatedFat"], "in the order they're followed, and none it doesn't list")
        #expect(beans.rows.map(\.value) == [14, 680, 180, 1])
        #expect(beans.rows.first?.share == 14.0 / 35, "of 14 g per 1,000 kcal")
        #expect(beans.sugar == 4)
        #expect(try portion(self.beans, kcal: 0).rows.first?.share == 0, "a target of nothing gives no share of it")
        #expect(try portion(self.beans, sex: nil).rows.map(\.share) == [nil, nil, nil, nil], "nobody's targets")
    }

    @Test func aFoodThatListsNone() throws {
        let plain = try portion(Foods.plain("Rice"))
        #expect(plain.rows.isEmpty && plain.sugar == nil)
    }

    @Test func theDaysCalories() {
        let today = Day(year: 2026, month: 12, day: 8)
        let since = today.adding(days: -30)
        let profile = SharedProfile(goals: [.leaner], sex: .male, birthYear: 1991, heightCm: 180, createdBy: .macroTrack, updatedAt: since.date())
        var analysis = MacroAnalyst.analyse(
            MacroState(profile: profile, settings: MacroSettings(assessmentStart: since), today: today, now: today.at(hour: 12, minute: 0)))
        analysis.targets.kcal = 1_850
        analysis.maintenance.kcal = 2_600
        #expect(PortionNutrients.kcal(analysis) == 1_850)
        // Ill or away, there's no target.
        analysis.targets.kcal = nil
        #expect(PortionNutrients.kcal(analysis) == 2_600)
        #expect(PortionNutrients.kcal(nil) == 2_000)
    }
}
