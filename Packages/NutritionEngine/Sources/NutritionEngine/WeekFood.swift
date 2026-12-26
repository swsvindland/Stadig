import SystemCore

/// A food-quality action of the week's: too much ultra-processed food, or too little fermented.
public enum QualityAction: String, Sendable {
    case ultra, fermented

    /// The key "Not now" puts it away under, beside the nutrients'.
    public var hideKey: String { "quality.\(rawValue)" }
}

/// One thing the week's food calls for: a nutrient off its target (over a safe upper limit it's
/// urgent, and Up next's), or a food-quality action.
public enum FoodAction: Hashable, Sendable, Identifiable {
    case nutrient(NutrientReading)
    case quality(QualityAction)

    public var id: String { hideKey }

    /// The key "Not now" puts it away under.
    public var hideKey: String {
        switch self {
        case .nutrient(let reading): reading.nutrient.key
        case .quality(let kind): kind.hideKey
        }
    }

    /// Over a safe upper limit: about safety, not food quality, so Up next says it.
    public var isUrgent: Bool {
        if case .nutrient(let reading) = self { return reading.overUpper }
        return false
    }

    /// What the week's food calls for, in order: a lot of ultra-processed food, then the most
    /// pressing nutrient, then fermented foods. Each is left out while put away ("Not now"), the
    /// nutrient once today has its food, and fermented foods once today has one. `fix` is the food
    /// found for a nutrient, by its key.
    public static func week(
        _ analysis: MacroAnalysis, todays: [FoodEntry], fix: (nutrient: String, food: String)?, isHidden: (String) -> Bool
    ) -> [FoodAction] {
        var list: [FoodAction] = []
        if analysis.quality.ultraStatus == .off, !isHidden(QualityAction.ultra.hideKey) {
            list.append(.quality(.ultra))
        }
        if let nutrient = analysis.micros.flagged.first(where: { !isHidden($0.nutrient.key) }) {
            // Done for today once its food is logged; the week's numbers catch up tomorrow.
            let fixed = fix.map { fix in fix.nutrient == nutrient.nutrient.key && todays.contains { $0.foodID == fix.food } } ?? false
            if !fixed { list.append(.nutrient(nutrient)) }
        }
        if analysis.quality.fermentedStatus == .off, !isHidden(QualityAction.fermented.hideKey), !todays.contains(where: Fermented.isFermented) {
            list.append(.quality(.fermented))
        }
        return list
    }
}

/// This week's food on Today: the numbers Progress's food quality reads, once the week has the
/// complete days they need, and the one fix it calls for.
public struct WeekFoodFacts: Hashable, Sendable {
    /// The week's numbers.
    public struct Numbers: Hashable, Sendable {
        /// Complete days read.
        public var days: Int
        /// The ultra-processed share, nil when too little of the food says how processed it is.
        public var ultra: Double?
        public var ultraStatus: QualityReport.Status
        public var fermentedDays: Int
        public var fermentedStatus: QualityReport.Status
        /// Fiber a day and its target, nil until it's known.
        public var fiber: Fiber?

        /// Of the days read, the share with something fermented.
        public var fermentedShare: Double { days > 0 ? Double(fermentedDays) / Double(days) : 0 }
    }

    public struct Fiber: Hashable, Sendable {
        public var reading: NutrientReading
        public var amount: Double
        public var target: Double
    }

    /// Nil before the week has enough complete days.
    public var numbers: Numbers?
    /// The first thing the week's food calls for, past what's urgent, which Up next has.
    public var fix: FoodAction?

    /// Nil when there's nothing to show. The arguments are ``FoodAction/week(_:todays:fix:isHidden:)``'s.
    public init?(_ analysis: MacroAnalysis, todays: [FoodEntry], fix: (nutrient: String, food: String)?, isHidden: (String) -> Bool) {
        let report = analysis.quality
        self.fix = FoodAction.week(analysis, todays: todays, fix: fix, isHidden: isHidden).first { !$0.isUrgent }
        if report.days.count >= QualityAnalyst.minimumDays {
            numbers = Numbers(
                days: report.days.count, ultra: report.share(.ultraProcessed), ultraStatus: report.ultraStatus,
                fermentedDays: report.fermentedDays, fermentedStatus: report.fermentedStatus,
                fiber: analysis.micros.reading("fiber").flatMap { reading in
                    guard let amount = reading.shown, let target = reading.target, target > 0 else { return nil }
                    return Fiber(reading: reading, amount: amount, target: target)
                })
        }
        if numbers == nil && self.fix == nil { return nil }
    }
}
