import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

/// The foods a person eats, by how often and how lately, with the portion they last had.
@Suite("A person's foods")
struct PersonalFoodsTests {
    func food(_ id: String, kcal: Double = 100) -> Food {
        Food(id: id, name: id, basis: .g, nutrients: Nutrients(kcal: kcal, protein: 5, carbs: 10, fat: 2), source: .usda)
    }

    func eaten(_ id: String?, daysAgo: Double, grams: Double = 100) -> FoodEntry {
        FoodEntry(
            date: noon.addingTimeInterval(-daysAgo * 86_400), name: id ?? "Quick add", foodID: id, amountLabel: "\(grams) g", grams: grams,
            unitID: "g",
            count: grams, nutrients: Nutrients(kcal: 100, protein: 5, carbs: 10, fat: 2), source: .search, updatedAt: noon)
    }

    /// Ranked over a catalog that has every food asked for but "gone".
    func ranked(
        _ entries: [FoodEntry], favorites: Set<String> = [], own: [Food] = [], corrections: [String: Food] = [:], known: [String: Food] = [:]
    ) throws -> PersonalFoods {
        try #require(
            PersonalFoods.ranked(
                entries, favorites: favorites, own: own, corrections: corrections, known: known, now: noon, food: { $0 == "gone" ? nil : food($0) }))
    }

    @Test func aFoodEatenLatelyRanksOverOneEatenOften() throws {
        // Three coffees two months ago are a quarter each.
        let personal = try ranked([
            eaten("coffee", daysAgo: 60), eaten("coffee", daysAgo: 60), eaten("coffee", daysAgo: 60), eaten("eggs", daysAgo: 0),
            eaten(nil, daysAgo: 0),
        ])
        #expect(personal.foods.map(\.food.id) == ["eggs", "coffee"])
        #expect(personal.foods.map(\.score) == [1, 0.75])
        #expect(personal.foods.allSatisfy { !$0.favorite })
        // Eaten later today counts as now does.
        #expect(try ranked([eaten("eggs", daysAgo: -0.5)]).foods.first?.score == 1)
    }

    /// Foods logged in one go score the same, and so does everything not logged yet: by name, then by id, so a search has them in one
    /// order at every launch.
    @Test func foodsLevelOnTheirScoreGoByName() throws {
        // The ids run against the names, and the last ten foods share one.
        let names = (0..<20).map { String(format: "Dish %02d", min($0, 10)) }
        func level(_ n: Int) -> String { n < 10 ? "id \(40 - n)" : "id \(50 + n)" }
        let together = (0..<20).map { n in
            var entry = eaten(level(n), daysAgo: 1)
            entry.name = names[n]
            return entry
        }
        #expect(try ranked(together.reversed()).foods.map(\.food.id) == (0..<20).map(level))
        // A favorite's name is the catalog's, and it's among the first four hundred by it.
        func dish(_ id: String) -> Food {
            var dish = food(id)
            dish.name = "Dish \(999 - (Int(id.dropFirst(5)) ?? 0))"
            return dish
        }
        let favorites = Set((0..<450).map { "dish \($0)" })
        for known in [[:], Dictionary(uniqueKeysWithValues: favorites.map { ($0, dish($0)) })] {
            let personal = try #require(
                PersonalFoods.ranked([], favorites: favorites, own: [], corrections: [:], known: known, now: noon, food: dish))
            #expect(personal.foods.map(\.food.name) == (550...949).map { "Dish \($0)" })
        }
    }

    /// By the name that's shown: one corrected since keeps its old name in the log.
    @Test func aCorrectedFoodGoesByItsNewName() throws {
        let entries = [eaten("Zander", daysAgo: 1), eaten("Melon", daysAgo: 1)]
        #expect(try ranked(entries).foods.map(\.food.name) == ["Melon", "Zander"])
        var corrected = food("Zander")
        corrected.name = "Aubergine"
        for known in [[:], ["Melon": food("Melon")]] {
            #expect(try ranked(entries, corrections: ["Zander": corrected], known: known).foods.map(\.food.name) == ["Aubergine", "Melon"])
        }
    }

    @Test func theLastPortionIsTheLatestEaten() throws {
        let personal = try ranked([eaten("eggs", daysAgo: 3, grams: 50), eaten("eggs", daysAgo: 1, grams: 120), eaten("eggs", daysAgo: 2, grams: 80)])
        let eggs = try #require(personal.foods.first)
        #expect(eggs.lastCount == 120 && eggs.lastUnitID == "g" && eggs.lastAmount == 120)
        #expect(eggs.lastLogged == noon.addingTimeInterval(-86_400))
        let portion = PersonalFoods.portion(of: food("eggs"), in: personal.foods)
        #expect(portion.unit.id == "g" && portion.count == 120)
        // One they've never had is offered at its own.
        let banana = PersonalFoods.portion(of: Foods.banana, in: personal.foods)
        let usual = FoodUnits.suggested(for: Foods.banana)
        #expect(banana.unit == usual.unit && banana.count == usual.count)
    }

    @Test func aFavoriteCountsForTwoMore() throws {
        let personal = try ranked([eaten("eggs", daysAgo: 0), eaten("coffee", daysAgo: 30)], favorites: ["coffee", "kefir", "gone"])
        let scores = Dictionary(uniqueKeysWithValues: personal.foods.map { ($0.food.id, $0.score) })
        #expect(scores == ["eggs": 1, "coffee": 2.5, "kefir": 2], "one the catalog no longer has isn't there")
        #expect(Set(personal.foods.filter(\.favorite).map(\.food.id)) == ["coffee", "kefir"])
        #expect(personal.foods.first { $0.food.id == "kefir" }?.lastLogged == nil)
    }

    @Test func theirOwnFoodsAndCorrectionsCountBeforeTheyreLogged() throws {
        let granola = food("custom:granola", kcal: 450)
        let corrected = food("oats", kcal: 380)
        let personal = try ranked([eaten("eggs", daysAgo: 0)], own: [granola], corrections: ["oats": corrected])
        #expect(personal.foods.first?.food.id == "eggs")
        #expect(Set(personal.foods.map(\.food)) == [food("eggs"), granola, corrected], "at the person's numbers, not the catalog's")
        // What's read is kept for the next time, but never a correction: taken away, it gives the catalog's back.
        #expect(personal.read == ["eggs": food("eggs"), granola.id: granola])
    }

    @Test func aKnownFoodIsntLookedUpAgain() throws {
        var asked: [String] = []
        let known = food("eggs", kcal: 155)
        let personal = PersonalFoods.ranked(
            [eaten("eggs", daysAgo: 0), eaten("coffee", daysAgo: 1)], favorites: [], own: [], corrections: [:], known: ["eggs": known], now: noon,
            food: { id in
                asked.append(id)
                return food(id)
            })
        #expect(asked == ["coffee"])
        #expect(personal?.foods.first?.food == known)
        #expect(personal?.read == ["eggs": known, "coffee": food("coffee")])
    }

    @Test func noMoreThanTheLimit() throws {
        let entries = (0..<450).map { eaten("food \($0)", daysAgo: Double($0) / 10) }
        let personal = try ranked(entries.reversed())
        #expect(PersonalFoods.limit == 400)
        #expect(personal.foods.map(\.food.id) == (0..<400).map { "food \($0)" }, "the ones eaten latest")
        #expect(personal.read.count == 400)
    }

    @Test func aCancelledRankingIsNil() {
        let entries = [eaten("eggs", daysAgo: 0), eaten("coffee", daysAgo: 1)]
        func ranked(cancelledAfter checks: Int) -> PersonalFoods? {
            var left = checks
            return PersonalFoods.ranked(
                entries, favorites: [], own: [], corrections: [:], known: [:], now: noon, food: { food($0) },
                isCancelled: {
                    left -= 1
                    return left < 0
                })
        }
        #expect(ranked(cancelledAfter: 0) == nil, "while the entries are read")
        #expect(ranked(cancelledAfter: 3) == nil, "while the foods are looked up")
        #expect(ranked(cancelledAfter: 4)?.foods.count == 2)
        var asked = 0
        let favorite = PersonalFoods.ranked(
            [], favorites: ["kefir"], own: [], corrections: [:], known: [:], now: noon,
            food: {
                asked += 1
                return food($0)
            }, isCancelled: { true })
        #expect(favorite == nil && asked == 0, "before a favorite is looked up")
    }
}
