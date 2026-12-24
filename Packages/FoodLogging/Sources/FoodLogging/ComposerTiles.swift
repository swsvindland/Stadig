import Foundation
import NutritionEngine
import SystemCore

/// The one-tap foods: what goes with the meal being eaten (one that ended under 45 minutes
/// ago), else what's usually eaten around now. Neither offers what's in that meal already.
public struct ComposerTiles: Sendable {
    /// The meal's main food, lowercased: "chicken" for "Goes with chicken". Nil when they're what's
    /// usually eaten around now.
    public var goesWith: String?
    /// Four at most, best first.
    public var foods: [LogAgainItem]

    /// `today` is today's log, food for later and all, `entries` the whole of it that suggestions are
    /// made from, and `logAgain` what's usual now (`LogAgain.rank`). Days are `calendar`'s.
    public init(today: [FoodEntry], entries: [FoodEntry], logAgain: [LogAgainItem], now: Date, calendar: Calendar) {
        let today = today.filter { $0.date <= now }
        let open = Timeline.moments(today).last.flatMap { now.timeIntervalSince($0.end) < Timeline.gap ? $0 : nil }
        let inMeal = Set(open?.entries.map(Self.key) ?? [])
        var offered: [LogAgainItem] = []
        if let open {
            offered = GoesWith.rank(with: open.entries, entries: entries, now: now, calendar: calendar)
                .filter { !inMeal.contains(Self.key($0.template)) }
        }
        // Named for the meal's main food, the one with the most calories: "Goes with chicken", not
        // with the coffee after it.
        if !offered.isEmpty, let main = open?.entries.max(by: { $0.nutrients.kcal < $1.nutrients.kcal }) {
            goesWith = FoodLabel.title(main.name).lowercased()
        } else {
            goesWith = nil
            offered = logAgain.filter { !inMeal.contains(Self.key($0.template)) }
        }
        foods = Array(offered.prefix(4))
    }

    private static func key(_ entry: FoodEntry) -> String { entry.foodID ?? entry.name.lowercased() }
}
