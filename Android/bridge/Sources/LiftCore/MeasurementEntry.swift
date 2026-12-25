import BridgeSupport
import Foundation
import SystemCore

// What the tape's sheet edits, and how a size typed in it is read. A draft keeps each as it's stored, in centimetres, kilograms and percent,
// so one nobody typed in is never rounded to what its field shows.

/// One of the sizes the sheet has, by `BodyMeasurements`' own name for it.
enum MeasurementField: String, CaseIterable {
    // As the sheet has them, top to bottom.
    case neckCm, shouldersCm, chestCm, waistCm, naturalWaistCm, hipsCm, glutesCm
    case armLeftCm, armRightCm, thighLeftCm, thighRightCm, calfLeftCm, calfRightCm
    /// From before both sides were measured.
    case armCm, thighCm, calfCm
    case weightKg, bodyFatPercent

    var path: WritableKeyPath<BodyMeasurements, Double?> {
        switch self {
        case .neckCm: \.neckCm
        case .shouldersCm: \.shouldersCm
        case .chestCm: \.chestCm
        case .waistCm: \.waistCm
        case .naturalWaistCm: \.naturalWaistCm
        case .hipsCm: \.hipsCm
        case .glutesCm: \.glutesCm
        case .armLeftCm: \.armLeftCm
        case .armRightCm: \.armRightCm
        case .thighLeftCm: \.thighLeftCm
        case .thighRightCm: \.thighRightCm
        case .calfLeftCm: \.calfLeftCm
        case .calfRightCm: \.calfRightCm
        case .armCm: \.armCm
        case .thighCm: \.thighCm
        case .calfCm: \.calfCm
        case .weightKg: \.weightKg
        case .bodyFatPercent: \.bodyFatPercent
        }
    }

    /// Whether it's a reading with no side, which nobody takes any more.
    var isUnsided: Bool { Limb.allCases.contains { BodyMeasurements.unsided($0) == path } }

    /// Whether the sheet has a row for it. One with no side is there to put right, while the check-in that's `stored` has it: emptied, its
    /// row stays until that's saved, for a slip to be typed again.
    func isOffered(in measurements: BodyMeasurements, over stored: BodyMeasurements?) -> Bool {
        !isUnsided || measurements[keyPath: path] != nil || stored?[keyPath: path] != nil
    }

    /// The field as a number of the person's, and back.
    private func shown(_ stored: Double, _ units: UnitPreference) -> Double {
        switch self {
        case .weightKg: units.weight.fromKilograms(stored)
        case .bodyFatPercent: stored
        default: units.length.fromCentimetres(stored)
        }
    }

    private func stored(_ typed: Double, _ units: UnitPreference) -> Double {
        switch self {
        case .weightKg: units.weight.toKilograms(typed)
        case .bodyFatPercent: typed
        default: units.length.toCentimetres(typed)
        }
    }

    /// Every size there is in a check-in, by its field's name.
    static func values(of measurements: BodyMeasurements) -> [String: Double] {
        var values: [String: Double] = [:]
        for field in allCases { values[field.rawValue] = measurements[keyPath: field.path] }
        return values
    }

    /// As a record is read (`BodyMeasurements.init(from:)`): what's none there would be taken here and gone once it's saved.
    private func plausible(_ stored: Double) -> Double? {
        switch self {
        case .weightKg: BodyMeasurements.plausibleWeight(stored)
        case .bodyFatPercent: BodyMeasurements.plausibleBodyFat(stored)
        default: BodyMeasurements.plausibleSize(stored)
        }
    }

    /// What its field shows, to one decimal.
    func shown(in measurements: BodyMeasurements, _ units: UnitPreference) -> Double? {
        measurements[keyPath: path].map { written($0, units) }
    }

    private func written(_ stored: Double, _ units: UnitPreference) -> Double { (shown(stored, units) * 10).rounded() / 10 }

    /// Reads what was typed, as onboarding reads a waist. Whether it was refused, which leaves the size as it was. Nothing typed clears it,
    /// and the very number its field shows changes nothing: 85.55 cm is shown as 85.6. The number it showed as the sheet `opened` is the size
    /// it was then, whatever has been typed since.
    func read(_ text: String, into measurements: inout BodyMeasurements, opened: MeasurementOpenedView?, _ units: UnitPreference) -> Bool {
        guard !text.isEmpty else {
            measurements[keyPath: path] = nil
            return false
        }
        guard let typed = TypedNumber.decimal(text), let value = plausible(stored(typed, units)) else { return true }
        if let before = opened?.values[rawValue], typed == written(before, units) {
            measurements[keyPath: path] = before
        } else if typed != shown(in: measurements, units) {
            measurements[keyPath: path] = value
        }
        return false
    }
}

extension RefusedNumber {
    init(_ field: MeasurementField) { self.init(number: field.rawValue, part: nil) }
}
