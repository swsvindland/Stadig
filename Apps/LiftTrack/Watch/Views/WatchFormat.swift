import ExerciseLibrary
import LiftEngine
import SwiftUI
import SystemCore

/// Numbers as people read them on the wrist. Loads are shown in the gym's unit.
enum WatchFormat {
    static func number(_ value: Double, digits: Int = 2) -> String {
        value.formatted(.number.precision(.fractionLength(0...digits)))
    }

    /// "82.5 kg"; "20 kg each" per hand; bodyweight work "Bodyweight" or "+10 kg"; assisted "20 kg assist".
    static func load(_ kg: Double?, unit: WeightUnit, basis: LoadBasis) -> String {
        switch LoadReading(kg: kg, unit: unit, basis: basis) {
        case .pickWeight: return "Pick a weight"
        case .bodyweight: return "Bodyweight"
        case .unloaded: return ""
        case .added(let amount): return "+\(number(amount)) \(unit.symbol)"
        case .assisted(let amount): return "\(number(amount)) \(unit.symbol) assist"
        case .perHand(let amount): return "\(number(amount)) \(unit.symbol) each"
        case .external(let amount): return "\(number(amount)) \(unit.symbol)"
        }
    }

    /// The load as the set face's big number and the word under it: ("70", "kg"), ("20", "kg each"),
    /// ("+10", "kg added"), ("20", "kg assist"), ("BW", "bodyweight"); ("–", "pick a weight") with none.
    static func loadParts(_ kg: Double?, unit: WeightUnit, basis: LoadBasis) -> (value: String, unit: String) {
        switch LoadReading(kg: kg, unit: unit, basis: basis) {
        case .pickWeight: return ("–", "pick a weight")
        case .bodyweight: return ("BW", "bodyweight")
        case .external(let amount), .unloaded(let amount): return (number(amount), unit.symbol)
        case .perHand(let amount): return (number(amount), "\(unit.symbol) each")
        case .added(let amount): return ("+\(number(amount))", "\(unit.symbol) added")
        case .assisted(let amount): return (number(amount), "\(unit.symbol) assist")
        }
    }

    /// "80 kg × 8", "8 reps", or "45 s" for timed work.
    static func prescription(_ prescription: SetPrescription, exercise: Exercise, unit: WeightUnit, plannedSeconds: Int? = nil) -> String {
        if exercise.timed || exercise.kind != .strength, let seconds = prescription.seconds ?? plannedSeconds {
            guard exercise.loadBasis != .none, exercise.kind == .strength else { return duration(seconds) }
            return "\(load(prescription.loadKg, unit: unit, basis: exercise.loadBasis)) · \(duration(seconds))"
        }
        if exercise.loadBasis == .none { return "\(prescription.targetReps) reps" }
        return "\(load(prescription.loadKg, unit: unit, basis: exercise.loadBasis)) × \(prescription.targetReps)"
    }

    /// The next set, short, as the rest face says it: "70 × 7", "70 × 7+" for a rep-out, "8 reps",
    /// "45 s"; loads that need a word keep it ("20 kg each × 10").
    static func nextSet(_ prescription: SetPrescription, exercise: Exercise, unit: WeightUnit, plannedSeconds: Int? = nil) -> String {
        if exercise.timed || exercise.kind != .strength, prescription.seconds ?? plannedSeconds != nil {
            return self.prescription(prescription, exercise: exercise, unit: unit, plannedSeconds: plannedSeconds)
        }
        let reps = "\(prescription.targetReps)\(prescription.kind == .repOut ? "+" : "")"
        guard exercise.loadBasis != .none else { return "\(reps) reps" }
        guard let kg = prescription.loadKg, exercise.loadBasis == .external else {
            return "\(load(prescription.loadKg, unit: unit, basis: exercise.loadBasis)) × \(reps)"
        }
        return "\(number(unit.fromKilograms(kg))) × \(reps)"
    }

