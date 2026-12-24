import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

/// What's typed in the logger's search: what to find, how much of it, or the calories it is.
@Suite("The logger's words")
struct LoggerWordsTests {
    let chicken = Foods.plain("Chicken", kcal: 165)

    @Test func theAmountIsForLoggingNotForFinding() {
        let words = LoggerWords(" chick 200 ")
        #expect(words.query == "chick" && words.part?.amount?.count == 200 && words.quickAdd == nil)
        #expect(LoggerWords("2 eggs").query == "eggs")
        #expect(LoggerWords("oats 1 cup").part?.amount?.unit == .cup)
    }

    @Test(arguments: ["chicken", "Chicken Breast", "chicken 200, rice", "200", "", "bowl of "])
    func withoutOneAmountItsAllTheSearch(typed: String) {
        let words = LoggerWords(typed)
        #expect(words.query == typed.trimmingCharacters(in: .whitespaces), "as typed")
        #expect(words.part == nil && words.quickAdd == nil)
    }

    @Test func caloriesTypedAreAQuickAdd() throws {
        let words = LoggerWords("coffee 120 cal")
        let quick = try #require(words.quickAdd)
        #expect(quick.kcal == 120 && quick.part.words == ["coffee"] && words.part == nil)
        #expect(words.query == "coffee 120 cal")
        #expect(ComposerReading.quickAdd(quick.part, kcal: quick.kcal, date: noon).name == "Coffee")
        #expect(LoggerWords("300 kcal, rice").quickAdd == nil, "one food at a time")
    }

    @Test func aFoodIsAtTheAmountTypedElseTheUsual() throws {
        let last = [PersonalFood(food: chicken, score: 1, lastCount: 150, lastUnitID: "g", lastAmount: 150)]
        func portion(_ typed: String, _ personal: [PersonalFood]) -> (String, Double) {
            let portion = LoggerWords(typed).portion(of: chicken, personal: personal)
            return (portion.unit.id, portion.count)
        }
        #expect(portion("chick 200", last) == ("g", 200))
        #expect(portion("chick x2", last) == ("g", 300))
        #expect(portion("chick", last) == ("g", 150))
        #expect(portion("chick", []) == ("g", 100))
        #expect(portion("chick 200, rice", last) == ("g", 150))
    }

    @Test func whatReturnWouldAdd() throws {
        #expect(LoggerWords("chick 200").adding(chicken, personal: [])?.isAbout(kcal: 330) == true)
        #expect(LoggerWords("chick").adding(chicken, personal: [])?.isAbout(kcal: 165) == true)
        #expect(LoggerWords("chick").adding(nil, personal: []) == nil)
        #expect(
            LoggerWords("200 kcal").adding(chicken, personal: []) == Nutrients(kcal: 200, protein: 0, carbs: 0, fat: 0), "the number, not the rows")
        #expect(LoggerWords("200 kcal").adding(nil, personal: [])?.kcal == 200)
        #expect(LoggerWords("  ").adding(chicken, personal: []) == nil, "nothing typed, whatever was found last")
    }

    /// The catalogs file it as "Soup, zorp", which nobody would type.
    @Test func theSearchGoesOnToFoodsAsTheyreSaid() {
        let soup = found(Foods.plain("Soup, zorp"))
        #expect(LoggerWords.completions(for: "zorp", in: soup) == ["zorp soup"])
        #expect(LoggerWords.completions(for: "chick", in: []).contains("chicken breast"), "everyday foods, whatever was found")
        #expect(LoggerWords.completions(for: "", in: soup).isEmpty)
    }
}
