import Foundation
import SystemCore
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// The screen state Kotlin decodes, held to the golden files in `Android/bridge/Contract`: the session's two
    /// screens, every load kind and unit by the name it crosses as, and the history. Kotlin's ContractTest reads the
    /// same files on the JVM, and on a device BridgeContractDeviceTest decodes a whole session and LiftStoreDeviceTest
    /// the history, so a field or a name renamed, added or dropped on one side fails a test before it reaches a screen.
    ///
    /// The files change only one way: change the types here, run `UPDATE_CONTRACT=1 Scripts/build.sh
    /// android-bridge-test`, which has the file tests write the files instead of comparing them, read the diff,
    /// and change Kotlin's types to match (`SessionScreen.kt`).
    @Suite("The bridge's contract")
    struct ContractTests {
        static let contract = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // LiftCoreTests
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

        @Test func midSessionScreenMatchesTheContract() throws {
            try check(SessionScreen.contractMidSession, against: "session-screen.json")
        }

        @Test func completeScreenMatchesTheContract() throws {
            try check(SessionScreen.contractComplete, against: "session-screen-complete.json")
            // A nil prompt is left out, not written as null: Kotlin's BridgeJson reads a missing key as null.
            let bytes = try Data(contentsOf: Self.contract.appendingPathComponent("session-screen-complete.json"))
            let keys = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any]).keys
            #expect(!keys.contains("prompt"))
        }

        @Test func everyLoadKindMatchesTheContract() throws {
            try check([LoadView].contractEveryKind, against: "load-views.json")
            // Every kind and both units, so a name changed on either side fails here or in Kotlin's ContractTest.
            #expect(Set([LoadView].contractEveryKind.map(\.kind)) == Set(LoadView.Kind.allCases))
            #expect(Set([LoadView].contractEveryKind.map(\.unit)) == Set(WeightUnit.allCases.map(\.rawValue)))
        }

        @Test func historyScreenMatchesTheContract() throws {
            try check(HistoryScreen.contractTwoSessions, against: "history-screen.json")
        }

        @Test func everyReadingMapsToAKind() {
            #expect(LoadView(.pickWeight, unit: .kg) == LoadView(kind: .pick, amount: nil, unit: "kg"))
            #expect(LoadView(.bodyweight, unit: .kg) == LoadView(kind: .bodyweight, amount: nil, unit: "kg"))
            // iOS shows no load at all for an exercise that takes none, so no number crosses with it.
            #expect(LoadView(.unloaded(40), unit: .kg) == LoadView(kind: .none, amount: nil, unit: "kg"))
            #expect(LoadView(.external(82.5), unit: .kg) == LoadView(kind: .external, amount: 82.5, unit: "kg"))
            #expect(LoadView(.perHand(12), unit: .kg) == LoadView(kind: .perHand, amount: 12, unit: "kg"))
            #expect(LoadView(.added(10), unit: .kg) == LoadView(kind: .added, amount: 10, unit: "kg"))
            #expect(LoadView(.assisted(20), unit: .kg) == LoadView(kind: .assisted, amount: 20, unit: "kg"))
            #expect(LoadView(.external(220.5), unit: .lb) == LoadView(kind: .external, amount: 220.5, unit: "lb"))
        }

        @Test func anExerciseThatTakesNoLoadSendsNoneWhateverItsWeight() {
            // The basis comes first, before the weight: iOS's scoreboard and the watch's set face show nothing for it,
            // where LoadReading alone reads a missing weight as one to pick.
            let none = LoadView(kind: .none, amount: nil, unit: "kg")
            #expect(LoadView(kg: nil, basis: .none, unit: .kg) == none)
            #expect(LoadView(kg: 40, basis: .none, unit: .kg) == none)
            #expect(LoadView(kg: nil, basis: .external, unit: .kg) == LoadView(kind: .pick, amount: nil, unit: "kg"))
            #expect(LoadView(kg: 0, basis: .bodyweightPlus, unit: .kg) == LoadView(kind: .bodyweight, amount: nil, unit: "kg"))
            #expect(LoadView(kg: 12, basis: .perHand, unit: .kg) == LoadView(kind: .perHand, amount: 12, unit: "kg"))
        }
    }
}

extension SessionScreen {
    /// The second work set of a bench press, five sets in: what `session-screen.json` holds, and Kotlin's fixture too.
    static let contractMidSession = SessionScreen(
        title: "Upper A",
        prompt: SetView(
            exerciseName: "Barbell bench press", position: PositionView(warmup: false, number: 2, count: 3), targetReps: 8,
            load: LoadView(kind: .external, amount: 82.5, unit: "kg")),
        done: 5, total: 27, isComplete: false)

    /// Every set logged: `session-screen-complete.json`.
    static let contractComplete = SessionScreen(title: "Upper A", prompt: nil, done: 27, total: 27, isComplete: true)
}

extension HistoryScreen {
    /// Two finished sessions, newest first: `history-screen.json`, and Kotlin's fixture too.
    static let contractTwoSessions = HistoryScreen(sessions: [
        HistoryRow(id: "6B1F3C52-2D4E-4F0A-9C77-2E1A5B8D0F13", title: "Upper A", day: "2026-06-10", sets: 15),
        HistoryRow(id: "0E9A7D41-8B3C-4C25-A1F6-7D2B9E4C5A80", title: "Lower A", day: "2026-06-08", sets: 18),
    ])
}

extension [LoadView] {
    /// One load of each kind and one in pounds: `load-views.json`, and Kotlin's fixture too. The whole numbers
    /// show how Swift writes one (`12`, where Kotlin writes `12.0`).
    static let contractEveryKind: [LoadView] = [
        LoadView(kind: .pick, amount: nil, unit: "kg"),
        LoadView(kind: .bodyweight, amount: nil, unit: "kg"),
        LoadView(kind: .none, amount: nil, unit: "kg"),
        LoadView(kind: .external, amount: 82.5, unit: "kg"),
        LoadView(kind: .perHand, amount: 12, unit: "kg"),
        LoadView(kind: .added, amount: 10, unit: "kg"),
        LoadView(kind: .assisted, amount: 20, unit: "kg"),
        LoadView(kind: .external, amount: 220.5, unit: "lb"),
    ]
}
