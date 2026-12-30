import BridgeSupport
import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore

extension MacroCoreSuites {
    /// The caffeine there is in a day, how much is too much, and what's said of it.
    @Suite("Macro's caffeine")
    struct MacroCaffeineTests {
        typealias Hand = HandTrackers

        /// A coffee with this much in it.
        private static func coffee(_ mg: Double, at millis: Int64) -> FoodEntry { Hand.drunk("Coffee", 240, caffeine: mg, at: millis) }

        private func drinks(_ app: MacroApp, at millis: Int64 = HandLog.now, zone: String = HandLog.newYork) throws -> MacroDrinks {
            try #require(try Hand.page(app, at: millis, zone: zone).drinks)
        }

        @Test func offUntilTurnedOn() throws {
            let app = try HandLog.app([Self.coffee(900, at: HandLog.at(8))])
            #expect(try Hand.page(app).drinks == nil)
        }

        @Test func theLowerOfTheLimitAndTheStep() throws {
            func limit(_ own: Double?, _ cut: CaffeineCutBack?) throws -> Int? {
                try drinks(try Hand.app { ($0.caffeineLimit, $0.caffeineCutBack) = (own, cut) }).caffeine?.limit
            }
            let cut = CaffeineCutBack(start: Hand.today.adding(days: -3), from: 500, goal: 100)
            #expect(try limit(nil, nil) == 400 && limit(200, nil) == 200)
            #expect(try limit(nil, cut) == 400 && limit(600, cut) == 400, "a step below 500 a day")
            #expect(try limit(300, cut) == 300, "their own is the lower")
            let later = CaffeineCutBack(start: Hand.today.adding(days: -15), from: 500, goal: 100)
            #expect(try limit(nil, later) == 200 && limit(300, later) == 200)
            #expect(try drinks(try Hand.app { $0.caffeineCutBack = cut }).cuttingBack && !drinks(try Hand.app()).cuttingBack)
        }

        @Test func overSaysDecaf() throws {
            func day(_ mg: Double, _ change: @escaping (inout MacroSettings) -> Void = { _ in }) throws -> MacroDrinks {
                try drinks(try Hand.app(entries: [Self.coffee(mg, at: HandLog.at(8))], change))
            }
            let at = try day(400.5)
            #expect(at.caffeine?.over == false && at.advice?.kind != "over" && at.caffeine?.fraction == 1, "half a milligram is rounding")
            let past = try day(401)
            #expect(past.caffeine?.over == true && past.caffeine?.total == 401 && past.caffeine?.fraction == 1)
            #expect(past.advice == MacroCaffeineAdvice(kind: "over", mg: 400))
            let own = try day(201) { $0.caffeineLimit = 200 }
            #expect(own.advice == MacroCaffeineAdvice(kind: "over", mg: 200))
            let step = try day(330) { $0.caffeineCutBack = CaffeineCutBack(start: Hand.today, from: 400, goal: 0) }
            #expect(step.caffeine?.limit == 320 && step.advice == MacroCaffeineAdvice(kind: "overStep", mg: 320))
            // None at all, for somebody who's cut it to nothing.
            let none = try day(20) { $0.caffeineLimit = 0 }
            #expect(none.caffeine?.over == true && none.caffeine?.fraction == 1 && none.advice == MacroCaffeineAdvice(kind: "over", mg: 0))
            let clear = try #require(try drinks(try Hand.app { $0.caffeineLimit = 0 }).caffeine)
            #expect(!clear.over && clear.fraction == 0 && clear.total == 0 && clear.lastMillis == nil && clear.atBedtime == nil)
        }

        /// 200 mg at 13:00 and bed at 23:00: two half-lives of five hours leave 50.
        @Test func whatsLeftAtBedtime() throws {
            let app = try Hand.app(entries: [Self.coffee(200, at: HandLog.at(13))]) { $0.doseTimes = [.bedtime: 23 * 60] }
            let day = try drinks(app, at: HandLog.at(14))
            #expect(day.caffeine?.atBedtime == 50 && day.caffeine?.lastMillis == HandLog.at(13))
            #expect(
                day.advice
                    == MacroCaffeineAdvice(kind: "bedtime", mg: 50, bedtimeMillis: HandLog.at(23), cutoffMillis: HandLog.at(15)),
                "eight hours before bed is when to stop")
            let little = try Hand.app(entries: [Self.coffee(195, at: HandLog.at(13))]) { $0.doseTimes = [.bedtime: 23 * 60] }
            #expect(try drinks(little, at: HandLog.at(14)).advice == nil)
        }

