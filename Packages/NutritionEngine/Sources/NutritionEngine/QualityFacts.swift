import SystemCore

/// What Progress's food quality says of a week: which of its lines there are, and what's in them.
public struct QualityFacts: Hashable, Sendable {
    /// One group of the bar, and its share of the calories whose group is known.
    public struct Part: Hashable, Sendable {
        public var group: Processing
        public var share: Double
    }

    /// Complete days read.
    public var days: Int
    /// Whether they're enough to say anything.
    public var isReady: Bool
    /// The ultra-processed share, nil when too little of the food says how processed it is.
    public var ultra: Double?
    public var ultraStatus: QualityReport.Status
    /// The groups eaten, whole foods first, as the bar has them. One eaten without a calorie (a diet cola) has a share of 0, which
    /// is said and not drawn.
    public var bar: [Part]
    /// The ones with a name under the bar: half a percent or more.
    public var legend: [Part]
    /// The one or two foods that gave the most ultra-processed calories, while there's something to do about them.
    public var mostFrom: [QualityReport.Source]
    /// The share of calories whose group is known.
    public var coverage: Double
    /// Whether that's little enough to say.
    public var saysCoverage: Bool
    public var fermentedDays: Int
    public var fermentedStatus: QualityReport.Status
    /// The one or two fermented foods eaten most often.
    public var fermentedFrom: [String]
    /// Fiber's row, once it's known.
    public var fiber: NutrientReading?

    /// Whether the week is past the aim, and so says what the trial found.
    public var isOverAim: Bool { ultraStatus == .fair || ultraStatus == .off }

    public init(_ report: QualityReport, fiber: NutrientReading?) {
        days = report.days.count
        isReady = report.days.count >= QualityAnalyst.minimumDays
        ultra = report.share(.ultraProcessed)
        ultraStatus = report.ultraStatus
        bar = Processing.allCases.compactMap { group in report.shares[group].map { Part(group: group, share: $0) } }
        legend = bar.filter { $0.share >= 0.005 }
        mostFrom = [.good, .unknown].contains(report.ultraStatus) ? [] : Array(report.ultraSources.prefix(2))
        coverage = report.coverage
        saysCoverage = report.coverage < 0.95
        fermentedDays = report.fermentedDays
        fermentedStatus = report.fermentedStatus
        fermentedFrom = Array(report.fermentedFoods.prefix(2))
        self.fiber = fiber.flatMap { $0.status == .unknown ? nil : $0 }
    }
}
