import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

/// The drinks one tap logs: the four everybody has, and the person's own.
struct QuickDrinksTests {
    private func drink(
        _ name: String, id: String? = nil, daysAgo: Double, fluid: Double? = 330, source: EntrySource = .search
    ) -> FoodEntry {
        let date = noon.addingTimeInterval(-daysAgo * 86_400)
        return FoodEntry(
            date: date, name: name, foodID: id, amountLabel: "330 ml", nutrients: Nutrients(kcal: 139, protein: 0, carbs: 35, fat: 0), fluid: fluid,
            source: source, updatedAt: date)
    }

    private func names(_ entries: [FoodEntry]) -> [String] { UsualDrinks.of(entries, now: noon).map(\.name) }

    /// Over the catalog the apps carry, whose portions decide the unit: a cup of coffee, two fluid ounces of espresso.
    @Test(arguments: [("coffee", 94.8), ("espresso", 125.5), ("tea", 47.4), ("green-tea", 29.4)])
    func aStandardDrinkIsItsUsualSize(_ id: String, _ caffeine: Double) throws {
        let drink = try #require(QuickDrink.standard.first { $0.id == id })
        let food = try #require(FoodCatalog.standard().food(id: drink.foodID))
        let entry = drink.entry(for: food, at: noon, calendar: try calendar(in: "Asia/Tokyo"))
        #expect(entry.name == drink.name && entry.foodID == drink.foodID && entry.source == .drink)
        #expect(abs((entry.grams ?? 0) - drink.ml) < 1 && entry.fluid == entry.grams)
        #expect(abs((entry.micros?["caffeine"] ?? 0) - caffeine) < 0.1)
        #expect(entry.count.map { ($0 * 2).truncatingRemainder(dividingBy: 1) } == 0, "a whole count of its unit, or a half")
    }

    /// Nine in the evening in Tokyo is the day it is there, wherever the test runs.
    @Test func itsDayIsThePersonsOwn() throws {
        let drink = QuickDrink.standard[0]
        let food = Foods.plain("Coffee")
        let late = noon.addingTimeInterval(4 * 3600)
        for (zone, day) in [("Asia/Tokyo", 27), ("America/New_York", 26)] {
            let entry = drink.entry(for: food, at: late, calendar: try calendar(in: zone))
            #expect(entry.date == late && entry.day == Day(year: 2026, month: 3, day: day), "\(zone)")
        }
    }

    @Test func usualDrinksMostLoggedFirst() {
        let cola = (1...4).map { drink("Cola", id: "off:cola", daysAgo: Double($0)) }
        let latte = (1...3).map { drink("Caffe latte", id: "off:latte", daysAgo: Double($0)) }
        #expect(names(latte + cola) == ["Cola", "Caffe latte"])
        // Five a month and a half ago are worth less than two yesterday.
        let juice = (43...47).map { drink("Orange juice", id: "off:juice", daysAgo: Double($0)) }
        #expect(names(juice + Array(latte.prefix(2))) == ["Caffe latte", "Orange juice"])
        #expect(names([drink("Kombucha", daysAgo: 59.9), drink("Kefir", daysAgo: 60.1)]) == ["Kombucha"], "two months and no more")
    }

    @Test func aDrinkIsAsItWasLastLogged() {
        var last = drink("Cola", id: "off:cola", daysAgo: 1)
        last.amountLabel = "500 ml"
        let all = [drink("Cola", id: "off:cola", daysAgo: 3), last, drink("Cola", id: "off:cola", daysAgo: 2)]
        #expect(UsualDrinks.of(all, now: noon) == [last])
    }

    /// They have taps of their own, and so has what goes by one of their names.
    @Test func theStandardOnesAreLeftOut() {
        let tapped = drink("Coffee", id: "usda:171890", daysAgo: 1, source: .drink)
        #expect(names([tapped, drink("COFFEE", id: "off:other", daysAgo: 1), drink("Chicken breast", daysAgo: 1, fluid: nil)]) == [])
        #expect(names([drink("Morning coffee", id: "usda:171890", daysAgo: 1, source: .drink)]) == [], "by its food, whatever it's called")
        #expect(
            names([drink("Beverages, coffee, brewed", id: "usda:171890", daysAgo: 1)]) == ["Beverages, coffee, brewed"], "unless it was searched for")
        // One name once, though two foods have it.
        #expect(names([drink("Cola", id: "off:1", daysAgo: 1), drink("cola", id: "off:2", daysAgo: 2)]) == ["Cola"])
    }

    @Test func sixAtTheMost() {
        #expect(names((1...9).map { drink("Juice \($0)", daysAgo: Double($0)) }) == (1...6).map { "Juice \($0)" })
    }

    /// Ten that score alike come from a dictionary, which is in another order at every launch.
    @Test func twoThatScoreTheSameKeepTheirOrder() {
        let ten = "JIHGFEDCBA".map { drink("Juice \($0)", id: "off:\($0)", daysAgo: 1) }
        #expect(names(ten) == ["Juice A", "Juice B", "Juice C", "Juice D", "Juice E", "Juice F"])
        // Of one name, the food decides which it is.
        let one = "JIHGFEDCBA".map { drink("Juice", id: "off:\($0)", daysAgo: 1) }
        #expect(UsualDrinks.of(one, now: noon).map(\.foodID) == ["off:A"])
    }
}
