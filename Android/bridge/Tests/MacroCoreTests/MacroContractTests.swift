import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import Testing

@testable import MacroCore

extension MacroCoreSuites {
    /// Holds Swift and Kotlin to one shape for Stadig Macro's screens, as LiftCore's ContractTests does for Stadig Lift's: the
    /// files `macro-*.json` in `Android/bridge/Contract` are what the bridge writes for the fixtures below, and `:macro:shared`'s
    /// MacroContractTest reads the same files on the JVM.
    ///
    /// They change only one way: change the types in `MacroContract.swift`, run `UPDATE_CONTRACT=1 Scripts/build.sh
    /// android-bridge-test`, read the diff, and change Kotlin's types to match (`MacroContract.kt`).
    @Suite("Macro's contract")
    struct MacroContractTests {
        static let contract = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // MacroCoreTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // bridge
            .appendingPathComponent("Contract")

        /// Set by hand to change the contract on purpose: never in CI.
        static let updating = ProcessInfo.processInfo.environment["UPDATE_CONTRACT"] == "1"

        /// `value` as the bridge writes it, against the file `name`: byte for byte, and decoded back.
        private func check<Value: Codable & Equatable>(_ value: Value, against name: String) throws {
            let file = Self.contract.appendingPathComponent(name)
            let expected = BridgeJSON.pretty(value) + "\n"
            if Self.updating {
                try Data(expected.utf8).write(to: file, options: .atomic)
            }
            let bytes = try Data(contentsOf: file)
            #expect(bytes == Data(expected.utf8), "Contract/\(name) should read:\n\(expected)")
            #expect(try JSONDecoder().decode(Value.self, from: bytes) == value)
        }

        private func keys(_ name: String) throws -> [String: Any] {
            let bytes = try Data(contentsOf: Self.contract.appendingPathComponent(name))
            return try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        }

        @Test func theStatusMatchesTheContract() throws {
            try check(MacroAppStatus.contractOnboarded, against: "macro-app-status.json")
        }

        @Test func theRequestMatchesTheContract() throws {
            try check(MacroOnboardingRequest.contractWeightStep, against: "macro-onboarding-request.json")
            // Every optional is present in the file, so Kotlin's mirror has to name each of them.
            let answers = try #require(try keys("macro-onboarding-request.json")["answers"] as? [String: Any])
            #expect(answers["birthYear"] != nil)
        }

        @Test func theScreenMatchesTheContract() throws {
            try check(try MacroOnboardingScreen.contract(.about), against: "macro-onboarding-screen.json")
            #expect(try keys("macro-onboarding-screen.json")["start"] == nil, "left out, not null")
        }

        @Test func theStartingPointMatchesTheContract() throws {
            try check(try MacroOnboardingScreen.contract(.start), against: "macro-onboarding-start.json")
            #expect(try keys("macro-onboarding-start.json")["start"] != nil)
        }

        @Test func todayMatchesTheContract() throws {
            try check(MacroTodayScreen.contractPlanned, against: "macro-today-screen.json")
            // Every optional is present in the file, so Kotlin's mirror has to name each of them.
            let screen = try keys("macro-today-screen.json")
            let hero = try #require(screen["hero"] as? [String: Any])
            #expect(["planned", "target", "fraction", "note"].allSatisfy { hero[$0] != nil })
            let place = try #require(screen["place"] as? [String: Any])
            #expect(["label", "number", "of"].allSatisfy { place[$0] != nil })
            let week = try #require(screen["week"] as? [String: Any])
            #expect((week["line"] as? [String: Any])?["kcal"] != nil && (week["average"] as? [String: Any])?["proteinTarget"] != nil)
        }

        @Test func todaysFirstDayMatchesTheContract() throws {
            try check(MacroTodayScreen.contractFirstDay, against: "macro-today-first-day.json")
            let screen = try keys("macro-today-first-day.json")
            #expect((screen["week"] as? [String: Any])?["average"] == nil, "left out, not null")
        }

        /// Every place and every line there is, under the names Kotlin reads them by: its MacroContractTest holds the same two
        /// files to `MacroTodayPlaces` and `MacroWeekLines`.
        @Test func everyPlaceAndLineMatchesTheContract() throws {
            let places = Array(sequence(first: TodayPlace.none, next: Self.following))
            let written = places.map(MacroTodayPlace.init)
            try check(written, against: "macro-today-places.json")
            #expect(Set(written.map(\.kind)).count == places.count, "no two share a name")

            let lines = Array(sequence(first: WeekCardFacts.Line.none, next: Self.following))
            try check(lines.map(MacroWeekLine.init), against: "macro-week-lines.json")
        }

        /// Each place leads to the next, in the enum's order, so a new one stops this compiling until it has its turn.
        static func following(_ place: TodayPlace) -> TodayPlace? {
            switch place {
            case .none: .ownTargets
            case .ownTargets: .assessment(day: 3, of: 21)
            case .assessment: .assessing
            case .assessing: .phase("Cut", week: 1, of: 4)
            case .phase: .miniCutMaintenance
            case .miniCutMaintenance: .dietBreak
            case .dietBreak: .deloadWeek
            case .deloadWeek: .crunch
            case .crunch: .ill
            case .ill: .vacation
            case .vacation: nil
            }
        }

