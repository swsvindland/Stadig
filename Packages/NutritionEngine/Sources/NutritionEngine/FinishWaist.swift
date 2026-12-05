import Foundation
import SystemCore

/// The finish line's waist as the person sets and reads it: in their length unit, to the step it's
/// set in there, half a centimetre or a quarter inch. Kept in centimetres (`MacroSettings`), so a
/// line set in inches comes back as it was typed.
public struct FinishWaist: Hashable, Sendable {
    /// In `unit`, to its step.
    public var value: Double
    public var unit: LengthUnit
    /// The default line, 0.46 of height, rather than the person's own.
    public var isDefault: Bool

    public init(value: Double, unit: LengthUnit, isDefault: Bool) {
        self.value = value
        self.unit = unit
        self.isDefault = isDefault
    }

    /// A waist in centimetres, in `unit` to its step.
    public init(cm: Double, unit: LengthUnit, isDefault: Bool) {
        self.init(value: Self.rounded(unit.fromCentimetres(cm), in: unit), unit: unit, isDefault: isDefault)
    }

    /// The line for `profile`, in its length unit: the person's own waist (`own`, centimetres), or
    /// the default from their height.
    public init(own: Double?, profile: SharedProfile) {
        self.init(cm: FinishLine.waistCm(own: own, profile: profile), unit: profile.units.length, isDefault: own == nil)
    }

    /// The step a waist is set and shown in.
    public static func step(_ unit: LengthUnit) -> Double { unit == .cm ? 0.5 : 0.25 }

    /// What a waist typed in `unit` keeps: centimetres, from the value taken to its step.
    public static func centimetres(_ value: Double, in unit: LengthUnit) -> Double { unit.toCentimetres(rounded(value, in: unit)) }

    static func rounded(_ value: Double, in unit: LengthUnit) -> Double {
        let step = step(unit)
        return (value / step).rounded() * step
    }
}
