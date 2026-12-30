import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore

extension MacroCoreSuites {
    /// The debug launch's stack, drinks and fasts, which the pages of what's tracked are looked at with. Each has to come to what it's named
    /// for, whichever day of the week the app is launched on and wherever the phone is.
    @Suite("Macro's seeded stack")
    struct MacroStackSeedTests {
        /// Each weekday from the Monday, and by turns in three zones.
        private static let launches = (0..<7).map { (ahead: $0, zone: [HandLog.newYork, "Europe/Oslo", "Asia/Tokyo"][$0 % 3]) }

        private struct Seeded {
            var app: MacroApp
            var moment: MacroApp.Moment
            var today: Day { moment.today }

            func all<Record: StoredRecord>(_ type: Record.Type) throws -> [Record] { try app.database.all(type) }
        }

        /// Launched so many days after the Monday, at an hour of the clock there.
        private func sample(
            _ ahead: Int, _ zone: String = HandLog.newYork, at hour: Int = 20, _ change: (inout MacroDebugSeed) -> Void
        ) throws -> Seeded {
            let app = try MacroSampleTests.app()
            let day = MacroAppTests.monday.adding(days: ahead)
            let millis = day.at(hour: hour, minute: 0, timeZone: try #require(TimeZone(identifier: zone))).wholeMilliseconds
            _ = try app.debugSeed(argumentsJSON: BridgeJSON.string(MacroSampleTests.seed(change)), nowMillis: millis, zoneID: zone)
            return Seeded(app: app, moment: try HandLog.moment(millis, zone: zone))
        }

        @Test func seedsAreTheSameEveryWeekday() throws {
            for (ahead, zone) in Self.launches {
                let seeded = try sample(ahead, zone) { $0.supplements = true }
                let (today, calendar) = (seeded.today, seeded.moment.calendar)
                let stack = MacroReading.supplements(try seeded.all(Supplement.self))
                #expect(stack.map(\.name) == ["Fish Oil 1200 mg", "Multivitamin", "Pre-Workout", "Sleep Gummies"], "\(today)")
                #expect(stack.allSatisfy { !$0.paused && $0.facts.barcode == nil && $0.facts.source == .custom && $0.facts.brand == nil })
                #expect(try #require(seeded.app.records).settings.drinks && seeded.app.status(seeded.moment).supplements, "\(today)")

                // Two weeks of them, most of what was due, and none of today's.
                let logs = try seeded.all(SupplementLog.self)
                let profile = try #require(seeded.app.records?.profile)
                let due = (1...14).flatMap { ago in
                    SupplementPlan.due(
                        on: today.adding(days: -ago), stack: stack, logs: [],
                        training: SupplementPlan.isTrainingDay(today.adding(days: -ago), profile: profile, lift: nil), calendar: calendar)
                }
                #expect(due.count > 60 && logs.count < due.count && logs.count * 10 > due.count * 7, "\(today): \(logs.count) of \(due.count)")
                #expect(Set(logs.map(\.day)) == Set((1...14).map { today.adding(days: -$0) }), "\(today)")
                #expect(Set(logs.map(\.name)) == Set(stack.map(\.name)), "\(today)")
                // A gummy at bedtime may be taken past midnight, and is still that night's.
                #expect(logs.allSatisfy { abs($0.day.days(until: Day($0.date, calendar: calendar))) <= 1 && $0.date < seeded.moment.now })

                let drinks = try seeded.all(FoodEntry.self).filter { $0.source == .drink }
                let (coffees, cans) = (drinks.filter { $0.name == "Coffee" }, drinks.filter { $0.name == "Energy drink" })
                #expect(coffees.count + cans.count == drinks.count && (15...29).contains(coffees.count) && (1...13).contains(cans.count))
                #expect(cans.allSatisfy { $0.fluid == 473 && $0.micros?["caffeine"] == 160 && $0.foodID == nil && $0.brand == nil })
                #expect(coffees.allSatisfy { ($0.micros?["caffeine"] ?? 0) > 50 && $0.fluid == 237 && $0.foodID != nil })
                let water = try seeded.all(WaterLog.self)
                #expect((25...56).contains(water.count) && water.allSatisfy { $0.ml == 500 && $0.day < today }, "\(today)")

                // Today has its first coffee, by the clock there, and its doses to take.
                let morning = try #require(coffees.max { $0.date < $1.date })
                #expect(morning.day == today && morning.date == today.at(hour: 7, minute: 30, calendar: calendar), "\(today)")
                let page = try trackers(seeded)
                #expect(page.doses?.taken == 0 && (4...5).contains(page.doses?.open ?? 0), "\(today)")
                #expect((page.drinks?.caffeine?.total ?? 0) > 50 && page.lastMeal == nil, "\(today)")
            }
        }

        private func trackers(_ seeded: Seeded) throws -> MacroTrackers {
            try HandLog.decode(
                seeded.app.trackersJSON(
                    requestJSON: BridgeJSON.string(MacroTrackersRequest()), nowMillis: seeded.moment.now.wholeMilliseconds,
                    zoneID: seeded.moment.zone.identifier))
        }

        /// Those of `SampleRandom(seed: 14)`, which iOS's launch draws by too.
        @Test func theSameDrawsEachTime() throws {
            let (one, other) = (try sample(0) { $0.supplements = true }, try sample(0) { $0.supplements = true })
            let dates = try one.all(SupplementLog.self).map(\.date).sorted()
            #expect(try dates == other.all(SupplementLog.self).map(\.date).sorted())
            let cans = try one.all(FoodEntry.self).filter { $0.name == "Energy drink" }.map { $0.day.days(until: one.today) }.sorted()
            let glasses = try one.all(WaterLog.self).count
            #expect(dates.count == 50 && glasses == 39 && cans == [4, 6, 7, 9, 10, 11, 14])
        }

        /// Before the morning's coffee there's none of it, and nothing of the day before is ahead.
        @Test func atNightNothingIsAhead() throws {
            let seeded = try sample(1, at: 1) { $0.supplements = true }
            #expect(try seeded.all(FoodEntry.self).filter { $0.source == .drink }.allSatisfy { $0.day < seeded.today })
            #expect(try seeded.all(SupplementLog.self).allSatisfy { $0.date < seeded.moment.now })
        }

        /// A night of 16 hours, with the breakfast that would have ended it gone, and with `-seedFast` one of 24 hours since last night's
        /// dinner.
        @Test func theNightAndTheFast() throws {
            for (ahead, zone) in Self.launches {
                let seeded = try sample(ahead, zone, at: 9) { $0.fast = true }
                let (records, now, today) = (try #require(seeded.app.records), seeded.moment.now, seeded.today)
                #expect(records.settings.mealTiming && !seeded.app.status(seeded.moment).supplements, "\(today)")
                let runs = records.fastRuns(at: now)
                try #require(runs.count == 2, "\(today)")
                #expect(!runs[0].isRunning && runs[0].duration(at: now) == 16 * 3_600 && runs[0].fast.goalHours == 16, "\(today)")
                #expect(runs[0].fast.start < today.adding(days: -1).date(calendar: seeded.moment.calendar), "earlier in the week: \(today)")
                #expect(runs[1].isRunning && runs[1].fast.goalHours == 24, "\(today)")
                #expect(Day(runs[1].fast.start, calendar: seeded.moment.calendar) == today.adding(days: -1), "\(today)")
            }
            let night = try sample(2, at: 9) { $0.mealTiming = true }
            #expect(try #require(night.app.records).settings.mealTiming && night.all(Fast.self).map(\.goalHours) == [16])
        }

        /// What S4's row is looked at with: vitamin D over the limit, from the supplement.
        @Test func overLimitIsFirstInUpNext() throws {
            for (ahead, zone) in Self.launches.suffix(3) {
                let seeded = try sample(ahead, zone) { $0.overLimit = true }
                let stack = try seeded.all(Supplement.self)
                #expect(stack.map(\.name) == ["Vitamin D3"] && stack.first?.facts.ingredients.map(\.value) == [250])
                #expect(try seeded.all(SupplementLog.self).count == 14)
                let row = try #require(try HandLog.more(seeded.app, at: seeded.moment.now.wholeMilliseconds, zone: zone).upNext.first)
                #expect(row.kind == "overLimit" && row.overLimit?.key == "vitaminD" && row.overLimit?.source == "Vitamin D3", "\(seeded.today)")
            }
            // Beside the stack it's a fifth.
            let both = try sample(2) {
                $0.supplements = true
                $0.overLimit = true
            }
            #expect(try both.all(Supplement.self).count == 5)
        }

        /// `-reminders`: what's seeded is reminded of at its usual times.
        @Test func remindersAreOn() throws {
            for (ahead, zone) in Self.launches {
                let seeded = try sample(ahead, zone, at: 9) { ($0.supplements, $0.reminders) = (true, true) }
                let millis = seeded.moment.now.wholeMilliseconds
                let settings = try HandOutside.settings(seeded.app, at: millis)
                #expect(settings.on && settings.times.map(\.minutes) == [480, 900, 1_140, 1_350], "\(seeded.today)")
                let doses = try HandOutside.page(seeded.app, at: millis, zone: zone).reminders.doses
                #expect(doses.first?.day == seeded.today.iso && doses.first { $0.time == "evening" }?.minutes == 1_140, "\(seeded.today)")
            }
            #expect(try !HandOutside.settings(sample(0) { $0.supplements = true }.app).on, "not without being asked for")
        }

        /// `-remindersAt 2`: the next comes two minutes on, whatever the hour, and with 90 what would have come before that comes with it.
        @Test func theNextReminderIsSoon() throws {
            // On a Wednesday there's nothing in the afternoon, which is for training days, as the Tuesday is.
            for (ahead, hour, minutes, next, times) in [
                (2, 6, 2, 362, ["morning"]), (2, 9, 2, 542, ["evening"]), (1, 9, 2, 542, ["afternoon"]), (2, 18, 90, 1_170, ["evening"]),
                (2, 18, 300, 1_380, ["evening", "bedtime"]), (2, 23, 2, 1_382, ["bedtime"]), (2, 23, 90, 1_439, ["bedtime"]),
            ] {
                let seeded = try sample(ahead, at: hour) { ($0.supplements, $0.remindersAt) = (true, minutes) }
                let doses = try HandOutside.page(seeded.app, at: seeded.moment.now.wholeMilliseconds).reminders.doses
                let first = doses.prefix { $0.day == seeded.today.iso && $0.minutes == next }
                #expect(first.map(\.time) == times, "\(ahead), \(hour) and \(minutes)")
            }
            // The person with years of log has a stack too.
            let app = try MacroSampleTests.app()
            try MacroSampleTests.run(MacroSampleTests.seed { ($0.sample, $0.longHistoryYears, $0.remindersAt) = (false, 1, 5) }, on: app)
            #expect(try HandOutside.page(app, at: MacroSampleTests.evening).reminders.doses.first?.minutes == 1_205)
            for minutes in [-5, 0, 1_440] {
                let app = try MacroSampleTests.app()
                #expect(throws: MacroCoreError.self) { try MacroSampleTests.run(MacroSampleTests.seed { $0.remindersAt = minutes }, on: app) }
                #expect(try app.database.all(FoodEntry.self).isEmpty, "refused before anything is saved")
            }
        }

        /// They're for the sample person. Somebody's own store has none of it put in.
        @Test func nobodyElsesStoreIsFilled() throws {
            let app = try HandLog.app()
            let seed = MacroSampleTests.seed {
                ($0.supplements, $0.overLimit) = (true, true)
                ($0.mealTiming, $0.fast, $0.remindersAt) = (true, true, 2)
            }
            try MacroSampleTests.run(seed, on: app)
            #expect(try app.database.all(Supplement.self).isEmpty && app.database.all(Fast.self).isEmpty)
            #expect(try app.database.all(MacroSettings.self).allSatisfy { !$0.drinks && !$0.mealTiming && !$0.remindsOfDoses })
        }
    }
}
