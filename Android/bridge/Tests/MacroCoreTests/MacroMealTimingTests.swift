import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore

/// Weeks of meals before Monday, December 14, for the card on Progress.
private enum HandTiming {
    /// The same meals on each of these days, at these times by a New York clock: 600 kcal with 24 g of protein each.
    static func meals(_ hours: [Double], daysAgo: ClosedRange<Int> = 1...7, kcal: Double = 600) -> [FoodEntry] {
        daysAgo.flatMap { ago in
            hours.map { HandLog.food("Plate", kcal, at: HandLog.at(Int($0), Int(($0 * 60).truncatingRemainder(dividingBy: 60)), daysAgo: ago)) }
        }
    }

    static func card(_ app: MacroApp, at millis: Int64 = HandLog.now) throws -> MacroMealTimingCard {
        try #require(try HandProgress.progress(app, at: millis).mealTiming)
    }

    static func fast(daysAgo: Int, hours: Double, goal: Double = 16) -> Fast {
        let start = MacroCoreSuites.MacroAppTests.date(HandLog.at(20, daysAgo: daysAgo))
        return Fast(start: start, goalHours: goal, end: start.addingTimeInterval(hours * 3600), updatedAt: start)
    }
}

extension MacroCoreSuites {
    /// The card of the week's meal timing on Progress. Its numbers and advice are NutritionEngine's (`MealTimingTests`), so these are about
    /// which days and whose fasts, and about how it crosses.
    @Suite("Macro's meal timing on Progress")
    struct MacroMealTimingTests {
        @Test func threeDaysBeforeAnyAdvice() throws {
            // Seven small meals a day an hour and a half apart, which is worth a word: too little to be a day that counts unless it's said to.
            let meals = HandTiming.meals([8, 9.5, 11, 12.5, 14, 15.5, 17], kcal: 100)
            let two = try HandTrackers.app(entries: meals, fasts: [HandTiming.fast(daysAgo: 12, hours: 16)], complete: [1, 3])
            #expect(
                try HandTiming.card(two)
                    == MacroMealTimingCard(
                        ready: false, bands: [], isAfterBed: false,
                        fasts: [
                            MacroPastFast(
                                id: two.records?.fasts.first?.id.uuidString ?? "", lasted: MacroDuration(hours: 16),
                                goal: MacroGoal(hours: 16), start: MacroMoment(millis: HandLog.at(20, daysAgo: 12), onToday: false),
                                day: HandTrackers.day(12), reached: true)
                        ]), "only the fasts")

            let three = try HandTiming.card(try HandTrackers.app(entries: meals, complete: [1, 3, 5]))
            #expect(three.ready && three.mealsADay == "7" && three.advice?.kind == "grazing" && three.fasts.isEmpty)
            // None of the nights has both its days in full.
            #expect(three.overnight == nil && three.gap == MacroDuration(hours: 1, minutes: 30))
            #expect(three.window == MacroDuration(hours: 9))
        }

        /// It's the seven days before today, whatever today and the days before them had.
        @Test func theWeekIsTheSevenDaysBefore() throws {
            let app = try HandTrackers.app(
                entries: HandTiming.meals([8, 13, 19], daysAgo: 1...3) + HandTiming.meals([8, 9, 10, 11, 12], daysAgo: 8...12)
                    + HandTiming.meals([5, 6, 7, 8], daysAgo: 0...0), complete: [1, 2, 3, 8, 9, 10, 11, 12])
            let card = try HandTiming.card(app)
            #expect(card.mealsADay == "3" && card.gap == MacroDuration(hours: 5, minutes: 30))
            #expect(card.overnight == MacroDuration(hours: 13))
            // By Thursday two of the three are more than a week ago.
            #expect(try !HandTiming.card(app, at: HandLog.now + 6 * MacroAppTests.day).ready)
        }

