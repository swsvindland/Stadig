import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

/// What a scanned or typed barcode turns out to be, over a small made-up catalog of foods and of labels (`one-code.db`, which holds both): an
/// oat bar and a bottle of capsules share one code, and a shake's is in both.
struct BarcodeLookupTests {
    private let shared = "036000291452"
    private let shake = "012345678905"

    private func file() throws -> URL { try #require(Bundle.module.url(forResource: "one-code", withExtension: "db", subdirectory: "Fixtures")) }

    /// Only the things named have anything in them.
    private func lookup(own: [Food] = [], corrected: [Food] = [], stack: [Supplement] = [], foods: Bool = false, labels: Bool = false) throws
        -> BarcodeLookup
    {
        BarcodeLookup(
            own: OwnFoods(
                foods: own.map { CustomFoodRecord(id: UUID(), food: $0, updatedAt: noon) },
                corrections: corrected.map { FoodCorrection(food: $0, updatedAt: noon) }),
            stack: stack, foods: FoodCatalog(usda: foods ? try file() : nil, off: nil, region: "us"),
            labels: labels ? try SupplementCatalog(url: file()) : nil)
    }

    private func bottle(_ name: String, barcode: String?) -> Supplement {
        Supplement(facts: SupplementFacts(id: "custom:\(name)", name: name, barcode: barcode, ingredients: [], source: .custom))
    }

    private func name(_ meaning: BarcodeMeaning) -> String {
        switch meaning {
        case .supplement(let supplement): "own: \(supplement.facts.name)"
        case .label(let facts): "label: \(facts.name)"
        case .food(let food): "food: \(food.name)"
        case .unknown: "unknown"
        }
    }

    /// Everybody who could know the code does; then one after another is taken away.
    @Test func theOrderABarcodeIsAsked() throws {
        var mine = Foods.plain("My bar")
        mine.barcode = "00036000291452"
        let stack = [bottle("Fish oil", barcode: nil), bottle("My capsules", barcode: "00036000291452")]
        #expect(name(try lookup(own: [mine], stack: stack, foods: true, labels: true).meaning(shared, for: .food)) == "own: My capsules")
        #expect(name(try lookup(own: [mine], foods: true, labels: true).meaning(shared, for: .food)) == "label: Energy capsules")
        #expect(name(try lookup(own: [mine], foods: true).meaning(shared, for: .food)) == "food: My bar")
        #expect(name(try lookup(foods: true).meaning(shared, for: .food)) == "food: Oat bar")
        #expect(name(try lookup(stack: [stack[0]], labels: true).meaning("098765432105", for: .food)) == "unknown")
        #expect(name(try lookup().meaning(shared, for: .food)) == "unknown")
    }

    /// Scanning a bottle, a food is no answer.
    @Test func aBottleIsASupplementOrNothing() throws {
        var mine = Foods.plain("My bar")
        mine.barcode = "00036000291452"
        let stack = [bottle("My capsules", barcode: "00036000291452")]
        #expect(name(try lookup(own: [mine], stack: stack, foods: true, labels: true).meaning(shared, for: .supplement)) == "own: My capsules")
        #expect(name(try lookup(own: [mine], foods: true, labels: true).meaning(shared, for: .supplement)) == "label: Energy capsules")
        #expect(name(try lookup(own: [mine], foods: true).meaning(shared, for: .supplement)) == "unknown")
        // A shake the food catalog has too is still the bottle that was asked for.
        #expect(name(try lookup(foods: true, labels: true).meaning(shake, for: .supplement)) == "label: Whey shake")
    }

    /// Nothing in an answer is made up for it, an id or a date, so what's asked again can be told from something new.
    @Test func askedTwiceItsTheSameAnswer() throws {
        let stack = [bottle("My capsules", barcode: "00036000291452")]
        let (bottles, foods, own) = (try lookup(labels: true), try lookup(foods: true), try lookup(stack: stack))
        for (lookup, said) in [(bottles, "label: Energy capsules"), (foods, "food: Oat bar"), (own, "own: My capsules")] {
            let first = lookup.meaning(shared, for: .food)
            #expect(name(first) == said && lookup.meaning(shared, for: .food) == first)
        }
    }

    @Test func underFiftyCaloriesItsASupplement() throws {
        #expect(name(try lookup(foods: true, labels: true).meaning(shake, for: .food)) == "food: Protein shake")
        #expect(name(try lookup(labels: true).meaning(shake, for: .food)) == "label: Whey shake", "no food catalog knows it")
        func label(_ kcal: Double?) -> SupplementFacts {
            SupplementFacts(
                id: "dsld:9", name: "Drink", ingredients: kcal.map { [SupplementIngredient(name: "Calories", amount: $0, unit: "kcal")] } ?? [],
                source: .dsld)
        }
        #expect(BarcodeLookup.isSupplement(label(49), food: Foods.banana) && !BarcodeLookup.isSupplement(label(50), food: Foods.banana))
        #expect(BarcodeLookup.isSupplement(label(nil), food: Foods.banana) && BarcodeLookup.isSupplement(label(500), food: nil))
    }

    /// In any form a code comes in, and with the person's own numbers.
    @Test func itsFoundInTheFormItsScannedIn() throws {
        let stack = [bottle("My capsules", barcode: "00036000291452")]
        for code in [shared, "0036000291452", "00036000291452"] {
            #expect(try lookup(stack: stack).supplement(barcode: code)?.facts.name == "My capsules", "\(code)")
            #expect(try lookup(foods: true).food(barcode: code)?.name == "Oat bar", "\(code)")
        }
        // On a can: the 12 digits its eight stand for, when the scanner says it read them so.
        let can = [bottle("Can", barcode: "00042100005264")]
        #expect(try lookup(stack: can).supplement(barcode: "04252614", symbology: .upcE)?.facts.name == "Can")
        var bar = try #require(try lookup(foods: true).food(barcode: shared))
        bar.nutrients.kcal = 420
        #expect(try lookup(corrected: [bar], foods: true).food(barcode: shared)?.nutrients.kcal == 420)
        #expect(try lookup(foods: true).food(barcode: shared)?.nutrients.kcal == 400)
    }
}
