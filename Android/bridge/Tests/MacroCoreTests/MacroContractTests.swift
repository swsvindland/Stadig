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
