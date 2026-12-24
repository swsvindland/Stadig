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

    /// A made-up food with no portions: 100 kcal in 100 g, 100 ml or a serving.
    static func plain(_ name: String, basis: FoodBasis = .g, kcal: Double = 100, portions: [Portion] = []) -> Food {
        Food(
            id: "own:\(name)", name: name, basis: basis, nutrients: Nutrients(kcal: kcal, protein: 10, carbs: 5, fat: 2), portions: portions,
            source: .custom)
    }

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

/// A calendar somewhere else, so a rule that reads the device's own is caught.
func calendar(in zone: String) throws -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: zone))
    return calendar
}

/// Answers as the catalogs give them, best first, no two at the same score.
func found(_ foods: Food...) -> [FoodMatch] {
    foods.enumerated().map { FoodMatch(food: $0.element, score: 10 - Double($0.offset), personal: false) }
}
