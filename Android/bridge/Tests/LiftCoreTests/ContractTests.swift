import Foundation
import LiftEngine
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

        @Test func appStatusMatchesTheContract() throws {
            try check(AppStatus.contractOnboarded, against: "app-status.json")
        }

        @Test func onboardingRequestMatchesTheContract() throws {
            try check(OnboardingRequest.contractBodyStep, against: "onboarding-request.json")
            // Every optional is present in the file, so Kotlin's mirror has to name each of them.
            let bytes = try Data(contentsOf: Self.contract.appendingPathComponent("onboarding-request.json"))
            let request = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            let answers = try #require(request["answers"] as? [String: Any])
            #expect(request["typed"] != nil)
            for key in ["phase", "birthYear", "heightCm", "bodyweightKg", "waistCm", "shouldersCm"] { #expect(answers[key] != nil, "\(key)") }
            #expect((answers["recurring"] as? [Any])?.count == 1)
        }

        @Test func onboardingScreenMatchesTheContract() throws {
            try check(try OnboardingScreen.contractBodyStep(), against: "onboarding-screen.json")
        }

        @Test func todayScreenMatchesTheContract() throws {
            try check(TodayScreen.contractFull, against: "today-screen.json")
            // Every optional is present in the file, so Kotlin's mirror has to name each of them.
            let bytes = try Data(contentsOf: Self.contract.appendingPathComponent("today-screen.json"))
            let screen = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            let session = try #require(screen["session"] as? [String: Any])
            for key in ["sessionIndex", "stage", "blockWeek", "mobilityMinutes", "heatName", "heatMinutes"] { #expect(session[key] != nil, "\(key)") }
            let note = try #require(screen["note"] as? [String: Any])
            #expect(note["nextDay"] != nil && note["text"] != nil)
        }

        @Test func emptyTodayMatchesTheContract() throws {
            try check(TodayScreen.contractEmpty, against: "today-screen-empty.json")
            // Nothing planned: no session and no note, left out rather than written as null.
            let bytes = try Data(contentsOf: Self.contract.appendingPathComponent("today-screen-empty.json"))
            let keys = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any]).keys
            #expect(!keys.contains("session") && !keys.contains("note"))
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

extension AppStatus {
    /// A person who has set up, five writes in: `app-status.json`, and Kotlin's fixture too.
    static let contractOnboarded = AppStatus(onboarded: true, revision: 5, today: "2026-12-12")
}

extension TodayScreen {
    /// A Monday session with every optional present, on the week of 2026-10-19: `today-screen.json`, and Kotlin's fixture
    /// too. (`nextDay` and `text` never go together in a real note; the file holds both so each key is named.)
    static let contractFull = TodayScreen(
        today: "2026-10-21",
        week: [
            WeekDayView(day: "2026-10-19", trained: true, planned: false, isToday: false),
            WeekDayView(day: "2026-10-20", trained: false, planned: false, isToday: false),
            WeekDayView(day: "2026-10-21", trained: false, planned: false, isToday: true),
            WeekDayView(day: "2026-10-22", trained: false, planned: true, isToday: false),
            WeekDayView(day: "2026-10-23", trained: false, planned: false, isToday: false),
            WeekDayView(day: "2026-10-24", trained: false, planned: true, isToday: false),
            WeekDayView(day: "2026-10-25", trained: false, planned: false, isToday: false),
        ],
        session: TodaySession(
            title: "Upper A", minutes: 55, sessionIndex: 2, sessionCount: 4, stage: "week", blockWeek: 2, checkIn: true,
            liftNames: ["squat", "bench press", "row"], moreLifts: 3, exerciseCount: 9, sets: 19, mobilityMinutes: 9, heatName: "sauna",
            heatMinutes: 10),
        note: TodayNote(kind: "restDay", nextDay: "2026-10-22", text: "Keep it easy."), hasBlock: true)

    /// Before onboarding: the week alone, with no block. `today-screen-empty.json`.
    static let contractEmpty = TodayScreen(
        today: "2026-12-12",
        week: (7...13).map { WeekDayView(day: "2026-12-\(String(format: "%02d", $0))", trained: false, planned: false, isToday: $0 == 12) },
        session: nil, note: nil, hasBlock: false)
}

extension OnboardingAnswers {
    /// A 3-day, 45-minute person in kilograms and centimetres with every optional answered and one class outside the
    /// gym: what the contract's request and screen hold.
    static let contractPerson = OnboardingAnswers(
        goals: ["stronger", "leaner"], focus: ["arms", "glutes"], daysPerWeek: 3, minutesPerSession: 45, preferredDays: [1, 3, 5],
        equipment: "fullGym", weightUnit: "kg", lengthUnit: "cm", rooms: ["sauna"], experience: "intermediate",
        recurring: [
            RecurringAnswer(
                id: "7C9E6679-7425-40DE-944B-E07FC1F90AE7", activity: "bjj", weekdays: [2, 4], minutes: 60, intensity: 7,
                timeOfDay: "evening")
        ], sex: "male", birthYear: 1990, heightCm: 180, bodyweightKg: 80.5, waistCm: 84, shouldersCm: 120, phase: "maintaining")
}

extension OnboardingRequest {
    /// Moving on from the body step after typing a weight with a decimal comma: `onboarding-request.json`, and Kotlin's
    /// fixture too.
    static let contractBodyStep = OnboardingRequest(
        step: "body", move: 1, answers: .contractPerson, typed: TypedText(field: "bodyweight", text: "80,5"), healthAvailable: false,
        localeID: "nb-NO")
}

extension OnboardingScreen {
    /// The body step of `OnboardingAnswers.contractPerson`, as the app builds it: `onboarding-screen.json`, and Kotlin's
    /// fixture too. Only the id of the activity "add" starts from is set here, where the app draws a new one, so the file
    /// is the same every time.
    static func contractBodyStep() throws -> OnboardingScreen {
        let day = Day(year: 2026, month: 12, day: 12)
        let records = try OnboardingRecords(.contractPerson, today: day, now: Date(timeIntervalSince1970: 1_797_076_800))
        var screen = OnboardingScreen(
            step: .body, guide: OnboardingGuide(reusedProfile: false, nutritionPlanned: false, healthAvailable: false), records: records,
            typedInvalid: false, today: day)
        screen.newActivity.id = "0E9A7D41-8B3C-4C25-A1F6-7D2B9E4C5A80"
        return screen
    }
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
