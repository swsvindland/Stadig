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
    public static func label(_ value: Double, unit: PortionUnit, locale: Locale = .current) -> String {
        let words = words(value, unit: unit, locale: locale)
        return words.unit.map { "\(words.number) \($0)" } ?? words.number
    }

    /// `label` with its unit apart, nil for a count on its own: for a screen that puts the phone's own marks in the number.
    public static func words(_ value: Double, unit: PortionUnit, locale: Locale = .current) -> (number: String, unit: String?) {
        guard unit.kind == .mass || unit.kind == .volume else { return (number(value, locale: locale), nil) }
        return (FoodUnits.format(value, unit), FoodUnits.unitLabel(count: value, unit: unit))
    }

    /// The same for an entry with no unit, as multiples of what was logged.
    public static let multipliers: [Double] = [0.5, 1, 1.5, 2]

    /// Half, one, one and a half and two times: what a person sees for an entry with no food.
    public static func label(multiplier: Double, locale: Locale = .current) -> String { "\(number(multiplier, locale: locale))×" }

    /// A count as people read it, to two decimals: the apps' `Format.number`, which a package can't see.
    public static func number(_ value: Double, locale: Locale = .current) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).locale(locale))
    }
}
