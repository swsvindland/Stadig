import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// Vitamins and minerals are read back by a way of their own (AmountDecoding.swift): the same values,
/// and the same refusals, as a dictionary's usual decoding.
@Suite("Amounts decoding")
struct AmountDecodingTests {
    private struct Amounts: Codable, Equatable {
        var needed: [String: Double]
        var optional: [String: Double]?
    }

    private func read(_ json: String) throws -> Amounts { try JSONDecoder().decode(Amounts.self, from: Data(json.utf8)) }

    @Test func amountsComeBackAsTheyWereSaved() throws {
        let entry = FoodEntry(
            date: Date(timeIntervalSince1970: 1_781_000_000), day: Day(year: 2026, month: 6, day: 9), name: "Lentils", foodID: "usda:1",
            amountLabel: "1 cup", nutrients: Nutrients(kcal: 230, protein: 18, carbs: 40, fat: 1),
            micros: ["iron": 6.6, "folate": 358, "zinc": 2.5, "vitamin c": 0], source: .search, updatedAt: Date(timeIntervalSince1970: 1_781_000_000))
        let data = try JSONEncoder().encode(entry)
        #expect(try JSONDecoder().decode(FoodEntry.self, from: data) == entry)
    }

    @Test func aMissingNullOrEmptyListIsReadAsItAlwaysWas() throws {
        #expect(try read(#"{"needed":{}}"#) == Amounts(needed: [:], optional: nil))
        #expect(try read(#"{"needed":{"iron":1},"optional":null}"#) == Amounts(needed: ["iron": 1], optional: nil))
        #expect(try read(#"{"needed":{"a.b":1.5,"日":2,"":3},"optional":{}}"#) == Amounts(needed: ["a.b": 1.5, "日": 2, "": 3], optional: [:]))
    }

    @Test(arguments: [#"{}"#, #"{"needed":null}"#, #"{"needed":[1]}"#, #"{"needed":{"iron":"1"}}"#, #"{"needed":{"iron":null}}"#])
    func whatIsNotAmountsIsRefused(_ json: String) {
        #expect(throws: DecodingError.self) { try read(json) }
    }
}
