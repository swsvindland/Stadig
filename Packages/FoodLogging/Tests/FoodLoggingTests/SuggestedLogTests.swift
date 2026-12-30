import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore
import Testing

@testable import FoodLogging

/// The log at the person's numbers, held to the plain way of making it, an entry at a time, whatever is kept or shared to make it quicker.
struct SuggestedLogTests {
    /// The plain way, as it was before anything was worked out once for more than one entry.
    private func plainly(_ entry: FoodEntry, _ corrections: [String: Food]) -> FoodEntry {
        guard let id = entry.foodID, let food = corrections[id], entry.grams != nil || entry.count != nil else { return entry }
        let amount = FoodUnits.logged(for: food, unitID: entry.unitID, count: entry.count, amount: entry.grams)
        var fresh = FoodEntries.entry(
            for: food, count: amount.count, unit: amount.unit, source: entry.source, confidence: entry.confidence, date: entry.date)
        guard fresh.nutrients != entry.nutrients || fresh.name != entry.name || fresh.brand != entry.brand else { return entry }
        fresh.id = entry.id
        fresh.day = entry.day
        fresh.updatedAt = entry.updatedAt
        fresh.loggedAt = entry.loggedAt
        return fresh
    }

    /// Foods as a catalog has them, each with what the person can have made of it: the portion it was logged in gone, a food by the serving
    /// that was by the gram, one at no calories, and one with only another name.
    private static func foods() throws -> [(catalogs: Food, theirs: [Food])] {
        func changed(_ food: Food, _ change: (inout Food) -> Void) -> Food {
            var food = food
            change(&food)
            return food
        }
        return [
            (
                Foods.banana,
                [
                    try Foods.banana(kcal: 120), changed(try Foods.banana(kcal: 120)) { $0.portions = [] },
                    changed(Foods.banana) { $0.basis = .serving }, changed(Foods.banana) { $0.nutrients = .zero },
                    changed(Foods.banana) { $0.name = "Bananas" },
                ]
            ),
            (
                Foods.latte,
                [changed(Foods.latte) { $0.nutrients.kcal = 90 }, changed(Foods.latte) { $0.portions = [Portion(label: "1 cup", amount: 355)] }]
            ),
            (Foods.oil, [changed(Foods.oil) { $0.brand = "Corner Kitchen" }]),
        ]
    }

    /// One made-up entry: any food in any of its units, or in one it hasn't got, at an amount that can be none or not known.
    private static func entry(_ random: inout SampleRandom, _ foods: [(catalogs: Food, theirs: [Food])]) throws -> FoodEntry {
        let food = try #require(foods.randomElement(using: &random)).catalogs
        let unit = try #require(FoodUnits.units(for: food).randomElement(using: &random))
        let count = try #require([0.5, 1, 1, 2, 40, 150].randomElement(using: &random))
        var entry = FoodEntries.entry(
            for: food, count: count, unit: unit, source: [.search, .copied, .photo].randomElement(using: &random) ?? .search,
            confidence: [nil, nil, 0.4, 0.8].randomElement(using: &random) ?? nil,
            date: noon.addingTimeInterval(Double(Int.random(in: 0..<100_000, using: &random)) * 60))
        entry.updatedAt = entry.date.addingTimeInterval(30)
        switch Int.random(in: 0..<12, using: &random) {
        case 0: (entry.grams, entry.count, entry.unitID) = (nil, nil, nil)
        case 1: entry.grams = nil
        case 2: (entry.count, entry.unitID) = (nil, nil)
        case 3: (entry.grams, entry.count) = (0, 0)
        case 4: entry.unitID = "a unit it never had"
        case 5: entry.foodID = nil
        case 6: entry.foodID = "usda:another"
        // What isn't read of it, which is its own.
        case 7: (entry.name, entry.amountLabel, entry.loggedAt) = ("Toast", "a bit", entry.date)
        case 8: (entry.micros, entry.fluid, entry.nutrients) = (["iron": 3], 12, Nutrients(kcal: 7, protein: 0, carbs: 0, fat: 0))
        default: break
        }
        return entry
    }

    @Test(arguments: 0..<20) func itsWhatEachEntryComesToByItself(seed: Int) throws {
        var random = SampleRandom(seed: UInt64(seed))
        let foods = try Self.foods()
        let log = try (0..<300).map { _ in try Self.entry(&random, foods) }
        var corrections: [String: Food] = [:]
        for food in foods { corrections[food.catalogs.id] = food.theirs.randomElement(using: &random) }
        let own = OwnFoods.at(corrections)
        let read = own.asSuggested(log)
        #expect(read == log.map { plainly($0, corrections) })
        #expect(read != log)
        #expect(log.map { FoodEntries.withCorrection($0, from: corrections) } == read)
        #expect(SuggestedLog(log, corrections: corrections).foods == read)
    }

