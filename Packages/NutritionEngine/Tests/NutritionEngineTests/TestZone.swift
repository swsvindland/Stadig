import Foundation
import NutritionEngine
import SystemCore

/// Where a test's days are. A rule that reads the device's time zone, when it was given a calendar,
/// passes on a machine that's in that calendar's zone. So the log's suites run in two, half a day
/// apart, and one of them is never the machine's.
struct TestZone: CustomStringConvertible, Sendable {
    static let newYork = TestZone("America/New_York")
    static let both = [newYork, TestZone("Asia/Tokyo")]

    let calendar: Calendar

    init(_ identifier: String) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier)!
        self.calendar = calendar
    }

    var description: String { calendar.timeZone.identifier }

    func at(_ day: Day, _ hour: Int, _ minute: Int = 0) -> Date { day.at(hour: hour, minute: minute, calendar: calendar) }

    /// A food eaten and logged at `date`, on the day that is here unless `day` says otherwise.
    func food(_ name: String, _ date: Date, kcal: Double = 300, day: Day? = nil, updatedAt: Date? = nil) -> FoodEntry {
        FoodEntry(
            date: date, day: day ?? Day(date, calendar: calendar), name: name, foodID: "usda:\(name)", amountLabel: "1 serving",
            nutrients: Nutrients(kcal: kcal, protein: kcal / 20, carbs: kcal / 8, fat: kcal / 30), source: .search, updatedAt: updatedAt ?? date)
    }
}
