import FoodDatabase
import FoodLogging
import Foundation
import SystemCore
import Testing

/// "Your numbers": what its fields open with, and the food with what's typed in them.
struct FoodNumbersTests {
    /// As both apps write a number into a field, with a point.
    private static func text(_ value: Double, _ digits: Int) -> String {
        value.formatted(.number.grouping(.never).precision(.fractionLength(0...digits)).locale(Locale(identifier: "en_US_POSIX")))
    }

    private func numbers(_ food: Food = Foods.banana, _ count: Double = 150, _ unit: String = "g") throws -> FoodNumbers {
        FoodNumbers(food: food, count: count, unit: try Foods.unit(unit, of: food))
    }

    private func corrected(_ numbers: FoodNumbers, _ change: (inout FoodNumbers.Fields) -> Void) -> Food? {
        var typed = numbers.opened(Self.text)
        change(&typed)
        return numbers.corrected(typed, number: FoodUnits.parseCount)
    }

    @Test func theFieldsOpenRounded() throws {
        #expect(
            try numbers().opened(Self.text)
                == FoodNumbers.Fields(name: "Bananas, raw", brand: "", kcal: "134", protein: "1.6", carbs: "34.3", fat: "0.5"))
        #expect(try numbers(Foods.latte, 240, "ml").opened(Self.text).brand == "Corner Cafe")
        #expect(try numbers().per == "150 g")
    }

    @Test func countedInCaloriesItsForTheBasis() throws {
        let calories = try #require(FoodUnits.units(for: Foods.banana).first { $0.kind == .energy })
        let counted = FoodNumbers(food: Foods.banana, count: 300, unit: calories)
        #expect(counted.count == 100 && counted.unit.id == "g" && counted.per == "100 g")
        #expect(try numbers(Foods.banana, 0).count == 100)
        #expect(try numbers(Foods.latte, 0, "ml").per == "100 ml")
        let bar = Foods.plain("Bar", basis: .serving)
        #expect(try numbers(bar, 0, "serving").count == 1)
        #expect(try numbers().count == 150, "an amount that says something is kept")
    }

    @Test func whatsTypedIsForTheAmount() throws {
        let food = try #require(corrected(try numbers()) { ($0.kcal, $0.protein, $0.carbs, $0.fat) = ("180", "3", "37,5", "½") })
        #expect(food.nutrients.isAbout(kcal: 120))
        #expect(abs(food.nutrients.protein - 2) < 1e-9 && abs(food.nutrients.carbs - 25) < 1e-9 && abs(food.nutrients.fat - 1.0 / 3) < 1e-9)
        #expect(food.id == Foods.banana.id && food.extras == Foods.banana.extras && food.portions == Foods.banana.portions)
    }

    /// All of it but what the six fields hold: what was in it, its barcode, where it came from and how it's ranked.
    @Test func theRestOfTheFoodStays() throws {
        let oats = Food(
            id: "off:oats", name: "Oats", brand: "Mill", barcode: "00012345678905", basis: .g,
            nutrients: Nutrients(kcal: 370, protein: 13, carbs: 60, fat: 7, fiber: 10, sugar: 1, saturatedFat: 1.2, sodium: 5),
            extras: ["iron": 4], portions: [Portion(label: "1 cup", amount: 80)], source: .off, sourceVersion: 3, popularity: 2.5,
            processing: .whole, fermented: false)
        var expected = oats
        (expected.name, expected.brand, expected.nutrients.kcal, expected.nutrients.fat) = ("Rolled oats", "Own", 380, 8)
        #expect(corrected(try numbers(oats, 100)) { ($0.name, $0.brand, $0.kcal, $0.fat) = ("Rolled oats", "Own", "380", "8") } == expected)
        #expect(corrected(try numbers(oats, 100)) { _ in } == oats, "saved as it opened, it's the same food")
    }

    @Test func aBlankMacroIsNone() throws {
        let food = try #require(corrected(try numbers()) { ($0.protein, $0.carbs, $0.fat) = ("", "  ", "") })
        #expect(food.nutrients.protein == 0 && food.nutrients.carbs == 0 && food.nutrients.fat == 0)
    }

    @Test func caloriesAreAskedFor() throws {
        for typed in ["", " ", "many", "-5", "1.2.3"] { #expect(corrected(try numbers()) { $0.kcal = typed } == nil, "\(typed)") }
        for typed in ["x", "-1"] { #expect(corrected(try numbers()) { $0.fat = typed } == nil, "\(typed)") }
    }

    /// Water has none, and says so.
    @Test func aFoodWithNoCaloriesIsAllowed() throws {
        let water = Food(id: "off:water", name: "Water", basis: .ml, nutrients: .zero, source: .off)
        let food = try #require(corrected(try numbers(water, 500, "ml")) { $0.name = "Spring water" })
        #expect(food.nutrients.kcal == 0 && food.name == "Spring water")
    }

    @Test func aNameIsAskedForAndABrandIsnt() throws {
        #expect(corrected(try numbers()) { $0.name = "  " } == nil)
        let named = try #require(corrected(try numbers()) { ($0.name, $0.brand) = (" Bananas ", " Corner Farm ") })
        #expect(named.name == "Bananas" && named.brand == "Corner Farm")
        #expect(try #require(corrected(try numbers(Foods.latte, 240, "ml")) { $0.brand = " " }).brand == nil)
    }

    /// Only the name changed, and the numbers are the rounded ones the fields opened with: at a small amount that's a long way off. It's
    /// what the iPhone does, and is kept as it is.
    @Test func renamedAloneTheNumbersAreTheRoundedOnes() throws {
        let food = try #require(corrected(try numbers(Foods.banana, 5)) { $0.name = "Bananas" })
        #expect(food.nutrients.isAbout(kcal: 80), "4 kcal in 5 g, where it was 4.45")
        #expect(abs(food.nutrients.protein - 2) < 1e-9, "0.1 g in 5 g, where it was 0.05")
    }

    /// Every field reads and the food still can't be saved: the page has something to say, and only then.
    @Test func moreThanAnyFoodHasIsSaid() throws {
        func said(_ count: Double, _ change: (inout FoodNumbers.Fields) -> Void) throws -> String? {
            let numbers = try numbers(Foods.banana, count)
            var typed = numbers.opened(Self.text)
            change(&typed)
            let said = numbers.tooMuch(typed, number: FoodUnits.parseCount)
            // Whatever can't be saved has a field to point at, a blank to fill or this to say.
            let saves = numbers.corrected(typed, number: FoodUnits.parseCount) != nil
            #expect(!(saves && said != nil))
            #expect(
                saves || said != nil || typed.name.isEmpty || typed.kcal.isEmpty || !numbers.refused(typed, number: FoodUnits.parseCount).isEmpty)
            return said
        }
        let words = "No food has that much in so little. Choose a larger amount, then type its numbers."
        #expect(try said(0.01) { $0.kcal = "500" } == words)
        #expect(try said(0.01) { $0.fat = "500" } == words)
        #expect(try said(100) { $0.kcal = "1000000" } == nil, "a million for 100 g is saved")
        #expect(try said(99) { $0.kcal = "1000000" } == words)
        #expect(try said(150) { _ in } == nil)
        for typed in ["", "many", "1000001"] { #expect(try said(0.01) { $0.kcal = typed } == nil, "\(typed)") }
        #expect(try said(0.01) { ($0.name, $0.kcal) = ("", "500") } == nil)
        #expect(try said(0.01) { ($0.kcal, $0.protein) = ("500", "x") } == nil)
    }

    @Test func whatIsntANumberIsPointedOut() throws {
        let numbers = try numbers()
        var typed = numbers.opened(Self.text)
        func refused() -> [WritableKeyPath<FoodNumbers.Fields, String>] { numbers.refused(typed, number: FoodUnits.parseCount) }
        #expect(refused().isEmpty)
        (typed.kcal, typed.protein, typed.fat) = ("", "1,5", " ")
        #expect(refused().isEmpty, "blank is not wrong")
        (typed.kcal, typed.carbs) = ("0", "0")
        #expect(refused().isEmpty, "and neither is none")
        (typed.kcal, typed.carbs) = ("many", "3 g")
        #expect(refused() == [\.kcal, \.carbs])
        #expect(numbers.refused(typed) { _ in -1 } == [\.kcal, \.protein, \.carbs])
        #expect(numbers.refused(typed) { _ in .infinity } == [\.kcal, \.protein, \.carbs])
        for wrong in ["x", "1000001"] {
            typed.fat = wrong
            #expect(refused() == [\.kcal, \.carbs, \.fat], "\(wrong)")
        }
    }
}