        @Test func theBandsAddUp() throws {
            // Gaps of an hour and a half, two and a half, and six, each day.
            let app = try HandTrackers.app(entries: HandTiming.meals([8, 9.5, 12, 18]), complete: Array(1...7))
            let card = try HandTiming.card(app)
            #expect(card.bands.map(\.band) == ["close", "short", "long"], "the shortest first, and none without a gap")
            #expect(card.bands.map(\.label) == ["Under 2 h", "2–3 h", "Over 5 h"] && card.bands.map(\.count) == [7, 7, 7])
            #expect(abs(card.bands.map(\.share).reduce(0, +) - 1) < 1e-9 && card.bands.allSatisfy { abs($0.share - 1.0 / 3) < 1e-9 })
            #expect(card.gap == MacroDuration(hours: 2, minutes: 30), "the middle one")

            // One meal a day has none.
            let once = try HandTiming.card(try HandTrackers.app(entries: HandTiming.meals([18]), complete: Array(1...7)))
            #expect(once.ready && once.bands.isEmpty && once.gap == nil && once.mealsADay == "1")
            #expect(once.window == MacroDuration(minutes: 0) && once.overnight == MacroDuration(hours: 24))
        }

        @Test func afterBedtimeIsAfter() throws {
            func card(_ last: Double) throws -> MacroMealTimingCard {
                try HandTiming.card(
                    try HandTrackers.app(entries: HandTiming.meals([9, 13, last]), complete: Array(1...7)) { $0.doseTimes = Self.bed })
            }
            let before = try card(20.5)
            #expect(before.toBed == MacroDuration(hours: 2) && !before.isAfterBed)
            let at = try card(22.5)
            #expect(at.toBed == MacroDuration(minutes: 0) && !at.isAfterBed)
            let after = try card(23.25)
            #expect(after.toBed == MacroDuration(minutes: 45) && after.isAfterBed)
        }

        /// In bed by half past ten.
        private static let bed = [DoseTime.bedtime: 22 * 60 + 30]

        /// Somebody in the third week of a phase of eight with this food, on days that are logged in full.
        private func phase(_ kind: PhaseKind, _ meals: [FoodEntry], complete: ClosedRange<Int>) throws -> MacroApp {
            let plan = HandPlan.made([(kind, 8)], from: -14)
            let app = try HandPlan.app(plan, [HandPlan.checkIn(-14, for: plan.phases[0])], weekly: 0)
            try app.database.save(meals)
            try app.database.save(
                complete.map { ago in
                    DayStatus(day: HandPlan.day(-ago), state: .complete, updatedAt: MacroAppTests.date(HandLog.at(23, daysAgo: ago)))
                })
            try app.records(at: try HandLog.moment(HandLog.at(8, 59)))
            try HandSettings.put(app) { $0.tracksMealTiming = true }
            app.forgetRecords()
            return app
        }

        @Test func onlyBuildingCountsProteinMeals() throws {
            // Two plates of 1,000 kcal with 40 g each, and two with 24 g.
            let meals = HandTiming.meals([8, 19], kcal: 1_000) + HandTiming.meals([12, 15.5])
            let building = try HandTiming.card(try phase(.leanBulk, meals, complete: 1...7))
            #expect(building.proteinGrams == 35 && building.proteinMeals == "2" && building.advice?.kind == "proteinMeals")
            #expect(building.advice?.detail.contains("About 35 g in 3–5 meals") == true)
            let cutting = try HandTiming.card(try phase(.cut, meals, complete: 1...7))
            #expect(cutting.proteinGrams == nil && cutting.proteinMeals == nil && cutting.advice == nil && cutting.mealsADay == "4")
        }

