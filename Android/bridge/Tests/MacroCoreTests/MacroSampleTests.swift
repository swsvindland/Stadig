import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import FoodLogging
@testable import MacroCore

extension MacroCoreSuites {
    /// The sample person a debug launch fills an empty store with, over the USDA catalog the app ships. The person is
    /// NutritionEngine's `SampleEater`, whose draws SampleEaterTests is about; the numbers here are the ones iOS's app gets for the
    /// same person (`AppModelTests.theSamplePersonIsTheSameEveryTime`), so the two apps' debug launches show one.
    @Suite("Macro's sample person")
    struct MacroSampleTests {
        /// The catalog as it is in the repo, which the Android app packs as an asset.
        static let usda = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // MacroCoreTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // bridge
            .deletingLastPathComponent()  // Android
            .deletingLastPathComponent()  // the repo
            .appendingPathComponent("Packages/FoodDatabase/Sources/FoodDatabase/Resources/usda.db").path

        /// Monday, December 14, 2026 at 20:00 in New York.
        static let evening = MacroAppTests.now + 11 * 3_600_000
        static let monday = MacroAppTests.monday

        /// Every argument off but the sample's own.
        static func seed(_ change: (inout MacroDebugSeed) -> Void = { _ in }) -> MacroDebugSeed {
            var seed = MacroDebugSeed(
                sample: true, plan: false, today: false, ownTargets: false, imperial: false, processed: false, emptyYesterday: false,
                noMeals: false, upcoming: false, ownFoods: false, checkIn: false, managedCut: false, cutDecision: false, finishLine: false,
                goalsChanged: false, planCheck: false, trip: false, supplements: false, overLimit: false, mealTiming: false, fast: false,
                reminders: false)
            change(&seed)
            return seed
        }

        static func app(catalog: String = usda) throws -> MacroApp { try MacroApp(path: "", catalogPath: catalog, inMemory: true) }

        @discardableResult
        static func run(_ seed: MacroDebugSeed, on app: MacroApp, at nowMillis: Int64 = evening) throws -> MacroAppStatus {
            let json = try app.debugSeed(argumentsJSON: BridgeJSON.string(seed), nowMillis: nowMillis, zoneID: MacroAppTests.newYork)
            return try JSONDecoder().decode(MacroAppStatus.self, from: Data(json.utf8))
        }

        /// How many records the store holds of each kind the sample writes.
        private func counts(_ app: MacroApp) throws -> [Int] {
            let store = app.database
            return [
                try store.all(ProfileRecord.self).count, try store.all(MacroSettings.self).count, try store.all(FoodEntry.self).count,
                try store.all(WeighIn.self).count, try store.all(DayStatus.self).count, try store.all(SavedMeal.self).count,
                try store.all(PhasePlan.self).count, try store.all(CheckIn.self).count,
            ]
        }

        // MARK: The person

        @Test func theSameNumbersAsOnIOS() throws {
            let app = try Self.app()
            let status = try Self.run(Self.seed(), on: app)
            #expect(status.onboarded && status.today == Self.monday.iso && status.revision > 0)

            let entries = try app.database.all(FoodEntry.self)
            #expect(entries.count == 205)
            #expect(abs(entries.map(\.nutrients.kcal).reduce(0, +) - 40_397.6) < 1)
            let weighIns = MacroReading.weighIns(try app.database.all(WeighIn.self))
            #expect(weighIns.count == 22)
            #expect(abs((weighIns.first?.kg ?? 0) - 84.375) < 0.01)
            #expect(abs((weighIns.last?.kg ?? 0) - 81.415) < 0.01)
            #expect(try app.database.all(DayStatus.self).count == 22)
            #expect(Set(try app.database.all(SavedMeal.self).map(\.name)) == ["Oats and yogurt", "Chicken and rice"])
        }

        @Test func everyFoodIsTheCatalogs() throws {
            let app = try Self.app()
            try Self.run(Self.seed(), on: app)
            let entries = try app.database.all(FoodEntry.self)
            #expect(entries.allSatisfy { $0.foodID?.hasPrefix("usda:") ?? false })
            #expect(Set(entries.map(\.foodID)).count == 11, "each of the menu's foods is one of the catalog's own")
            #expect(entries.allSatisfy { $0.micros?.isEmpty == false && $0.amountLabel.hasSuffix(" g") })
            #expect(entries.allSatisfy { $0.day < Self.monday && $0.day == Day($0.date, timeZone: TimeZone(identifier: MacroAppTests.newYork)!) })
        }

