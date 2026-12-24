import Foundation
import NutritionEngine
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// What the app says of the log's rules, which NutritionEngine holds: the logger's time in its chips
/// and over its header, what a toast counts, a food's row, a meal's name, and the stamps an edit and
/// its Undo reach the store with.
@MainActor
struct LogWordsAppTests {
    func food(
        _ name: String, brand: String? = nil, amount: String = "1 serving", kcal: Double = 300, caffeine: Double? = nil, at date: Date = Date(),
        day: Day? = nil, updatedAt: Date = Date()
    ) -> FoodEntry {
        FoodEntry(
            date: date, day: day, name: name, brand: brand, amountLabel: amount,
            nutrients: Nutrients(kcal: kcal, protein: kcal / 20, carbs: kcal / 8, fat: kcal / 30), micros: caffeine.map { ["caffeine": $0] },
            source: .search, updatedAt: updatedAt)
    }

    func model() -> AppModel {
        let model = TestEnvironment().model()
        model.onboard()
        return model
    }

    // MARK: The logger's time

    @Test func theLoggersTimeReadsAsNowOrHowLongAgo() {
        let model = model()
        #expect(LogTime.label(model) == "Now")
        #expect(LogTime.eyebrow(model) == "Today · Now")

        for (minutes, label) in [(30, "30 min ago"), (31, "30 min ago"), (60, "1 h ago"), (118, "2 h ago")] {
            model.loggerTime = Date().addingTimeInterval(-Double(minutes) * 60)
            #expect(LogTime.label(model) == label)
        }
        let picked = Date().addingTimeInterval(-40 * 60)
        model.loggerTime = picked
        #expect(LogTime.label(model) == LogTime.time(model), "no chip is within two minutes of it")
        #expect(LogTime.label(model).hasSuffix(Format.time(picked)))
        #expect(LogTime.eyebrow(model).hasSuffix("day · \(Format.time(picked))"))
    }

    @Test func aTimeOfLastNightNamesItsDay() {
        let model = model()
        let yesterday = model.today.adding(days: -1)
        // Two and a half hours before midnight: longer ago than any chip, whatever time these run.
        let night = yesterday.at(hour: 21, minute: 30)
        model.loggerTime = night
        let named = "\(Format.day(yesterday, style: .dateTime.weekday(.abbreviated))) \(Format.time(night))"
        #expect(LogTime.label(model) == named)
        #expect(LogTime.time(model) == named)
        #expect(LogTime.eyebrow(model).hasPrefix("Yesterday · "))
    }

    /// "Same as yesterday": a day within a sentence, over a new year too. A day still to come goes by its date.
    @Test func aDayWithinASentence() {
        let today = Day(year: 2027, month: 1, day: 1)
        #expect(Format.relative(today, today: today) == "today")
        #expect(Format.relative(today.adding(days: -1), today: today) == "yesterday")
        for days in [-2, 1] {
            let day = today.adding(days: days)
            #expect(Format.relative(day, today: today) == Format.day(day))
        }
    }

    @Test func anotherDaysTimeNamesThatDay() {
        let model = model()
        let day = model.today.adding(days: -3)
        model.selectedDay = day
        model.loggerTime = day.at(hour: 13, minute: 45)
        let time = Format.time(day.at(hour: 13, minute: 45))
        #expect(LogTime.label(model) == "\(Format.day(day, style: .dateTime.weekday(.abbreviated))) \(time)")
        #expect(LogTime.time(model) == time, "the day's in the title already")
        #expect(LogTime.eyebrow(model) == "\(Format.day(day)) · \(time)")
    }

    /// Food logged in another time zone is on the day it was logged on, so an hour of that page can
    /// belong to another day here. The chip goes by the page.
    @Test func aTimeFromAnotherTimeZoneIsLabelledByItsPage() {
        let model = model()
        let page = model.today.adding(days: -3)
        let time = page.adding(days: 1).at(hour: 2, minute: 0)
        model.selectedDay = page
        model.loggerTime = time
        #expect(LogTime.label(model) == "\(Format.day(page, style: .dateTime.weekday(.abbreviated))) \(Format.time(time))")
        #expect(LogTime.time(model) == "\(Format.day(page.adding(days: 1), style: .dateTime.weekday(.abbreviated))) \(Format.time(time))")
    }

    // MARK: Toasts, rows and names

    @Test func aDrinkWithNextToNoCaloriesCountsItsCaffeine() {
        let model = model()
        model.log([food("Espresso", kcal: 2, caffeine: 63)])
        #expect(model.toast?.message == "Logged Espresso · 63 mg caffeine")
        model.log([food("Latte", kcal: 120, caffeine: 63)])
        #expect(model.toast?.message == "Logged Latte · 120 kcal")
        model.log([food("Water", kcal: 0)])
        #expect(model.toast?.message == "Logged Water · 0 kcal")
    }