        /// The analysis wrote its own by the phone's locale: two such meals on two days of three, and one on the third.
        @Test func theAdvicesNumberHasAPoint() throws {
            let meals = HandTiming.meals([8, 19], daysAgo: 1...2, kcal: 1_000) + HandTiming.meals([19], daysAgo: 3...3, kcal: 1_000)
            let app = try phase(.leanBulk, meals, complete: 1...3)
            let card = try HandTiming.card(app)
            #expect(card.proteinMeals == "1.7" && card.mealsADay == "1.7")
            #expect(card.advice?.detail.hasSuffix("This week averaged 1.7 a day.") == true)
            var report = try #require(app.analysed?.analysis?.mealTiming)
            report.advice?.detail = "This week averaged 1,7 a day."
            #expect(MacroMealTimingCard(report, runs: [], try HandLog.moment()).advice == card.advice)
        }

        /// It began on the evening before them. None of the other nights has both its days in full.
        @Test func theWeeksFirstNightCounts() throws {
            let app = try HandTrackers.app(entries: HandTiming.meals([8, 19], daysAgo: 3...8), complete: [3, 5, 7, 8])
            #expect(try HandTiming.card(app).overnight == MacroDuration(hours: 13))
        }

        /// The bedtime is the one there is now, before the change has settled: the analysis is of the one before.
        @Test func aBedtimeMovedCountsAtOnce() throws {
            let app = try HandTrackers.app(entries: HandTiming.meals([8, 13, 19]), complete: Array(1...7)) { $0.doseTimes = Self.bed }
            let before = try HandTiming.card(app)
            #expect(before.toBed == MacroDuration(hours: 3, minutes: 30) && !before.isAfterBed)
            let analyses = app.analyses
            try HandTracking.change(app, "bedtime", 21 * 60)
            #expect(try HandTiming.card(app).toBed == MacroDuration(hours: 2))
            try HandTracking.change(app, "bedtime", 18 * 60)
            let after = try HandTiming.card(app)
            #expect(after.toBed == MacroDuration(hours: 1) && after.isAfterBed)
            #expect(app.analyses == analyses, "nothing is analysed for it")
            // The analysis comes to the same, once it's made.
            _ = try HandLog.settle(app)
            let moment = try HandLog.moment()
            let report = try #require(app.analysed?.analysis?.mealTiming)
            let runs = try #require(app.records).fastRuns(at: moment.now)
            #expect(try app.analyses > analyses && HandTiming.card(app) == after && MacroMealTimingCard(report, runs: runs, moment) == after)
        }

        @Test func threeFastsAtMost() throws {
            let app = try HandTrackers.app(
                fasts: [
                    HandTiming.fast(daysAgo: 20, hours: 16), HandTiming.fast(daysAgo: 9, hours: 14),
                    HandTiming.fast(daysAgo: 15, hours: 48, goal: 36),
                    HandTiming.fast(daysAgo: 6, hours: 18),
                    Fast(
                        start: MacroAppTests.date(HandLog.at(20, daysAgo: 1)), goalHours: 16,
                        updatedAt: MacroAppTests.date(HandLog.at(20, daysAgo: 1))),
                ])
            let card = try HandTiming.card(app)
            #expect(!card.ready && card.fasts.map(\.day) == [6, 9, 15].map(HandTrackers.day), "the latest first, and not the one that runs")
            #expect(card.fasts.map(\.reached) == [true, false, true])
            #expect(card.fasts[2].lasted == MacroDuration(days: 2) && card.fasts[2].goal == MacroGoal(hours: 36))
            #expect(card.fasts == Array(try HandFast.page(app).past.prefix(3)), "as the fast's page has them")
        }

        @Test func offIsNil() throws {
            let entries = HandTiming.meals([8, 13, 19])
            let off = try HandTrackers.app(entries: entries, fasts: [HandTiming.fast(daysAgo: 9, hours: 16)], complete: Array(1...7)) {
                $0.tracksMealTiming = false
            }
            #expect(try HandProgress.progress(off).mealTiming == nil)
            #expect(try HandProgress.progress(try MacroApp(path: "", catalogPath: "", inMemory: true)).mealTiming == nil)
        }
    }
}
