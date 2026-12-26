import FoodDatabase
import NutritionEngine

/// The person's own foods, their corrections of the catalogs' and the ones they starred, as one value: which food an id or a barcode is,
/// before a catalog is asked.
public struct OwnFoods: Sendable, Equatable {
    /// Newest first, as the store gives the records.
    public var foods: [Food]
    /// Under the catalog's ids; of two for one food, the newest.
    public var corrections: [String: Food]
    public var favorites: Set<String>

    /// From the records as the store gives them, newest first.
    public init(foods: [CustomFoodRecord] = [], corrections: [FoodCorrection] = [], favorites: [FavoriteRecord] = []) {
        self.foods = foods.map(\.food)
        self.corrections = Dictionary(corrections.map { ($0.food.id, $0.food) }, uniquingKeysWith: { first, _ in first })
        self.favorites = Set(favorites.map(\.foodID))
    }

    /// The food an id is of when it's the person's: a correction, else one of their own. Nil when it's a catalog's to say.
    public func food(_ id: String) -> Food? { corrections[id] ?? foods.first { $0.id == id } }

    /// One of the person's own by its barcode, in any of the forms a code is scanned in.
    public func food(barcode: String, symbology: Barcode.Symbology? = nil) -> Food? {
        let keys = Set(Barcode.keys(for: barcode, symbology: symbology) + [barcode])
        return foods.first { food in food.barcode.map { keys.contains($0) || Barcode.keys(for: $0).contains(where: keys.contains) } ?? false }
    }

    /// The person's numbers for a catalog food, when they corrected it; else the food as it is.
    public func corrected(_ food: Food) -> Food { corrections[food.id] ?? food }

    public func isCorrected(_ id: String) -> Bool { corrections[id] != nil }

    /// Whether an id is of a food the person made, which is changed in place where a catalog's gets a correction.
    public func isOwn(_ id: String) -> Bool { CustomFoodRecord.recordID(fromFoodID: id) != nil }

    /// The log as the suggestions read it: entries of a food corrected since carry the person's numbers, so a Log Again chip or "Same as
    /// yesterday" says what a tap logs. The analysis and the timeline keep the entries as logged.
    public func asSuggested(_ entries: [FoodEntry]) -> [FoodEntry] {
        corrections.isEmpty ? entries : entries.map { FoodEntries.withCorrection($0, from: corrections) }
    }
}
