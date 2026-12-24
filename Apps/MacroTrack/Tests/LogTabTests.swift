import Foundation
import NutritionEngine
import SwiftUI
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// Which day and tab the app is on: one day, kept by the Log tab and Foods, and let go of anywhere
/// else, so a food never lands on a day nobody's looking at.
@MainActor
struct LogTabTests {
    func model() -> AppModel {
        let model = TestEnvironment().model()
        model.onboard()
        return model
    }

    var yesterdayIn: (AppModel) -> Day { { $0.today.adding(days: -1) } }

    /// Today too: food logged for later is the plan for the rest of the day, not room to spare.
    @Test func aDaysLineCountsAllOfItsFoodOnAnyDay() {
        let intake = DayIntake(eaten: Nutrients(kcal: 500, protein: 0, carbs: 0, fat: 0), later: Nutrients(kcal: 300, protein: 0, carbs: 0, fat: 0))
        #expect(intake.counted.kcal == 800)
    }

    @Test func leavingTheLogGoesBackToToday() {
        let model = model()
        model.show(day: yesterdayIn(model))
        #expect(model.tab == .log)
        #expect(model.selectedDay == yesterdayIn(model))

        model.tab = .plan

        #expect(model.selectedDay == model.today)
    }

    @Test func leavingFoodsGoesBackToTodayToo() {
        let model = model()
        model.tab = .foods
        model.selectedDay = yesterdayIn(model)
        model.tab = .today
        #expect(model.selectedDay == model.today)
    }

    @Test func betweenTheLogAndFoodsTheDayStays() {
        let model = model()
        model.show(day: yesterdayIn(model))
        model.tab = .foods
        #expect(model.selectedDay == yesterdayIn(model))
        model.tab = .log
        #expect(model.selectedDay == yesterdayIn(model))
    }

    @Test func aWhileAwayComesBackToToday() {
        let model = model()
        model.show(day: yesterdayIn(model))
        let anchors = model.logAnchorRequest
        let left = Date()

        model.wentToBackground(at: left)
        model.cameToFront(at: left.addingTimeInterval(AppModel.awayLimit))

        #expect(model.selectedDay == model.today)
        #expect(model.logAnchorRequest == anchors + 1)
    }

    @Test func aGlanceAwayStaysPut() {
        let model = model()
        model.show(day: yesterdayIn(model))
        let left = Date()
        model.wentToBackground(at: left)
        model.cameToFront(at: left.addingTimeInterval(AppModel.awayLimit - 1))
        #expect(model.selectedDay == yesterdayIn(model))
    }

    @Test func aLoggerLeftOpenKeepsItsDay() {
        let model = model()
        model.show(day: yesterdayIn(model))
        model.openLogger(.quickAdd)
        let left = Date()
        model.wentToBackground(at: left)
        model.cameToFront(at: left.addingTimeInterval(AppModel.awayLimit * 2))
        #expect(model.selectedDay == yesterdayIn(model))
    }

    /// The Mac says so twice when it's behind another app and then gets hidden: the time away runs
    /// from the first.
    @Test func aWhileAwayRunsFromTheFirstSignOfLeaving() {
        let model = model()
        model.show(day: yesterdayIn(model))
        let left = Date(timeIntervalSinceReferenceDate: 800_000_000)

        model.wentToBackground(at: left)
        model.wentToBackground(at: left.addingTimeInterval(AppModel.awayLimit - 1))
        model.cameToFront(at: left.addingTimeInterval(AppModel.awayLimit))

        #expect(model.selectedDay == model.today)
    }

    /// Coming back says so twice too, on the Mac: the second is for the same return, not a new one.
    @Test func comingBackOnceMovesTheDayOnce() {
        let model = model()
        model.show(day: yesterdayIn(model))
        let left = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let back = left.addingTimeInterval(AppModel.awayLimit)
        model.wentToBackground(at: left)
        model.cameToFront(at: back)
        let anchors = model.logAnchorRequest

        model.show(day: yesterdayIn(model))
        model.cameToFront(at: back)

        #expect(model.selectedDay == yesterdayIn(model))
        #expect(model.logAnchorRequest == anchors)
    }

