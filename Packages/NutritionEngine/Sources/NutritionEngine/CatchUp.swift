import Foundation
import SystemCore

/// Catching up a past day from its usual times (`UsualMeals.missing`): what a tap logs there, and how that's said.
public struct CatchUp: Hashable, Sendable {
    public enum Said: Hashable, Sendable {
        /// A food alone, by its own name.
        case food
        /// One meal, by the name it was saved under, else its foods'.
        case meal(String)
        /// Several, counted.
        case meals(Int)
    }

    /// What was last eaten at each of the times, at that time on the day, for one write with one Undo.
    public var entries: [FoodEntry]
    public var said: Said

    /// `usual` is the one meal tapped, or everything still missing. Nil when that's nothing.
    public init?(_ usual: [UsualMeal], savedMeals: [SavedMeal], calendar: Calendar = .current) {
        guard let first = usual.first else { return nil }
        entries = usual.flatMap { LogAgain.copy($0.latest, to: $0.time, calendar: calendar) }
        if usual.count > 1 {
            said = .meals(usual.count)
        } else {
            said = entries.count == 1 ? .food : .meal(SavedMeals.name(of: first.latest, in: savedMeals))
        }
    }

    /// Whether all of `missing` is offered in one tap as well: one meal has its own.
    public static func offersAll(_ missing: [UsualMeal]) -> Bool { missing.count > 1 }
}
