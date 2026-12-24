import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

/// What the logger lists, in groups, the likeliest first.
@Suite("The logger's list")
struct LoggerListTests {
    typealias Item = LoggerList.Item

    func entry(_ name: String, minutes: Double = 0) -> FoodEntry {
        FoodEntry(
            date: noon.addingTimeInterval(minutes * 60), name: name, amountLabel: "1", nutrients: Nutrients(kcal: 100, protein: 1, carbs: 1, fat: 1),
            source: .search, updatedAt: noon)
    }

    func meal(_ name: String, _ foods: String...) -> SavedMeal { SavedMeal(name: name, foods: foods.map { entry($0) }, updatedAt: noon) }

    func again(_ names: String...) -> [LogAgainItem] { LogAgain.rank(names.map { entry($0) }, now: noon) }

    // MARK: Something typed

    let chicken = Foods.plain("Chicken")
    let soup = Foods.plain("Chicken soup")

    @Test func thePaneKeepsTheMealsOverTheFoods() {
        let salad = meal("Chicken salad", "Chicken", "Lettuce")
        let words = LoggerWords("chicken")
        let results = found(chicken, soup)
        #expect(
            LoggerList.typed(words, results: results, meals: [salad], bestNearField: false) == [
                .init(title: .myMeals, items: [.meal(salad)]), .init(title: .foods, items: [.food(chicken, best: true), .food(soup, best: false)]),
            ])
        #expect(
            LoggerList.typed(words, results: results, meals: [salad], bestNearField: true).map(\.title) == [.foods, .myMeals],
            "a phone's sit on the field")
    }

    @Test func foodsAloneNeedNoTitle() {
        let words = LoggerWords("chicken")
        #expect(
            LoggerList.typed(words, results: found(chicken), meals: [], bestNearField: true) == [
                .init(title: nil, items: [.food(chicken, best: true)])
            ])
        let salad = meal("Chicken salad", "Chicken")
        #expect(LoggerList.typed(words, results: [], meals: [salad], bestNearField: true) == [.init(title: .myMeals, items: [.meal(salad)])])
        #expect(LoggerList.typed(words, results: [], meals: [], bestNearField: true).isEmpty)
    }

    /// Return logs the number, so no food is the best.
    @Test(arguments: [true, false])
    func caloriesTypedAsCaloriesComeFirst(bestNearField: Bool) {
        let snack = meal("Snack 120 cal", "Nuts")
        let groups = LoggerList.typed(LoggerWords("snack 120 cal"), results: found(chicken), meals: [snack], bestNearField: bestNearField)
        #expect(groups.first == .init(title: nil, items: [.quickAdd(120)]))
        #expect(groups.dropFirst().map(\.title) == (bestNearField ? [.foods, .myMeals] : [.myMeals, .foods]))
        #expect(groups.flatMap(\.items).contains(.food(chicken, best: false)))
    }

    /// The whole of what's typed, its amount with it, as the search over the meals has always read it.
    @Test func mealsAreFoundByAllThatsTyped() {
        let meals = [meal("Lunch", "Turkey", "Bread"), meal("Turkey plate", "Turkey"), meal("Eggs", "Egg")]
        func listed(_ typed: String) -> [Item] {
            LoggerList.typed(LoggerWords(typed), results: [], meals: meals, bestNearField: false).flatMap(\.items)
        }
        #expect(listed("turkey") == [.meal(meals[1]), .meal(meals[0])], "by its name, then by a food in it")
        #expect(listed("turkey 200").isEmpty)
        #expect(listed(" ").isEmpty)
    }

    // MARK: Nothing typed

    @Test func whatsUsualForTheTimeComesFirst() throws {
        let auckland = try calendar(in: "Pacific/Auckland")
        let usual = Moment(entries: [entry("Rice"), entry("Beans", minutes: 2)])
        let lunch = meal("Lunch", "Turkey", "Bread")
        let favorite = PersonalFood(food: chicken, score: 3, favorite: true)
        let oats = again("Oats")
        let groups = LoggerList.suggested(
            usual: usual, meals: [lunch], again: oats, at: nil, favorites: [favorite], own: [soup], saved: [lunch],
            calendar: auckland)
        #expect(
            groups == [
                .init(title: .sameAs(Day(noon, calendar: auckland)), items: [.usual(usual)]), .init(title: .myMeals, items: [.meal(lunch)]),
                .init(title: .logAgain, items: oats.map(Item.again)), .init(title: .favorites, items: [.favorite(favorite)]),
                .init(title: .myFoods, items: [.mine(soup)]),
            ])
        #expect(
            LoggerList.suggested(usual: nil, meals: [], again: [], at: nil, favorites: [], own: [], saved: [], calendar: auckland).isEmpty,
            "no group without anything in it")
    }

    /// Noon UTC is on a different day in each, so reading the device's zone gets at least one wrong.
    @Test(arguments: [("Pacific/Auckland", "2026-03-27"), ("Pacific/Pago_Pago", "2026-03-26")])
    func aUsualMomentsDayIsTheCalendars(zone: String, day: String) throws {
        let groups = LoggerList.suggested(
            usual: Moment(entries: [entry("Rice")]), meals: [], again: [], at: nil, favorites: [], own: [], saved: [],
            calendar: try calendar(in: zone))
        guard groups.count == 1, case .sameAs(let named) = groups[0].title else {
            Issue.record("\(groups.map(\.title))")
            return
        }
        #expect(named.description == day)
    }

    @Test func atATimePickedLogAgainSaysTheTime() {
        let groups = LoggerList.suggested(
            usual: nil, meals: [], again: again("Oats"), at: noon, favorites: [], own: [], saved: [], calendar: .current)
        #expect(groups.map(\.title) == [.logAgainFor(noon)])
    }

    /// It's in My meals, whether or not it's near enough to its time to be listed there.
    @Test func aUsualMomentThatsASavedMealIsntOfferedTwice() throws {
        let auckland = try calendar(in: "Pacific/Auckland")
        let usual = Moment(entries: [entry("Turkey"), entry("Bread", minutes: 1)])
        let lunch = meal("Lunch", "Turkey", "Bread")
        func titles(saved: [SavedMeal]) -> [LoggerList.Title?] {
            LoggerList.suggested(usual: usual, meals: [], again: [], at: nil, favorites: [], own: [], saved: saved, calendar: auckland)
                .map(\.title)
        }
        #expect(titles(saved: [lunch]).isEmpty)
        #expect(titles(saved: [meal("Toast", "Bread")]) == [.sameAs(Day(noon, calendar: auckland))])
    }

    @Test func eachGroupHasItsMost() {
        let many = 0..<50
        let groups = LoggerList.suggested(
            usual: nil, meals: many.map { meal("Meal \($0)", "Food \($0)") },
            again: LogAgain.rank(many.map { entry("Food \($0)") }, now: noon, limit: 50), at: nil,
            favorites: many.map { PersonalFood(food: Foods.plain("Food \($0)"), score: 1, favorite: true) },
            own: many.map { Foods.plain("Food \($0)") },
            saved: [], calendar: .current)
        #expect(groups.map(\.items.count) == [20, 12, 20, 30])
        let results = many.map { FoodMatch(food: Foods.plain("Food \($0)"), score: 100 - Double($0), personal: false) }
        let more = results + (50..<70).map { FoodMatch(food: Foods.plain("Food \($0)"), score: 100 - Double($0), personal: false) }
        #expect(LoggerList.typed(LoggerWords("food"), results: more, meals: [], bestNearField: true).map(\.items.count) == [60])
        #expect(LoggerList.mostFoods == 60, "as many as are searched for")
    }
}
