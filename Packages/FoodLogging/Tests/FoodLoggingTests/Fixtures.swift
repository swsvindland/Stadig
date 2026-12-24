import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

/// Thursday, March 26, 2026, 12:00 UTC.
let noon = Date(timeIntervalSince1970: 1_774_526_400)

/// Foods as the catalogs have them, with their numbers written out so a rebuilt catalog can't move a test.
enum Foods {
    static let banana = Food(
        id: "usda:173944", name: "Bananas, raw", basis: .g, nutrients: Nutrients(kcal: 89, protein: 1.09, carbs: 22.84, fat: 0.33),
        extras: ["potassium": 358],
        portions: [Portion(label: "1 medium (7\" to 7-7/8\" long)", amount: 118), Portion(label: "1 cup, mashed", amount: 225)],
        source: .usda, processing: .whole)
    static let latte = Food(
        id: "off:latte", name: "Caffe latte", brand: "Corner Cafe", basis: .ml, nutrients: Nutrients(kcal: 50, protein: 3, carbs: 5, fat: 2),
        extras: ["calcium": 120], portions: [Portion(label: "1 cup", amount: 240)], source: .off)
    static let oil = Food(
        id: "off:oil", name: "Olive oil", basis: .ml, nutrients: Nutrients(kcal: 800, protein: 0, carbs: 0, fat: 91), source: .off)

    /// Bananas at `kcal` per 100 g, as the person corrected them.
    static func banana(kcal: Double) throws -> Food {
        try #require(banana.correcting(kcal: kcal, protein: 1, carbs: 22, fat: 0.3, count: 100, unit: unit("g", of: banana)))
    }

    static func unit(_ id: String, of food: Food) throws -> PortionUnit {
        try #require(FoodUnits.units(for: food).first { $0.id == id }, "\(food.name) has no \(id)")
    }
}

extension Nutrients {
    /// Within a rounding error of `kcal`.
    func isAbout(kcal: Double) -> Bool { abs(self.kcal - kcal) < 0.01 }
}