    /// Two entries that differ only in what isn't read are worked out as one, and each keeps what's its own.
    @Test func eachAmountIsWorkedOutOnce() throws {
        let corrected = try Foods.banana(kcal: 120)
        let grams = try Foods.unit("g", of: Foods.banana)
        func banana(_ count: Double, minute: Double, confidence: Double? = nil) -> FoodEntry {
            FoodEntries.entry(
                for: Foods.banana, count: count, unit: grams, source: confidence == nil ? .search : .photo, confidence: confidence,
                date: noon.addingTimeInterval(minute * 60))
        }
        let log = [banana(150, minute: 0), banana(150, minute: 1), banana(100, minute: 2), banana(150, minute: 3, confidence: 0.4)]
        let kept = SuggestedLog(log + [banana(150, minute: 4, confidence: 0.8)], corrections: [corrected.id: corrected])
        #expect(kept.timesWorkedOut == 3, "150 g, 100 g and about 150 g")
        #expect(kept.foods.map(\.amountLabel) == ["150 g", "150 g", "100 g", "≈ 150 g", "≈ 150 g"])
        #expect(kept.foods.map(\.confidence) == [nil, nil, nil, 0.4, 0.8])
        #expect(kept.foods.prefix(4).map(\.id) == log.map(\.id) && kept.foods.prefix(4).map(\.date) == log.map(\.date))
    }

    /// Whatever is logged, changed, moved, deleted or corrected in between, it's what it would be made anew.
    @Test(arguments: 0..<20) func keptItsAsMadeAnew(seed: Int) throws {
        var random = SampleRandom(seed: 1_000 + UInt64(seed))
        let foods = try Self.foods()
        var log = try (0..<40).map { _ in try Self.entry(&random, foods) }
        var corrections: [String: Food] = [:]
        var kept = SuggestedLog(log, corrections: corrections)
        for step in 0..<60 {
            switch Int.random(in: 0..<9, using: &random) {
            case 0, 1: log.append(try Self.entry(&random, foods))
            case 2: log.insert(try Self.entry(&random, foods), at: Int.random(in: 0...log.count, using: &random))
            case 3 where !log.isEmpty: log.remove(at: Int.random(in: 0..<log.count, using: &random))
            case 4 where !log.isEmpty: log[Int.random(in: 0..<log.count, using: &random)] = try Self.entry(&random, foods)
            case 5: log.shuffle(using: &random)
            // A meal that was doubled is in the log twice, and the same from both ends.
            case 7 where !log.isEmpty:
                let index = Int.random(in: 0..<log.count, using: &random)
                log.insert(log[index], at: index)
            case 6: log.removeAll { _ in Bool.random(using: &random) && Bool.random(using: &random) }
            default:
                let food = try #require(foods.randomElement(using: &random))
                corrections[food.catalogs.id] = Bool.random(using: &random) ? nil : food.theirs.randomElement(using: &random)
                kept.take(corrections: corrections)
            }
            kept.take(logged: log)
            #expect(kept.foods == log.map { plainly($0, corrections) }, "step \(step)")
        }
    }

    /// A log that's read again is equal to the one before and another array. All of it is gone over to know that, once.
    @Test func anEqualLogTakesTheOldOnesPlace() throws {
        func place(_ log: [FoodEntry]) -> UnsafePointer<FoodEntry>? { log.withUnsafeBufferPointer(\.baseAddress) }
        let grams = try Foods.unit("g", of: Foods.banana)
        let log = (0..<20).map {
            FoodEntries.entry(
                for: Foods.banana, count: 150, unit: grams, source: .search, date: noon.addingTimeInterval(Double($0) * 60))
        }
        var kept = SuggestedLog(log, corrections: [Foods.banana.id: try Foods.banana(kcal: 120)])
        let again = log.map { $0 }
        try #require(place(again) != place(log) && again == log)
        kept.take(logged: again)
        #expect(place(kept.logged) == place(again))
    }

    /// Every entry here is of another amount, so that each that's worked out again counts.
    @Test func onlyWhatChangedIsWorkedOut() throws {
        let (banana, latte) = (try Foods.banana(kcal: 120), Foods.latte)
        var theirLatte = latte
        theirLatte.nutrients.kcal = 90
        let units = (try Foods.unit("g", of: banana), try Foods.unit("ml", of: latte))
        func eaten(_ n: Int) -> FoodEntry {
            FoodEntries.entry(
                for: n % 2 == 0 ? Foods.banana : latte, count: Double(100 + n), unit: n % 2 == 0 ? units.0 : units.1, source: .search,
                date: noon.addingTimeInterval(Double(n) * 60))
        }
        var log = (0..<50).map(eaten)
        var kept = SuggestedLog(log, corrections: [banana.id: banana, latte.id: theirLatte])
        #expect(kept.timesWorkedOut == 50)
        func workedOut(_ change: () -> Void) -> Int {
            let before = kept.timesWorkedOut
            change()
            return kept.timesWorkedOut - before
        }
        log.append(eaten(50))
        #expect(workedOut { kept.take(logged: log) } == 1, "one more")
        #expect(workedOut { kept.take(logged: log) } == 0)
        log.remove(at: 10)
        #expect(workedOut { kept.take(logged: log) } == 0, "one fewer")
        log[20].count = 7
        log[20].grams = 7
        #expect(workedOut { kept.take(logged: log) } == 1, "one of them changed")
        theirLatte.nutrients.kcal = 95
        #expect(workedOut { kept.take(corrections: [banana.id: banana, latte.id: theirLatte]) } == 25, "only that food's")
        #expect(workedOut { kept.take(corrections: [banana.id: banana, latte.id: theirLatte]) } == 0)
        #expect(workedOut { kept.take(corrections: [banana.id: banana]) } == 0, "the catalog's again, which is what's logged")
        #expect(kept.foods == log.map { plainly($0, [banana.id: banana]) })
    }
}

extension OwnFoods {
    fileprivate static func at(_ corrections: [String: Food]) -> OwnFoods {
        OwnFoods(corrections: corrections.values.map { FoodCorrection(food: $0, updatedAt: noon) })
    }
}
