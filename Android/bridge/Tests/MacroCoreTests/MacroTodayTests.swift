import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore

extension MacroCoreSuites {
    /// Today through the bridge: the numbers are NutritionEngine's (`TodayFactsTests`), so these are about whose records, which
    /// day and which zone they are made from.
    @Suite("Macro's Today")
    struct MacroTodayTests {
        static let morning = MacroAppTests.now
        static let newYork = MacroAppTests.newYork
        static let hour: Int64 = 3_600_000

        static func today(_ app: MacroApp, _ nowMillis: Int64 = morning, zone: String = newYork) throws -> MacroTodayScreen {
            try JSONDecoder().decode(MacroTodayScreen.self, from: Data(app.todayJSON(nowMillis: nowMillis, zoneID: zone).utf8))
        }

        /// The person of setup's tests (82 kg, 180 cm, leaner), just set up at `nowMillis`.
        static func setUp(at nowMillis: Int64 = morning) throws -> MacroApp {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try MacroAppTests.finish(app, MacroAppTests.answers, nowMillis)
            return app
        }

        static func food(_ kcal: Double, at millis: Int64) -> FoodEntry {
            let date = MacroAppTests.date(millis)
            return FoodEntry(
                date: date, day: Day(date, timeZone: TimeZone(identifier: newYork)!), name: "Soup", amountLabel: "1 bowl",
                nutrients: Nutrients(kcal: kcal, protein: 20, carbs: 40, fat: 10), source: .quickAdd, updatedAt: date)
        }

        // MARK: The first day

        @Test func theFirstDay() throws {
            let screen = try Self.today(try Self.setUp())
            #expect(screen.day == "2026-12-14")
            #expect(screen.place == MacroTodayPlace(kind: "assessment", number: 1, of: 21))

            #expect(screen.hero.calories == 0 && screen.hero.reading == "eaten" && screen.hero.eaten == 0)
            #expect(screen.hero.planned == nil && screen.hero.target == nil && screen.hero.fraction == nil)
            #expect(screen.hero.note == "Eat as you normally do and log everything. No deficit or surplus yet.")
            #expect(
                screen.hero.macros == [
                    MacroTodayGrams(kind: "protein", grams: 150, reading: "left", leftToSay: 150, target: 150, fraction: 0),
                    MacroTodayGrams(kind: "carbs", grams: 0, reading: "logged", fraction: 0),
                    MacroTodayGrams(kind: "fat", grams: 0, reading: "logged", fraction: 0),
                ])

            #expect(screen.week.line == MacroWeekLine(kind: "none") && screen.week.average == nil)
            #expect(screen.week.days.map(\.day) == (14...20).map { "2026-12-\($0)" })
            #expect(screen.week.days.map(\.timing) == ["today"] + Array(repeating: "ahead", count: 6))
            #expect(screen.week.days.allSatisfy { $0.eaten == 0 && $0.eatenShare == 0 && $0.totalShare == 0 && $0.target == nil })
        }

        @Test func beforeSetupTheresOnlyTheDay() throws {
            let screen = try Self.today(try MacroApp(path: "", catalogPath: "", inMemory: true))
            #expect(screen.day == "2026-12-14" && screen.place == MacroTodayPlace(kind: "none"))
            #expect(screen.hero.calories == 0 && screen.hero.note == nil && screen.hero.macros.allSatisfy { $0.target == nil })
            #expect(screen.week.days.count == 7)
        }

        // MARK: Which day

        @Test func justPastMidnightIsTheNewDay() throws {
            let app = try Self.setUp()
            // Tuesday, December 15, 2026 at 00:01 in New York: 21:01 the evening before in Los Angeles.
            let midnight = Self.morning + 15 * Self.hour + 60_000
            let newYork = try Self.today(app, midnight)
            #expect(newYork.day == "2026-12-15" && newYork.place == MacroTodayPlace(kind: "assessment", number: 2, of: 21))
            #expect(newYork.week.days.map(\.timing).prefix(2) == ["past", "today"])
            let losAngeles = try Self.today(app, midnight, zone: "America/Los_Angeles")
            #expect(losAngeles.day == "2026-12-14" && losAngeles.place == MacroTodayPlace(kind: "assessment", number: 1, of: 21))
            #expect(losAngeles.week.days.map(\.timing).prefix(2) == ["today", "ahead"])
        }

        @Test func aSundayEndsItsWeek() throws {
            let sunday = try Self.today(try Self.setUp(), Self.morning + 6 * MacroAppTests.day)
            #expect(sunday.day == "2026-12-20")
            #expect(sunday.week.days.first?.day == "2026-12-14" && sunday.week.days.last?.day == "2026-12-20")
            #expect(sunday.week.days.map(\.timing) == Array(repeating: "past", count: 6) + ["today"])
        }

        // MARK: What it's made from

