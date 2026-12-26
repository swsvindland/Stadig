import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

/// Numbers as people read them: loads in the gym's unit, lengths in the person's.
enum Format {
    static func number(_ value: Double, digits: Int = 1) -> String {
        value.formatted(.number.precision(.fractionLength(0...digits)))
    }

    /// "82.5 kg"; bodyweight exercises read "Bodyweight" or "+10 kg", assisted "−20 kg assist".
    static func load(_ kg: Double?, unit: WeightUnit, basis: LoadBasis = .external) -> String {
        load(LoadReading(kg: kg, unit: unit, basis: basis), unit: unit)
    }

    /// A load reading in words; its number is already in `unit`.
    static func load(_ reading: LoadReading, unit: WeightUnit) -> String {
        switch reading {
        case .pickWeight: return "Pick a weight"
        case .bodyweight: return "Bodyweight"
        case .unloaded: return ""
        case .added(let amount): return "+\(number(amount, digits: 2)) \(unit.symbol)"
        case .assisted(let amount): return "\(number(amount, digits: 2)) \(unit.symbol) assist"
        case .perHand(let amount): return "\(number(amount, digits: 2)) \(unit.symbol) each"
        case .external(let amount): return "\(number(amount, digits: 2)) \(unit.symbol)"
        }
    }

    static func weight(_ kg: Double?, unit: WeightUnit) -> String {
        guard let kg else { return "—" }
        return "\(number(unit.fromKilograms(kg))) \(unit.symbol)"
    }

    static func length(_ cm: Double?, unit: LengthUnit) -> String {
        guard let cm else { return "—" }
        return "\(number(unit.fromCentimetres(cm))) \(unit.symbol)"
    }

    /// "82.5 kg × 5", or "45 s" for timed work. A rest-pause or drop set goes on with its parts as
    /// planned: "180 kg × 12 + 4 + 4 + 4", "45 kg × 12 → 35 × 8 → 25 × 7".
    static func set(_ prescription: SetPrescription, exercise: Exercise, unit: WeightUnit) -> String {
        words(SetLineFacts.prescribed(prescription, exercise: exercise, unit: unit), unit: unit)
    }

    /// A set's first set alone, with no parts after it: "45 kg × 12". What the Lock Screen and a rest's
    /// "Next" set large, where a drop set's whole line has no room.
    static func firstSet(_ prescription: SetPrescription, exercise: Exercise, unit: WeightUnit) -> String {
        words(SetLineFacts.firstSet(prescription, exercise: exercise, unit: unit), unit: unit)
    }

    /// As `set`, as it was done: "180 kg × 12 + 4 + 4 + 3"; with no parts done, the first set alone.
    static func logged(_ set: LoggedSet, exercise: Exercise, unit: WeightUnit) -> String {
        words(SetLineFacts.logged(set, exercise: exercise, unit: unit), unit: unit)
    }

    /// What follows a rest-pause or drop set's first set: " + 4 + 4 + 3", or " → 35 × 8 → 25 × 7" with
    /// each drop's weight a bare number in the gym's unit (the first set's says the unit, and "each"
    /// for dumbbells, once). Nothing for a straight set or one with no parts. The drops in `guessed`
    /// read "about 8": the logger's guesses, until they're changed.
    static func parts(_ parts: [SetPart]?, style: SetStyle?, unit: WeightUnit, guessed: Set<Int> = []) -> String {
        words(SetLineFacts.parts(parts, style: style, unit: unit, guessed: guessed))
    }

    static func words(_ parts: [SetLineFacts.Part]) -> String {
        parts.map { part in
            part.amount.map { " → \(number($0, digits: 2)) × \(part.guess ? "about " : "")\(part.reps)" } ?? " + \(part.reps)"
        }
        .joined()
    }

