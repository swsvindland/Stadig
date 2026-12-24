import Foundation
import SystemCore

/// The Log tab's now line: what's worth one tap at the hour it is, the meals of now and then foods. It's taken once a visit and
/// holds still in between, so a food logged stays where it was and doesn't move the next one out from under a thumb.
public struct NowLine: Hashable, Sendable {
    public var meals: [NowLineMeal]
    public var foods: [LogAgainItem]

    /// As many foods as are worth looking through; the logger has the rest.
    public static let foodsAtMost = 10

    /// How long a ranking stays right as the clock moves, where one is kept from an earlier analysis to make the line of. It's
    /// the Android app's: it analyses after a write, not on every visit, and this is as long away as the iPhone counts as a new
    /// visit. The iPhone ranks again whenever it recomputes, so it has no use for it.
    public static let rankingLasts: TimeInterval = 10 * 60

    public init(meals: [NowLineMeal] = [], foods: [LogAgainItem] = []) {
        self.meals = meals
        self.foods = foods
    }

    /// The line at `now`, from Log Again and the saved meals as ranked for then. `eaten` is the log up to now, and `logged` all of
    /// `today`'s, food for later included: what's already planned around now isn't offered again.
    public init(
        at now: Date, logAgain: [LogAgainItem], suggestions: [MealSuggestion], eaten: [FoodEntry], logged: [FoodEntry], today: Day,
        calendar: Calendar = .current
    ) {
        let usual = LogAgain.usual(at: now, entries: eaten, logged: logged, today: today, calendar: calendar)
        self.init(meals: SavedMealEdits.nowLine(usual: usual, suggestions: suggestions), foods: Array(logAgain.prefix(Self.foodsAtMost)))
    }

    public var isEmpty: Bool { meals.isEmpty && foods.isEmpty }

    /// Whether to take it again: for a new visit (or a new day), whose hour is another, and while there's nothing in it, since the
    /// first food ever logged has no order yet.
    public func isDue(newVisit: Bool) -> Bool { newVisit || isEmpty }
}