    @Test func aFoodsRowHasItsBrandAmountAndMacro() throws {
        #expect(ThreadRow.caption(food("Yogurt", brand: "Dairyland", amount: "170 g"), estimate: false) == "Dairyland · 170 g")
        #expect(ThreadRow.caption(food("Rice", amount: "≈ 1 cup · 158 g"), estimate: true) == "1 cup · 158 g · estimate")
        #expect(ThreadRow.caption(food("Rice", amount: "≈ 1 cup · 158 g"), estimate: false) == "≈ 1 cup · 158 g")
        #expect(ThreadRow.caption(food("Rice", brand: "", amount: ""), estimate: false).isEmpty)

        let chicken = try #require(ThreadRow.lead(Nutrients(kcal: 280, protein: 54, carbs: 0, fat: 6)))
        #expect(chicken.grams == 54 && chicken.letter == "P" && chicken.color == Ink.protein)
        let rice = try #require(ThreadRow.lead(Nutrients(kcal: 270, protein: 5, carbs: 60, fat: 1)))
        #expect(rice.grams == 60 && rice.letter == "C" && rice.color == Ink.carbs)
        let oil = try #require(ThreadRow.lead(Nutrients(kcal: 120, protein: 0, carbs: 0, fat: 14)))
        #expect(oil.grams == 14 && oil.letter == "F" && oil.color == Ink.fat)
        #expect(ThreadRow.lead(.zero) == nil)
    }

    @Test func aMealGoesByItsSavedNameElseItsFoods() {
        let model = model()
        let nuts = food("Nuts, almonds")
        let foods = [food("Oats, rolled", kcal: 400), food("Milk, whole", kcal: 150)]
        #expect(model.name(of: Moment(entries: [nuts])) == "Nuts, almonds")
        #expect(model.name(of: Moment(entries: foods)) == SavedMeals.suggestedName(foods))
        model.saveMeal(named: "Breakfast", from: foods)
        #expect(model.name(of: Moment(entries: foods)) == "Breakfast")
    }

    @Test func theNowLineHasThreeSavedMealsAtMost() {
        let model = model()
        let then = model.today.adding(days: -1).at(sameTimeAs: Date())
        let foods = ["Oats", "Milk", "Banana", "Coffee"].map { food($0, at: then) }
        model.log(foods)
        for entry in foods { model.saveMeal(named: "Just \(entry.name)", from: [entry]) }
        #expect(model.mealSuggestions.filter(\.usualNow).count == 4)
        let line = model.nowLine(at: Date()).meals
        #expect(line.count == 4, "yesterday's meal, then three of the four saved")
        #expect(line.dropFirst().map(\.id) == model.mealSuggestions.prefix(3).map(\.meal.id.uuidString))
    }

    // MARK: Stamps

    /// Another device's clock runs ahead: an edit here still has to be the newer copy.
    @Test func anEditIsStampedPastACopyFromAClockAhead() throws {
        let model = model()
        let ahead = Date().addingTimeInterval(3600).roundedToMilliseconds
        model.log([food("Oats", updatedAt: ahead)])
        var entry = try #require(model.allEntries(on: model.today).first)
        #expect(entry.updatedAt == ahead)
        entry.nutrients.kcal = 500
        model.update(entry)
        let edited = try #require(model.allEntries(on: model.today).first)
        #expect(edited.nutrients.kcal == 500)
        #expect(edited.updatedAt == ahead.addingTimeInterval(0.001).roundedToMilliseconds)
        #expect(edited.firstLogged == ahead)
    }

    /// Food logged abroad is on the day it was there, whatever day its time is here: a move's Undo
    /// puts it back on that one.
    @Test func undoingAMovePutsAFoodBackOnTheDayItWasOn() throws {
        let model = model()
        let abroad = model.today.adding(days: -4)
        model.log([food("Ramen", at: abroad.adding(days: 1).at(hour: 2, minute: 0), day: abroad)])
        var entry = try #require(model.allEntries(on: abroad).first)
        entry.date = model.today.adding(days: -2).at(hour: 12, minute: 0)
        model.update([entry], message: "Moved 1 food")
        #expect(model.allEntries(on: abroad).isEmpty)
        model.undo(try #require(model.toast))
        #expect(model.allEntries(on: abroad).map(\.name) == ["Ramen"])
    }

    @Test func aMealIsStampedPastItsCopyAndOnlyWhenItChanges() throws {
        let model = model()
        let meal = model.saveMeal(named: "Breakfast", from: [food("Oats"), food("Milk")])
        var ahead = meal
        ahead.updatedAt = Date().addingTimeInterval(3600).roundedToMilliseconds
        model.save(ahead)
        let stored = try #require(model.savedMeal(meal.id))
        #expect(stored.updatedAt == ahead.updatedAt.addingTimeInterval(0.001).roundedToMilliseconds)

        model.rename(stored, to: " Breakfast ")
        #expect(model.savedMeal(meal.id) == stored, "the same name isn't a change")
        model.rename(stored, to: "Brunch")
        #expect(model.savedMeal(meal.id)?.updatedAt == stored.updatedAt.addingTimeInterval(0.001).roundedToMilliseconds)
    }
}