    static func words(_ line: SetLineFacts, unit: WeightUnit) -> String {
        let after = words(line.parts)
        switch line.amount {
        case .duration(let seconds): return duration(seconds)
        case .reps(let reps): return "\(reps)\(after) reps"
        case .load(let reading, let reps): return "\(load(reading, unit: unit)) × \(reps)\(after)"
        }
    }

    /// An exercise still to do: "3 × 8 · 60 kg", or "2 × 12, then a drop set · 45 kg", where a styled set counts as the two it
    /// stands for.
    static func words(_ line: ItemLine, unit: WeightUnit) -> String {
        switch line {
        case .conditioning(let summary): return summary
        case .block(let block): return block.label
        case .sets(let count, let reps, let styled, let load):
            let sets = styled ?? "\(count) × \(reps)"
            guard let load else { return sets }
            return "\(sets) · \(Format.load(load, unit: unit))"
        case .timed(let count, let line):
            return "\(count) × \(words(line, unit: unit))"
        }
    }

    /// How far along an exercise is: "2 of 4 sets".
    static func words(_ progress: ItemProgress) -> String {
        switch progress {
        case .skipped: "Skipped"
        case .conditioning(let summary): summary
        case .block(let block): block.label
        case .sets(let done, let total): "\(done) of \(total) \(total == 1 ? "set" : "sets")"
        }
    }

    /// "190°F" or "88°C".
    static func temperature(_ celsius: Double, fahrenheit: Bool) -> String {
        "\(HeatEntry.shown(celsius, fahrenheit: fahrenheit))°\(fahrenheit ? "F" : "C")"
    }

    static func duration(_ seconds: Int) -> String {
        if seconds >= 60 {
            let m = seconds / 60
            let s = seconds % 60
            return s == 0 ? "\(m) min" : "\(m):\(String(format: "%02d", s))"
        }
        return "\(seconds) s"
    }

    static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return "\(s / 60):\(String(format: "%02d", s % 60))"
    }

    static func day(_ day: Day, style: Date.FormatStyle = .dateTime.weekday(.abbreviated).month(.abbreviated).day()) -> String {
        day.date().formatted(style)
    }

    static func range(_ range: DayRange) -> String {
        "\(day(range.start, style: .dateTime.month(.abbreviated).day())) – \(day(range.end, style: .dateTime.month(.abbreviated).day()))"
    }

    static func percent(_ value: Double) -> String { value.formatted(.percent.precision(.fractionLength(0))) }

    static func rir(_ value: Double) -> String {
        value == 0 ? "to failure" : "\(number(value)) in reserve"
    }

    static func benchmark(_ value: Double, _ benchmark: EnduranceBenchmark) -> String {
        switch benchmark.measure {
        case .timeSeconds: clock(Int(value))
        case .distanceMeters: "\(number(value, digits: 0)) m"
        case .floors: "\(number(value, digits: 0)) floors"
        }
    }

    /// Mobility as the extra it is after a session's time, like the sauna: "+10 min mobility"; nil with none.
    static func mobilityExtra(minutes: Int) -> String? { minutes > 0 ? "+\(minutes) min mobility" : nil }

    /// " · +10 min mobility" after a day's minutes, or nothing when the day (shown in session order,
    /// `AppModel.inSessionOrder(_:minutes:)`) offers none.
    static func mobilityNote(_ day: PlannedDay) -> String { mobilityExtra(minutes: day.mobilityMinutes).map { " · \($0)" } ?? "" }

    static func mobility(_ value: Double, _ test: MobilityTest) -> String { test.words(value) }

    /// A session's mobility test as done: "Clean", or "35 s · it hurt".
    static func mobility(_ result: MobilityResult) -> String { result.words }

    /// Why a test that hurt can't be saved yet: pain is kept with a result, so it needs one, even none.
    static func painNeedsResult(_ test: MobilityTest) -> String {
        test.measure == .seconds
            ? "Time what you managed, even a second, so the pain is recorded."
            : "Pick what you managed (\(test.ratings.first ?? "") counts) so the pain is recorded."
    }
}
