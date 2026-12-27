import Foundation
import MealPlanner
import Testing

/// The words of MealPlanner's types, in a stored week, as the apps have stored them so far. A record with a word an app doesn't know isn't read at
/// all, so a case renamed while tidying up would take away everything stored with it. A renamed case keeps its old word: `case new = "old"`.
@Suite("Stored words")
struct StoredWordsTests {
    @Test func everyWordStoredIsStillRead() {
        let changes: [[String]] = [
            changed(MealSlot.self, "breakfast lunch snack dinner"),
            changed(PlanPreferences.Diet.self, "everything pescatarian vegetarian"),
            lost(PlannedMeal.Storage.self, "fridge freezer onTheDay"),
            lost(PlannedRecipe.Kind.self, "bowl template"),
        ]
        #expect(changes.flatMap(\.self) == [])
    }

    /// What somebody leaves out is stored as one of these words or as a building block's id. With one renamed, a food they can't have would
    /// be back in the next week they plan. What they want, and the parts of a planned dish, are ids too.
    @Test func everyFoodLeftOutOrWantedIsStillKnown() {
        let words: Set = [
            "meat", "red meat", "beef", "poultry", "pork", "fish", "seafood", "shellfish", "dairy", "lactose", "milk", "cheese", "eggs", "egg",
            "gluten", "wheat", "nuts", "nut", "tree nuts", "peanuts", "peanut", "soy",
        ]
        #expect(Set(FoodTags.named.filter { !$0.tags.isEmpty }.map(\.word)) == words)
        #expect(
            Set(Library.ingredients.map(\.id)) == [
                "chicken-breast", "chicken-thigh", "turkey", "beef", "pork", "salmon", "cod", "shrimp", "tofu", "lentils", "chickpeas",
                "black-beans", "rice-white", "rice-brown", "quinoa", "pasta", "potato", "sweet-potato", "broccoli", "green-beans", "carrots",
                "peppers", "zucchini", "cauliflower", "brussels", "spinach", "onion", "tomatoes", "olive-oil", "soy-sauce", "honey", "flour",
                "sesame", "peanut-butter", "canned-tomatoes", "lime", "lemon", "feta", "parmesan", "kimchi", "greek-yogurt", "yogurt", "kefir",
                "cottage-cheese", "milk", "eggs", "boiled-eggs", "oats", "chia", "blueberries", "banana", "apple", "orange", "pineapple",
                "almonds",
            ])
        #expect(
            Set(Library.profiles.map(\.id)) == ["teriyaki", "tex-mex", "mediterranean", "curry", "italian", "peanut", "japanese-curry"])
        #expect(
            Set(Library.templates.map(\.id)) == [
                "overnight-oats", "egg-muffins", "yogurt-bowl", "kefir-banana", "yogurt-berries", "cottage-pineapple", "eggs-orange", "apple-almonds",
            ])
    }

    /// What's wrong with `words`, each as an app has stored it: one that isn't read any more, or is written differently.
    private func lost<T: Codable>(_ type: T.Type, _ words: String) -> [String] {
        words.split(separator: " ").filter { word in
            let json = "[\(Int(word) == nil ? "\"\(word)\"" : String(word))]"
            let read = try? JSONDecoder().decode([T].self, from: Data(json.utf8))
            return read.flatMap { try? JSONEncoder().encode($0) }.map { String(decoding: $0, as: UTF8.self) } != json
        }.map { "\(type) \($0)" }
    }

    /// And one that's new, so that it's listed here before anything is stored with it.
    private func changed<T: Codable & CaseIterable & RawRepresentable>(_ type: T.Type, _ words: String) -> [String] {
        let listed = Set(words.split(separator: " ").map(String.init))
        return lost(type, words) + T.allCases.map { "\($0.rawValue)" }.filter { !listed.contains($0) }.map { "\(type) \($0) isn't listed" }
    }
}
