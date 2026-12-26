import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// Drinks and caffeine as they're shown and set, and the tiles Today has room for.
struct DrinkFactsTests {
    private let today = Day(year: 2026, month: 3, day: 9)

    // MARK: Water

    @Test func volumesReadAsTheyDid() {
        func said(_ ml: Double, ounces: Bool = false) -> String {
            let volume = Volume(ml: ml, ounces: ounces)
            return
                "\(volume.value.formatted(.number.precision(.fractionLength(0...volume.digits)).grouping(.never).locale(Locale(identifier: "en_US")))) \(volume.unit.rawValue)"
        }
        #expect(
            [0, 236.6, 999.4, 999.6, 1_000, 1_249, 1_250, 2_960, 3_000].map { said($0) } == [
                "0 ml", "237 ml", "999 ml", "1000 ml", "1 L", "1.2 L", "1.2 L", "3 L", "3 L",
            ])
        #expect(
            [0, 14, 15, 236.6, 500, 3_000].map { said($0, ounces: true) } == ["0 fl oz", "0 fl oz", "1 fl oz", "8 fl oz", "17 fl oz", "101 fl oz"])
    }

    /// Both numbers in one unit, so "0.25 of 3 L" and never "250 ml of 3 L".
    @Test func theTilesTwoNumbers() {
        let day = HydrationDay(day: today, water: 250, drinks: 237, target: 3_000)
        let metric = day.tile(ounces: false)
        #expect(metric.total == Volume(value: 0.487, digits: 2, unit: .litres) && metric.target == Volume(value: 3, digits: 1, unit: .litres))
        let ounces = day.tile(ounces: true)
        #expect(
            ounces.total == Volume(value: 16, digits: 0, unit: .fluidOunces) && ounces.target == Volume(value: 101, digits: 0, unit: .fluidOunces))
    }

    @Test func waterADayGoesByGlasses() {
        #expect(Hydration.target(after: 2_200, ounces: false) == 2_450 && Hydration.target(before: 2_200, ounces: false) == 1_950)
        #expect(Hydration.target(after: 5_900, ounces: false) == 6_000 && Hydration.target(after: 6_000, ounces: false) == nil)
        #expect(Hydration.target(before: 1_100, ounces: false) == 1_000 && Hydration.target(before: 1_000, ounces: false) == nil)
        #expect(Hydration.target(after: 3_000, ounces: true) == 3_236.6 && Hydration.target(before: 3_000, ounces: true) == 2_763.4)
    }

    // MARK: Caffeine

    @Test func theLimitGoesByAQuarterOfACup() {
        #expect(Caffeine.limit(after: 400) == 425 && Caffeine.limit(before: 400) == 375)
        #expect(Caffeine.limit(after: 600) == nil && Caffeine.limit(before: 0) == nil && Caffeine.limit(before: 10) == 0)
        #expect(Caffeine.limit(before: 1_000) == 600, "a damaged one comes back in one step")
    }

    private func report(
        _ mg: Double, limit: Double = 400, atBedtime: Double = 0, average: Double? = nil, cutBack: CaffeineCutBack? = nil
    ) -> CaffeineReport {
        let bedtime = TestZone.newYork.at(today, 22, 30)
        return CaffeineReport(
            day: today, doses: [CaffeineDose(id: UUID(), date: bedtime.addingTimeInterval(-9 * 3600), mg: mg, name: "Coffee")], limit: limit,
            bedtime: bedtime, atBedtime: atBedtime, cutoff: bedtime.addingTimeInterval(-8 * 3600), weekAverage: average, cutBack: cutBack)
    }

    /// Each, and over it the ones that come before it.
    @Test func oneThingToDoAboutCaffeine() {
        let bedtime = TestZone.newYork.at(today, 22, 30)
        let cut = CaffeineCutBack(start: today, from: 400, goal: 200)
        let asleep = CaffeineAdvice.bedtime(mg: 50, bedtime: bedtime, cutoff: bedtime.addingTimeInterval(-8 * 3600))
        #expect(report(95).advice == nil)
        #expect(report(95, average: 401).advice == .average(mg: 401) && report(95, average: 400).advice == nil)
        #expect(report(95, limit: 600, average: 450).advice == .average(mg: 450), "past what's fine for most, whatever limit they set")
        #expect(report(95, limit: 300, average: 350).advice == nil)
        #expect(report(95, limit: 320, average: 500, cutBack: cut).advice == .step(limit: 320, goal: 200, from: today.adding(days: 14)))
        #expect(report(95, limit: 200, average: 500, cutBack: cut).advice == nil, "at the goal, and an average needs no word while cutting back")
        #expect(report(95, atBedtime: 49.9).advice == nil && report(95, atBedtime: 50).advice == asleep)
        #expect(report(95, limit: 320, atBedtime: 50, cutBack: cut).advice == asleep)
        #expect(report(400.5, atBedtime: 50).advice == asleep, "half a milligram over isn't over")
        #expect(report(400.6, atBedtime: 50, average: 500).advice == .over(limit: 400, cuttingBack: false))
        #expect(report(330, limit: 320, atBedtime: 50, cutBack: cut).advice == .over(limit: 320, cuttingBack: true))
    }

    @Test func whatsLeftIsShownFromTenMilligrams() {
        #expect(!report(95, atBedtime: 9.9).showsBedtime && report(95, atBedtime: 10).showsBedtime)
    }

    // MARK: Today's tiles

    @Test func theTilesInOrder() {
        #expect(Glance.shown(weight: true, drinks: true, doses: true, mealTiming: true) == [.weight, .water, .supplements, .lastMeal])
        #expect(Glance.shown(weight: false, drinks: false, doses: false, mealTiming: false) == [])
        #expect(Glance.shown(weight: true, drinks: false, doses: false, mealTiming: false) == [.weight])
        #expect(Glance.shown(weight: false, drinks: true, doses: false, mealTiming: false) == [.water])
        #expect(Glance.shown(weight: false, drinks: false, doses: true, mealTiming: false) == [.supplements])
        #expect(Glance.shown(weight: false, drinks: false, doses: false, mealTiming: true) == [.lastMeal])
    }
}