        @Test(arguments: ["", "/nonexistent/usda.db"]) func withoutACatalogTheDaysAreStillFilled(path: String) throws {
            let app = try Self.app(catalog: path)
            #expect(try Self.run(Self.seed(), on: app).onboarded)
            let entries = try app.database.all(FoodEntry.self)
            #expect(entries.count == 205 && entries.allSatisfy { $0.foodID == nil })
            #expect(try app.database.all(MacroSettings.self).first?.assessmentStart == Self.monday.adding(days: -24))
            #expect(try app.database.all(DayStatus.self).count == 22)
            #expect(try app.database.all(SavedMeal.self).isEmpty)
        }

        @Test func theArgumentsMakeThePerson() throws {
            let app = try Self.app()
            try Self.run(
                Self.seed {
                    $0.imperial = true
                    $0.processed = true
                    $0.emptyYesterday = true
                    $0.noMeals = true
                }, on: app)
            #expect(try app.database.all(ProfileRecord.self).first?.profile.units == UnitPreference(weight: .lb, length: .inch))
            let entries = try app.database.all(FoodEntry.self)
            #expect(entries.contains { $0.name.localizedCaseInsensitiveContains("pizza") })
            #expect(!entries.contains { $0.day == Self.monday.adding(days: -1) })
            #expect(try app.database.all(SavedMeal.self).isEmpty)
        }

        /// Every day since they began, arriving at today's: the change this month that Your shape shows, and the shape it's drawn over.
        @Test(arguments: [false, true]) func theScoresAreKeptDayByDay(onAPlan: Bool) throws {
            let app = try Self.app()
            try Self.run(Self.seed { $0.plan = onAPlan }, on: app)
            let days = try app.database.all(ScoreDayRecord.self).sorted { $0.day < $1.day }
            #expect(days.map(\.day) == (-24...0).map { Self.monday.adding(days: $0) })
            #expect(days.allSatisfy { Set($0.scores.keys) == [.vitality, .discipline] })
            #expect(days.last?.updatedAt == MacroAppTests.date(Self.evening))
            #expect(app.scores.history == ScoreHistory(app: .macroTrack, days: days, today: Self.monday), "read back, and measured from")
        }

        // MARK: What comes after

        @Test func aPlanIsTheOneRecommended() throws {
            let app = try Self.app()
            try Self.run(Self.seed { $0.plan = true }, on: app)
            let plans = try app.database.all(PhasePlan.self)
            let plan = try #require(plans.first)
            // Leaner is among the sample's goals, so it's one Stadig Macro runs.
            #expect(plans.count == 1 && plan.isManaged)
            #expect(plan.phases.first?.start == Self.monday)
            #expect(plan.created == MacroAppTests.date(Self.evening), "the moment it was given, not the clock's")
            let checkIns = try app.database.all(CheckIn.self)
            #expect(checkIns.map(\.day) == [Self.monday])
            #expect(try app.database.all(MacroSettings.self).first?.checkInPutAway == Self.monday)
            #expect(app.records?.plan?.id == plan.id && app.analysed?.analysis?.plan?.id == plan.id)
        }

        @Test func ownTargetsOverAPlanHoldFromToday() throws {
            let app = try Self.app()
            try Self.run(
                Self.seed {
                    $0.plan = true
                    $0.ownTargets = true
                }, on: app)
            let checkIns = try app.database.all(CheckIn.self)
            let own = try #require(checkIns.first)
            #expect(checkIns.count == 1 && own.isOwn && own.day == Self.monday)
            #expect([own.kcal, own.protein, own.carbs, own.fat] == [2_100, 180, 210, 60])
            #expect(own.plan != nil, "the plan's own are kept beside them")
            #expect(try app.database.all(MacroSettings.self).first?.checkInPutAway == Self.monday)
        }

        @Test func ownTargetsWithoutAPlanRanFromTheStart() throws {
            let app = try Self.app()
            try Self.run(Self.seed { $0.ownTargets = true }, on: app)
            let checkIns = try app.database.all(CheckIn.self)
            #expect(checkIns.map(\.day) == [Self.monday.adding(days: -24)] && checkIns.allSatisfy(\.isOwn))
            #expect(checkIns.first?.updatedAt == MacroAppTests.date(Self.evening), "the moment it was given, not the clock's")
            #expect(app.analysed?.analysis?.own?.since == Self.monday.adding(days: -24))
        }

