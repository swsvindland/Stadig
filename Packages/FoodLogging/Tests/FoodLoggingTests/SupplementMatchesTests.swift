import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

/// What a search for a supplement lists, over the made-up labels of `one-code.db`, and what its rows say.
struct SupplementMatchesTests {
    private let english = Locale(identifier: "en_US")

    private func labels() throws -> SupplementCatalog {
        try SupplementCatalog(url: try #require(Bundle.module.url(forResource: "one-code", withExtension: "db", subdirectory: "Fixtures")))
    }

    private func facts(_ id: String, _ name: String, brand: String? = nil, _ lines: [(String, Double, String)] = []) -> SupplementFacts {
        SupplementFacts(
            id: id, name: name, brand: brand, ingredients: lines.map { SupplementIngredient(name: $0.0, amount: $0.1, unit: $0.2) }, source: .custom)
    }

    @Test func theirOwnBottlesFirst() throws {
        let labels = try labels()
        let found = labels.search("zinc").map(\.id)
        #expect(Set(found) == ["dsld:3", "dsld:4"])
        let stack = [facts("custom:a", "Magnesium"), facts("custom:b", "Evening mix", brand: "Zinc & Co"), facts("dsld:3", "My zinc")]
        let list = SupplementMatches.list("zinc", stack: stack, labels: labels, locale: english)
        // By name or by brand, in the stack's order; the label that's in the stack isn't listed twice.
        #expect(list.map(\.id) == ["custom:b", "dsld:3", "dsld:4"] && list[1].name == "My zinc")
        #expect(SupplementMatches.list("ZINC", stack: stack, labels: nil, locale: english).map(\.id) == ["custom:b", "dsld:3"])
        #expect(SupplementMatches.list("copper", stack: stack, labels: labels, locale: english).map(\.id) == ["dsld:4"])
        #expect(SupplementMatches.list("", stack: stack, labels: labels, locale: english).isEmpty)
    }

    /// In Turkish the big letter of "i" is "İ", and "I" is another.
    @Test func bigAndSmallLettersAreTheLocales() {
        let stack = [facts("custom:a", "ZINC"), facts("custom:b", "ZİNC")]
        func found(_ locale: String) -> [String] {
            SupplementMatches.list("zinc", stack: stack, labels: nil, locale: Locale(identifier: locale)).map(\.id)
        }
        #expect(found("en_US") == ["custom:a"] && found("tr_TR") == ["custom:b"])
    }

    @Test func caffeineBeforeAll() {
        func said(_ lines: [(String, Double, String)]) -> [String] {
            SupplementMatches.highlights(facts("custom:a", "Mix", lines)).map { "\($0.info.key) \($0.value)" }
        }
        // 90 mg of vitamin C is a day's, 22 mg of zinc two: the larger share of a day first, not the larger number.
        #expect(said([("Vitamin C", 90, "mg"), ("Zinc", 22, "mg"), ("Calcium", 100, "mg")]) == ["zinc 22.0", "vitaminC 90.0"])
        #expect(said([("Vitamin C", 900, "mg"), ("Zinc", 22, "mg"), ("Caffeine", 10, "mg")]) == ["caffeine 10.0", "vitaminC 900.0"])
        #expect(said([("Zinc", 11, "mg")]) == ["zinc 11.0"])
        // What there's no need of in a day isn't worth saying, and neither is none of something.
        #expect(said([("Sodium", 500, "mg"), ("Zinc", 0, "mg")]).isEmpty && said([]).isEmpty)
    }
}
