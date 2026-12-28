import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore

/// What a barcode turned out to be.
public enum BarcodeMeaning: Hashable, Sendable {
    /// One of the person's own supplements, from their stack.
    case supplement(Supplement)
    /// A bottle from the label catalog, which is no supplement of theirs until it's made one.
    case label(SupplementFacts)
    case food(Food)
    /// Nothing knows it.
    case unknown
}

/// Who a barcode is asked of, and in what order: the person's own things before any catalog's.
public struct BarcodeLookup: Sendable {
    public var own: OwnFoods
    public var stack: [Supplement]
    public var foods: FoodCatalog
    public var labels: SupplementCatalog?

    public init(own: OwnFoods, stack: [Supplement], foods: FoodCatalog, labels: SupplementCatalog?) {
        self.own = own
        self.stack = stack
        self.foods = foods
        self.labels = labels
    }

    /// Scanning a package, a supplement in the stack comes first, then a label that's better taken as a supplement than logged as a food, then
    /// the food. Scanning a bottle, it's a supplement or nothing.
    public func meaning(_ digits: String, symbology: Barcode.Symbology? = nil, for kind: PackageScan.Kind) -> BarcodeMeaning {
        if let supplement = supplement(barcode: digits, symbology: symbology) { return .supplement(supplement) }
        let food = kind == .food ? food(barcode: digits, symbology: symbology) : nil
        if let facts = labels?.supplement(barcode: digits, symbology: symbology), Self.isSupplement(facts, food: food) {
            return .label(facts)
        }
        return food.map(BarcodeMeaning.food) ?? .unknown
    }

    /// A supplement in the stack, by any of its barcode's forms.
    public func supplement(barcode: String, symbology: Barcode.Symbology? = nil) -> Supplement? {
        let keys = Set(Barcode.keys(for: barcode, symbology: symbology))
        return stack.first { $0.facts.barcode.map(keys.contains) ?? false }
    }

    /// The person's own food, else the catalog's with the person's numbers.
    public func food(barcode: String, symbology: Barcode.Symbology? = nil) -> Food? {
        own.food(barcode: barcode, symbology: symbology) ?? foods.food(barcode: barcode, symbology: symbology).map(own.corrected)
    }

    /// Whether a scanned label is better taken as a supplement than logged as a food. Packaged foods sold as supplements (protein powders,
    /// meal replacements) are foods when the food catalog knows them too.
    public static func isSupplement(_ facts: SupplementFacts, food: Food?) -> Bool {
        food == nil || (facts.nutrients?.kcal ?? 0) < 50
    }
}
