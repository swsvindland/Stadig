import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// Settings as Kotlin asks for it, and one setting changed at a time. Each request says what should be so, and the revision tells a
    /// second one that wrote from one that didn't. At noon on Wednesday 2026-12-16 in Oslo.
    @Suite("Settings")
    struct SettingsScreenTests: SheetSuite {
        typealias Plan = PlanScreenTests

        static func settings(_ app: LiftApp, at millis: Int64 = now) throws -> SettingsScreen {
            try decoded(app.settingsJSON(nowMillis: millis, zoneID: Today.oslo))
        }

        @discardableResult
        static func set(_ app: LiftApp, _ name: String, on: Bool? = nil, _ choice: String? = nil) throws -> AppStatus {
            let request = SettingRequest(name: name, on: on, choice: choice)
            return try decoded(app.settingJSON(requestJSON: BridgeJSON.string(request), nowMillis: now, zoneID: Today.oslo))
        }

        static func stored(_ app: LiftApp) throws -> LiftSettings {
            let all = try app.database.all(LiftSettings.self)
            #expect(all.count == 1)
            return try #require(all.first)
        }

        @Test func beforeSetupThereIsNoAboutYou() throws {
            let app = try LiftApp(path: "", inMemory: true)
            let screen = try Self.settings(app)
            #expect(screen.profile == nil && screen.gym.equipment > 0 && screen.focus.isEmpty && screen.phase == nil)
            // There's nobody whose they would be.
            let before = app.revision
            try Self.set(app, "conditioning", on: false)
            #expect(try app.revision == before && Self.settings(app).conditioning)
        }

        @Test func theRowsSayWhatIsSet() throws {
            let app = try Today.setUp(
                Self.with(Today.withBJJ) {
                    $0.goals = ["leaner", "stronger"]
                    ($0.daysPerWeek, $0.minutesPerSession) = (4, 75)
                })
            let screen = try Self.settings(app)
            let profile = try #require(screen.profile)
            // As the cards have them, not as they were tapped.
            #expect(profile.goals == OutcomeGoal.cardOrder.filter([.leaner, .stronger].contains).map(\.label))
            #expect(profile.daysPerWeek == 4 && profile.minutes == 75)
            #expect(profile.outside == [OutsideFactsView(activity: "BJJ", weekdays: [2])])
            let gym = try #require(app.read?.gym)
            #expect(screen.gym == GymFactsView(name: gym.name, equipment: gym.equipment.count, unit: "kg"))
        }

        /// Each by its name, with every other left as it was, and each a save of its own.
        @Test func eachSettingIsSavedAlone() throws {
            let app = try Today.setUp()
            let changes: [(name: String, on: Bool?, choice: String?, change: (inout LiftSettings) -> Void)] = [
                ("conditioning", false, nil, { $0.includeConditioning = false }), ("mobility", false, nil, { $0.offersMobility = false }),
                ("supersets", false, nil, { $0.pairsSupersets = false }), ("setStyles", false, nil, { $0.plansSetStyles = false }),
                ("benchmark", nil, "run2_4k", { $0.benchmark = .run2400m }),
                ("phase", nil, "cutting", { ($0.selfReportedPhase, $0.selfReportedPhaseSince) = (.cutting, Today.december(16)) }),
                ("proportions", nil, "leannessOnly", { $0.proportionTargets = .leannessOnly }),
                ("focus", true, "arms", { $0.focus = [.arms] }),
            ]
            for (name, on, choice, change) in changes {
                let before = app.revision
                var expected = try Self.stored(app)
                #expect(try Self.set(app, name, on: on, choice).revision == before + 1, "\(name)")
                let kept = try Self.stored(app)
                change(&expected)
                expected.updatedAt = kept.updatedAt
                #expect(kept == expected, "\(name)")
                // Said again it's so already.
                #expect(try Self.set(app, name, on: on, choice).revision == before + 1, "\(name) again")
            }
            let screen = try Self.settings(app)
            #expect(!screen.conditioning && !screen.mobility && !screen.supersets && !screen.setStyles && screen.autoPrioritise)
            #expect(screen.benchmark == "run2_4k" && screen.phase == "cutting" && screen.proportions == "leannessOnly" && screen.focus == ["arms"])
        }

        /// These are nil until they're first changed, and read as on.
        @Test func whatReadsAsOnIsOnAlready() throws {
            let app = try Today.setUp()
            let before = app.revision
            for name in ["conditioning", "mobility", "supersets", "setStyles"] { try Self.set(app, name, on: true) }
            #expect(app.revision == before)
            #expect(try Self.stored(app).mobilityAfterTraining == nil)
        }

        @Test func aThirdAreaIsRefusedQuietly() throws {
            let app = try Today.setUp()
            try Self.set(app, "focus", on: true, "chest")
            #expect(try !Self.settings(app).focusFull)
            try Self.set(app, "focus", on: true, "shoulders")
            let full = try Self.settings(app)
            // In the areas' order, whichever was picked first.
            #expect(full.focus == ["shoulders", "chest"] && full.focusFull && full.focusLimit == 2 && full.focusAreas.count == 8)
            let before = app.revision
            try Self.set(app, "focus", on: true, "arms")
            try Self.set(app, "focus", on: false, "arms")
            #expect(try app.revision == before && Self.settings(app).focus == full.focus)
            try Self.set(app, "focus", on: false, "chest")
            #expect(try Self.settings(app).focus == ["shoulders"])
            #expect(try Plan.plan(app).options.focus == ["Shoulders"], "Plan's menu says it")
        }

        /// The usual count of steps is from the weeks before the answer changed.
        @Test func aPhaseAnswerIsDatedToday() throws {
            let app = try Today.setUp(Self.with(Today.answers) { $0.phase = nil })
            #expect(try Self.settings(app).phase == nil && Self.stored(app).selfReportedPhaseSince == nil)
            try Self.set(app, "phase", "bulking")
            #expect(try Self.stored(app).selfReportedPhaseSince == Today.december(16))
            // Another setting is no answer about the phase.
            var older = try Self.stored(app)
            older.selfReportedPhaseSince = Today.december(1)
            try app.save([older])
            try Self.set(app, "conditioning", on: false)
            #expect(try Self.stored(app).selfReportedPhaseSince == Today.december(1))
            try Self.set(app, "phase")
            #expect(try Self.settings(app).phase == nil && Self.stored(app).selfReportedPhaseSince == Today.december(16))
        }

        @Test func proportionsShowTheStandardUntilChosen() throws {
            let app = try Today.setUp(Self.with(Today.answers) { $0.sex = "female" })
            let standard = ProportionTargets.standard(for: .female).rawValue
            #expect(try Self.settings(app).proportions == standard)
            // The ones that are shown already aren't a choice, and go on following the person's standards.
            let before = app.revision
            try Self.set(app, "proportions", standard)
            #expect(app.revision == before)
            #expect(try Self.stored(app).proportionTargets == nil)
            let other = try #require(ProportionTargets.allCases.first { $0.rawValue != standard })
            try Self.set(app, "proportions", other.rawValue)
            #expect(try Self.settings(app).proportions == other.rawValue)
            try Self.set(app, "proportions", standard)
            #expect(try Self.settings(app).proportions == standard && Self.stored(app).proportionTargets?.rawValue == standard)
            #expect(try Self.settings(app).proportionTargets.allSatisfy { $0.detail?.isEmpty == false })
        }

        @Test func whatSaysTooLittleIsRefused() throws {
            let app = try Today.setUp()
            let asked: [(String, Bool?, String?)] = [
                // Not shown until a watch reads a heart rate, and Plan's own.
                ("heartRateGuidedRest", false, nil), ("autoPrioritise", false, nil),
                // No side, no choice, and choices there aren't.
                ("mobility", nil, nil), ("focus", nil, "arms"), ("focus", true, nil), ("benchmark", nil, nil), ("proportions", nil, nil),
                ("focus", true, "ears"), ("phase", nil, "resting"), ("benchmark", nil, "marathon"),
            ]
            try Self.expectInvalid(
                app, asked.map { name, on, choice in ("\(name) \(choice ?? "")", { try Self.set(app, name, on: on, choice) }) })
        }

        /// From before every device saved under one id, as an old backup has them.
        @Test func anOldRecordKeepsItsId() throws {
            let id = UUID()
            let app = try LiftApp(path: "", inMemory: true)
            let records = try OnboardingRecords(Today.answers, over: nil, today: Today.december(14), now: Self.date(Self.now))
            let gym = Gym.preset(.fullGym, unit: .kg)
            var settings = LiftSettings(id: id, gymID: gym.id)
            settings.onboardedAt = Self.date(Self.now)
            try app.save([ProfileRecord(records.profile)])
            try app.save([gym])
            try app.save([settings])
            try Self.set(app, "conditioning", on: false)
            let stored = try Self.stored(app)
            #expect(stored.id == id && !stored.includeConditioning)
        }

        /// A block with pairs in it, and a person who no longer wants any.
        @Test func supersetsOffPutsAPairedBlockOutOfStep() throws {
            let app = try Plan.seeded()
            var profile = try #require(app.read?.profile)
            // Short enough for its lifts to go in pairs.
            profile.schedule.minutesPerSession = 30
            profile.updatedAt = Self.date(Self.now)
            try app.save([ProfileRecord(profile)])
            try Plan.addTrainingBlock(app, from: Today.december(16))
            let paired = try Plan.block(app).days.contains { $0.blocks.contains { $0.slots.contains { $0.supersetGroup != nil } } }
            #expect(paired)
            #expect(try Today.today(app, Self.now).replan == nil)
            try Self.set(app, "supersets", on: false)
            #expect(try Today.today(app, Self.now).replan != nil)
        }

        @Test func anOldSessionIsClosedFirst() throws {
            try Self.expectClosesAnOldSession([
                ("asked", { _ = try $0.settingsJSON(nowMillis: $1, zoneID: Today.oslo) }),
                (
                    "changed",
                    {
                        let request = SettingRequest(name: "conditioning", on: false, choice: nil)
                        _ = try $0.settingJSON(requestJSON: BridgeJSON.string(request), nowMillis: $1, zoneID: Today.oslo)
                    }
                ),
            ])
        }
    }
}
