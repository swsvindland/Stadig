import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What a nutrient's row, Progress's card and the page of every nutrient say, as facts each app words for itself.
@Suite("What a nutrient's row says")
struct NutrientFactsTests {
    /// A nutrient with these numbers, its target 100.
    static func reading(
        _ key: String, _ status: NutrientReading.Status, daily: Double? = nil, measured: Double = 0, coverage: Double = 1,
        target: Double? = 100, sources: [String] = [], supplemented: Double = 0, upper: Double? = nil
    ) throws -> NutrientReading {
        NutrientReading(
            nutrient: try #require(Micronutrients.info(key)), daily: daily, measured: measured, coverage: coverage, target: target, status: status,
            sources: sources, supplemented: supplemented, upper: upper)
    }

    @Test func anAmountsDecimals() {
        #expect([2_150, 10, 9.99, 1, 0.99, 0].map(NutrientAmount.digits) == [0, 0, 1, 1, 2, 2])
    }

    @Test func aNameMidSentence() throws {
        let said = try ["vitaminD", "omega3", "thiamin"].map { try #require(Micronutrients.info($0)).inSentence }
        #expect(said == ["vitamin D", "omega-3", "thiamin (B1)"])
    }

    @Test func aCatalogNameInASentence() {
        #expect(FoodLabel.firstTwoParts("Potatoes, baked, flesh, without salt") == "Potatoes, baked")
        #expect(FoodLabel.firstTwoParts("Kefir") == "Kefir" && FoodLabel.firstTwoParts("") == "")
    }

    @Test func whatARowSays() throws {
        let about = try Self.reading("magnesium", .low, daily: 60, measured: 45, coverage: 0.75)
        #expect(about.shown == 60 && about.isEstimated && about.standing == .low)
        #expect(about.notes == [.listed(share: 0.75)])
        // Enough of it was measured, though too little of the food lists it to work out the rest.
        let measured = try Self.reading("magnesium", .ok, measured: 120, coverage: 0.3)
        #expect(measured.shown == 120 && !measured.isEstimated && measured.standing == .fine)
        let unknown = try Self.reading("magnesium", .unknown, daily: 40, measured: 20, coverage: 0, sources: ["Oats"])
        #expect(unknown.shown == nil && !unknown.isEstimated && unknown.standing == .unknown && unknown.notes.isEmpty)

        // Past a limit to stay under is over; past a safe upper limit is more than that.
        #expect(try Self.reading("sodium", .high, measured: 130).standing == .over)
        let zinc = try Self.reading("zinc", .high, daily: 50, coverage: 1, sources: ["Zinc 50", "Beef", "Oats"], supplemented: 45, upper: 40)
        #expect(zinc.standing == .overLimit)
        #expect(zinc.notes == [.supplements(45), .mostFrom(["Zinc 50", "Beef"])])
        #expect(try Self.reading("magnesium", .ok, daily: 110, sources: ["Oats"]).notes.isEmpty, "where it's from is for what's low or high")
    }

    @Test func whereMostOfItIsFrom() throws {
        #expect(try Self.reading("zinc", .high, sources: ["Zinc 50", "Beef"]).overLimitSource == "Zinc 50")
        #expect(try Self.reading("zinc", .high).overLimitSource == nil)
    }

    @Test func theTargetIsTwoThirdsAlongTheRuler() throws {
        #expect(NutrientReading.rulerTarget == 1 / 1.5)
        #expect(try Self.reading("magnesium", .ok, daily: 100).ruler == NutrientReading.rulerTarget)
        #expect(try Self.reading("magnesium", .low, daily: 30).ruler == 0.3 / 1.5)
        #expect(try Self.reading("magnesium", .ok, daily: 300).ruler == 2, "past the end, where the ruler stops it")
        #expect(try Self.reading("magnesium", .unknown).ruler == 0)
    }

    @Test func theBandsInOrder() throws {
        let readings = try [
            Self.reading("fiber", .ok, daily: 100), Self.reading("iron", .unknown), Self.reading("sodium", .high, measured: 130),
            Self.reading("calcium", .low, daily: 40), Self.reading("zinc", .low, daily: 50),
        ]
        let bands = MicroReport(days: [], readings: readings).bands
        #expect(bands.map(\.status) == [.low, .high, .ok, .unknown])
        #expect(bands.map { $0.readings.map(\.id) } == [["calcium", "zinc"], ["sodium"], ["fiber"], ["iron"]])
        #expect(MicroReport(days: [], readings: Array(readings.prefix(1))).bands.map(\.status) == [.ok], "none without a row")
    }

    @Test func theCardLeavesFiberToFoodQuality() throws {
        let days = (1...3).map { Day(year: 2026, month: 12, day: $0) }
        let readings = try [Self.reading("fiber", .low), Self.reading("iron", .unknown), Self.reading("vitaminD", .low)]
        #expect(MicroReport(days: days, readings: readings).watched.map(\.id) == ["iron"])
        #expect(MicroReport(days: days, readings: []).isReady && !MicroReport(days: Array(days.prefix(2)), readings: []).isReady)
    }

    @Test func theFoodIsForTheShortest() throws {
        let days = (1...3).map { Day(year: 2026, month: 12, day: $0) }
        let readings = try [
            Self.reading("sodium", .high, measured: 190), Self.reading("iron", .low, daily: 60), Self.reading("calcium", .low, daily: 30),
            Self.reading("vitaminD", .low, daily: 1),
        ]
        var report = MicroReport(days: days, readings: readings)
        #expect(report.flagged.map(\.id) == ["sodium", "calcium", "iron"])
        #expect(report.shortest?.id == "calcium", "no food helps with sodium, and vitamin D isn't one to act on")
        report.days.removeLast()
        #expect(report.shortest == nil, "two days say nothing yet")
    }

    /// Iron past its safe limit is one to get enough of too, and the last thing to offer a food for.
    @Test func nothingIsOfferedForWhatIsOver() throws {
        let days = (1...3).map { Day(year: 2026, month: 12, day: $0) }
        let over = try Self.reading("iron", .high, measured: 60, target: 8, supplemented: 50, upper: 45)
        let report = MicroReport(days: days, readings: [over, try Self.reading("sodium", .high, measured: 190)])
        #expect(over.overUpper && report.flagged.map(\.id) == ["iron", "sodium"])
        #expect(report.shortest == nil)
    }
}
