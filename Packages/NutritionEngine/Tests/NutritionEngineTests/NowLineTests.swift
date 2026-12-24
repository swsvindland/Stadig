import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What the Log tab's now line is made of, and when it's taken again.
@Suite("The now line")
struct NowLineTests {
    let today = Day(year: 2026, month: 3, day: 26)

    /// The line at 8:30 after two weeks of oats and yogurt at 8, one breakfast on toast, and a food at each hour of an evening.
    func line(logged: [FoodEntry] = [], in zone: TestZone) -> NowLine {
        let now = zone.at(today, 8, 30)
        var eaten = (1...12).map { zone.food("Food \($0)", zone.at(today.adding(days: -14), 10 + $0)) }
        let toast = [zone.food("Toast", zone.at(today.adding(days: -9), 8)), zone.food("Egg", zone.at(today.adding(days: -9), 8, 1))]
        eaten += toast
        for back in 1...2 {
            let day = today.adding(days: -back)
            eaten += [zone.food("Oats", zone.at(day, 8)), zone.food("Yogurt", zone.at(day, 8, 1))]
        }
        eaten += logged.filter { $0.date <= now }
        let meals = [SavedMeal(name: "Eggs on toast", from: toast, updatedAt: zone.at(today, 7))]
        return NowLine(
            at: now, logAgain: LogAgain.rank(eaten, now: now, calendar: zone.calendar),
            suggestions: SavedMeals.rank(meals, entries: eaten, logged: logged, now: now, calendar: zone.calendar), eaten: eaten, logged: logged,
            today: today, calendar: zone.calendar)
    }

    func names(_ line: NowLine) -> [String] {
        line.meals.map { meal in
            switch meal {
            case .sameAs(let moment): moment.entries.map(\.name).joined(separator: "+")
            case .saved(let meal): meal.name
            }
        }
    }

    @Test(arguments: TestZone.both) func theMealsOfNowLeadTenFoods(in zone: TestZone) {
        let line = line(in: zone)
        #expect(names(line) == ["Oats+Yogurt", "Eggs on toast"])
        #expect(line.foods.count == 10)
        #expect(Set(line.foods.prefix(2).map(\.template.name)) == ["Oats", "Yogurt"])
        #expect(line.foods.map(\.score) == line.foods.map(\.score).sorted(by: >))
    }

    /// Eaten already, or planned for a little later: the recent day's isn't offered on top of it.
    @Test(arguments: TestZone.both, [8, 9]) func whatsLoggedAroundNowLeavesTheRecentDaysOut(in zone: TestZone, hour: Int) {
        #expect(names(line(logged: [zone.food("Porridge", zone.at(today, hour, 15))], in: zone)) == ["Eggs on toast"])
    }

    @Test func itsTakenOnceAVisit() {
        #expect(NowLine().isEmpty && NowLine().isDue(newVisit: false), "the first food ever logged has no order yet")
        let taken = line(in: .newYork)
        #expect(!taken.isDue(newVisit: false))
        #expect(taken.isDue(newVisit: true))
        #expect(!NowLine(meals: taken.meals).isDue(newVisit: false))
        #expect(!NowLine(foods: taken.foods).isDue(newVisit: false))
    }
}
