import Foundation
import SystemCore

/// What the logger offers for a time that isn't now: the foods and meals eaten around then, and
/// what was eaten then on another recent day.
public struct TimedSuggestions: Sendable {
    public var time: Date
    public var logAgain: [LogAgainItem]
    public var meals: [MealSuggestion]
    /// "Same as yesterday" for that time, while that day has nothing logged near it.
    public var usual: Moment?

    /// Ranked for `time`, with days ago counted from `now`. `entries` is what's been eaten, a food
    /// corrected since at the person's numbers, so a suggestion says what a tap logs. `asLogged` is
    /// the log as it stands, food for later included, on the days around `time` at least: what's
    /// already planned then isn't offered again.
    public init(at time: Date, now: Date, today: Day, entries: [FoodEntry], asLogged: [FoodEntry], meals: [SavedMeal], calendar: Calendar) {
        let day = Day(time, calendar: calendar)
        // The day and those beside it: a time ranked for reaches across midnight either way.
        let around = asLogged.filter { abs($0.day.days(until: day)) <= 1 }
        self.time = time
        logAgain = LogAgain.rank(entries, now: now, at: time, calendar: calendar)
        self.meals = SavedMeals.rank(meals, entries: entries, logged: around, now: now, at: time, calendar: calendar)
        usual = LogAgain.usual(at: time, entries: entries, logged: around.filter { $0.day == day }, today: today, calendar: calendar)
    }
}
