import Foundation
import SystemCore

/// The line over the keyboard while food is typed, in whole numbers: what's left of the day now, and after what's typed. Unlike the
/// day's own line (`DaySummary`) it goes below nothing rather than saying "over", so that its two numbers are of one kind.
public struct TypingSummary: Hashable, Sendable {
    /// `left` of a calorie target, or `logged` without one.
    public var reading: DaySummary.Reading
    /// Calories now: below 0 once more than the target is counted.
    public var now: Int
    /// Calories with what's typed. Nil while nothing typed adds food.
    public var after: Int?
    /// How much of the calorie target is counted once what's typed is in, 0 to 1: the ruler. Nil without a target to draw one to.
    public var fraction: Double?
    /// Grams left of each target once what's typed is in, never less than none. Nil without a target.
    public var protein: Int?
    public var carbs: Int?
    public var fat: Int?

    /// `counted` is all the day's food, what's logged for later included (`DayIntake.counted`), and `adding` what's typed.
    public init(targets: DailyTargets?, counted: Nutrients, adding: Nutrients?) {
        let total = counted + (adding ?? .zero)
        let target = targets?.kcal
        func calories(_ counted: Double) -> Int { Int(whole: target.map { $0 - counted } ?? counted) }
        func left(_ target: Double?, _ counted: Double) -> Int? { target.map { Int(whole: max(0, $0 - counted)) } }
        reading = target == nil ? .logged : .left
        now = calories(counted.kcal)
        after = adding == nil ? nil : calories(total.kcal)
        fraction = target.flatMap { $0 > 0 ? share(total.kcal, of: $0) : nil }
        protein = left(targets?.protein, total.protein)
        carbs = left(targets?.carbs, total.carbs)
        fat = left(targets?.fat, total.fat)
    }
}