        @Test func todayIsYesterdaysFoodUpToFive() throws {
            let app = try Self.app()
            try Self.run(Self.seed { $0.today = true }, on: app)
            let entries = try app.database.all(FoodEntry.self)
            let today = entries.filter { $0.day == Self.monday }
            // As iOS's `seedToday` has it after 17:00.
            #expect(entries.count == 213 && today.count == 8)
            #expect(abs(today.map(\.nutrients.kcal).reduce(0, +) - 1_412.2) < 1)
            #expect(today.allSatisfy { $0.date < MacroAppTests.date(Self.evening) })
        }

        // MARK: Only an empty store

        @Test func aSecondTimeAddsNothing() throws {
            let app = try Self.app()
            let everything = Self.seed {
                $0.plan = true
                $0.today = true
                $0.ownTargets = true
            }
            let status = try Self.run(everything, on: app)
            let before = try counts(app)
            #expect(try Self.run(everything, on: app) == status)
            #expect(try counts(app) == before)
        }

        @Test func somebodyElsesDataIsLeftAlone() throws {
            let everything = Self.seed {
                $0.plan = true
                $0.today = true
                $0.ownTargets = true
            }
            // Someone who set up, and food without a profile, as an import can leave.
            let setUp = try Self.app()
            try MacroAppTests.finish(setUp)
            let before = try counts(setUp)
            try Self.run(everything, on: setUp)
            #expect(try counts(setUp) == before)

            let fed = try Self.app()
            let entry = FoodEntry(
                date: MacroAppTests.date(MacroAppTests.now), day: Self.monday, name: "Soup", amountLabel: "1 bowl",
                nutrients: Nutrients(kcal: 300, protein: 10, carbs: 40, fat: 10), source: .quickAdd)
            try fed.database.save([entry])
            #expect(try !Self.run(everything, on: fed).onboarded)
            #expect(try counts(fed) == [0, 0, 1, 0, 0, 0, 0, 0])
        }

        /// Dinner at seven while that's still to come, and lunch and dinner on the two days after, stamped as they're seeded.
        @Test func foodForLater() throws {
            for (nowMillis, names) in [
                (MacroAppTests.now, ["Salmon and rice", "Chicken salad", "Pasta bake", "Chicken salad", "Pasta bake"]),
                (Self.evening, ["Chicken salad", "Pasta bake", "Chicken salad", "Pasta bake"]),
            ] {
                let app = try Self.app()
                try Self.run(Self.seed { $0.upcoming = true }, on: app, at: nowMillis)
                let later = try #require(app.records).foodLog.upcoming
                #expect(later.map(\.name) == names && later.last?.date == Self.monday.adding(days: 2).at(hour: 19, minute: 0))
                #expect(later.allSatisfy { $0.updatedAt == MacroAppTests.date(nowMillis) && $0.day == Day($0.date) })
                #expect(later.last?.nutrients == Nutrients(kcal: 720, protein: 48, carbs: 80, fat: 24) && later.last?.amountLabel == "1 serving")
            }
        }

        /// Foods of their own, which nobody can make on Android yet, two stars, and a banana at what a package says.
        @Test func foodsOfTheirOwn() throws {
            let app = try Self.app()
            try Self.run(Self.seed { $0.ownFoods = true }, on: app)
            let own = try #require(app.records).own
            try #require(own.foods.count == 2)
            #expect(own.foods.map(\.name) == ["Granola", "Beef stew"] && own.foods.map(\.source) == [.label, .custom])
            #expect(own.foods.first?.barcode == "00012345678905" && own.foods.last?.basis == .serving)
            #expect(own.corrections.keys.sorted() == ["usda:173944"])
            let banana = try #require(own.corrections["usda:173944"]).nutrients
            #expect([banana.kcal, banana.protein, banana.carbs, banana.fat] == [120, 2, 25, 0.5])
            #expect(own.favorites == Set([own.foods[1].id, "usda:173944"]))
            let groups = try HandLog.logger(app, at: Self.evening).groups
            #expect(groups.suffix(2).map(\.kind) == ["favorites", "myFoods"] && groups.suffix(2).map(\.rows.count) == [2, 2])

            // Without the catalog there's no banana, and without the sample nobody.
            let bare = try Self.app(catalog: "")
            try Self.run(Self.seed { $0.ownFoods = true }, on: bare)
            #expect(bare.records?.own.foods.count == 2 && bare.records?.own.corrections.isEmpty == true && bare.records?.own.favorites.count == 1)
            let nobody = try Self.app()
            try Self.run(
                Self.seed {
                    $0.sample = false
                    $0.ownFoods = true
                }, on: nobody)
            #expect(nobody.records?.own == OwnFoods())
        }

