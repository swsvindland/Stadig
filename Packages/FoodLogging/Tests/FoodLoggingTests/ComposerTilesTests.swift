import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

/// The one-tap foods over the field.
@Suite("The composer's tiles")
struct ComposerTilesTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    func eaten(_ name: String, kcal: Double = 100, daysAgo: Int = 0, minutes: Double = 0, id: String? = nil) -> FoodEntry {
        let date = noon.addingTimeInterval(-Double(daysAgo) * 86_400 - minutes * 60)
        return FoodEntry(
            date: date, day: Day(date, calendar: calendar), name: name, foodID: id, amountLabel: "1",
            nutrients: Nutrients(kcal: kcal, protein: 1, carbs: 1, fat: 1), source: .search, updatedAt: date)
    }

    /// Log Again's, best first: each eaten a day longer ago than the one before.
    func usual(_ names: String...) -> [LogAgainItem] {
        LogAgain.rank(names.enumerated().map { eaten($0.element, daysAgo: $0.offset + 1) }, now: noon, calendar: calendar)
    }

    /// Rice and beans with chicken on two days, soup with it on one.
    var past: [FoodEntry] {
        [
            eaten("Chicken breast", daysAgo: 1), eaten("Rice", daysAgo: 1, minutes: 1), eaten("Chicken breast", daysAgo: 2),
            eaten("Rice", daysAgo: 2, minutes: 1), eaten("Soup", daysAgo: 2, minutes: 2), eaten("Toast", daysAgo: 3),
        ]
    }

    func tiles(_ today: [FoodEntry], again: [LogAgainItem]? = nil, now: Date = noon) -> ComposerTiles {
        ComposerTiles(today: today, entries: past + today, logAgain: again ?? usual("Toast", "Rice", "Soup"), now: now, calendar: calendar)
    }

    @Test func withNothingEatenLatelyTheyreWhatsUsualNow() {
        let tiles = tiles([])
        #expect(tiles.goesWith == nil && tiles.foods.map(\.template.name) == ["Toast", "Rice", "Soup"])
    }

    @Test func aMealBeingEatenIsOfferedWhatGoesWithIt() {
        let tiles = tiles([
            eaten("Chicken, breast", kcal: 300, minutes: 21), eaten("Chicken breast", kcal: 200, minutes: 20), eaten("Coffee", kcal: 5),
        ])
        #expect(tiles.goesWith == FoodLabel.title("Chicken, breast").lowercased(), "its main food, not the coffee after it")
        #expect(tiles.foods.map(\.template.name) == ["Rice", "Soup"], "the one eaten with it more often first")
    }

    @Test func nothingInTheMealIsOfferedAgain() {
        let withRice = tiles([eaten("Chicken breast", kcal: 300, minutes: 1), eaten("Rice")])
        #expect(withRice.foods.map(\.template.name) == ["Soup"])
        // Nor another brand of it.
        var branded = eaten("Soup", daysAgo: 2, minutes: 3)
        branded.brand = "Acme"
        let withSoup = [eaten("Chicken breast", kcal: 300, minutes: 1), eaten("Soup")]
        let brands = ComposerTiles(today: withSoup, entries: past + [branded] + withSoup, logAgain: [], now: noon, calendar: calendar)
        #expect(brands.foods.map(\.template.name) == ["Rice"])
        // Nothing left that goes with it: what's usual now, without what's in the meal.
        let toast = tiles([eaten("Toast")])
        #expect(toast.goesWith == nil && toast.foods.map(\.template.name) == ["Rice", "Soup"])
        // The same food by its id, whatever it's called.
        let renamed = ComposerTiles(
            today: [eaten("Porridge", id: "own:oats")], entries: [],
            logAgain: LogAgain.rank([eaten("Oats", daysAgo: 1, id: "own:oats"), eaten("Tea", daysAgo: 2)], now: noon, calendar: calendar), now: noon,
            calendar: calendar)
        #expect(renamed.foods.map(\.template.name) == ["Tea"])
    }

    @Test func aMealIsOverAfterThreeQuartersOfAnHour() {
        #expect(tiles([eaten("Chicken breast", minutes: 44)]).goesWith == "chicken breast")
        let over = tiles([eaten("Chicken breast", minutes: 46)], again: usual("Chicken breast", "Toast"))
        #expect(over.goesWith == nil && over.foods.map(\.template.name) == ["Chicken breast", "Toast"], "it can be had again")
    }

    @Test func foodForLaterIsntBeingEaten() {
        let planned = tiles([eaten("Chicken breast", minutes: -30)])
        #expect(planned.goesWith == nil && planned.foods.count == 3)
    }

    @Test func fourAtMost() {
        #expect(tiles([], again: usual("A", "B", "C", "D", "E")).foods.map(\.template.name) == ["A", "B", "C", "D"])
    }

    /// Yesterday is the calendar's: at noon UTC it's already tomorrow in Auckland, and today's chicken was
    /// eaten with yesterday's rice.
    @Test func daysAreTheCalendars() throws {
        var auckland = calendar
        auckland.timeZone = try #require(TimeZone(identifier: "Pacific/Auckland"))
        let earlier = [eaten("Chicken breast", minutes: 240), eaten("Rice", minutes: 239)].map { entry in
            var entry = entry
            entry.day = Day(entry.date, calendar: auckland)
            return entry
        }
        let now = [eaten("Chicken breast", minutes: 1)]
        let there = ComposerTiles(today: now, entries: earlier + now, logAgain: [], now: noon, calendar: auckland)
        #expect(there.foods.map(\.template.name) == ["Rice"])
        let here = ComposerTiles(today: now, entries: earlier + now, logAgain: [], now: noon, calendar: calendar)
        #expect(here.foods.isEmpty, "eaten today, by this one")
    }
}
