import Foundation
import SystemCore
import Testing

@testable import MealPlanner

/// How much of something to buy, and how far the shopping is.
@Suite("Shopping")
struct ShoppingTests {
    func item(
        _ grams: Double, liquid: Bool = false, count: Int? = nil, unit: String? = nil, size: String? = nil, pantry: Bool = false, uses: [String] = [],
        id: String = "a"
    ) -> GroceryItem {
        GroceryItem(
            id: id, name: "Something", aisle: .produce, grams: grams, count: count, unit: unit, size: size, liquid: liquid, pantry: pantry, uses: uses
        )
    }

    /// To a tenth, which is as far as it's said.
    func amount(_ grams: Double, liquid: Bool = false, _ unit: WeightUnit) -> String {
        let amount = ShopAmount(grams: grams, liquid: liquid, unit: unit)
        return "\((amount.value * 10).rounded(.toNearestOrEven) / 10) \(amount.unit.rawValue)"
    }

    @Test func amountsAreSaidAsBefore() {
        let dry: [(Double, String, String)] = [
            (10, "10.0 g", "0.0 oz"), (250, "250.0 g", "9.0 oz"), (450, "450.0 g", "16.0 oz"), (453.5, "453.0 g", "16.0 oz"),
            (454, "454.0 g", "1.0 lb"), (500, "500.0 g", "1.1 lb"), (999.9, "999.0 g", "2.2 lb"), (1_000, "1.0 kg", "2.2 lb"),
            (1_250, "1.2 kg", "2.8 lb"), (1_350, "1.4 kg", "3.0 lb"), (12_000, "12.0 kg", "26.5 lb"), (0, "0.0 g", "0.0 oz"),
        ]
        for (grams, metric, imperial) in dry {
            #expect(amount(grams, .kg) == metric, "\(grams) g")
            #expect(amount(grams, .lb) == imperial, "\(grams) g")
        }
        let liquid: [(Double, String, String)] = [
            (50, "50.0 ml", "0.0 cups"), (100, "100.0 ml", "0.5 cups"), (240, "240.0 ml", "1.0 cups"), (300, "300.0 ml", "1.5 cups"),
            (850, "850.0 ml", "3.5 cups"), (999.9, "999.0 ml", "4.0 cups"), (1_000, "1.0 l", "4.0 cups"), (1_500, "1.5 l", "6.5 cups"),
        ]
        for (grams, metric, imperial) in liquid {
            #expect(amount(grams, liquid: true, .kg) == metric, "\(grams) ml")
            #expect(amount(grams, liquid: true, .lb) == imperial, "\(grams) ml")
        }
    }

    @Test func somethingSoldWholeIsCounted() {
        let kilos = ShopAmount(grams: 1_200, liquid: false, unit: .kg)
        #expect(item(1_200).amount(in: .kg) == .loose(kilos))
        #expect(item(1_200, count: 4, unit: "heads").amount(in: .kg) == .whole(count: 4, name: "heads", kilos))
        #expect(
            item(1_200, count: 4, unit: "heads").amount(in: .lb)
                == .whole(count: 4, name: "heads", ShopAmount(grams: 1_200, liquid: false, unit: .lb)))
        #expect(item(1_000, count: 2, unit: "tubs", size: "500 g").amount(in: .lb) == .packs(count: 2, name: "tubs", size: "500 g"))
        #expect(item(300, liquid: true, count: 3).amount(in: .kg) == .loose(ShopAmount(grams: 300, liquid: true, unit: .kg)), "a count of nothing")
        // A spice is only checked for.
        #expect(item(0, pantry: true).amount(in: .kg) == nil && item(0, count: 1, unit: "jar", size: "40 g").amount(in: .kg) == nil)
    }

    @Test func theCupboardIsntCounted() {
        let items = [item(100, id: "a"), item(100, id: "b"), item(100, pantry: true, id: "oil"), item(0, pantry: true, id: "spice:Cumin")]
        func counts(_ checked: Set<String>) -> [Int] {
            let counts = GroceryCounts(items: items, checked: checked)
            return [counts.toBuy, counts.left]
        }
        #expect(counts([]) == [2, 2])
        #expect(counts(["oil", "spice:Cumin"]) == [2, 2], "ticked at home, not bought")
        #expect(counts(["a", "oil"]) == [2, 1] && counts(["a", "b"]) == [2, 0])
        // One ticked for a dish that's since been swapped.
        #expect(counts(["gone"]) == [2, 2])
        #expect(GroceryCounts(items: [], checked: ["a"]) == GroceryCounts(items: [items[2]], checked: []))
    }

    @Test func aRowSaysWhatItsForWhileThatsShort() {
        #expect([[], ["A"], ["A", "B"], ["A", "B", "C"]].map { item(1, uses: $0).saysWhatFor } == [false, true, true, false])
    }
}