        /// The person the timings are measured with, who isn't the sample.
        @Test func aLongHistory() throws {
            let app = try Self.app()
            let status = try Self.run(
                Self.seed {
                    $0.sample = false
                    $0.longHistoryYears = 1
                }, on: app)
            #expect(status.onboarded && status.today == Self.monday.iso)
            let history = LongHistory(years: 1, now: MacroAppTests.date(Self.evening))
            let read = try #require(app.records)
            #expect(read.foodLog.all.count == history.entries.count && history.entries.count > 4_300)
            #expect(read.settings.id == MacroSettings.singletonID && read.plan != nil && read.weighIns.count == history.weighIns.count)
            #expect(read.supplementLogs.count == history.supplementLogs.count && read.water.count == history.water.count)
            #expect(read.fasts.count == history.fasts.count && read.savedMeals.count == history.savedMeals.count)
            // It's a person's store from then on.
            try Self.run(
                Self.seed {
                    $0.sample = false
                    $0.longHistoryYears = 1
                }, on: app)
            #expect(app.records?.foodLog.all.count == history.entries.count)
        }

        /// The same person with two foods in every day of it that they've corrected since, which is what the timings of a correction are over.
        @Test func aLongHistoryWithFoodsCorrected() throws {
            let app = try Self.app()
            try Self.run(
                Self.seed {
                    $0.sample = false
                    $0.longHistoryYears = 1
                    $0.ownFoods = true
                }, on: app)
            let read = try #require(app.records)
            #expect(read.own.corrections.keys.sorted() == ["usda:171890", "usda:173944"] && read.own.foods.isEmpty)
            let daily = read.foodLog.eaten.filter { read.own.isCorrected($0.foodID ?? "") }
            #expect(daily.count == 2 * 365 && Set(daily.map(\.day)).count == 365)
            #expect(daily.allSatisfy { $0.updatedAt == $0.date })
            let suggested = app.suggested(read).filter { read.own.isCorrected($0.foodID ?? "") }
            #expect(suggested.allSatisfy { abs($0.nutrients.kcal - 1.2 * ($0.grams ?? 0)) < 0.01 } && suggested.count == daily.count)
            #expect(app.suggestedLog?.timesWorkedOut == 16, "eight amounts of each")
        }

        @Test func nothingIsSeededWithoutTheSample() throws {
            let app = try Self.app()
            let status = try Self.run(
                Self.seed {
                    $0.sample = false
                    $0.upcoming = true
                    $0.plan = true
                    $0.today = true
                    $0.ownTargets = true
                }, on: app)
            #expect(status == MacroAppStatus(onboarded: false, revision: 0, analysis: 1, today: Self.monday.iso, supplements: false))
            #expect(try counts(app).allSatisfy { $0 == 0 })
        }

        @Test func argumentsThatArentOnesAreRefused() throws {
            let app = try Self.app()
            let error = #expect(throws: MacroCoreError.self) {
                try app.debugSeed(argumentsJSON: "{}", nowMillis: Self.evening, zoneID: MacroAppTests.newYork)
            }
            guard case .invalidRequest = error else {
                Issue.record("Expected .invalidRequest, got \(String(describing: error))")
                return
            }
            #expect(try counts(app).allSatisfy { $0 == 0 })
        }

        // MARK: The catalog

        /// `Bundle.module` ends an Android app's process: its foods come from the file the app copied, never from the package's own.
        @Test func theCatalogIsNeverThePackages() throws {
            let sources = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources/MacroCore")
            let files = try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil).filter {
                $0.pathExtension == "swift"
            }
            #expect(files.count > 5)
            for file in files {
                let text = try String(contentsOf: file, encoding: .utf8)
                #expect(!text.contains("standard()") && !text.contains("bundledUSDA"), "\(file.lastPathComponent)")
            }
        }
    }
}