        @Test func theSampleWithAPlan() throws {
            let app = try MacroSampleTests.app()
            // 18:00, with today's food up to 17:00.
            let evening = Self.morning + 9 * Self.hour
            try MacroSampleTests.run(
                MacroSampleTests.seed {
                    $0.plan = true
                    $0.today = true
                }, on: app, at: evening)
            let screen = try Self.today(app, evening)

            let monday = MacroAppTests.monday
            let plan = try #require(try app.database.all(PhasePlan.self).first?.phases.first)
            #expect(screen.place == MacroTodayPlace(kind: "phase", label: plan.kind.label, number: 1, of: plan.weeks))
            let checkIn = try #require(try app.database.all(CheckIn.self).first)
            #expect(checkIn.day == monday && screen.hero.target == Int(checkIn.kcal.rounded()))
            #expect(["left", "over"].contains(screen.hero.reading) && screen.hero.note == nil)

            // The facts of the same records, read again here.
            let now = MacroAppTests.date(evening)
            let entries = MacroReading.entries(try app.database.all(FoodEntry.self))
            let intake = DayIntake(entries.filter { $0.day == monday }, doses: [], now: now)
            #expect(intake.eaten.kcal > 1_000)
            let targets = DailyTargets(
                mode: .phase, kcal: checkIn.kcal, protein: checkIn.protein, carbs: checkIn.carbs, fat: checkIn.fat, note: "")
            #expect(screen.hero == MacroTodayHero(TodayHeroFacts(targets: targets, intake: intake, showAllMacros: true)))
            let today = try #require(screen.week.days.first)
            #expect(today.day == monday.iso && today.eaten == screen.hero.eaten && today.target == screen.hero.target)
            #expect(screen.week.line == MacroWeekLine(kind: "one", kcal: screen.hero.target))
        }

        @Test func proteinAloneWhenTheOthersAreOff() throws {
            let app = try Self.setUp()
            var settings = try #require(try app.database.all(MacroSettings.self).first)
            settings.showAllMacros = false
            settings.updatedAt = MacroAppTests.date(Self.morning + 1)
            try app.save([settings], .init(nowMillis: Self.morning, zoneID: Self.newYork))
            #expect(try Self.today(app).hero.macros.map(\.kind) == ["protein"])
        }

        /// Dinner logged at noon is planned until its time comes, with nothing written since.
        @Test func foodForLaterIsEatenOnceItsTimeComes() throws {
            let app = try Self.setUp()
            let seven = Self.morning + 10 * Self.hour
            try app.save(
                [Self.food(500, at: Self.morning), Self.food(700, at: seven)], .init(nowMillis: Self.morning, zoneID: Self.newYork))
            let noon = try Self.today(app, Self.morning + 3 * Self.hour).hero
            #expect(noon.eaten == 500 && noon.planned == 700 && noon.calories == 1_200 && noon.reading == "logged")
            let evening = try Self.today(app, seven).hero
            #expect(evening.eaten == 1_200 && evening.planned == nil && evening.calories == 1_200 && evening.reading == "eaten")
        }

        /// What a tap logs has to show before the analysis that follows it, so the food is the records' and the rest the last
        /// analysis's.
        @Test func theFoodIsTheRecordsAndTheRestTheLastAnalysis() throws {
            let app = try MacroSampleTests.app()
            let evening = Self.morning + 9 * Self.hour
            try MacroSampleTests.run(MacroSampleTests.seed { $0.plan = true }, on: app, at: evening)
            let moment = try MacroApp.Moment(nowMillis: evening, zoneID: Self.newYork)
            let read = try #require(app.records)
            let analysis = try #require(app.analysed?.analysis)
            let before = MacroTodayScreen(records: read, analysis: analysis, moment: moment)
            #expect(before.hero.eaten == 0)

            var records = read
            records.foodLog = records.foodLog.inserting(
                [Self.food(500, at: evening - Self.hour), Self.food(300, at: evening + Self.hour)], now: moment.now)
            var reads = 0
            app.beforeRead = {
                reads += 1
                return nil
            }
            let after = MacroTodayScreen(records: records, analysis: analysis, moment: moment)
            #expect(reads == 0 && after.hero.eaten == 500 && after.hero.planned == 300)
            #expect(after.week.days.first?.eaten == 500 && after.week.days.first?.planned == 300)
            #expect(after.hero.target == before.hero.target && after.place == before.place && after.week.line == before.week.line)

            // And targets come from the analysis given, not from the last one made.
            var other = analysis
            other.targets.kcal = 1_000
            let given = MacroTodayScreen(records: read, analysis: other, moment: moment)
            #expect(given.hero.target == 1_000 && given.week.days.first?.target == 1_000)
        }

        // MARK: Asking

        @Test func askingAgainReadsAndSavesNothing() throws {
            let app = try Self.setUp()
            let first = try Self.today(app)
            let revision = app.revision
            app.beforeRead = { .storage("read again") }
            #expect(try Self.today(app) == first)
            #expect(app.revision == revision)
        }

        @Test func aZoneNobodyKnowsIsRefused() throws {
            let app = try Self.setUp()
            #expect(throws: MacroCoreError.unknownTimeZone("Mars/Olympus")) {
                try app.todayJSON(nowMillis: Self.morning, zoneID: "Mars/Olympus")
            }
        }
    }
}