        /// Bed at half past midnight is the night of the day before it: 200 mg at 14:30 is 50 by then.
        @Test func aBedtimeAfterMidnight() throws {
            let app = try Hand.app(entries: [Self.coffee(200, at: HandLog.at(14, 30))]) { $0.doseTimes = [.bedtime: 30] }
            let day = try drinks(app, at: HandLog.at(15))
            #expect(day.caffeine?.atBedtime == 50)
            #expect(day.advice?.bedtimeMillis == HandLog.at(24, 30) && day.advice?.cutoffMillis == HandLog.at(16, 30))
        }

        /// The night of 13 March 2027 New York's clocks jump from 02:00 to 03:00: bed at 03:30 is ten hours from 16:30 and not eleven. In
        /// November the night is an hour longer.
        @Test func bedtimeOverAChangeOfTheClocks() throws {
            let calendar = try HandLog.moment().calendar
            for (day, drunk, hours) in [
                (Day(year: 2027, month: 3, day: 13), 16, 10.0), (Day(year: 2027, month: 11, day: 6), 16, 12),
                (Day(year: 2027, month: 6, day: 1), 16, 11),
            ] {
                let millis = day.at(hour: drunk, minute: 30, calendar: calendar).wholeMilliseconds
                let app = try Hand.app(entries: [Self.coffee(400, at: millis)]) { $0.doseTimes = [.bedtime: 3 * 60 + 30] }
                let page = try drinks(app, at: millis + 60_000)
                let left = 400 * pow(0.5, hours / 5)
                #expect(page.caffeine?.atBedtime == Int(left.rounded()), "\(day.iso)")
                let bed = day.adding(days: 1).at(hour: 3, minute: 30, calendar: calendar).wholeMilliseconds
                #expect(page.advice?.bedtimeMillis == bed && page.advice?.cutoffMillis == bed - 8 * HandLog.hour, "\(day.iso)")
                #expect(bed - millis == Int64(hours) * HandLog.hour)
            }
        }

        /// The bedtime is the one there is now, before the change has settled: the analysis is of the one before.
        @Test func aBedtimeMovedCountsAtOnce() throws {
            let app = try Hand.app(entries: [Self.coffee(200, at: HandLog.at(13))]) { $0.doseTimes = [.bedtime: 23 * 60] }
            #expect(try drinks(app, at: HandLog.at(14)).caffeine?.atBedtime == 50)
            var settings = try app.records(at: try HandLog.moment(HandLog.at(14))).settings
            (settings.doseTimes, settings.updatedAt) = ([.bedtime: 18 * 60], MacroAppTests.date(HandLog.at(14)))
            try app.put([settings], try HandLog.moment(HandLog.at(14)))
            #expect(try drinks(app, at: HandLog.at(14)).caffeine?.atBedtime == 100)
        }

        /// A fifth of where it started each week, and never less than 25 mg.
        @Test func theStepsDown() throws {
            func step(_ from: Double, _ goal: Double, daysIn: Int) throws -> MacroDrinks {
                let start = Hand.today.adding(days: -daysIn)
                return try drinks(try Hand.app { $0.caffeineCutBack = CaffeineCutBack(start: start, from: from, goal: goal) })
            }
            let first = try step(400, 100, daysIn: 0)
            #expect(first.caffeine?.limit == 320)
            #expect(first.advice == MacroCaffeineAdvice(kind: "step", mg: 320, goal: 100, day: Hand.today.adding(weeks: 3).iso))
            #expect(try step(400, 100, daysIn: 6).caffeine?.limit == 320 && step(400, 100, daysIn: 7).caffeine?.limit == 240)
            #expect(try step(400, 100, daysIn: 21).caffeine?.limit == 100 && step(400, 100, daysIn: 200).caffeine?.limit == 100)
            #expect(try step(100, 0, daysIn: 0).caffeine?.limit == 75, "20 is too small a step to keep to")
        }

