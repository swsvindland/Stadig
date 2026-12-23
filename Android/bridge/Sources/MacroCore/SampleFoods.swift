import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore

/// The sample eater's food out of the catalog: for each of its queries the first food found, searched for once, since the same
/// dozen are eaten for weeks. How a catalog food becomes an entry is written here as the iOS app has it (`SampleData`), until
/// the loggers come to Android and the two share it.
struct SampleFoods {
    let catalog: FoodCatalog
    /// The entries' days are in it.
    let zone: TimeZone

    private var found: [String: Food?] = [:]

    init(catalog: FoodCatalog, zone: TimeZone) {
        self.catalog = catalog
        self.zone = zone
    }

    /// So many grams of what `query` finds, or nil when it finds nothing.
    mutating func entry(_ query: String, grams: Double, at date: Date) -> FoodEntry? {
        let food = found[query] ?? catalog.search(query, limit: 1).first?.food
        found[query] = .some(food)
        guard let food else { return nil }
        let unit = PortionUnit(id: "g", label: "g", kind: .mass, amount: 1)
        return FoodEntry(
            date: date, day: Day(date, timeZone: zone), name: food.name, brand: food.brand, foodID: food.id,
            amountLabel: FoodUnits.label(count: grams.rounded(), unit: unit), grams: grams, nutrients: food.nutrients(for: grams),
            micros: food.extras(for: grams), processing: food.processing, fermented: food.fermented, source: .search, updatedAt: date)
    }
}