    @Test func comingToTheFrontWithoutHavingLeftDoesNothing() {
        let model = model()
        model.show(day: yesterdayIn(model))
        model.cameToFront()
        #expect(model.selectedDay == yesterdayIn(model))
    }

    /// What a past day's foot takes goes on that day, and leaves today alone.
    @Test func aPastDaysDosesAndWaterGoOnThatDay() throws {
        let model = model()
        let yesterday = yesterdayIn(model)
        let facts = SupplementFacts(
            id: "custom:Multi", name: "Multi", unit: "tablet", ingredients: [SupplementIngredient(name: "Zinc", amount: 11, unit: "mg")],
            source: .custom)
        model.store.save(Supplement(facts: facts, doses: [Dose(time: .morning, count: 1)]))
        model.reload()
        model.show(day: yesterday)

        model.take(model.doses(on: yesterday), on: yesterday)
        model.addWater(ml: 250)
        model.setState(.partial, for: yesterday)

        #expect(model.doses(on: yesterday).map(\.taken) == [true])
        #expect(model.doses(on: model.today).map(\.taken) == [false])
        #expect(Day(try #require(model.water.last).date) == yesterday)
        #expect(model.state(of: yesterday) == .partial)
        #expect(model.state(of: model.today) == nil)
    }

    /// Chips hold still once they're there: a food logged doesn't move the next one out from under
    /// a thumb, whatever happens to the row meanwhile. Going away is where they're taken again.
    @Test func logAgainsOrderHoldsUntilTheNextVisit() throws {
        let model = model()
        let day = yesterdayIn(model)
        func food(_ name: String, kcal: Double) -> FoodEntry {
            FoodEntry(
                date: day.at(hour: 8, minute: 0), name: name, amountLabel: "1", nutrients: Nutrients(kcal: kcal, protein: 1, carbs: 1, fat: 1),
                source: .search)
        }
        model.log([food("Oats", kcal: 300), food("Yogurt", kcal: 120)])
        let before = model.logAgainChips.map(\.template.name)
        #expect(Set(before) == ["Oats", "Yogurt"], "it fills itself with nothing there yet")
        let last = try #require(before.last)

        // The lower chip, tapped again and again, climbs the ranking but not the row.
        for _ in 0..<6 { model.logAgain(try #require(model.logAgainChips.first { $0.template.name == last })) }
        #expect(model.logAgain.first?.template.name == last)
        #expect(model.logAgainChips.map(\.template.name) == before)

        // As on the Mac, where switching apps never reaches the scene phase's background.
        model.wentToBackground()
        #expect(model.logAgainChips.first?.template.name == last)
    }

    @Test func logAgainsOrderIsTakenOnChangingTab() throws {
        let model = model()
        let day = yesterdayIn(model)
        func food(_ name: String, kcal: Double) -> FoodEntry {
            FoodEntry(
                date: day.at(hour: 8, minute: 0), name: name, amountLabel: "1", nutrients: Nutrients(kcal: kcal, protein: 1, carbs: 1, fat: 1),
                source: .search)
        }
        model.log([food("Oats", kcal: 300), food("Yogurt", kcal: 120)])
        let last = try #require(model.logAgainChips.last)
        for _ in 0..<6 { model.logAgain(last) }

        model.tab = .log
        #expect(model.logAgainChips.first?.template.name == last.template.name)
    }

    /// Ten foods at most, after the meals eaten around now: the recent day's, then saved ones. Both are held for the visit.
    @Test func theNowRowIsTheMealsOfNowThenTenFoods() throws {
        let model = model()
        func food(_ name: String, kcal: Double, hoursAgo: Double) -> FoodEntry {
            FoodEntry(
                date: Date().addingTimeInterval(-hoursAgo * 3600), name: name, amountLabel: "1",
                nutrients: Nutrients(kcal: kcal, protein: 1, carbs: 1, fat: 1), source: .search)
        }
        #expect(model.logAgainChips.isEmpty && model.nowLineMeals.isEmpty)
        // A saved meal two days ago at this hour, two other foods yesterday, and more foods than fit.
        let toast = [food("Toast", kcal: 150, hoursAgo: 48.01), food("Egg", kcal: 80, hoursAgo: 48)]
        model.log(toast + (1...9).map { food("Food \($0)", kcal: 100, hoursAgo: 60 + Double($0) * 0.1) })
        model.saveMeal(named: "Eggs on toast", from: toast)
        model.log([food("Oats", kcal: 300, hoursAgo: 24.01), food("Yogurt", kcal: 120, hoursAgo: 24)])
        model.wentToBackground()
        #expect(model.logAgain.count == 12)
        #expect(model.logAgainChips == Array(model.logAgain.prefix(10)))
        func names() -> [String] {
            model.nowLineMeals.map { chip in
                switch chip {
                case .sameAs(let moment): moment.entries.map(\.name).joined(separator: "+")
                case .saved(let meal): meal.name
                }
            }
        }
        #expect(names() == ["Oats+Yogurt", "Eggs on toast"])

        // Eaten now, the recent day's isn't offered any more, but its chip stays until the next visit.
        model.log(try #require(model.nowLineMeals.first))
        #expect(model.usualMoment(at: Date()) == nil)
        #expect(names() == ["Oats+Yogurt", "Eggs on toast"])
        model.wentToBackground()
        #expect(names() == ["Eggs on toast"])
    }

    @Test func theColumnsNeedRoomAndOrdinaryText() {
        #expect(LogColumns.fit(width: 600, textSize: .large))
        #expect(LogColumns.fit(width: 600, textSize: .xxxLarge), "these still fit, scaled")
        #expect(!LogColumns.fit(width: 519, textSize: .large), "beside a pane in the smallest window")
        #expect(!LogColumns.fit(width: 900, textSize: .accessibility1), "no scale factor saves these")
    }

    @Test func theLastTabComesBackOnTheNextLaunch() throws {
        let defaults = try #require(UserDefaults(suiteName: "LogTabTests-\(UUID().uuidString)"))
        let environment = TestEnvironment()
        func launched() -> AppModel {
            AppModel(
                store: environment.store, shared: environment.shared, widgetURL: environment.widgetURL, defaults: defaults, catalog: Catalogs.food,
                supplementCatalog: nil)
        }
        let first = launched()
        first.onboard()
        #expect(first.tab == .today)
        first.tab = .log

        #expect(launched().tab == .log)
    }

    @Test func aLinkGoesToTodayWhateverTheLogShows() throws {
        let model = model()
        model.show(day: yesterdayIn(model))
        DeepLink.open(try #require(URL(string: "macrotrack://quickadd")), model: model)
        #expect(model.selectedDay == model.today)
        #expect(model.logger == .quickAdd)
    }

    @Test func aNarrowWindowFallsBackToWhatTheTabBarHas() {
        #expect(AppTab.foods.compactFallback == .log)
        #expect(AppTab.mealPlan.compactFallback == .plan)
        #expect(AppTab.history.compactFallback == .progress)
        #expect(AppTab.log.compactFallback == .log)
        #expect(!AppTab.log.isSidebarOnly)
    }

    @Test func aReminderLeavesTheLogTab() {
        let model = model()
        model.tab = .log
        model.showDoses()
        #expect(model.tab == .today, "supplements are off here, so there's no tab of theirs")
    }

    /// Monday's reminder, tapped on Tuesday with the app already on Today: the tab doesn't change, so
    /// nothing else brings the day back, and a Log again chip would land on Monday.
    @Test func aReminderFromAnEarlierDayLeavesNoDayBehindToday() throws {
        let model = model()
        model.tab = .today
        model.selectedDay = yesterdayIn(model)

        model.showDoses()

        #expect(model.tab == .today)
        #expect(model.selectedDay == model.today)
        #expect(Day(model.logDate()) == model.today)
    }

    @Test func theMenusKeepToTheirOrder() {
        #expect(AppTab.allCases.firstIndex(of: .log) == 1, "⌘2")
        #expect(AppTab.allCases.firstIndex(of: .foods) == 2, "⌘3")
        #expect(AppTab.allCases.firstIndex(of: .history) == 7, "⌘8")
    }

    /// Just after midnight a time picked last night is on another day than the one selected, and
    /// that's the day the food goes on.
    @Test func quickAddNamesTheDayItsFoodLandsOn() {
        let model = model()
        #expect(model.quickAddNote.contains("toward today"))

        let lastNight = yesterdayIn(model).at(hour: 23, minute: 30)
        model.openLogger(.quickAdd, at: lastNight)
        #expect(model.selectedDay == model.today)
        #expect(model.quickAddNote.contains("toward yesterday"))

        model.quickAdd(name: "Toast", nutrients: Nutrients(kcal: 200, protein: 8, carbs: 30, fat: 4))
        #expect(model.allEntries(on: yesterdayIn(model)).map(\.name).contains("Toast"))
    }

    @Test func quickAddNamesASelectedDayToo() {
        let model = model()
        model.show(day: yesterdayIn(model))
        #expect(model.quickAddNote.contains("toward yesterday"))
        let earlier = model.today.adding(days: -3)
        model.selectedDay = earlier
        #expect(model.quickAddNote.contains("toward \(Format.day(earlier))"))
    }

    @Test func aDaysTargetsAreThoseOfThatDay() throws {
        let model = model()
        let plan = try #require(model.recommendation)
        model.start(plan)
        #expect(model.targets(on: model.today)?.kcal == model.analysis?.targets.kcal)
        // Long before the plan began: only protein.
        let old = model.today.adding(days: -200)
        #expect(model.targets(on: old)?.kcal == nil)
        #expect(model.targets(on: old)?.protein != nil)
    }

    /// Yesterday's banana and coffee at this time of day: the meal the now line offers again.
    func yesterdaysBreakfast(_ model: AppModel) throws -> [FoodEntry] {
        let at = model.today.adding(days: -1).at(sameTimeAs: Date())
        let foods = [
            try model.entry(foodID: Foods.bananaID, grams: 120, date: at),
            try model.entry(foodID: Foods.coffeeID, grams: 237, date: at.addingTimeInterval(1)),
        ]
        model.log(foods)
        return foods
    }

    /// "sameAs" or "saved Name", so a list reads in one line.
    func described(_ chips: [NowLineMeal]) -> [String] {
        chips.map {
            switch $0 {
            case .sameAs: "sameAs"
            case .saved(let meal): "saved \(meal.name)"
            }
        }
    }

    @Test func theNowLineLeadsWithTheMealsOfNow() throws {
        let model = model()
        let foods = try yesterdaysBreakfast(model)
        // Not the whole of yesterday's meal, so no match for it, but eaten at this hour all the same.
        model.saveMeal(named: "Banana", from: [foods[0]])
        model.tab = .log

        #expect(described(model.nowLineMeals) == ["sameAs", "saved Banana"])
    }

    @Test func aSavedMealIsOfferedOnceByName() throws {
        let model = model()
        let foods = try yesterdaysBreakfast(model)
        model.saveMeal(named: "Breakfast", from: foods)
        model.tab = .log

        #expect(described(model.nowLineMeals) == ["saved Breakfast"])
    }

    @Test func aMealChipLogsTheMeal() throws {
        let model = model()
        _ = try yesterdaysBreakfast(model)
        model.tab = .log
        let before = model.entries.count
        let chip = try #require(model.nowLineMeals.first)

        model.log(chip)

        #expect(model.entries.count == before + 2)
        #expect(model.toast?.message.hasPrefix("Logged 2 foods again") == true)
        model.undo(try #require(model.toast))
        #expect(model.entries.count == before)
    }

    /// The meal chips hold still for the visit as the food chips do: one logged stays where it was,
    /// for another tap or for the next chip not to slide under the thumb, though breakfast is now
    /// logged near now. The next visit has nothing to offer again.
    @Test func theMealChipsHoldStillUntilTheNextVisit() throws {
        let model = model()
        _ = try yesterdaysBreakfast(model)
        model.tab = .log
        let chip = try #require(model.nowLineMeals.first)

        model.log(chip)

        #expect(model.nowLineMeals.map(\.id) == [chip.id])
        model.wentToBackground()
        #expect(model.nowLineMeals.isEmpty, "today's breakfast is logged: nothing of yesterday's to offer")
    }

    /// The chips were worked out as the app went away, for a time that's gone by the time it's back:
    /// at 3 PM they'd still offer breakfast. Coming back after a new visit works them out again. The
    /// clock is passed in; `Date()` only stands for the hour the breakfast was eaten at.
    @Test func comingBackAfterAWhileTakesTheMealChipsForThatHour() throws {
        let model = model()
        _ = try yesterdaysBreakfast(model)
        model.tab = .log
        #expect(!model.nowLineMeals.isEmpty)
        let left = Date()
        model.wentToBackground(at: left)
        #expect(!model.nowLineMeals.isEmpty, "going away leaves them")

        let back = left.addingTimeInterval(5 * 3600)
        model.cameToFront(at: back)
        model.refreshDay(now: back)

        #expect(model.nowLineMeals.isEmpty, "five hours on, breakfast isn't the meal of now")
    }

    /// The Mac's activation and an iPad's `appearsActive` call `cameToFront` and nothing else, so it
    /// takes the chips itself, and a later recompute (a food logged) leaves them be.
    @Test func comingBackAloneTakesTheChipsOnceAndThenTheyHold() throws {
        let model = model()
        _ = try yesterdaysBreakfast(model)
        model.tab = .log
        let left = Date()
        model.wentToBackground(at: left)
        let back = left.addingTimeInterval(5 * 3600)

        model.cameToFront(at: back)
        #expect(model.nowLineMeals.isEmpty, "retaken for five hours on, with no refreshDay after")

        // An unrelated recompute (a food logged runs one), at the real clock, which is breakfast's
        // hour: it would bring the chip back if the flag were still set.
        model.recompute()
        #expect(model.nowLineMeals.isEmpty, "held for the visit")
    }

    @Test func aGlanceAwayKeepsTheMealChips() throws {
        let model = model()
        _ = try yesterdaysBreakfast(model)
        model.tab = .log
        let chips = model.nowLineMeals.map(\.id)
        let left = Date()

        model.wentToBackground(at: left)
        let back = left.addingTimeInterval(AppModel.awayLimit - 1)
        model.cameToFront(at: back)
        model.refreshDay(now: back)

        #expect(model.nowLineMeals.map(\.id) == chips)
    }

    /// Past midnight the app comes up on the new day with last night's chips still in hand.
    @Test func aNewDayTakesTheChipsAgain() throws {
        let model = model()
        _ = try yesterdaysBreakfast(model)
        model.tab = .log
        let chip = try #require(model.nowLineMeals.first)
        model.log(chip)
        #expect(model.nowLineMeals.map(\.id) == [chip.id], "held for the visit")

        // `Day.today` reads the real clock, so a rollover is made by putting `today` a day behind, as it
        // is when the app's been open past midnight.
        model.today = model.today.adding(days: -1)
        model.refreshDay()

        #expect(model.nowLineMeals.isEmpty, "today's breakfast is logged: nothing of yesterday's to offer")
    }
}