        @Test func aHighAverageSaysSo() throws {
            func advice(_ mg: Double, days: Int, _ change: @escaping (inout MacroSettings) -> Void = { _ in }) throws -> MacroCaffeineAdvice? {
                try drinks(try Hand.app(entries: (1...days).map { Self.coffee(mg, at: HandLog.at(8, daysAgo: $0)) }, change)).advice
            }
            #expect(try advice(450, days: 3) == MacroCaffeineAdvice(kind: "average", mg: 450))
            #expect(try advice(450, days: 2) == nil, "two days aren't a habit")
            #expect(try advice(400, days: 5) == nil)
            let cutting = try advice(450, days: 3) { $0.caffeineCutBack = CaffeineCutBack(start: Hand.today, from: 450, goal: 100) }
            #expect(cutting?.kind == "step")
            let there = CaffeineCutBack(start: Hand.today.adding(days: -60), from: 450, goal: 400)
            #expect(try advice(450, days: 3) { $0.caffeineCutBack = there } == nil, "who cuts back knows")
            // Days that are logged in full with none on them count too.
            let entries =
                (1...3).map { Self.coffee(450, at: HandLog.at(8, daysAgo: $0)) }
                + [4, 5].map { HandLog.food("Eggs", 900, at: HandLog.at(8, daysAgo: $0)) }
            #expect(try drinks(try Hand.app(entries: entries, complete: [4, 5])).advice == nil)
        }

        @Test func aPreWorkoutCountsToo() throws {
            let powder = Hand.supplement("Pre-workout", [Dose(time: .midday)], unit: "scoop", [("Caffeine", 300, "mg")])
            var latte = Hand.drunk("Latte", 300, at: HandLog.at(8))
            latte.micros = nil
            let app = try Hand.app([powder], entries: [latte])
            let before = try #require(try drinks(app, at: HandLog.at(12)).caffeine)
            #expect(before.total == 0, "the food's own numbers, as they were logged")
            _ = try Hand.mark(app, Hand.ids(powder), at: HandLog.at(12, 5))
            _ = try Hand.extra(app, powder, at: HandLog.at(12, 30))
            let after = try drinks(app, at: HandLog.at(13))
            #expect(after.caffeine?.total == 600 && after.caffeine?.lastMillis == HandLog.at(12, 30) && after.advice?.kind == "over")
            #expect(try Hand.page(app, on: HandLog.today, at: HandLog.at(24, 5)).drinks?.caffeineTaken == 600)
        }

        /// A drink with no number for it gets the usual amount for its kind when it's logged.
        @Test func aDrinkWithoutANumberGetsTheUsual() throws {
            let app = try Hand.app(catalog: HandLog.usda)
            var tea = try #require(app.catalog.food(id: "usda:171917"))
            #expect(tea.extras.removeValue(forKey: "caffeine") != nil)
            try app.put([FoodCorrection(food: tea, updatedAt: MacroAppTests.date(HandLog.at(8)))], try HandLog.moment())
            let quick = try #require(try drinks(app).quick.first { $0.kind == "green-tea" })
            let logged = try #require(try Hand.drink(app, quick: quick.id).caffeine)
            #expect(logged == 49, "20 mg in 100 ml of tea")
            #expect(try drinks(app).caffeine?.total == 49)
        }

        @Test func aBeerIsntWater() throws {
            var beer = HandLog.food("Beer, lager", 153, at: HandLog.at(8))
            beer.grams = 355
            var mixed = HandLog.food("Rum and cola", 200, at: HandLog.at(8))
            mixed.grams = 300
            let app = try Hand.app(entries: [beer, mixed, Hand.drunk("Kombucha", 250, at: HandLog.at(8))])
            #expect(try drinks(app).fromDrinks == MacroQuantity(value: 250, unit: "ml"))
            #expect(try drinks(app).usual.map(\.name) == ["Kombucha"])
        }
    }
}
