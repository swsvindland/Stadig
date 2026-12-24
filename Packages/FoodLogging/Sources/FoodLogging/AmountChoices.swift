import FoodDatabase
import Foundation

/// The 0.5–2× choices on an amount.
public enum AmountChoices {
    /// Half, one, one and a half and two of the usual amount, each rounded the way that unit is
    /// measured (quarters of a cup or a portion, tenths of an ounce or a pound, whole grams),
    /// without repeats.
    public static func quick(base: Double, unit: PortionUnit) -> [Double] {
        var seen = Set<Double>()
        return [0.5, 1, 1.5, 2].map { FoodUnits.convert(base * $0, from: unit, to: unit) }.filter { $0.isFinite && seen.insert($0).inserted }
    }

    /// A weight or volume with its unit ("0.5 lb", "150 g"), a count of portions on its own.
    public static func label(_ value: Double, unit: PortionUnit) -> String {
        unit.kind == .mass || unit.kind == .volume ? FoodUnits.label(count: value, unit: unit) : number(value)
    }

    /// The same for an entry with no unit, as multiples of what was logged.
    public static let multipliers: [Double] = [0.5, 1, 1.5, 2]

    /// Half, one, one and a half and two times: what a person sees for an entry with no food.
    public static func label(multiplier: Double) -> String { "\(number(multiplier))×" }

    /// A count as people read it, to two decimals: the apps' `Format.number`, which a package can't see.
    static func number(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...2))) }
}