        static func following(_ line: WeekCardFacts.Line) -> WeekCardFacts.Line? {
            switch line {
            case .none: .one(2_200)
            case .one: .eachDay
            case .eachDay: nil
            }
        }

        @Test func theDebugSeedMatchesTheContract() throws {
            try check(MacroDebugSeed.contractPlanInPounds, against: "macro-debug-seed.json")
        }
    }
}

// MARK: - The fixtures

extension MacroAppStatus {
    /// A person who has set up, three writes in: `macro-app-status.json`, and Kotlin's fixture too.
    static let contractOnboarded = MacroAppStatus(onboarded: true, revision: 3, today: "2026-12-14")
}

extension MacroDebugSeed {
    /// `-seedSampleData -seedPlan -imperial -sampleNoMeals`: `macro-debug-seed.json`, and Kotlin's fixture too.
    static let contractPlanInPounds = MacroDebugSeed(
        sample: true, plan: true, today: false, ownTargets: false, imperial: true, processed: false, emptyYesterday: false, noMeals: true)
}

extension MacroOnboardingAnswers {
    /// The man of 180 cm and 82 kg the starting point's tests are about, with a second goal and a decimal comma.
    static let contractPerson = MacroOnboardingAnswers(
        goals: ["leaner", "stronger"], weightUnit: "kg", sex: "male", birthYear: 1990, heightText: "180", daysPerWeek: 4,
        experience: "intermediate", weightText: "82,0")
}

extension MacroOnboardingRequest {
    /// Moving on from the weight: `macro-onboarding-request.json`, and Kotlin's fixture too.
    static let contractWeightStep = MacroOnboardingRequest(step: "weight", move: 1, answers: .contractPerson, localeID: "nb-NO")
}

extension MacroOnboardingScreen {
    /// `step` for `MacroOnboardingAnswers.contractPerson` on December 14, 2026, as the app builds it.
    static func contract(_ step: MacroOnboardingStep) throws -> MacroOnboardingScreen {
        let records = try OnboardingRecords(.contractPerson, now: MacroCoreSuites.MacroAppTests.date(MacroCoreSuites.MacroAppTests.now))
        return MacroOnboardingScreen(step: step, records: records, today: MacroCoreSuites.MacroAppTests.monday)
    }
}

extension MacroTodayScreen {
    /// Wednesday, December 16, 2026 in a cut's first week, with dinner logged for later and Thursday's lunch ahead:
    /// `macro-today-screen.json`, and Kotlin's fixture too. A phase's targets have no note; this one has, so that the file names
    /// every field.
    static let contractPlanned: MacroTodayScreen = {
        let zone = Calendar.current
        let days = WeekDesk.days(of: MacroCoreSuites.MacroAppTests.monday)
        func food(_ kcal: Double, _ protein: Double, _ carbs: Double, _ fat: Double, on day: Day, at hour: Int) -> FoodEntry {
            FoodEntry(
                date: day.at(hour: hour, minute: 0, calendar: zone), day: day, name: "Food", amountLabel: "1",
                nutrients: Nutrients(kcal: kcal, protein: protein, carbs: carbs, fat: fat), source: .quickAdd, updatedAt: day.date())
        }
        let entries = [
            food(2_180, 160, 230, 62, on: days[0], at: 12), food(1_240, 95, 130, 38, on: days[2], at: 9),
            food(624, 45, 60, 27, on: days[2], at: 19), food(1_900, 170, 190, 50, on: days[3], at: 12),
        ]
        let targets = DailyTargets(mode: .own, kcal: 2_200, protein: 180, carbs: 220, fat: 60, note: Targets.ownNote)
        let now = days[2].at(hour: 15, minute: 0, calendar: zone)
        let week = WeekLog(entries: entries, targets: Dictionary(uniqueKeysWithValues: days.map { ($0, targets) }), maintenance: 2_600)
        return MacroTodayScreen(
            day: days[2].iso, place: MacroTodayPlace(.phase("Cut", week: 1, of: 4)),
            hero: MacroTodayHero(
                TodayHeroFacts(
                    targets: targets, intake: DayIntake(entries.filter { $0.day == days[2] }, doses: [], now: now), showAllMacros: true)),
            week: MacroTodayWeek(WeekCardFacts(WeekDesk.board(week, week: days[0], now: now, calendar: zone))))
    }()

    /// The first day of the assessment, on a Monday with nothing logged: `macro-today-first-day.json`, and Kotlin's fixture too.
    static let contractFirstDay: MacroTodayScreen = {
        let monday = MacroCoreSuites.MacroAppTests.monday
        let targets = DailyTargets(
            mode: .assessment, kcal: nil, protein: 150, carbs: nil, fat: nil,
            note: "Eat as you normally do and log everything. No deficit or surplus yet.")
        let week = WeekLog(
            entries: [], targets: Dictionary(uniqueKeysWithValues: WeekDesk.days(of: monday).map { ($0, targets) }), maintenance: 2_670)
        return MacroTodayScreen(
            day: monday.iso, place: MacroTodayPlace(.assessment(day: 1, of: 21)),
            hero: MacroTodayHero(TodayHeroFacts(targets: targets, intake: DayIntake(eaten: .zero, later: .zero), showAllMacros: true)),
            week: MacroTodayWeek(WeekCardFacts(WeekDesk.board(week, week: monday, now: monday.at(hour: 9, minute: 0)))))
    }()
}
