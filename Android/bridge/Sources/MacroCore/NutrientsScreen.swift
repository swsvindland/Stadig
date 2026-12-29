import BridgeSupport
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore

// Vitamins, minerals and food quality for Kotlin: NutritionEngine's facts (`NutrientFacts.swift`, `QualityFacts.swift`), which the
// iPhone's cards are drawn from too, and FoodLogging's of a portion (`PortionNutrients`), as the contract's values.

extension MacroQuantity {
    /// As it's shown: to the decimals it needs.
    init(_ value: Double, _ unit: NutrientUnit) {
        self.init(value: Double(rounded(value, decimals: 0...NutrientAmount.digits(for: value))) ?? value, unit: unit.symbol)
    }
}

extension MacroNutrient {
    init(_ reading: NutrientReading) {
        let info = reading.nutrient
        self.init(
            key: info.key, label: info.label, why: info.why, amount: reading.shown.map { MacroQuantity($0, info.unit) },
            estimated: reading.isEstimated, target: reading.target.map { MacroQuantity($0, info.unit) }, share: reading.ruler,
            mark: NutrientReading.rulerTarget, standing: reading.standing.rawValue,
            upper: reading.overUpper ? reading.upper.map { MacroQuantity($0, info.unit) } : nil, sources: [])
        for note in reading.notes {
            switch note {
            case .listed(let share): listed = Int(percent: share)
            case .supplements(let amount): supplements = MacroQuantity(amount, info.unit)
            case .mostFrom(let foods): sources = foods
            }
        }
    }
}

extension MacroNutrientsCard {
    init(_ report: MicroReport) {
        self.init(
            days: report.days.count, ready: report.isReady, count: report.readings.count,
            rows: report.isReady ? report.watched.map(MacroNutrient.init) : [])
    }
}

extension MacroNutrientsScreen {
    init(_ report: MicroReport?, status: MacroAppStatus) {
        self.init(
            revision: status.revision, analysis: status.analysis, today: status.today, days: report?.days.count ?? 0,
            bands: report?.bands.map { MacroNutrientBand(status: $0.status.rawValue, rows: $0.readings.map(MacroNutrient.init)) } ?? [])
    }
}

extension MacroPortionNutrients {
    /// Nil for a food that lists none, whatever its sugar.
    init?(_ portion: PortionNutrients) {
        guard !portion.rows.isEmpty else { return nil }
        self.init(
            rows: portion.rows.map { row in
                MacroPortionNutrient(
                    key: row.info.key, label: row.info.label, value: MacroQuantity(row.value, row.info.unit),
                    percent: row.share.map { Int(percent: $0) })
            }, sugar: portion.sugar.map { MacroQuantity($0, .g) })
    }
}

extension MacroQualityCard {
    init(_ facts: QualityFacts) {
        self.init(
            days: facts.days, ready: facts.isReady, ultra: facts.ultra.map { Int(percent: $0) }, aim: Int(percent: QualityAnalyst.ultraAim),
            ultraStatus: facts.ultraStatus.rawValue,
            groups: facts.bar.map { part in
                MacroFoodGroup(
                    kind: part.group.name, label: part.group.label, share: part.share, percent: Int(percent: part.share),
                    listed: facts.legend.contains(part))
            }, mostFrom: facts.mostFrom.map { MacroUltraSource(name: FoodLabel.firstTwoParts($0.name), percent: Int(percent: $0.share)) },
            trial: facts.isOverAim, known: Int(percent: facts.coverage), partly: facts.saysCoverage, fermentedDays: facts.fermentedDays,
            fermentedStatus: facts.fermentedStatus.rawValue, fermentedFoods: facts.fermentedFrom.map(FoodLabel.firstTwoParts),
            fiber: facts.fiber.map(MacroNutrient.init))
    }
}

extension Processing {
    /// Its name in the contract: its own raw value is a number, the group's in the published classification.
    var name: String {
        switch self {
        case .whole: "whole"
        case .culinary: "culinary"
        case .processed: "processed"
        case .ultraProcessed: "ultraProcessed"
        }
    }
}
