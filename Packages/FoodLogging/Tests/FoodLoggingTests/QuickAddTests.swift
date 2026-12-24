import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

/// Calories and protein typed in, when that's all there is.
@Suite("Quick add")
struct QuickAddTests {
    func typed(_ kcal: String = "", protein: String = "", carbs: String = "", fat: String = "") -> Nutrients {
        QuickAdd.nutrients(kcal: kcal, protein: protein, carbs: carbs, fat: fat)
    }

    @Test func numbersReadAsAnyFieldsDo() {
        #expect(typed("300", protein: "2,5", carbs: "1½", fat: " 1 1/2 ") == Nutrients(kcal: 300, protein: 2.5, carbs: 1.5, fat: 1.5))
        #expect(typed("٣٠٠").kcal == 300)
    }

    @Test func withoutCaloriesTheGramsSayThem() {
        #expect(typed(protein: "30") == Nutrients(kcal: 120, protein: 30, carbs: 0, fat: 0))
        #expect(typed(protein: "10", carbs: "20", fat: "5").kcal == 165, "4, 4 and 9 a gram")
        #expect(typed("0", fat: "10").kcal == 90)
        #expect(typed("200", protein: "30").kcal == 200, "typed, they stand")
    }

    @Test func whatCantBeReadIsNothing() {
        #expect(typed() == .zero)
        #expect(typed("lots", protein: "-5") == .zero)
        #expect(typed("lots", protein: "20").kcal == 80)
    }

    @Test func aBlankNameIsQuickAdd() {
        let nutrients = typed("650", protein: "40")
        let entry = QuickAdd.entry(name: "", nutrients: nutrients, date: noon)
        #expect(entry.name == "Quick add" && entry.amountLabel == "1 serving" && entry.source == .quickAdd)
        #expect(entry.nutrients == nutrients && entry.date == noon)
        #expect(entry.foodID == nil && entry.grams == nil && entry.count == nil && !entry.isEstimate)
        #expect(QuickAdd.entry(name: "Airport sandwich", nutrients: nutrients, date: noon).name == "Airport sandwich")
    }
}