    /// A set as it was done, the same way.
    static func logged(_ set: LoggedSet, exercise: Exercise, unit: WeightUnit) -> String {
        if exercise.timed || exercise.kind != .strength, let seconds = set.seconds {
            guard exercise.loadBasis != .none, exercise.kind == .strength else { return duration(seconds) }
            return "\(load(set.loadKg, unit: unit, basis: exercise.loadBasis)) · \(duration(seconds))"
        }
        if exercise.loadBasis == .none { return "\(set.reps) reps" }
        return "\(load(set.loadKg, unit: unit, basis: exercise.loadBasis)) × \(set.reps)"
    }

    /// A rest-pause or drop set on one line, the face's size: "180 × 12 +4 +4 +4" (the bursts' reps) or
    /// "45 × 12 → 35 → 25" (the drops' loads), bare numbers in the gym's unit.
    static func styled(_ set: SetPrescription, unit: WeightUnit) -> String {
        guard let style = set.style, let kg = set.loadKg else { return "\(set.targetReps)" }
        return styled(loadKg: kg, reps: set.targetReps, style: style, parts: set.parts ?? [], unit: unit)
    }

    static func styled(_ set: LoggedSet, unit: WeightUnit) -> String {
        guard let style = set.style else { return "\(number(unit.fromKilograms(set.loadKg))) × \(set.reps)" }
        return styled(loadKg: set.loadKg, reps: set.reps, style: style, parts: set.parts ?? [], unit: unit)
    }

    static func styled(loadKg: Double, reps: Int, style: SetStyle, parts: [SetPart], unit: WeightUnit) -> String {
        let first = "\(number(unit.fromKilograms(loadKg))) × \(reps)"
        let tail = parts.map { style == .restPause ? " +\($0.reps)" : " → \(number(unit.fromKilograms($0.loadKg)))" }
        return first + tail.joined()
    }

    /// "1:05".
    static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return "\(s / 60):\(String(format: "%02d", s % 60))"
    }

    /// "45 s", "5 min", "1:30".
    static func duration(_ seconds: Int) -> String {
        guard seconds >= 60 else { return "\(seconds) s" }
        return seconds % 60 == 0 ? "\(seconds / 60) min" : clock(seconds)
    }

    /// "Warm-up 1 of 2" or "Set 2 of 3": warm-ups and work are counted apart.
    static func setPosition(_ index: Int, in sets: [LiveSet]) -> String {
        let position = SetPosition(index, in: sets)
        if position.isWarmup {
            return "Warm-up \(position.number) of \(position.count)"
        } else {
            return "Set \(position.number) of \(position.count)"
        }
    }

    /// What a set asks for, in a few words.
    static func hint(_ prescription: SetPrescription) -> String {
        switch prescription.kind {
        case .warmup: return "Ramp-up set. Keep it easy."
        case .findingWeight:
            return prescription.loadKg == nil
                ? "Pick a weight you think you can do for \(prescription.targetReps)."
                : "Finding your weight. Rate it honestly."
        case .repOut:
            return prescription.stopAtFormBreakdown ? "Rep-out: as many as you can, stop when form breaks." : "Rep-out: as many as you can."
        case .deload: return "Deload: nowhere near failure."
        case .working:
            let reserve = Int(prescription.targetRIR.rounded())
            return reserve == 0 ? "Close to failure." : "Leave about \(reserve) in the tank."
        }
    }
}

extension WatchFormat {
    /// The go face's line for a set: "Last set. All you can." for a rep-out, else what it asks for.
    static func goLine(_ prescription: SetPrescription, last: Bool) -> String {
        if prescription.kind == .repOut { return last ? "Last set. All you can." : "All you can." }
        return last ? "Last set. \(hint(prescription))" : hint(prescription)
    }
}

extension SetRating {
    /// The rating's second line on the wrist, shorter than the phone's: "3+ left", "fell short".
    var wristDetail: String {
        switch self {
        case .green: "3+ left"
        case .orange: "0–2 left"
        case .red: "fell short"
        }
    }

    /// The rating's colour; it always travels with its symbol and label.
    var tint: Color {
        switch self {
        case .green: WatchInk.good
        case .orange: WatchInk.ok
        case .red: WatchInk.bad
        }
    }
}

extension HeartRateZones {
    /// Zone colours as Apple Workout shows them.
    static func tint(for zone: Int) -> Color {
        switch zone {
        case ...1: .blue
        case 2: .green
        case 3: .yellow
        case 4: .orange
        default: .red
        }
    }
}
