import Foundation
import SystemCore

/// The Log tab's line for a day, in whole numbers: what's left of its calories or over them, or the day's own where there's no
/// calorie target, and the protein beside it. The calories are Today's hero's (`TodayHeroFacts`), so the two can't say one day
/// differently.
public struct DaySummary: Hashable, Sendable {
    /// What the calories are: left of a target or over it, or without one the day's own, eaten so far, logged once some of it is
    /// for later, or planned on a day to come.
    public enum Reading: String, Sendable { case left, over, eaten, logged, planned }

    public var kcal: Int
    public var reading: Reading
    /// Grams left of the target, or over it when `proteinOver`. Nil without a target.
    public var protein: Int?
    public var proteinOver: Bool
    /// Today's food for later, once it's enough to round to a calorie: counted already, not room to spare. Nil on any other day,
    /// where nothing's still to come or all of it is.
    public var planned: Int?
    /// How much of the calorie target is counted, 0 to 1: the ruler. Nil without a target to draw one to.
    public var fraction: Double?

    public init(_ intake: DayIntake, targets: DailyTargets?, day: Day, today: Day) {
        let hero = TodayHeroFacts(targets: targets, intake: intake, showAllMacros: false)
        kcal = hero.calories
        reading =
            switch hero.reading {
            case .left: .left
            case .over: .over
            case .eaten: day > today ? .planned : .eaten
            case .logged: day > today ? .planned : .logged
            }
        let left = targets?.protein.map { LeftOfTarget($0, counted: intake.counted.protein) }
        protein = left?.amount
        proteinOver = left?.isOver ?? false
        planned = day == today ? hero.planned : nil
        fraction = hero.fraction
    }
}
