import Foundation

/// One thing a cardio piece is measured in: how it's shown, how it steps and where it can sit. Values are
/// stored metric (distance in metres, speed in km/h, paces in seconds per 500 m or per km); kilometres or
/// miles is a display choice, so `mileStep` is the step as shown in miles.
public struct CardioMeasure: Hashable, Codable, Sendable {
    public enum Unit: String, Codable, Sendable, CaseIterable {
        case level, speed, splitPace, pace, skips, floors, metres, distance, rounds
    }

    public var unit: Unit
    /// As shown in metric: levels, km/h, seconds, skips, floors, metres, km, rounds.
    public var step: Double
    /// As shown in miles (mph, seconds a mile, miles); nil where the unit is the same everywhere.
    public var mileStep: Double?
    /// In stored units.
    public var range: ClosedRange<Double>
    /// In stored units: where a blank control begins when it's first stepped.
    public var start: Double
    public var label: String
    /// The two paces: fewer seconds is the harder piece.
    public var lowerIsHarder: Bool

    public init(
        unit: Unit, step: Double, mileStep: Double? = nil, range: ClosedRange<Double>, start: Double, label: String, lowerIsHarder: Bool = false
    ) {
        self.unit = unit
        self.step = step
        self.mileStep = mileStep
        self.range = range
        self.start = start
        self.label = label
        self.lowerIsHarder = lowerIsHarder
    }
}

/// What a conditioning entry asks for and takes back: an intensity and an amount.
public struct CardioSpec: Hashable, Codable, Sendable {
    /// A setting noted and carried over from one time to the next, never progressed.
    public enum Setting: String, Codable, Sendable, CaseIterable { case incline, easyInterval }

    public var intensity: CardioMeasure
    public var amount: CardioMeasure
    public var setting: Setting?

    public init(intensity: CardioMeasure, amount: CardioMeasure, setting: Setting? = nil) {
        self.intensity = intensity
        self.amount = amount
        self.setting = setting
    }
}
