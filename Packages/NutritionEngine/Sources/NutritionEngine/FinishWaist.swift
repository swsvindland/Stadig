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

    /// The waists a line can be set to, in centimetres. Outside them it's a slip of the keys (a
    /// digit short or one too many), not a waist.
    public static let settable = 40.0...200.0

    /// Whether `value`, typed in `unit`, is a waist a line can be set to.
    public static func accepts(_ value: Double, in unit: LengthUnit) -> Bool {
        value.isFinite && settable.contains(centimetres(value, in: unit))
    }

    /// What the line keeps for `value` typed in the profile's length unit, in centimetres: nil, the
    /// default, when it's the default as shown. In inches the default shown is a rounding of a
    /// rounding (0.46 of 180 cm is 82.8, kept as 83 cm and shown as 32.75 in), so typing it back
    /// would otherwise keep 83.185 cm as the person's own line: a hair off the default, and no
    /// longer following their height.
    public static func kept(_ value: Double, profile: SharedProfile) -> Double? {
        let unit = profile.units.length
        return rounded(value, in: unit) == FinishWaist(own: nil, profile: profile).value ? nil : centimetres(value, in: unit)
    }
}

extension FinishLine {
    /// What there is to say how far the line is by: a tape, or the ask for one.
    private enum Tape {
        /// None to go by, or one that's too old.
        case ask(String)
        case toGo(Double)
    }

    private var tape: Tape {
        guard case .waist = measure, let toGo else { return .ask("Measure your waist in Stadig Lift to see how far your finish line is.") }
        if stale { return .ask("Your last waist measurement is over 8 weeks old. Take a new one in Stadig Lift.") }
        return .toGo(toGo)
    }

    /// Whether `progress` can only ask for a tape.
    var asksForTape: Bool { if case .ask = tape { true } else { false } }

    /// What Plan's phase card says of the line in a cut: how far there is to go from the latest
    /// tape, in whole centimetres or half inches ("6 cm to your finish line"). With no tape to go by
    /// (body fat may set the pace, but only a tape says how far) or one over eight weeks old
    /// (`stale`), it asks for one in Stadig Lift instead.
    public func progress(in unit: LengthUnit) -> String {
        switch tape {
        case .ask(let ask): return ask
        case .toGo(let toGo):
            guard toGo > 0 else { return "Your last tape is at your finish line." }
            let step = unit == .cm ? 1.0 : 0.5
            // Never "0 cm" short of it: that's for a tape at the line.
            let distance = max(step, (unit.fromCentimetres(toGo) / step).rounded() * step)
            return "\(distance.formatted(.number.precision(.fractionLength(0...1)))) \(unit.symbol) to your finish line"
        }
    }
}
