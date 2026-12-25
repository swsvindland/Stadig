import Foundation
import SystemCore

/// How a nutrient's amount is written: "2,150 mg", "3.2 µg".
public enum NutrientAmount {
    /// The most decimals an amount needs: none from 10, one from 1, two below.
    public static func digits(for value: Double) -> Int { value >= 10 ? 0 : (value >= 1 ? 1 : 2) }
}

extension NutrientInfo {
    /// Its name mid-sentence: "vitamin D", "omega-3", "thiamin (B1)".
    public var inSentence: String { label.prefix(1).lowercased() + label.dropFirst() }
}

extension FoodLabel {
    /// A catalog name short enough for a sentence: "Potatoes, baked" from "Potatoes, baked, flesh, without salt". Not ``short(_:)``,
    /// which turns the name round, nor `SavedMeals.shortName`, which stops at the first comma.
    public static func firstTwoParts(_ name: String) -> String {
        name.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.prefix(2).joined(separator: ", ")
    }
}

/// What a nutrient's row says: its amount on a ruler, how it stands, and what that rests on.
extension NutrientReading {
    /// How a row says it stands. Past a safe upper limit isn't the same as past a limit to stay under.
    public enum Standing: String, Sendable { case low, overLimit, over, fine, unknown }

    /// What the number rests on, in the order it's said.
    public enum Note: Hashable, Sendable {
        /// This share of the calories eaten listed it: some, but not all.
        case listed(share: Double)
        /// This much a day of it came from supplements.
        case supplements(Double)
        /// The one or two foods most of it came from.
        case mostFrom([String])
    }

    /// The amount a day to show: worked out where foods that don't list it are allowed for, else what was measured. Nil when
    /// too little of the food says.
    public var shown: Double? { status == .unknown ? nil : daily ?? measured }

    /// Whether ``shown`` is worked out, and so is said as "about".
    public var isEstimated: Bool { status != .unknown && daily != nil }

    /// Where the amount falls on the row's ruler, which runs half as far again as the target so going over shows.
    public var ruler: Double { (fraction ?? 0) / 1.5 }
    /// Where the target is on that ruler.
    public static let rulerTarget = 1 / 1.5

    public var standing: Standing {
        switch status {
        case .low: .low
        case .high: overUpper ? .overLimit : .over
        case .ok: .fine
        case .unknown: .unknown
        }
    }

    public var notes: [Note] {
        var notes: [Note] = []
        if coverage < 1, coverage > 0 { notes.append(.listed(share: coverage)) }
        if supplemented > 0 { notes.append(.supplements(supplemented)) }
        if status != .ok, status != .unknown, !sources.isEmpty { notes.append(.mostFrom(Array(sources.prefix(2)))) }
        return notes
    }

    /// The food or supplement most of it came from, which is what's named when it's over its safe limit. It can be a food where a
    /// supplement is what took it over.
    public var overLimitSource: String? { sources.first }
}

extension MicroReport {
    /// Whether enough complete days are known to say anything.
    public var isReady: Bool { days.count >= MicroAnalyst.minimumDays }

    /// The nutrients on Progress's card: the ones watched, but fiber, which is under food quality.
    public var watched: [NutrientReading] { readings.filter { $0.nutrient.watched && $0.nutrient.key != "fiber" } }

    /// The shortest nutrient a food can help with, which is what the week's food is looked for. The one put away ("Not now")
    /// counts too, so the next one in its place has no food to log, and can't be done for the day, until the one put away is no
    /// longer the shortest.
    public var shortest: NutrientReading? { flagged.first { $0.nutrient.goal == .atLeast && $0.status == .low } }

    /// Every nutrient in the order it matters: running short, over, on target, then not enough data. No band is empty.
    public var bands: [(status: NutrientReading.Status, readings: [NutrientReading])] {
        [NutrientReading.Status.low, .high, .ok, .unknown].compactMap { status in
            let band = readings.filter { $0.status == status }
            return band.isEmpty ? nil : (status, band)
        }
    }
}
