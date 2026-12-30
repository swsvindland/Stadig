import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// The screen state Kotlin decodes, held to the golden files in `Android/bridge/Contract`: the session's two
    /// screens, every load kind and unit by the name it crosses as, and the live session's screens. Kotlin's ContractTest
    /// reads the same files on the JVM, and on a device BridgeContractDeviceTest decodes a whole session, so a field or a
    /// name renamed, added or dropped on one side fails a test before it reaches a screen.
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
        func check<Value: Codable & Equatable>(_ value: Value, against name: String) throws {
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

        @Test func appStatusMatchesTheContract() throws {
            try check(AppStatus.contractOnboarded, against: "app-status.json")
        }

        @Test func sessionRequestMatchesTheContract() throws {
            try check(SessionRequest.contractTyped, against: "session-request.json")
            // Every optional is present in the file, so Kotlin's mirror has to name each of them.
            let bytes = try Data(contentsOf: Self.contract.appendingPathComponent("session-request.json"))
            let request = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            for key in ["itemID", "setID", "minutes", "rating", "reps", "step", "text", "draft", "part", "exerciseID", "field", "look"] {
                #expect(request[key] != nil, "\(key)")
            }
        }

        @Test func theLoggerScreenMatchesTheContract() throws {
            try check(LiveSessionScreen.contractLogger, against: "live-session-logger.json")
        }

        @Test func theRestScreenMatchesTheContract() throws {
            try check(LiveSessionScreen.contractRest, against: "live-session-rest.json")
        }

        @Test func anotherExerciseLookedAtMatchesTheContract() throws {
            try check(LiveSessionScreen.contractLook, against: "live-session-look.json")
        }

        @Test func theMobilityQuestionMatchesTheContract() throws {
            try check(LiveSessionScreen.contractMobility, against: "live-session-mobility.json")
        }

        @Test func theDoneScreenMatchesTheContract() throws {
            try check(LiveSessionScreen.contractDone, against: "live-session-done.json")
        }

        @Test func noSessionMatchesTheContract() throws {
            try check(LiveSessionScreen.contractNone, against: "live-session-none.json")
            let bytes = try Data(contentsOf: Self.contract.appendingPathComponent("live-session-none.json"))
            let keys = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any]).keys
            #expect(!keys.contains("live"))
            #expect(keys.contains("ended"))
        }

        /// Every optional field of the session's types is written at least once across the session goldens, so Kotlin's mirror
        /// has to name each one and a field that is never present can't hide a misspelling. `AppStatus.summary` is the status
        /// golden's.
        @Test func theSessionGoldensNameEveryOptional() throws {
            var keys: Set<String> = []
            func collect(_ value: Any) {
                if let object = value as? [String: Any] {
                    for (key, inner) in object {
                        keys.insert(key)
                        collect(inner)
                    }
                } else if let array = value as? [Any] {
                    array.forEach(collect)
                }
            }
            for name in [
                "logger", "rest", "look", "mobility", "done", "none", "styled", "heat", "conditioning", "cardio", "test", "edit", "edit-cardio",
            ] {
                let bytes = try Data(contentsOf: Self.contract.appendingPathComponent("live-session-\(name).json"))
                collect(try JSONSerialization.jsonObject(with: bytes))
            }
            let optionals = [
                "ended", "live", "exercise", "strip", "focus", "next", "options", "style", "muscle", "insteadOf", "supersetWarmup", "advice",
                "warmups",
                "rating", "ratingLabel", "doneOn", "note", "chip", "seconds", "load", "amount", "conditioning", "block", "sets", "reps",
                "styled", "timed", "setsDone", "setsCount", "logger", "rest", "mobility", "undo", "platesPerSide", "loadTitle", "parts",
                "timerStartedMillis", "empty", "lastTime", "number", "count", "filler", "logged", "message", "upNext", "repOutReps", "bar",
                "exercise", "edit", "conditioningDone", "averageHeartRate", "heat", "startedMillis", "endsAtMillis", "shown", "change", "today",
                "noteForTheEnd", "missingNumbers", "symbol", "look", "doNow", "instructions", "test", "testBest", "cardio", "howTo", "fillerID",
                "saved", "undoes", "position", "target", "words", "short",
            ]
            for key in optionals { #expect(keys.contains(key), "No golden carries \(key)") }
        }

        @Test func theStyledScreenMatchesTheContract() throws {
            try check(LiveSessionScreen.contractStyled, against: "live-session-styled.json")
        }

        @Test func theSaunaScreenMatchesTheContract() throws {
            try check(LiveSessionScreen.contractHeat, against: "live-session-heat.json")
        }

        @Test func theConditioningScreenMatchesTheContract() throws {
            try check(LiveSessionScreen.contractConditioning, against: "live-session-conditioning.json")
        }

        @Test func theCardioNumbersMatchTheContract() throws {
            try check(LiveSessionScreen.contractCardio, against: "live-session-cardio.json")
        }

        @Test func theMobilityTestMatchesTheContract() throws {
            try check(LiveSessionScreen.contractTest, against: "live-session-test.json")
            try check(MobilityTestView.contractTests, against: "mobility-tests.json")
        }

        @Test func theCardioCorrectionMatchesTheContract() throws {
            try check(LiveSessionScreen.contractEditCardio, against: "live-session-edit-cardio.json")
        }

        @Test func theCorrectionMatchesTheContract() throws {
            try check(LiveSessionScreen.contractEdit, against: "live-session-edit.json")
        }

        @Test func theSwapRequestMatchesTheContract() throws {
            try check(SwapRequest.contractSearch, against: "swap-request.json")
        }

        @Test func theSwapScreenMatchesTheContract() throws {
            try check(SwapScreen.contractTwo, against: "swap-screen.json")
            // A reason is in the file, so Kotlin's mirror has to name it.
            let bytes = try Data(contentsOf: Self.contract.appendingPathComponent("swap-screen.json"))
            let options = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])["options"] as? [[String: Any]]
            #expect(try #require(options).allSatisfy { $0["reason"] != nil })
        }

        @Test func theSourcesMatchTheContract() throws {
            try check(SourcesView.contractTwo, against: "sources.json")
        }

        @Test func theTodayRequestMatchesTheContract() throws {
            try check(TodayRequest.contractAll, against: "today-request.json")
            // Every optional is present in the file, so Kotlin's mirror has to name each of them.
            let bytes = try Data(contentsOf: Self.contract.appendingPathComponent("today-request.json"))
            let request = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            for key in ["rooms", "week", "sessionID", "effort", "recovered", "recurringID", "day", "went", "actionID"] {
                #expect(request[key] != nil, "\(key)")
            }
        }

        /// The sheets Today opens. Between a sheet's two files every optional is present, so Kotlin's mirror has to name each of them.
        @Test func theSheetsMatchTheContract() throws {
            try check(LifeModeRequest.contractAll, against: "life-mode-request.json")
            try check(LifeModeScreen.contractInjury, against: "life-mode-screen.json")
            try check(ActivityRequest.contractAll, against: "activity-request.json")
            try check(ActivityScreen.contractSparring, against: "activity-screen.json")
            try check(CheckInRequest.contractAll, against: "check-in-request.json")
            try check(CheckInScreen.contractFull, against: "check-in-screen.json")

            func object(_ name: String) throws -> [String: Any] {
                let bytes = try Data(contentsOf: Self.contract.appendingPathComponent(name))
                return try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            }
            func expect(_ keys: [String], in value: Any?, _ what: String) throws {
                let object = try #require(value as? [String: Any], "\(what)")
                for key in keys { #expect(object[key] != nil, "\(what).\(key)") }
            }
            let lifeMode = try object("life-mode-request.json")
            try expect(["periodID", "choice", "draft", "moved", "change", "query"], in: lifeMode, "life mode")
            try expect(["end", "crunch", "injury", "illness"], in: lifeMode["draft"], "life mode draft")
            try expect(["setAside", "exercises", "done"], in: try object("life-mode-screen.json"), "life mode screen")
            let activity = try object("activity-request.json")
            try expect(["declaredID", "startMillis", "week", "draft"], in: activity, "activity")
            try expect(["gassed", "declaredID"], in: activity["draft"], "activity draft")
            try expect(["done"], in: try object("activity-screen.json"), "activity screen")
            let checkIn = try object("check-in-request.json")
            try expect(["changed", "test", "text", "benchmark", "draft"], in: checkIn, "check-in")
            let draft = try #require(checkIn["draft"] as? [String: Any])
            try expect(["benchmarkValue"], in: draft, "check-in draft")
            let entries = try #require(draft["tests"] as? [[String: Any]])
            #expect(
                entries.map { entry in ["rating", "startedMillis", "held"].filter { entry[$0] != nil } } == [["rating"], ["startedMillis", "held"]])
            try expect(["done"], in: try object("check-in-screen.json"), "check-in screen")
        }

        /// Between them the files have every optional, so Kotlin's mirror has to name each of them.
        @Test func thePlanScreensMatchTheContract() throws {
            try check(PlanScreen.contractFull, against: "plan-screen.json")
            try check(PlanScreen.contractEmpty, against: "plan-screen-empty.json")
            try check(PlanDayScreen.contractFull, against: "plan-day-screen.json")
            try check(ProgramSwapRequest.contractLift, against: "program-swap-request.json")
            try check(ProgramSwapScreen.contractTwo, against: "program-swap-screen.json")

            func object(_ name: String) throws -> [String: Any] {
                let bytes = try Data(contentsOf: Self.contract.appendingPathComponent(name))
                return try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            }
            func expect(_ keys: [String], in value: Any?, _ what: String) throws {
                let object = try #require(value as? [String: Any], "\(what)")
                for key in keys { #expect(object[key] != nil, "\(what).\(key)") }
            }
            let plan = try object("plan-screen.json")
            try expect(["block", "prompt", "replan", "priorities", "week"], in: plan, "plan")
            try expect(["phase", "deloadReason", "nextDayID", "confidence"], in: plan["block"], "block")
            try expect(["start", "headline"], in: plan["prompt"], "prompt")
            try expect(["replan"], in: plan["options"], "options")
            try expect(["planned"], in: plan["week"], "week")
            // Nothing planned: left out rather than written as null, and the life modes are still there.
            let empty = try object("plan-screen-empty.json")
            #expect(Set(empty.keys) == ["canStartAssessment", "life", "options"])
            #expect(try #require(empty["life"] as? [[String: Any]]).map { $0["end"] == nil } == [true])
            let day = try #require(try object("plan-day-screen.json")["day"] as? [String: Any])
            try expect(["mobilityMinutes", "heat"], in: day, "day")
            // A lift's slot has all of it, and the four between them each kind of amount.
            let slots = try #require(day["blocks"] as? [[String: Any]]).flatMap { ($0["slots"] as? [[String: Any]]) ?? [] }
            try expect(["weekSets", "restSeconds", "safety", "line", "reason", "filler", "amount"], in: slots.first, "slot")
            #expect(
                slots.map { ($0["amount"] as? [String: Any]).map { Set($0.keys) } } == [
                    ["low", "high", "reps"], ["low", "high", "reps"], ["text"], ["seconds"], nil,
                ])
        }

        /// Between them the files have every optional, so Kotlin's mirror has to name each of them.
        @Test func theExerciseScreensMatchTheContract() throws {
            let files = ["exercise-screen.json", "exercise-screen-drill.json", "exercise-screen-injured.json"]
            let screens = [try ExerciseScreen.contractLift(), try ExerciseScreen.contractDrill(), try ExerciseScreen.contractInjured()]
            for (screen, file) in zip(screens, files) { try check(screen, against: file) }

            func keys(_ path: String...) throws -> Set<String> {
                var keys: Set<String> = []
                for file in files {
                    var value = try JSONSerialization.jsonObject(with: try Data(contentsOf: Self.contract.appendingPathComponent(file)))
                    for step in path { value = (value as? [String: Any])?[step] ?? [:] }
                    keys.formUnion((value as? [String: Any] ?? [:]).keys)
                }
                return keys
            }
            #expect(try keys().isSuperset(of: ["role", "cue", "action", "standing", "estimate", "best"]))
            #expect(try keys("estimate").isSuperset(of: ["sentence", "ratio", "score"]))
            #expect(try keys("estimate", "score").isSuperset(of: ["points", "nextLevel"]))
            #expect(try keys("best").contains("last"))
            #expect(
                try keys("facts").isSuperset(of: [
                    "failure", "wholeBody", "local", "stimulus", "repsForSize", "repsForStrength", "restSeconds", "heavyRestSeconds",
                    "eachSetSeconds",
                ]))
        }

        /// What each app hands to the other, which Kotlin's lists of paths are held to (`ServedPathsTest`, in `:sharing`).
        @Test func theSharedFilesMatchTheContract() throws {
            let apps: [AppID] = [.liftTrack, .macroTrack]
            try check(
                Dictionary(uniqueKeysWithValues: apps.map { ($0.rawValue, SharedExchange.served(by: $0)) }), against: "shared-files.json")
        }

        /// Between them the files have every optional, so Kotlin's mirror has to name each of them.
        @Test func progresssScreensMatchTheContract() throws {
            let files = [
                "progress-screen.json", "progress-screen-new.json", "shape-screen.json", "score-screen-endurance.json", "score-screen-agility.json",
                "score-screen-discipline.json",
            ]
            try check(try ProgressScreen.contractYear(), against: files[0])
            try check(try ProgressScreen.contractNew(), against: files[1])
            try check(try ShapeScreen.contractMonth(), against: files[2])
            try check(try ScoreScreen.contractEndurance(), against: files[3])
            try check(try ScoreScreen.contractAgility(), against: files[4])
            try check(try ScoreScreen.contractDiscipline(), against: files[5])

            /// Every key of an object anywhere in the files.
            func keys(_ value: Any) -> Set<String> {
                if let list = value as? [Any] { return list.reduce(into: []) { $0.formUnion(keys($1)) } }
                guard let object = value as? [String: Any] else { return [] }
                return object.values.reduce(into: Set(object.keys)) { $0.formUnion(keys($1)) }
            }
            var seen: Set<String> = []
            for file in files {
                seen.formUnion(keys(try JSONSerialization.jsonObject(with: try Data(contentsOf: Self.contract.appendingPathComponent(file)))))
            }
            #expect(
                seen.isSuperset(of: [
                    "block", "strength", "ratings", "level", "next", "reason", "weakest", "exerciseID", "score", "fraction", "estimate", "tendency",
                    "change", "since", "opens", "text", "minutes", "earlier", "endurance", "agility", "discipline", "recoveryImproving", "benchmark",
                    "advice", "changePercent", "limiter", "percent", "band", "vo2Max", "restingHeartRate",
                ]))
            // Two objects have a "weakest": the next level's is the one that can be missing.
            let new = try JSONSerialization.jsonObject(with: try Data(contentsOf: Self.contract.appendingPathComponent(files[1])))
            let next = ((new as? [String: Any])?["strength"] as? [String: Any])?["next"] as? [String: Any]
            #expect(next?["weakest"] != nil)
        }

        /// The history's and the detail's between them have every optional.
        @Test func historysScreensMatchTheContract() throws {
            try check(try HistoryScreen.contractMore(), against: "history-screen.json")
            try check(HistoryScreen(sessions: 0, activities: 0, months: [], more: false), against: "history-screen-empty.json")
            try check(try SessionDetailScreen.contractFull(), against: "session-detail.json")
            let rows = try HistoryScreen.contractMore().months.flatMap(\.rows)
            #expect(rows.contains { $0.sets != nil && $0.device != nil } && rows.contains { $0.effort != nil && $0.source != nil })
            let detail = try SessionDetailScreen.contractFull()
            #expect(detail.device != nil && detail.feeling != nil && detail.heat.contains { $0.temperature != nil && $0.rating != nil })
            #expect(detail.cardio.contains { $0.averageBpm != nil && $0.howItWent != nil })
            let sets = detail.exercises.flatMap(\.sets)
            #expect(sets.contains { $0.number != nil && $0.rating != nil && $0.ratingLabel != nil } && sets.contains { $0.kindLabel != nil })
        }

        /// Body's two between them have every optional, and the sheet's have theirs.
        @Test func bodysScreensMatchTheContract() throws {
            let full = try BodyScreen.contractFull()
            try check(full, against: "body-screen.json")
            try check(try LiftCoreSuites.BodyScreenTests.body(try LiftCoreSuites.BodyScreenTests.setUp()), against: "body-screen-empty.json")
            #expect(full.lastCheckIn != nil && full.waistToHeight != nil && full.waist != nil && full.physique?.change?.since != nil)
            #expect(full.tape.contains { $0.change != nil } && full.tape.contains { $0.change == nil })
            let proportions = try #require(full.proportions)
            #expect(proportions.targets != nil && proportions.bodyFat != nil && proportions.ffmi != nil && proportions.waistChange != nil)
            #expect(proportions.ratios.contains { $0.target != nil } && !proportions.sides.isEmpty && !proportions.lagging.isEmpty)
            #expect(proportions.gaps.contains { $0.title != nil && $0.action != nil })
            #expect(
                full.checkIns.contains { $0.waist != nil && $0.shoulders != nil && $0.weight != nil } && full.checkIns.contains { $0.weight == nil })
        }

        @Test func theTapesSheetMatchesTheContract() throws {
            try check(MeasurementRequest.contractAll, against: "measurement-request.json")
            try check(MeasurementScreen.contractFull, against: "measurement-screen.json")
        }

        /// Between them the files have every optional.
        @Test func settingsMatchTheContract() throws {
            try check(try SettingsScreen.contractFull(), against: "settings-screen.json")
            try check(try SettingsScreen.contractEmpty(), against: "settings-screen-empty.json")
            try check(SettingRequest(name: "focus", on: true, choice: "arms"), against: "setting-request.json")
            try check(try ProfileEditRequest.contractAll(), against: "profile-edit-request.json")
            try check(try ProfileEditScreen.contractFull(), against: "profile-edit-screen.json")

            let full = try SettingsScreen.contractFull()
            #expect(full.profile?.outside.isEmpty == false && full.phase != nil && full.macroPhase != nil && !full.focus.isEmpty)
            let page = try ProfileEditScreen.contractFull()
            #expect(page.draft.birthYear != nil && page.draft.heightCm != nil && page.shownHeight != nil && !page.draft.recurring.isEmpty)
        }

        /// Between them the files have every optional.
        @Test func theGymsPageMatchesTheContract() throws {
            try check(try GymEditRequest.contractAll(), against: "gym-edit-request.json")
            try check(try GymEditScreen.contractFull(), against: "gym-edit-screen.json")
            try check(WeightStepRequest(action: "save", exerciseID: "leg-press", text: "20"), against: "weight-step-request.json")
            let steps = WeightStepScreen(
                name: "Leg Press", gym: "Full gym", unit: "kg", own: 20, usual: 2.5, refused: false, done: .contractOnboarded)
            try check(steps, against: "weight-step-screen.json")
            #expect(try !GymEditScreen.contractFull().ownSteps.isEmpty)
        }

        /// A phone's own paths, as short as they can be.
        @Test func backupsMatchTheContract() throws {
            let name = Export.backupName(on: Day(year: 2026, month: 12, day: 16))
            let made = BackupMade(path: "/cache/share/backup/\(name)", name: name, bytes: 1_234_567, records: 412, photos: 2)
            try check(made, against: "backup-made.json")
            try check(RestoreAnswer(refused: nil, records: 412, status: .contractOnboarded), against: "restore-answer.json")
            try check(RestoreAnswer(refused: nil, records: 412, status: nil), against: "restore-unread.json")
            let refused = RestoreAnswer(refused: SystemStoreError.notABackup.errorDescription, records: 0, status: .contractOnboarded)
            try check(refused, against: "restore-refused.json")
            let folder = "/cache/share/\(Export.folderName(on: Day(year: 2026, month: 12, day: 16)))"
            let files = ["sets.csv", "cardio.csv"].map { CSVFileView(name: $0, path: "\(folder)/\($0)") }
            try check(CSVMade(files: files), against: "csv-made.json")
        }

        @Test func photosMatchTheContract() throws {
            let screen = PhotosScreen(photos: [
                PhotoView(id: "3D816C0E-529B-4A77-9E10-642F8AB3C5D1", day: "2026-10-01", pose: "front"),
                PhotoView(id: "3D816C0E-529B-4A77-9E10-642F8AB3C5D2", day: "2026-12-16", pose: "side"),
            ])
            try check(screen, against: "photos-screen.json")
            try check(PhotoRequest(id: "3D816C0E-529B-4A77-9E10-642F8AB3C5D1", pose: "front"), against: "photo-request.json")
            try check(PhotoSize(width: 1050, height: 1400, quality: 70), against: "photo-size.json")
        }

        @Test func aDeleteAndItsAnswerMatchTheContract() throws {
            try check(RecordRequest.contractDelete, against: "record-request.json")
            try check(RecordAnswer(status: .contractOnboarded, done: true), against: "record-answer.json")
        }

        /// Between them the files have every optional, as Plan's own do.
        @Test func whatPlanChangesMatchesTheContract() throws {
            try check(NextBlockRequest.contractAll, against: "next-block-request.json")
            try check(NextBlockScreen.contractQuestion, against: "next-block-question.json")
            try check(NextBlockScreen.contractPlan, against: "next-block-plan.json")
            try check(NextBlockScreen.contractNothing, against: "next-block-nothing.json")
            try check(PlanAnswer.contractAll, against: "plan-answer.json")
            try check(LiveBarScreen.contractResting, against: "live-bar.json")

            func object(_ name: String) throws -> [String: Any] {
                let bytes = try Data(contentsOf: Self.contract.appendingPathComponent(name))
                return try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            }
            #expect(Set(try object("next-block-request.json").keys) == ["action", "replan", "phase", "previewID"])
            let plan = try object("next-block-plan.json")
            #expect(Set(plan.keys) == ["kind", "phases", "reason", "replan", "plan", "status", "done"])
            let block = try #require(plan["plan"] as? [String: Any])
            #expect(block["confidence"] != nil)
            #expect(try #require(block["days"] as? [[String: Any]]).map { $0["mobilityMinutes"] != nil } == [true, false])
            // No plan is left out, not written as null.
            for name in ["next-block-question.json", "next-block-nothing.json"] {
                #expect(Set(try object(name).keys) == ["kind", "phases", "status", "done"], "\(name)")
            }
            #expect(
                Set(try object("plan-answer.json").keys) == ["action", "mesocycleID", "dayID", "slotID", "exerciseID", "periodID", "on"])
            #expect(Set(try #require(object("live-bar.json")["live"] as? [String: Any]).keys) == ["restEndsAtMillis", "next"])
        }

        @Test func theDebugSessionMatchesTheContract() throws {
            try check(DebugSession.contractAll, against: "debug-session.json")
            let bytes = try Data(contentsOf: Self.contract.appendingPathComponent("debug-session.json"))
            let keys = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any]).keys
            #expect(keys.contains("sessionAt"))
        }

        /// What the tools add is in the goldens: every optional the session tools' types have is written at least once, and the files
        /// that carry them are the ones for the screen that has them.
        @Test func theToolsGoldensNameTheirOptionals() throws {
            func object(_ name: String) throws -> [String: Any] {
                let bytes = try Data(contentsOf: Self.contract.appendingPathComponent(name))
                return try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            }
            func inner(_ value: [String: Any], _ keys: String...) throws -> [String: Any] {
                var current = value
                for key in keys { current = try #require(current[key] as? [String: Any], "\(key)") }
                return current
            }
            let heat = try inner(try object("live-session-heat.json"), "live", "dock", "logger", "heat")
            for key in ["startedMillis", "endsAtMillis", "explanation"] { #expect(heat[key] != nil, "heat.\(key)") }
            let explanation = try inner(heat, "explanation")
            for key in ["shown", "change", "today"] { #expect(explanation[key] != nil, "explanation.\(key)") }
            let conditioning = try object("live-session-conditioning.json")
            #expect(try inner(conditioning, "live", "dock", "logger")["conditioning"] != nil)
            let focus = try inner(conditioning, "live", "focus")
            #expect(focus["conditioning"] != nil)
            #expect(try inner(focus, "conditioningDone")["averageHeartRate"] != nil)
            // Its clock running, and its numbers once it's done: what's said at one isn't at the other.
            let running = try inner(conditioning, "live", "dock", "logger", "conditioning")
            #expect(running["noteForTheEnd"] != nil && running["missingNumbers"] == nil)
            let confirming = try inner(try object("live-session-cardio.json"), "live", "dock", "logger", "conditioning")
            #expect(confirming["noteForTheEnd"] == nil && confirming["missingNumbers"] != nil)
            let symbols = try #require(confirming["fields"] as? [[String: Any]]).map { $0["symbol"] as? String }
            #expect(symbols == [nil, "floors", "min"])
            let edit = try inner(try object("live-session-edit.json"), "edit")
            for key in ["load", "loadTitle", "rating", "parts"] { #expect(edit[key] != nil, "edit.\(key)") }
            #expect(try edit["cardio"] == nil && object("live-session-none.json")["edit"] == nil)
            // A refused number of the set's own, and a drop's.
            #expect(try #require(edit["refused"] as? [[String: Any]]).map { $0["part"] as? Int } == [nil, 1])
            // A cardio piece's correction has its numbers and nothing of a set's.
            let cardio = try inner(try object("live-session-edit-cardio.json"), "edit")
            #expect(cardio["cardio"] != nil && cardio["rating"] != nil)
            for key in ["load", "loadTitle", "parts"] { #expect(cardio[key] == nil, "edit.\(key)") }
            // A test is rated, or a hold that runs, or one that has stopped: between them, every optional a test has.
            let bytes = try Data(contentsOf: Self.contract.appendingPathComponent("mobility-tests.json"))
            let tests = try #require(try JSONSerialization.jsonObject(with: bytes) as? [[String: Any]])
            let optionals = ["rating", "holdStartedMillis", "holdEndsAtMillis", "heldSeconds"]
            #expect(
                tests.map { test in optionals.filter { test[$0] != nil } } == [
                    ["rating"], ["holdStartedMillis", "holdEndsAtMillis"], ["holdStartedMillis", "heldSeconds"],
                ])
        }

        /// Every token-valued field in the session goldens is one the builder can send, so Kotlin's `when`s are built from what
        /// Swift really says and not from a fixture's guess.
        @Test func theGoldensHoldOnlyTokensTheBuilderSends() throws {
            let lineKinds: Set = ["duration", "reps", "load"]
            let states = Set([.logged, .skipped, .now, .upNext, .open].map { LiveSessionBuilder.token($0 as SetListFacts.State) })
            let styles = Set(SetStyle.allCases.map(\.rawValue))
            let chips =
                styles.union(
                    [SetChip.toFormBreakdown, .asManyAsYouCan, .findWeight, .easy, .fast].map { LiveSessionBuilder.token($0) })
            let empties = Set([PartsDraft.Empty.noBursts, .noDrops, .nothingLighter].map { LiveSessionBuilder.token($0) })
            let docks: Set = ["logger", "rest", "mobility", "done"]
            let controls = Set(LoggerControls.allCases.map(\.rawValue))
            let labels: Set = ["warmup", "fast", "repOut", "pickWeight", "findingWeight", "work"]
            let loadTitles = Set([LoadBasis.external, .perHand, .bodyweightPlus, .assisted, .none].map { LiveSessionBuilder.loadTitle($0) })
            let loggerKinds: Set = ["warmup", "fast", "rated", "repOut"]
            let ratings = Set(SetRating.allCases.map(\.rawValue))
            let loadKinds = Set(LoadView.Kind.allCases.map(\.rawValue))
            var seen: [String: Set<String>] = [:]
            func check(_ field: String, _ value: String?, in allowed: Set<String>) {
                guard let value else { return }
                seen[field, default: []].insert(value)
                #expect(allowed.contains(value), "\(field) = \(value) is not one the builder sends")
            }
            func line(_ view: SetLineView?, _ field: String) {
                guard let view else { return }
                check("SetLineView.kind (\(field))", view.kind, in: lineKinds)
                check("LoadView.kind", view.load?.kind.rawValue, in: loadKinds)
            }
            func just(_ view: JustLoggedView?) { check("JustLoggedView.rating", view?.rating, in: ratings) }
            let changes = Set([HeatDose.Plan.Change.more, .same, .less].map { LiveSessionBuilder.token($0) })
            let comparisons = Set([HeatEntry.Explanation.Comparison.hotter, .cooler].map { LiveSessionBuilder.token($0) })
            let stages = Set([CardioDraft.Stage.ready, .running, .confirming, .howFar].map(\.rawValue))
            let fields = Set(CardioDraft.Field.allCases.map(\.rawValue))
            let numbers = fields.union(["load", "reps", "temperature"])
            let backs: Set = ["now", "upNext", "done"]
            for name in [
                "logger", "rest", "look", "mobility", "done", "styled", "heat", "conditioning", "cardio", "test", "edit", "edit-cardio",
            ] {
                let bytes = try Data(contentsOf: Self.contract.appendingPathComponent("live-session-\(name).json"))
                let screen = try JSONDecoder().decode(LiveSessionScreen.self, from: bytes)
                if let edit = screen.edit {
                    check("EditView.kind", edit.kind, in: loggerKinds)
                    check("EditView.loadTitle", edit.loadTitle, in: loadTitles)
                    check("EditView.rating", edit.rating, in: ratings)
                    check("PartsView.style (edit)", edit.parts?.style, in: styles)
                    check("PartsView.empty (edit)", edit.parts?.empty, in: empties)
                    check("LoadView.kind (edit)", edit.load?.kind.rawValue, in: loadKinds)
                    for field in edit.cardio ?? [] { check("CardioFieldView.field", field.field, in: fields) }
                    for refused in edit.refused { check("RefusedNumber.number", refused.number, in: numbers) }
                }
                if let cardio = screen.live?.dock.logger?.conditioning {
                    check("ConditioningView.stage", cardio.stage, in: stages)
                    for field in cardio.fields { check("CardioFieldView.field", field.field, in: fields) }
                }
                if let explanation = screen.live?.dock.logger?.heat?.explanation {
                    check("HeatExplanationView.change", explanation.change, in: changes)
                    check("HeatExplanationView.today", explanation.today, in: comparisons)
                }
                guard let live = screen.live else { continue }
                check("DockView.kind", live.dock.kind, in: docks)
                check("BackView.state", live.look?.back.state, in: backs)
                check("FocusView.style", live.focus?.style, in: styles)
                for row in live.focus?.sets ?? [] {
                    check("SetRowView.state", row.state, in: states)
                    check("SetRowView.chip", row.chip, in: chips)
                    check("SetRowView.style", row.style, in: styles)
                    check("SetRowView.rating", row.rating, in: ratings)
                    // Only an open row wears a chip.
                    #expect(row.chip == nil || row.state == "open", "A \(row.state) row wears a chip")
                    line(row.line, "row")
                }
                line(live.next?.timed, "next")
                if let logger = live.dock.logger {
                    check("LoggerView.controls", logger.controls, in: controls)
                    check("LoggerView.kind", logger.kind, in: loggerKinds)
                    check("LoggerView.loadTitle", logger.loadTitle, in: loadTitles)
                    check("HeaderView.label", logger.header.label, in: labels)
                    check("HeaderView.style", logger.header.style, in: styles)
                    check("PartsView.style", logger.parts?.style, in: styles)
                    check("PartsView.empty", logger.parts?.empty, in: empties)
                    line(logger.header.lastTime, "lastTime")
                    for refused in logger.refused { check("RefusedNumber.number", refused.number, in: numbers) }
                }
                if let rest = live.dock.rest {
                    just(rest.logged)
                    check("NextSetView.style", rest.next?.style, in: styles)
                    line(rest.next?.target, "nextSet")
                }
                just(live.dock.undo)
            }
            let words = try BoardWords.sent()
            let muscles = Set(Muscle.allCases.map(\.label))
            for name in ["set", "rest", "hold", "logger"] {
                let bytes = try Data(contentsOf: Self.contract.appendingPathComponent("board-\(name).json"))
                let board = try #require(try JSONDecoder().decode(BoardScreen.self, from: bytes).board)
                check("BoardView.pane", board.pane, in: Set(words.panes))
                check("TapeView.stage", board.tape.stage, in: Set(words.stages))
                if let set = board.set {
                    check("BoardSetView.style", set.style, in: styles)
                    check("BoardSetView.muscle", set.muscle, in: muscles)
                    check("BoardSetView.prompt", set.prompt, in: Set(words.prompts))
                    for segment in set.strip { check("BoardSetView.strip", segment, in: Set(words.segments)) }
                    line(set.lastTime, "board")
                }
                for row in board.tape.rows {
                    check("TapeLineView.kind", row.line.kind, in: Set(words.lines))
                    check("TapeLineView.style", row.line.style, in: styles)
                    line(row.line.target, "tape")
                    for tick in row.ticks {
                        check("TickView.state", tick.state, in: Set(words.ticks))
                        check("TickView.rating", tick.rating, in: ratings)
                    }
                }
                // The board shows the exercise it's of, and one that's in front of you is.
                #expect(board.tape.rows.filter(\.shown).map(\.current) == [true], "\(name)")
                #expect(board.tape.rows.first(where: \.shown)?.name == board.set?.name ?? board.rest?.name ?? board.logger?.name, "\(name)")
            }
            // The fixtures between them show each kind of line, so a kind nobody sends can't hide in one.
            #expect(seen["SetLineView.kind (row)"] == ["load", "reps"])
            #expect(seen["SetLineView.kind (next)"] == ["duration"])
            #expect(seen["SetRowView.chip"] == ["asManyAsYouCan"])
            #expect(seen["PartsView.empty"] == ["nothingLighter"])
            #expect(seen["BackView.state"] == ["upNext"])
            #expect(seen["HeatExplanationView.change"] == ["more"] && seen["HeatExplanationView.today"] == ["hotter"])
            #expect(seen["LoggerView.controls"] == ["strength", "heat", "conditioning", "test"])
            #expect(seen["ConditioningView.stage"] == ["running", "confirming"])
            #expect(seen["CardioFieldView.field"] == ["intensity", "amount", "setting", "minutes"])
            #expect(seen["EditView.kind"] == ["rated"] && seen["EditView.loadTitle"] == ["weight"])
            #expect(seen["RefusedNumber.number"] == ["load", "reps", "amount", "temperature"])
            let summary = try JSONDecoder().decode(
                SummaryScreen.self, from: Data(contentsOf: Self.contract.appendingPathComponent("summary-screen.json")))
            let tones: Set = ["good", "ok", "bad", "accent"]
            let kinds: Set = ["up", "held", "down", "missed", "rest", "ratings", "found"]
            for lesson in summary.lessons {
                check("LessonView.tone", lesson.tone, in: tones)
                check("LessonView.kind", lesson.kind, in: kinds)
            }
        }

        @Test func finishRequestMatchesTheContract() throws {
            try check(FinishRequest.contractTired, against: "finish-request.json")
        }

        @Test func finishResultMatchesTheContract() throws {
            try check(FinishResult.contractKept, against: "finish-result.json")
        }

        @Test func summaryMatchesTheContract() throws {
            try check(SummaryScreen.contractFull, against: "summary-screen.json")
            // Every optional is present in the file, so Kotlin's mirror has to name each of them.
            let bytes = try Data(contentsOf: Self.contract.appendingPathComponent("summary-screen.json"))
            let summary = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            for key in ["underPlan", "plannedSets", "lifted", "liftedChange", "disciplineRate", "strength", "nextDay", "nextName"] {
                #expect(summary[key] != nil, "\(key)")
            }
            let lessons = try #require(summary["lessons"] as? [[String: Any]])
            #expect(lessons.contains { $0["detail"] != nil } && lessons.contains { $0["detail"] == nil })
            let moved = try #require(summary["moved"] as? [[String: Any]])
            #expect(moved.contains { $0["bestAmount"] != nil && $0["bestReps"] != nil })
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
            #expect(screen["live"] != nil && screen["minutes"] != nil)
            #expect((screen["shortOnTime"] as? [Int]) == [30, 45])
            for key in ["assessment", "recovery", "weekQuestions"] { #expect(screen[key] != nil, "\(key)") }
        }

        @Test func emptyTodayMatchesTheContract() throws {
            try check(TodayScreen.contractEmpty, against: "today-screen-empty.json")
            // Nothing planned: no session and no note, left out rather than written as null.
            let bytes = try Data(contentsOf: Self.contract.appendingPathComponent("today-screen-empty.json"))
            let keys = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any]).keys
            #expect(!keys.contains("session") && !keys.contains("note") && !keys.contains("live") && !keys.contains("minutes"))
            // Nothing to pick from is an empty list, which Kotlin reads as it is.
            #expect(keys.contains("shortOnTime"))
            #expect(!keys.contains("assessment") && !keys.contains("recovery") && !keys.contains("weekQuestions"))
        }

        /// Health Connect's, with every optional in one of them, and what Today says of the steps.
        @Test func healthMatchesTheContract() throws {
            try check(HealthRequest.contractSaves, against: "health-request.json")
            try check(HealthAnswer.contractPlan, against: "health-answer.json")
            try check(HealthAnswer.contractRefused, against: "health-answer-refused.json")
            try check(HealthReading.contractFull, against: "health-reading.json")
            try check(HealthWritesRequest.contractTried, against: "health-writes-request.json")
            try check(HealthWrites.contractAll, against: "health-writes.json")
            #expect(HealthWrites.contractAll.writes.map(\.kind) == LiftApp.HealthWriting.Kind.allCases.map(\.rawValue))
            // `:health`'s tests read these two: what it calls a kind and a type of workout is what's called so here.
            try check(HealthStanding.Kind.allCases.map(\.rawValue), against: "health-kinds.json")
            try check(HealthWorkoutType.allCases.map(\.rawValue), against: "health-workout-types.json")

            let steps = try TodayScreen.contractSteps()
            try check(steps, against: "today-screen-steps.json")
            #expect(steps.steps?.recent != nil && steps.steps?.short != nil && steps.steps?.onTrack == false)
            let waiting = try TodayScreen.contractWaiting()
            try check(waiting, against: "today-screen-steps-waiting.json")
            #expect(waiting.steps == nil && waiting.stepsWaiting == "notAllowed")
        }

        @Test func theWidgetMatchesTheContract() throws {
            try check(WidgetScreen.contractAssessment, against: "widget-screen.json")
            try check(WidgetScreen.contractRestDay, against: "widget-screen-rest-day.json")
            try check(WidgetScreen.contractEmpty, against: "widget-screen-empty.json")
            try check([WidgetCard].contractOthers, against: "widget-cards.json")
            // Every optional is in one of the first two, so Kotlin's mirror has to name each of them.
            func card(_ name: String) throws -> [String: Any] {
                let bytes = try Data(contentsOf: Self.contract.appendingPathComponent(name))
                return try #require((try JSONSerialization.jsonObject(with: bytes) as? [String: Any])?["card"] as? [String: Any])
            }
            let (assessment, restDay) = (try card("widget-screen.json"), try card("widget-screen-rest-day.json"))
            #expect(assessment["title"] != nil)
            let readings = try [assessment, restDay].flatMap { try #require($0["readings"] as? [[String: Any]]) }
            for key in ["weekday", "badge", "minutes"] { #expect(readings.contains { $0[key] != nil }, "\(key)") }
            for key in ["week", "label"] { #expect(readings.contains { ($0["badge"] as? [String: Any])?[key] != nil }, "\(key)") }
        }

        @Test func everyReadingMapsToAKind() throws {
            #expect(try LoadView(.pickWeight, unit: .kg) == LoadView(kind: .pick, amount: nil, unit: "kg"))
            #expect(try LoadView(.bodyweight, unit: .kg) == LoadView(kind: .bodyweight, amount: nil, unit: "kg"))
            // iOS shows no load at all for an exercise that takes none, so no number crosses with it.
            #expect(try LoadView(.unloaded(40), unit: .kg) == LoadView(kind: .none, amount: nil, unit: "kg"))
            #expect(try LoadView(.external(82.5), unit: .kg) == LoadView(kind: .external, amount: 82.5, unit: "kg"))
            #expect(try LoadView(.perHand(12), unit: .kg) == LoadView(kind: .perHand, amount: 12, unit: "kg"))
            #expect(try LoadView(.added(10), unit: .kg) == LoadView(kind: .added, amount: 10, unit: "kg"))
            #expect(try LoadView(.assisted(20), unit: .kg) == LoadView(kind: .assisted, amount: 20, unit: "kg"))
            #expect(try LoadView(.external(220.5), unit: .lb) == LoadView(kind: .external, amount: 220.5, unit: "lb"))
        }

        @Test func anExerciseThatTakesNoLoadSendsNoneWhateverItsWeight() throws {
            // The basis comes first, before the weight: iOS's scoreboard and the watch's set face show nothing for it,
            // where LoadReading alone reads a missing weight as one to pick.
            let none = LoadView(kind: .none, amount: nil, unit: "kg")
            #expect(try LoadView(kg: nil, basis: .none, unit: .kg) == none)
            #expect(try LoadView(kg: 40, basis: .none, unit: .kg) == none)
            #expect(try LoadView(kg: nil, basis: .external, unit: .kg) == LoadView(kind: .pick, amount: nil, unit: "kg"))
            #expect(try LoadView(kg: 0, basis: .bodyweightPlus, unit: .kg) == LoadView(kind: .bodyweight, amount: nil, unit: "kg"))
            #expect(try LoadView(kg: 12, basis: .perHand, unit: .kg) == LoadView(kind: .perHand, amount: 12, unit: "kg"))
        }
    }
}

extension SessionScreen {
    /// The second work set of a bench press, five sets in: what `session-screen.json` holds, and Kotlin's fixture too.
    static let contractMidSession = SessionScreen(
        title: "Upper A",
        prompt: SetView(
            exerciseName: "Barbell bench press", position: PositionView(warmup: false, fast: false, number: 2, count: 3), targetReps: 8,
            load: LoadView(kind: .external, amount: 82.5, unit: "kg")),
        done: 5, total: 27, isComplete: false)

    /// Every set logged: `session-screen-complete.json`.
    static let contractComplete = SessionScreen(title: "Upper A", prompt: nil, done: 27, total: 27, isComplete: true)
}

extension AppStatus {
    /// A person who has set up, five writes in: `app-status.json`, and Kotlin's fixture too.
    static let contractOnboarded = AppStatus(onboarded: true, revision: 5, summary: "6B1F3C52-2D4E-4F0A-9C77-2E1A5B8D0F13", today: "2026-12-12")
}

extension TodayScreen {
    /// A Monday session with every optional present, on the week of 2026-10-19: `today-screen.json`, and Kotlin's fixture
    /// too. (`nextDay` and `text` never go together in a real note, nor a `live` session with a planned one; the file holds both
    /// so each key is named.)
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
        ], banners: contractBanners, reentry: true,
        session: TodaySession(
            title: "Upper A", minutes: 55, sessionIndex: 2, sessionCount: 4, stage: "week", blockWeek: 2, checkIn: true,
            liftNames: ["squat", "bench press", "row"], moreLifts: 3,
            shorterLifts: [
                LiftNamesView(liftNames: ["squat", "bench press"], moreLifts: 4), LiftNamesView(liftNames: ["squat"], moreLifts: 5),
            ], exerciseCount: 9, sets: 19, mobilityMinutes: 9, heatName: "sauna", heatMinutes: 10),
        note: TodayNote(kind: "restDay", nextDay: "2026-10-22", text: "Keep it easy."), hasBlock: true,
        live: TodayLive(title: "Upper A", percentDone: 42), shortOnTime: [30, 45], minutes: 45,
        scores: [
            ScoreView(
                stat: "strength", label: "Strength", score: 41, trend: "onPace",
                change: ScoreChangeView(points: 2, period: "thisMonth", since: nil, withYear: false)),
            ScoreView(stat: "endurance", label: "Endurance", score: nil, trend: "notEnoughData", change: nil),
            ScoreView(stat: "agility", label: "Agility", score: 58, trend: "notEnoughData", change: nil),
            ScoreView(stat: "discipline", label: "Discipline", score: 90, trend: "notEnoughData", change: nil),
        ],
        assessment: AssessmentView(
            week: 2, totalWeeks: 4, complete: false, canFinishEarly: true, progress: 0.5,
            learned: ["Working weights found for 12 of 12 exercises."], note: "Week 2: the same lifts again."),
        actions: [
            ActionView(
                id: "check-in-2026-10-25", kind: "checkIn", title: "Check-in this week", detail: "At the end of the deload.",
                action: "Mobility tests and measurements.", actionable: true),
            ActionView(
                id: "measure", kind: "measure", title: "Measurements due", detail: "No tape measurements yet.",
                action: "Two minutes with a tape.", actionable: true),
        ],
        replan: TodayReplanView(waiting: false, reason: "Planned for 4 days a week; you now train 5."),
        recovery: RecoveryQuestionView(
            rooms: [ChoiceOption(id: "sauna", label: "Sauna", detail: nil), ChoiceOption(id: "steamRoom", label: "Steam room", detail: nil)],
            popUp: true),
        quests: [
            QuestView(id: "lift-2026-10-21-walk", title: "30-minute walk", detail: "Steps are behind the aim.", minutes: 30, moved: false),
            QuestView(id: "lift-2026-10-21-core", title: "Core this evening", detail: "It didn't fit.", minutes: nil, moved: true),
        ],
        stepsPending: false,
        declared: [DeclaredView(recurringID: contractClass, activity: "BJJ", timeOfDay: "Evening", logged: true)],
        logged: [LoggedView(id: "9D2C7F10-4B1E-4E0B-8A35-6C1D9F2E7B44", activity: "Running", minutes: 35, intensity: 7)],
        weekQuestions: WeekQuestionsView(
            week: "2026-10-12", end: "2026-10-18",
            sessions: [
                WeekSessionView(id: "1B7A3E52-0C6D-4F8E-9A21-5D3C8B7F6E10", day: "2026-10-13", title: "Upper A", effort: "aboutRight"),
                WeekSessionView(id: "2C8B4F63-1D7E-4A9F-8B32-6E4D9C8A7F21", day: "2026-10-15", title: "Lower A", effort: nil),
            ], efforts: [ChoiceOption(id: "easy", label: "Easy", detail: nil), ChoiceOption(id: "aboutRight", label: "About right", detail: nil)],
            recoveredQuestion: "Did you recover between sessions?", recovered: "mostly",
            recoveredChoices: [ChoiceOption(id: "yes", label: "Yes", detail: nil), ChoiceOption(id: "mostly", label: "Mostly", detail: nil)],
            classes: [WeekClassView(recurringID: contractClass, day: "2026-10-13", activity: "BJJ", timeOfDay: "Evening")]))

    static let contractClass = "7C9E6679-7425-40DE-944B-E07FC1F90AE7"

    /// One of each kind of life mode, so that every field of a banner is in one of them.
    static let contractBanners: [LifeModeBannerView] = [
        LifeModeBannerView(
            id: "3D9C5A74-2E8F-4BA0-9C43-7F5EAD9B8A32", kind: "vacation", until: "2026-10-25", parts: [], severity: nil, crunchMinutes: nil,
            equipment: nil, exempt: nil, illness: nil, illnessLabel: nil),
        LifeModeBannerView(
            id: "4EAD6B85-3F9A-4CB1-8D54-8A6FBEAC9B43", kind: "crunch", until: "2026-10-25", parts: [], severity: nil, crunchMinutes: 20,
            equipment: "Hotel gym", exempt: false, illness: nil, illnessLabel: nil),
        LifeModeBannerView(
            id: "5FBE7C96-4AAB-4DC2-9E65-9B7ACFBDAC54", kind: "injury", until: nil, parts: ["Left knee", "Lower back"], severity: "Moderate",
            crunchMinutes: nil, equipment: nil, exempt: nil, illness: nil, illnessLabel: nil),
        LifeModeBannerView(
            id: "6ACF8DA7-5BBC-4ED3-8F76-AC8BDACEBD65", kind: "illness", until: nil, parts: [], severity: nil, crunchMinutes: nil, equipment: nil,
            exempt: nil, illness: "aboveNeck", illnessLabel: "Head cold"),
    ]

    /// Before onboarding: the week alone, with no block. `today-screen-empty.json`.
    static let contractEmpty = TodayScreen(
        today: "2026-12-12",
        week: (7...13).map { WeekDayView(day: "2026-12-\(String(format: "%02d", $0))", trained: false, planned: false, isToday: $0 == 12) },
        banners: [], reentry: false, session: nil, note: nil, hasBlock: false, live: nil, shortOnTime: [], minutes: nil, scores: [],
        assessment: nil, actions: [], replan: nil, recovery: nil, quests: [], stepsPending: false, declared: [],
        logged: [], weekQuestions: nil)
}

extension TodayScreen {
    private typealias Health = LiftCoreSuites.HealthTests

    /// Behind the steps' aim: `today-screen-steps.json`.
    static func contractSteps() throws -> TodayScreen {
        let phone = try Health.setUp()
        try phone.read(Health.everything)
        return try phone.today()
    }

    /// Connected, and the steps left out on Health Connect's sheet: `today-screen-steps-waiting.json`.
    static func contractWaiting() throws -> TodayScreen {
        let phone = try Health.setUp()
        try phone.ask(granted: [.weight, .sleep])
        return try phone.today()
    }
}

extension HealthRequest {
    /// The switch turned on, with everything a request can say: `health-request.json`.
    fileprivate static let contractSaves = HealthRequest(
        kind: "saves", on: true, force: false, availability: "available", granted: ["weight", "steps", "saveWorkouts"],
        kept: #"{"asked":true,"disconnected":false,"saves":false}"#)
}

extension HealthAnswer {
    /// Some of it allowed, and a reading to be done: `health-answer.json`.
    fileprivate static let contractPlan = HealthAnswer(
        status: .contractOnboarded, link: HealthLinkView(state: "savingOff", saves: true, notAllowed: ["bodyFat", "vo2Max"]),
        keep: #"{"asked":true,"disconnected":false}"#,
        read: HealthPlan(
            ticket: 3, newest: ["weight", "restingHeartRate"], sleepFromMillis: 1_793_617_200_000, daysFromMillis: 1_793_746_800_000,
            workoutsFromMillis: 1_792_234_800_000, stepsFrom: "2026-10-21", known: ["4f3b2a10-5c6d-4e7f-8091-a2b3c4d5e6f7"]))

    /// Nothing allowed on the sheet: `health-answer-refused.json`.
    fileprivate static let contractRefused = HealthAnswer(
        status: .contractOnboarded, link: HealthLinkView(state: "refused", saves: true, notAllowed: []),
        keep: #"{"asked":true,"disconnected":false}"#, read: nil)
}

extension HealthReading {
    /// One of everything, made up: `health-reading.json`.
    fileprivate static let contractFull = HealthReading(
        ticket: 3, failed: ["bodyFat"], wholeFromMillis: ["sleep": 1_796_000_000_000], weight: HealthSample(atMillis: 1_797_400_000_000, value: 80.5),
        bodyFat: HealthSample(atMillis: 1_797_400_000_000, value: 17), vo2Max: HealthSample(atMillis: 1_797_300_000_000, value: 47.5),
        restingHeartRate: HealthSample(atMillis: 1_797_375_600_000, value: 52),
        sleep: [
            HealthSleep(fromMillis: 1_797_373_800_000, toMillis: 1_797_381_000_000, stage: "light"),
            HealthSleep(fromMillis: 1_797_381_000_000, toMillis: 1_797_381_900_000, stage: "awake"),
        ], hrv: [HealthSample(atMillis: 1_797_390_000_000, value: 62.4)], restingDays: [HealthSample(atMillis: 1_797_375_600_000, value: 52)],
        steps: [HealthSteps(day: "2026-12-15", count: 8_412), HealthSteps(day: "2026-12-16", count: 3_120)],
        workouts: [
            HealthWorkout(
                id: "4f3b2a10-5c6d-4e7f-8091-a2b3c4d5e6f7", type: "running", fromMillis: 1_797_267_600_000, toMillis: 1_797_270_000_000,
                pauses: [HealthSpan(fromMillis: 1_797_268_200_000, toMillis: 1_797_268_500_000)], averageHeartRate: 150, meters: 7_200,
                source: "com.example.samplerunner", app: "Sample Runner")
        ])
}

extension HealthWritesRequest {
    /// Something of each, though one round has no `failed` and `putOff` both, and the fifth wasn't sent: `health-writes-request.json`.
    fileprivate static let contractTried = HealthWritesRequest(done: [1], refused: [2], failed: [3], putOff: [4])
}

extension HealthWrites {
    /// One of each kind, across the night the clocks went back: `health-writes.json`.
    fileprivate static let contractAll = HealthWrites(writes: [
        HealthWrite(
            number: 3, kind: "saveSession", id: "9f2c1d3e-4b5a-4678-8a9b-0c1d2e3f4a5b", version: 2, fromMillis: 1_792_884_600_000,
            toMillis: 1_792_891_800_000, fromOffsetSeconds: 7_200, toOffsetSeconds: 3_600, title: "Upper A"),
        HealthWrite(number: 4, kind: "deleteSession", id: "0a1b2c3d-4e5f-4a6b-8c7d-8e9f0a1b2c3d", version: 0),
        HealthWrite(
            number: 5, kind: "saveBodyFat", id: "3d816c0e-529b-4a77-9e10-642f8ab3c5d1", version: 1_797_411_600_000,
            fromMillis: 1_797_411_600_000, fromOffsetSeconds: 3_600, percent: 17.5),
        HealthWrite(number: 6, kind: "deleteBodyFat", id: "3d816c0e-529b-4a77-9e10-642f8ab3c5d1", version: 0),
    ])
}

extension WidgetScreen {
    /// Monday's session, the first of the assessment's second week: `widget-screen.json`, and Kotlin's fixture too.
    static let contractAssessment = WidgetScreen(
        card: WidgetCard(
            title: "Upper A", exercises: ["Barbell Bench Press", "Barbell Row", "Overhead Press", "Lat Pulldown"], planned: 4,
            readings: [
                WidgetReading(from: "2026-10-18", day: "next", weekday: 1, badge: .contractWeek(1), minutes: 57, done: 3),
                WidgetReading(from: "2026-10-19", day: "today", weekday: nil, badge: .contractWeek(2), minutes: 57, done: 0),
                WidgetReading(from: "2026-10-20", day: "past", weekday: nil, badge: .contractWeek(2), minutes: nil, done: 0),
                WidgetReading(from: "2026-10-26", day: "past", weekday: nil, badge: .contractWeek(3), minutes: nil, done: 0),
            ]))

    /// A Friday away, home on the Sunday to a deload, with its first session on its Tuesday: `widget-screen-rest-day.json`.
    static let contractRestDay = WidgetScreen(
        card: WidgetCard(
            title: "Lower A", exercises: ["Barbell Back Squat"], planned: 2,
            readings: [
                WidgetReading(from: "2026-10-22", day: "next", weekday: 2, badge: nil, minutes: 60, done: 2),
                WidgetReading(from: "2026-10-23", day: "next", weekday: 2, badge: .contractAway, minutes: 60, done: 2),
                WidgetReading(from: "2026-10-25", day: "next", weekday: 2, badge: nil, minutes: 60, done: 2),
                WidgetReading(from: "2026-10-26", day: "next", weekday: 2, badge: .contractDeload, minutes: 60, done: 0),
                WidgetReading(from: "2026-10-27", day: "today", weekday: nil, badge: .contractDeload, minutes: 60, done: 0),
                WidgetReading(from: "2026-10-28", day: "past", weekday: nil, badge: .contractDeload, minutes: nil, done: 0),
            ]))

    /// Before setup: `widget-screen-empty.json`.
    static let contractEmpty = WidgetScreen(card: nil)
}

extension WidgetBadge {
    static func contractWeek(_ week: Int) -> WidgetBadge { WidgetBadge(kind: "assessment", week: week, label: nil) }
    static let contractDeload = WidgetBadge(kind: "deload", week: nil, label: nil)
    static let contractAway = WidgetBadge(kind: "life", week: nil, label: "Vacation")
}

extension [WidgetCard] {
    /// The day the other two don't have, and a block with nothing next: `widget-cards.json`.
    static let contractOthers = [
        WidgetCard(
            title: "Full Body A", exercises: ["Barbell Back Squat"], planned: 1,
            readings: [WidgetReading(from: "2026-10-19", day: "upNext", weekday: nil, badge: .contractDeload, minutes: 40, done: 0)]),
        WidgetCard(
            title: nil, exercises: [], planned: 0,
            readings: [WidgetReading(from: "2026-10-19", day: "upNext", weekday: nil, badge: nil, minutes: nil, done: 0)]),
    ]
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
        let records = try OnboardingRecords(.contractPerson, over: nil, today: day, now: Date(timeIntervalSince1970: 1_797_076_800))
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

extension SessionRequest {
    /// Typing a load with a decimal comma, with every optional present: `session-request.json`.
    static let contractTyped = SessionRequest(
        action: "typeLoad", itemID: "5A4E57FA-3F4F-4D6F-B5D0-BE75363F5FD0", setID: "32A4EB31-5FD7-41BE-A614-048F496AE840",
        sessionID: "A09E7345-4F85-4730-A1D8-07CC4DE03565", minutes: 30, rating: "orange", reps: 5, step: 1, text: "82,5",
        draft: "edit", part: 1, exerciseID: "barbell-row", field: "amount", place: 2, painful: true, look: "1C2D3E4F-5A6B-4C7D-8E9F-A0B1C2D3E4F5",
        tappedMillis: 1_792_404_645_000)
}

extension FinishRequest {
    /// A tired finish with two joints named: `finish-request.json`.
    static let contractTired = FinishRequest(
        sessionID: "A09E7345-4F85-4730-A1D8-07CC4DE03565", energy: 2, soreness: 4, joints: ["knee", "shoulder"], tappedMillis: 1_792_407_600_000)
}

extension FinishResult {
    /// The session kept: `finish-result.json`.
    static let contractKept = FinishResult(
        status: AppStatus(onboarded: true, revision: 9, summary: nil, today: "2026-10-19"), summaryID: "A09E7345-4F85-4730-A1D8-07CC4DE03565")
}

private let contractStatus = AppStatus(onboarded: true, revision: 7, summary: "6B1F3C52-2D4E-4F0A-9C77-2E1A5B8D0F13", today: "2026-10-19")
private let contractOptions = ItemOptionsView(doNow: true, swap: true, addSet: true, weightSteps: false, split: false, straighten: true, skip: true)
private let contractLoad = LoadView(kind: .external, amount: 82.5, unit: "kg")

extension LiveSessionScreen {
    /// A bench press in front with a drop set to do: every field of the focus, the other rows and the logger.
    /// `live-session-logger.json`.
    static let contractLogger = LiveSessionScreen(
        status: contractStatus,
        live: LiveView(
            id: "A09E7345-4F85-4730-A1D8-07CC4DE03565", title: "Upper A", startedMillis: 1_792_404_000_000, progress: 0.25, exercise: 1,
            exercises: 4, strip: [StripRuler(done: 0.5, skipped: false), StripRuler(done: 0, skipped: true)],
            focus: FocusView(
                itemID: "5A4E57FA-3F4F-4D6F-B5D0-BE75363F5FD0", exerciseID: "barbell-bench-press", name: "Barbell Bench Press", style: "dropSet",
                superset: true, block: "Main lift", muscle: "Chest", insteadOf: "Dumbbell Press", supersetWarmup: "Warm up both, then alternate",
                advice: "Add a set when the last one was easy.", conditioning: nil, conditioningDone: nil,
                warmups: WarmupsView(sets: [ShortView(amount: 20, reps: 5), ShortView(amount: nil, reps: 3)], done: true),
                sets: [
                    SetRowView(
                        setID: "E0B30784-3DFE-4BA4-A1FE-7F98C79AC6A9", warmup: false, fast: false, number: 1, state: "logged",
                        line: SetLineView(kind: "load", seconds: nil, reps: 5, load: contractLoad, parts: [], plus: false), rating: "orange",
                        ratingLabel: "Just right", doneOn: "Cable Row", style: "dropSet", note: "Felt heavy", editable: true, chip: nil),
                    SetRowView(
                        setID: "32A4EB31-5FD7-41BE-A614-048F496AE840", warmup: false, fast: false, number: 2, state: "now",
                        line: SetLineView(
                            kind: "load", seconds: nil, reps: 5, load: contractLoad,
                            parts: [PartView(reps: 3, amount: 70, guess: true), PartView(reps: 3, amount: nil, guess: false)], plus: false),
                        rating: nil, ratingLabel: nil, doneOn: nil, style: nil, note: nil, editable: false, chip: nil),
                    // Only an open row wears a chip.
                    SetRowView(
                        setID: "3399FB76-ADC6-478E-AF65-7014D683A194", warmup: false, fast: false, number: 3, state: "open",
                        line: SetLineView(kind: "reps", seconds: nil, reps: 5, load: nil, parts: [], plus: true), rating: nil,
                        ratingLabel: nil, doneOn: nil, style: nil, note: nil, editable: false, chip: "asManyAsYouCan"),
                ]),
            next: NextExerciseView(
                name: "Barbell Row", conditioning: "Level 8 until 120 floors · about 15 min", block: "Main lift", sets: 3, reps: 8,
                styled: "2 × 12, then a drop set", load: contractLoad,
                timed: SetLineView(kind: "duration", seconds: 600, reps: 0, load: nil, parts: [], plus: false)),
            look: nil,
            others: [
                OtherRow(
                    itemID: "5A4E57FA-3F4F-4D6F-B5D0-BE75363F5FD0", exerciseID: "barbell-bench-press", name: "Barbell Bench Press", current: true,
                    shown: true, done: false, skipped: false, conditioning: nil, block: nil, setsDone: 1, setsCount: 3, options: contractOptions),
                OtherRow(
                    itemID: "1C2D3E4F-5A6B-4C7D-8E9F-A0B1C2D3E4F5", exerciseID: "stairmaster-zone-2", name: "Stair Climber", current: false,
                    shown: false, done: false, skipped: true, conditioning: "Level 8 until 120 floors · about 15 min", block: "Conditioning",
                    setsDone: nil, setsCount: nil,
                    options: contractOptions),
            ], notes: ["Warm up the shoulders."],
            dock: DockView(
                kind: "logger",
                logger: LoggerView(
                    itemID: "5A4E57FA-3F4F-4D6F-B5D0-BE75363F5FD0", setID: "32A4EB31-5FD7-41BE-A614-048F496AE840", controls: "strength",
                    header: HeaderView(
                        label: "work", number: 2, count: 3, reps: 5, stopAtFormBreakdown: true, style: "dropSet",
                        lastTime: SetLineView(kind: "load", seconds: nil, reps: 5, load: contractLoad, parts: [], plus: false)),
                    platesPerSide: [20, 1.25], plateUnit: "kg", load: contractLoad, loadTitle: "weight", reps: 5, kind: "rated",
                    compactLoadTitle: true, compactRepsTitle: false, styled: true,
                    parts: PartsView(
                        style: "dropSet",
                        parts: [PartView(reps: 3, amount: 70, load: LoadView(kind: .external, amount: 70, unit: "kg"), guess: true)],
                        canAddBurst: true, canRemoveBurst: true,
                        empty: "nothingLighter"), missed: [4, 3, 2, 1, 0], asksMissed: true, seconds: 45,
                    timerStartedMillis: 1_792_404_030_000, unilateral: true, conditioning: nil, heat: nil,
                    refused: [RefusedNumber(number: "load", part: 0), RefusedNumber(number: "reps", part: nil)], refusedNews: 3), rest: nil,
                mobility: nil,
                undo: nil, logged: "0F7A3B5C-6E2D-4C1B-9A8E-7D6C5B4A3F21"),
            options: contractOptions, joints: [ChoiceOption(id: "knee", label: "Knee", detail: nil)],
            glance: contractGlance("Barbell Bench Press", number: 2, style: "dropSet")),
        ended: nil, edit: nil, saved: false)

    /// The rest after a set: `live-session-rest.json`.
    static let contractRest = LiveSessionScreen(
        status: contractStatus,
        live: LiveView(
            id: "A09E7345-4F85-4730-A1D8-07CC4DE03565", title: "Upper A", startedMillis: 1_792_404_000_000, progress: 0.5, exercise: nil,
            exercises: 4, strip: nil, focus: nil, next: nil, look: nil, others: [], notes: [],
            dock: DockView(
                kind: "rest", logger: nil,
                rest: RestView(
                    startedMillis: 1_792_404_600_000, endsAtMillis: 1_792_404_690_000, filler: "Wall Slides", fillerID: "wall-slides",
                    logged: JustLoggedView(
                        warmup: false, fast: false, number: 2, rating: "red", ratingLabel: "Too heavy", repOutReps: 9, undoes: contractSetID),
                    message: "Take your time.",
                    next: NextSetView(
                        warmup: false, fast: false, number: 3, count: 3, style: "restPause", exercise: "Barbell Row", repOut: true,
                        stopAtFormBreakdown: true,
                        target: SetLineView(kind: "load", seconds: nil, reps: 5, load: contractLoad, parts: [], plus: true),
                        platesPerSide: [20, 1.25], plateUnit: "kg", bar: 20), upNext: "Barbell Row"), mobility: nil, undo: nil,
                logged: contractSetID),
            options: nil, joints: [], glance: contractGlance("Barbell Row", number: 3, style: "restPause")),
        ended: nil, edit: nil, saved: true)

    /// An exercise with one of its three sets done, looked at while the rest runs, with the superset it's in to do now:
    /// `live-session-look.json`.
    static let contractLook = LiveSessionScreen(
        status: contractStatus,
        live: LiveView(
            id: "A09E7345-4F85-4730-A1D8-07CC4DE03565", title: "Upper A", startedMillis: 1_792_404_000_000, progress: 0.5, exercise: 2,
            exercises: 4, strip: nil,
            focus: FocusView(
                itemID: "1C2D3E4F-5A6B-4C7D-8E9F-A0B1C2D3E4F5", exerciseID: "lat-pulldown", name: "Lat Pulldown", style: nil, superset: true,
                block: "Accessory", muscle: "Back", insteadOf: nil, supersetWarmup: nil, advice: nil, conditioning: nil, conditioningDone: nil,
                warmups: nil,
                sets: [
                    SetRowView(
                        setID: "E0B30784-3DFE-4BA4-A1FE-7F98C79AC6A9", warmup: false, fast: false, number: 1, state: "logged",
                        line: SetLineView(kind: "load", seconds: nil, reps: 5, load: contractLoad, parts: [], plus: false), rating: "orange",
                        ratingLabel: "Just right", doneOn: nil, style: nil, note: nil, editable: true, chip: nil)
                ]),
            next: nil,
            look: LookView(
                itemID: "1C2D3E4F-5A6B-4C7D-8E9F-A0B1C2D3E4F5",
                doNow: DoNowView(
                    offered: true, words: "A superset with Cable Row, which goes first. Barbell Bench Press waits until they're done.",
                    retake: false),
                back: BackView(name: "Barbell Bench Press", state: "upNext")),
            others: [
                OtherRow(
                    itemID: "5A4E57FA-3F4F-4D6F-B5D0-BE75363F5FD0", exerciseID: "barbell-bench-press", name: "Barbell Bench Press", current: true,
                    shown: false, done: false, skipped: false, conditioning: nil, block: nil, setsDone: 1, setsCount: 3, options: contractOptions),
                OtherRow(
                    itemID: "1C2D3E4F-5A6B-4C7D-8E9F-A0B1C2D3E4F5", exerciseID: "lat-pulldown", name: "Lat Pulldown", current: false, shown: true,
                    done: false, skipped: false, conditioning: nil, block: nil, setsDone: 1, setsCount: 3, options: contractOptions),
            ], notes: [],
            dock: DockView(
                kind: "rest", logger: nil,
                rest: RestView(
                    startedMillis: 1_792_404_600_000, endsAtMillis: 1_792_404_690_000, filler: nil, logged: nil, message: nil, next: nil,
                    upNext: "Barbell Bench Press"), mobility: nil, undo: nil, logged: nil),
            options: contractOptions, joints: [], glance: contractGlance("Barbell Bench Press", number: 2, style: nil)),
        ended: nil, edit: nil)

    /// The mobility question: `live-session-mobility.json`.
    static let contractMobility = LiveSessionScreen(
        status: contractStatus,
        live: LiveView(
            id: "A09E7345-4F85-4730-A1D8-07CC4DE03565", title: "Upper A", startedMillis: 1_792_404_000_000, progress: 0.8, exercise: nil,
            exercises: 12, strip: nil, focus: nil, next: nil, look: nil, others: [], notes: [],
            dock: DockView(
                kind: "mobility", logger: nil, rest: nil, mobility: "You're at 0:55. Mobility is about 10 more minutes.", undo: nil, logged: nil),
            options: nil, joints: [],
            glance: contractGlance(
                "Wall Slides", target: SetLineView(kind: "reps", seconds: nil, reps: 10, load: nil, parts: [], plus: false), number: 1)),
        ended: nil, edit: nil)

    /// Every set done, the last one still to undo: `live-session-done.json`.
    static let contractDone = LiveSessionScreen(
        status: contractStatus,
        live: LiveView(
            id: "A09E7345-4F85-4730-A1D8-07CC4DE03565", title: "Upper A", startedMillis: 1_792_404_000_000, progress: 1, exercise: nil,
            exercises: 4, strip: nil, focus: nil, next: nil, look: nil, others: [], notes: [],
            dock: DockView(
                kind: "done", logger: nil, rest: nil, mobility: nil,
                undo: JustLoggedView(
                    warmup: false, fast: false, number: 2, rating: "orange", ratingLabel: "Just right", repOutReps: nil, undoes: contractSetID),
                logged: contractSetID),
            options: nil, joints: [], glance: contractGlance(nil)),
        ended: nil, edit: nil)

    /// No session, and a stale one closed by this call: `live-session-none.json`.
    static let contractNone = LiveSessionScreen(
        status: contractStatus, live: nil, ended: "6B1F3C52-2D4E-4F0A-9C77-2E1A5B8D0F13", edit: nil)
}

private let contractSetID = "32A4EB31-5FD7-41BE-A614-048F496AE840"
private let contractItemID = "5A4E57FA-3F4F-4D6F-B5D0-BE75363F5FD0"

/// A session with one exercise in front and its dock: what the tools' goldens each change a little of.
private func contractLive(focus: FocusView, logger: LoggerView, glance: SessionGlanceView) -> LiveView {
    LiveView(
        id: "A09E7345-4F85-4730-A1D8-07CC4DE03565", title: "Upper A", startedMillis: 1_792_404_000_000, progress: 0.25, exercise: 1,
        exercises: 4, strip: nil, focus: focus, next: nil, look: nil, others: [], notes: [],
        dock: DockView(kind: "logger", logger: logger, rest: nil, mobility: nil, undo: nil, logged: nil), options: contractOptions, joints: [],
        glance: glance)
}

/// The set in front, or nothing left with no exercise. Any other line than a load's is said.
private func contractGlance(_ exercise: String?, target: SetLineView? = nil, number: Int = 2, style: String? = nil) -> SessionGlanceView {
    let load = SetLineView(kind: "load", seconds: nil, reps: 5, load: contractLoad, parts: [], plus: false)
    return SessionGlanceView(
        exercise: exercise, position: exercise.map { _ in PositionView(warmup: false, fast: false, number: number, count: 3) }, style: style,
        target: exercise.map { _ in target ?? load }, words: nil, short: nil, mobilityTest: false, openUntilMillis: 1_792_425_600_000)
}

/// What isn't a set: a cardio piece's words, or a mobility test with none.
private func contractGlance(_ exercise: String, words: String?, short: String?) -> SessionGlanceView {
    SessionGlanceView(
        exercise: exercise, position: nil, style: nil, target: nil, words: words, short: short, mobilityTest: words == nil,
        openUntilMillis: 1_792_425_600_000)
}

private func contractFocus(
    _ exerciseID: String, name: String, style: String?, conditioning: String?, conditioningDone: ConditioningDoneView?
) -> FocusView {
    FocusView(
        itemID: contractItemID, exerciseID: exerciseID, name: name, style: style, superset: false, block: "Accessory", muscle: nil,
        insteadOf: nil, supersetWarmup: nil, advice: nil, conditioning: conditioning, conditioningDone: conditioningDone, howTo: nil,
        warmups: nil, sets: [])
}

private func contractLoggerView(
    controls: String, kind: String, styled: Bool, parts: PartsView?, conditioning: ConditioningView?, heat: HeatView?,
    refused: [RefusedNumber] = []
) -> LoggerView {
    LoggerView(
        itemID: contractItemID, setID: contractSetID, controls: controls,
        header: HeaderView(label: "work", number: 2, count: 3, reps: nil, stopAtFormBreakdown: false, style: nil, lastTime: nil),
        platesPerSide: nil, plateUnit: "kg", load: controls == "strength" ? contractLoad : nil, loadTitle: controls == "strength" ? "weight" : nil,
        reps: 8, kind: kind, compactLoadTitle: false, compactRepsTitle: kind == "repOut", styled: styled, parts: parts, missed: [],
        asksMissed: false, seconds: nil,
        timerStartedMillis: controls == "conditioning" ? 1_792_404_030_000 : nil, unilateral: false, conditioning: conditioning, heat: heat,
        refused: refused, refusedNews: refused.count)
}

/// One of a cardio piece's numbers; nil is one still blank.
private func contractField(
    _ field: String, _ label: String, _ number: String?, _ symbol: String?, labelSaysUnit: Bool = false, accepts: String
) -> CardioFieldView {
    CardioFieldView(
        field: field, label: label, number: number ?? "–", blank: number == nil, symbol: symbol, labelSaysUnit: labelSaysUnit,
        typedText: number ?? "", accepts: accepts)
}

extension LiveSessionScreen {
    /// A rest-pause set in front, its bursts as planned: `live-session-styled.json`.
    static let contractStyled = LiveSessionScreen(
        status: contractStatus,
        live: contractLive(
            focus: contractFocus("lat-pulldown", name: "Lat Pulldown", style: "restPause", conditioning: nil, conditioningDone: nil),
            logger: contractLoggerView(
                controls: "strength", kind: "rated", styled: true,
                parts: PartsView(
                    style: "restPause",
                    parts: [PartView(reps: 4, amount: nil, guess: false), PartView(reps: 3, amount: nil, guess: false)],
                    canAddBurst: true, canRemoveBurst: true, empty: nil), conditioning: nil, heat: nil),
            glance: contractGlance("Lat Pulldown", style: "restPause")),
        ended: nil, edit: nil)

    /// The sauna, with the thermometer read and the timer running: `live-session-heat.json`.
    static let contractHeat = LiveSessionScreen(
        status: contractStatus,
        live: contractLive(
            focus: contractFocus("sauna", name: "Sauna", style: nil, conditioning: nil, conditioningDone: nil),
            logger: contractLoggerView(
                controls: "heat", kind: "rated", styled: false, parts: nil, conditioning: nil,
                heat: HeatView(
                    shown: 176, fahrenheit: true, minutes: 12,
                    explanation: HeatExplanationView(first: false, minutes: 10, shown: 175, change: "more", today: "hotter"),
                    startedMillis: 1_792_404_030_000, endsAtMillis: 1_792_404_750_000, finished: false),
                refused: [RefusedNumber(number: "temperature", part: nil)]),
            glance: contractGlance("Sauna", target: SetLineView(kind: "duration", seconds: 720, reps: 0, load: nil, parts: [], plus: false))),
        ended: nil, edit: nil)

    /// A first time on the treadmill, its clock running. (What it logged and the logger never go together in a real screen; the
    /// file holds both so each key is named.) `live-session-conditioning.json`.
    static let contractConditioning = LiveSessionScreen(
        status: contractStatus,
        live: contractLive(
            focus: contractFocus(
                "treadmill-incline-walk", name: "Treadmill Incline Walk", style: nil, conditioning: "20 minutes at a speed you can hold",
                conditioningDone: ConditioningDoneView(
                    summary: "5.5 km/h · 1.8 km · 20 min", minutes: 20, averageHeartRate: 128, canCorrect: true)),
            logger: contractLoggerView(
                controls: "conditioning", kind: "rated", styled: false, parts: nil,
                conditioning: ConditioningView(
                    summary: "20 minutes at a speed you can hold", minutes: 20, stage: "running",
                    fields: [
                        contractField("intensity", "Speed", nil, "km/h", accepts: "Between 2 and 25 km/h."),
                        contractField("amount", "Distance", nil, "km", accepts: "Between 0.1 and 42 km."),
                        contractField("setting", "Incline", "5", "%", accepts: "Between 0 and 30%."),
                        contractField("minutes", "Time", "20", "min", accepts: "Between 1 and 1440 min."),
                    ], needsNumbers: true, noteForTheEnd: "Note your speed and distance at the end: next time builds on them.", missingNumbers: nil,
                    offersKeepGoing: false), heat: nil),
            glance: contractGlance("Treadmill Incline Walk", words: "20 minutes at a speed you can hold", short: "20 min")),
        ended: nil, edit: nil)

    /// A first time on the stair climber after Done, its floors still to fill in: `live-session-cardio.json`.
    static let contractCardio = LiveSessionScreen(
        status: contractStatus,
        live: contractLive(
            focus: contractFocus(
                "stairmaster-zone-2", name: "Stair Climber", style: nil, conditioning: "15 minutes at a level you can hold", conditioningDone: nil),
            logger: contractLoggerView(
                controls: "conditioning", kind: "rated", styled: false, parts: nil,
                conditioning: ConditioningView(
                    summary: "15 minutes at a level you can hold", minutes: 15, stage: "confirming",
                    fields: [
                        contractField("intensity", "Level", "8", nil, labelSaysUnit: true, accepts: "Between 1 and 20."),
                        contractField("amount", "Floors", nil, "floors", labelSaysUnit: true, accepts: "Between 10 and 500 floors."),
                        contractField("minutes", "Time", "14", "min", accepts: "Between 1 and 1440 min."),
                    ], needsNumbers: true, noteForTheEnd: nil, missingNumbers: "Fill in the floors: next time builds on them.",
                    offersKeepGoing: true), heat: nil, refused: [RefusedNumber(number: "amount", part: nil)]),
            glance: contractGlance("Stair Climber", words: "15 minutes at a level you can hold", short: "15 min")),
        ended: nil, edit: nil)

    /// A drop set being corrected, over the session: `live-session-edit.json`.
    static let contractEdit = LiveSessionScreen(
        status: contractStatus, live: LiveSessionScreen.contractLogger.live, ended: nil,
        edit: EditView(
            itemID: contractItemID, setID: "E0B30784-3DFE-4BA4-A1FE-7F98C79AC6A9", name: "Seated Leg Curl", load: contractLoad,
            loadTitle: "weight", reps: 12, rating: "orange", kind: "rated",
            parts: PartsView(
                style: "dropSet",
                parts: [
                    PartView(reps: 8, amount: 35, load: LoadView(kind: .external, amount: 35, unit: "kg"), guess: false),
                    PartView(reps: 7, amount: 25, load: LoadView(kind: .external, amount: 25, unit: "kg"), guess: true),
                ],
                canAddBurst: false, canRemoveBurst: false, empty: nil), cardio: nil,
            refused: [RefusedNumber(number: "reps", part: nil), RefusedNumber(number: "load", part: 1)], refusedNews: 2))
}

extension MobilityTestDraft {
    /// The deep squat hold started at the contract's clock, and stopped after `seconds` when there are any.
    fileprivate static func contractHold(seconds: Int? = nil, painful: Bool = false) -> MobilityTestDraft {
        let start = Date(timeIntervalSince1970: 1_792_404_030)
        var draft = MobilityTestDraft(.deepSquatHold)
        draft.clock.start(now: start)
        if let seconds { draft.clock.stop(now: start.addingTimeInterval(TimeInterval(seconds))) }
        draft.painful = painful
        return draft
    }

    /// The toe touch, which has the most ratings, with one picked.
    fileprivate static var contractRated: MobilityTestDraft {
        var draft = MobilityTestDraft(.toeTouch)
        draft.rating = 1
        return draft
    }
}

extension MobilityTestView {
    /// One test each way: rated, a hold that runs and has hurt before there's anything to save, and one that has stopped:
    /// `mobility-tests.json`.
    static let contractTests = [
        MobilityTestView(.contractRated), MobilityTestView(.contractHold(painful: true)), MobilityTestView(.contractHold(seconds: 35)),
    ]
}

extension LiveSessionScreen {
    /// The session's mobility test in front, rated and with an earlier result that counts: `live-session-test.json`.
    static let contractTest: LiveSessionScreen = {
        let test = MobilityTest.toeTouch
        var focus = contractFocus(test.exerciseID, name: test.label, style: nil, conditioning: nil, conditioningDone: nil)
        focus.block = "Mobility"
        focus.instructions = test.instructions
        // A test has no still, as a drill has no instructions: the file holds both so each key is named.
        focus.howTo = "wall-slides-2"
        var logger = contractLoggerView(controls: "test", kind: "rated", styled: false, parts: nil, conditioning: nil, heat: nil)
        logger.test = MobilityTestView(.contractRated)
        logger.testBest = "Ankles"
        let glance = contractGlance(test.label, words: nil, short: nil)
        return LiveSessionScreen(status: contractStatus, live: contractLive(focus: focus, logger: logger, glance: glance), ended: nil, edit: nil)
    }()

    /// A finished cardio piece being corrected, its floors refused: `live-session-edit-cardio.json`.
    static let contractEditCardio = LiveSessionScreen(
        status: contractStatus, live: LiveSessionScreen.contractDone.live, ended: nil,
        edit: EditView(
            itemID: contractItemID, setID: contractSetID, name: "Stair Climber", load: nil, loadTitle: nil, reps: 1, rating: "orange",
            kind: "rated", parts: nil,
            cardio: [
                contractField("intensity", "Level", "8", nil, labelSaysUnit: true, accepts: "Between 1 and 20."),
                contractField("amount", "Floors", "120", "floors", labelSaysUnit: true, accepts: "Between 10 and 500 floors."),
                contractField("minutes", "Time", "14", "min", accepts: "Between 1 and 1440 min."),
            ], refused: [RefusedNumber(number: "amount", part: nil)], refusedNews: 1))
}

extension SwapRequest {
    /// A search for a row: `swap-request.json`.
    static let contractSearch = SwapRequest(itemID: contractItemID, query: "row")
}

extension SwapScreen {
    /// Two swaps, each with why it fits: `swap-screen.json`.
    static let contractTwo = SwapScreen(options: [
        SwapOption(exerciseID: "cable-row", name: "Cable Row", reason: "Same movement · Cables"),
        SwapOption(exerciseID: "seal-row", name: "Seal Row", reason: "Same muscles · Plate-loaded machines · Less tiring"),
    ])
}

extension SourcesView {
    /// A page's topic with two studies, one with no year, and another the rest of the list has: `sources.json`.
    static let contractTwo = SourcesView(
        topics: [
            SourceTopicView(
                title: "Strength score", summary: "Your lifts beside other people's.",
                citations: [
                    CitationView(
                        title: "Strength by age and weight", authors: "Hansen et al.", published: "J Strength, 2018",
                        url: "https://example.org/strength"),
                    CitationView(title: "Standards", authors: "A lifting body", published: "example.org", url: "https://example.org/standards"),
                ])
        ],
        others: [
            SourceTopicView(
                title: "Sauna", summary: "Longer as you get used to it.",
                citations: [
                    CitationView(title: "Heat and health", authors: "Berg", published: "Heat Rev, 2020", url: "https://example.org/heat")
                ])
        ])
}

extension DebugSession {
    /// A launch with everything asked: `debug-session.json`.
    static let contractAll = DebugSession(
        seedSampleData: true, outOfStep: true, strengthBlock: true, forgotClass: true, askRecovery: true, startSession: true,
        sessionAt: "rest-pause", gymSauna: true, macro: "cut", sharedProfile: true)
}

extension TodayRequest {
    /// A request with every optional present, which no real one has: `today-request.json`.
    static let contractAll = TodayRequest(
        action: "class", rooms: ["sauna"], week: "2026-12-07", sessionID: "A09E7345-4F85-4730-A1D8-07CC4DE03565", effort: "aboutRight",
        recovered: "mostly", recurringID: "7C9E6679-7425-40DE-944B-E07FC1F90AE7", day: "2026-12-10", went: true, actionID: "deload-early")
}

extension PlanHeatView {
    fileprivate static let contractSauna = PlanHeatView(exerciseID: "sauna", name: "Sauna", minutes: 10)
}

extension PlanScreen {
    fileprivate static let contractBlock = "8F4C2A17-5B9E-4D36-9C81-2A7E6F0B3D54"
    fileprivate static let contractDays = ["3E1B7D90-64AF-4C28-B5D3-7F9A0C8E2B16", "A6D50C3F-9E72-4B81-8F14-D03B5E7C9A28"]

    /// A training block with the next one waiting, both out of step with the schedule: `plan-screen.json`. A block sure of itself has no
    /// `confidence`, so this one has more than most.
    static let contractFull = PlanScreen(
        block: PlanBlockView(
            id: contractBlock, start: "2026-11-30", end: "2027-01-03", split: "Upper / lower", phase: "Maintenance", kind: "Training block",
            week: 3, weeks: 5, deloadReason: "Your vacation lands near the planned deload, so it becomes the deload.",
            bars: [
                WeekBarView(number: 1, deload: false, height: 0.64, state: "done", current: false, done: true, away: false),
                WeekBarView(number: 2, deload: false, height: 0.76, state: "done", current: false, done: true, away: false),
                WeekBarView(number: 3, deload: false, height: 0.88, state: "now", current: true, done: false, away: false),
                WeekBarView(number: 4, deload: false, height: 1, state: "heaviest", current: false, done: false, away: false),
                WeekBarView(number: 5, deload: true, height: 0.46, state: "away", current: false, done: false, away: true),
            ],
            days: [
                PlanDayCard(
                    dayID: contractDays[0], name: "Upper A", minutes: 57, mobilityMinutes: 8, next: true,
                    lifts: [
                        PlanLiftView(name: "Barbell Bench Press", sets: 3, reps: "3–6", line: "Then 2 fast sets of 3"),
                        PlanLiftView(name: "Barbell Row", sets: 3, reps: "5–8", line: nil),
                    ], extras: [PlanExtraView(label: "Conditioning", minutes: 25)], heat: .contractSauna),
                PlanDayCard(
                    dayID: contractDays[1], name: "Lower A", minutes: 59, mobilityMinutes: nil, next: false,
                    lifts: [PlanLiftView(name: "Barbell Back Squat", sets: 3, reps: "3–6", line: nil)], extras: [], heat: nil),
            ], nextDayID: contractDays[0], minutes: 60, headline: "Conditioning first: your engine lags your lifts.",
            reasons: ["Upper / lower, 4 days a week, about 60 minutes each."], confidence: "Built on three weeks of sessions, so expect changes."),
        canStartAssessment: false,
        prompt: NextBlockPromptView(kind: "waiting", start: "2027-01-04", headline: "Your chest gets the extra sets."),
        replan: ReplanPromptView(waiting: true, fromToday: false, reasons: ["Planned for 4 days a week; you now train 5."]),
        options: PlanOptionsView(planNextBlock: false, replan: "waiting", autoPrioritise: true, focus: ["Shoulders", "Chest"]),
        priorities: [
            PriorityView(label: "Conditioning", reason: "Your engine lags your lifts.", less: false, score: 38),
            PriorityView(label: "Chest", reason: "it leads the rest.", less: true, score: nil),
        ],
        week: PlanWeekView(
            done: 1, planned: 4,
            rows: [
                PlanSessionRow(
                    day: "2026-12-14", title: "Lower B", minutes: 62, state: "done", dayID: nil, sessionID: "A09E7345-4F85-4730-A1D8-07CC4DE03565"),
                PlanSessionRow(day: "2026-12-16", title: "Upper A", minutes: 57, state: "today", dayID: contractDays[0], sessionID: nil),
                PlanSessionRow(day: "2026-12-18", title: "Lower A", minutes: 59, state: "planned", dayID: contractDays[1], sessionID: nil),
            ]),
        life: [
            PlanLifeRow(periodID: "2C8B4F63-1D7E-4A9F-8B32-6E4D9C8A7F21", kind: "vacation", start: "2026-12-28", end: "2027-01-03")
        ])

    /// Between setup and a block, with a knee that hurts: `plan-screen-empty.json`.
    static let contractEmpty = PlanScreen(
        block: nil, canStartAssessment: true, prompt: nil, replan: nil,
        options: PlanOptionsView(planNextBlock: false, replan: nil, autoPrioritise: true, focus: []), priorities: nil, week: nil,
        life: [PlanLifeRow(periodID: "2C8B4F63-1D7E-4A9F-8B32-6E4D9C8A7F21", kind: "injury", start: "2026-12-10", end: nil)])
}

extension PlanDayScreen {
    /// The next day of `PlanScreen.contractFull`'s block, with a slot of each kind: `plan-day-screen.json`.
    static let contractFull: PlanDayScreen = {
        func drill(_ slotID: String, _ exerciseID: String, _ name: String, _ amount: SlotAmountView?) -> PlanSlotView {
            PlanSlotView(
                slotID: slotID, exerciseID: exerciseID, name: name, swaps: false, weekSets: nil, restSeconds: nil, safety: nil, line: nil,
                reason: nil, filler: nil, amount: amount)
        }
        let bench = PlanSlotView(
            slotID: "5C9D2E71-0A8B-4F63-B7E4-1D6A3C5F8092", exerciseID: "barbell-bench-press", name: "Barbell Bench Press", swaps: true,
            weekSets: [3, 3, 4, 4, 2], restSeconds: 120, safety: "fail with setup", line: "Then 2 fast sets of 3", reason: "Your chest lags.",
            filler: "Couch Stretch", amount: SlotAmountView(text: nil, low: 2, high: 4, reps: "3–6", seconds: nil))
        let raise = PlanSlotView(
            slotID: "E72F4B08-3C6D-4A95-8E1B-9F0D7A2C5B34", exerciseID: "db-lateral-raise", name: "Dumbbell Lateral Raise", swaps: true,
            weekSets: nil, restSeconds: 75, safety: "safe to fail", line: nil, reason: nil, filler: nil,
            amount: SlotAmountView(text: nil, low: 3, high: 3, reps: "12–20", seconds: nil))
        return PlanDayScreen(
            day: PlanDayView(
                mesocycleID: PlanScreen.contractBlock, dayID: PlanScreen.contractDays[0], name: "Upper A", minutes: 57, mobilityMinutes: 8,
                liftCount: 2,
                blocks: [
                    PlanDayBlock(label: "Main lifts", minutes: 24, optional: false, slots: [bench]),
                    PlanDayBlock(label: "Accessories", minutes: 8, optional: false, slots: [raise]),
                    PlanDayBlock(
                        label: "Conditioning", minutes: 25, optional: false,
                        slots: [
                            drill(
                                "0D6B8A3E-7F51-4C29-A4E6-C85D1B9F2073", "bike-zone-2", "Bike",
                                SlotAmountView(text: "25 min in zone 2", low: nil, high: nil, reps: nil, seconds: nil))
                        ]),
                    PlanDayBlock(
                        label: "Mobility", minutes: 8, optional: true,
                        slots: [
                            drill(
                                "B31C7F92-4E8A-4D05-96B7-2F5E0A6D8C41", "couch-stretch", "Couch Stretch",
                                SlotAmountView(text: nil, low: nil, high: nil, reps: nil, seconds: 45)),
                            drill("6F0E9D24-B5A7-4183-8C3D-7A1B4E6F9250", "toe-touch-test", "Toe Touch", nil),
                        ]),
                ], heat: .contractSauna, recoveryLabel: "Recovery", overflow: ["Easy cardio, 20 min"]))
    }()
}

extension ProgramSwapRequest {
    /// The bench press of `PlanDayScreen.contractFull`: `program-swap-request.json`.
    static let contractLift = ProgramSwapRequest(
        mesocycleID: PlanScreen.contractBlock, dayID: PlanScreen.contractDays[0], slotID: "5C9D2E71-0A8B-4F63-B7E4-1D6A3C5F8092")
}

extension ProgramSwapScreen {
    /// `program-swap-screen.json`.
    static let contractTwo = ProgramSwapScreen(
        current: "Barbell Bench Press",
        options: [
            SwapOption(exerciseID: "db-bench-press", name: "Dumbbell Bench Press", reason: "Same muscles, easier on the shoulders"),
            SwapOption(exerciseID: "machine-chest-press", name: "Machine Chest Press", reason: nil),
        ])
}

extension NextBlockRequest {
    /// A request with both optionals present, which no real one has: `next-block-request.json`.
    static let contractAll = NextBlockRequest(
        action: "start", replan: true, phase: "cutting", previewID: "7E1F4A93-2C5B-4D80-9E37-3B8C5E7A0214")
}

extension NextBlockScreen {
    fileprivate static let contractStatus = AppStatus(onboarded: true, revision: 7, summary: nil, today: "2026-12-16")

    /// `next-block-question.json`.
    static let contractQuestion = NextBlockScreen(
        kind: "question",
        phases: [("cutting", "Cutting"), ("maintaining", "Maintaining"), ("bulking", "Bulking"), ("notSure", "Not sure")]
            .map { ChoiceOption(id: $0.0, label: $0.1, detail: nil) }, reason: nil, replan: nil, plan: nil, status: contractStatus, done: false)

    /// A plan that has just been saved, with both a reason and a replan, which no real one has: `next-block-plan.json`.
    static let contractPlan = NextBlockScreen(
        kind: "plan", phases: [], reason: "Planned for cutting, as you said.",
        replan: ReplanEffectView(title: "thisBlock", effect: "cutShort", start: "2026-12-17", startsToday: false),
        plan: NextBlockPlanView(
            previewID: "7E1F4A93-2C5B-4D80-9E37-3B8C5E7A0214", split: "Upper / lower", loadingWeeks: 5, minutes: 60,
            headline: "Four days, upper and lower.", reasons: ["Four days fit an upper and lower split.", "Your pull lags, so it gets more."],
            confidence: "Based on three weeks of sessions.",
            days: [
                NextBlockDayView(name: "Upper A", minutes: 57, mobilityMinutes: 8, lifts: ["Barbell Bench Press", "Cable Row"]),
                NextBlockDayView(name: "Lower A", minutes: 60, mobilityMinutes: nil, lifts: ["Back Squat"]),
            ]), status: contractStatus, done: true)

    /// `next-block-nothing.json`.
    static let contractNothing = NextBlockScreen(
        kind: "nothing", phases: [], reason: nil, replan: nil, plan: nil, status: contractStatus, done: false)
}

extension PlanAnswer {
    /// An answer with every optional present, which no real one has: `plan-answer.json`.
    static let contractAll = PlanAnswer(
        action: "swap", mesocycleID: PlanScreen.contractBlock, dayID: PlanScreen.contractDays[0],
        slotID: "5C9D2E71-0A8B-4F63-B7E4-1D6A3C5F8092", exerciseID: "db-bench-press", periodID: "2C8B4F63-1D7E-4A9F-8B32-6E4D9C8A7F21", on: true)
}

extension LiveBarScreen {
    /// `live-bar.json`.
    static let contractResting = LiveBarScreen(live: LiveBarView(restEndsAtMillis: 1_797_418_890_000, next: "Barbell Bench Press"))
}

extension ExerciseScreen {
    private typealias Pages = LiftCoreSuites.ExerciseScreenTests

    // Each page is one the app gives, of records like a person's: a page made up here could say what no exercise's can, and Kotlin's
    // screens are drawn from these.

    /// A main lift with a history: `exercise-screen.json`.
    static func contractLift() throws -> ExerciseScreen { try Pages.page(try Pages.benching(), "barbell-bench-press") }

    /// A drill with its steps, never done, before setup: `exercise-screen-drill.json`.
    static func contractDrill() throws -> ExerciseScreen { try Pages.page(try LiftApp(path: "", inMemory: true), "couch-stretch") }

    /// A timed lift set aside, which one injury rules out, with everything there is to do instead, and another allows:
    /// `exercise-screen-injured.json`.
    static func contractInjured() throws -> ExerciseScreen {
        func injury(_ id: String, _ joint: Joint, _ side: BodySide, _ severity: InjurySeverity, from start: Int) throws -> LifeModeRecord {
            LifeModeRecord(
                LifeModePeriod(
                    id: try #require(UUID(uuidString: id)), kind: .injury(Injury(parts: [InjuredPart(joint, side: side)], severity: severity)),
                    start: Pages.Today.december(start), createdBy: .liftTrack, updatedAt: Pages.Today.noonDate))
        }
        let app = try Pages.Today.setUp {
            try $0.save([try Pages.session("plank", 14, seconds: 60)])
            try $0.save([
                try injury("2C8B4F63-1D7E-4A9F-8B32-6E4D9C8A7F21", .lowerBack, .both, .severe, from: 14),
                try injury("7C9E6679-7425-40DE-944B-E07FC1F90AE7", .shoulder, .left, .mild, from: 15),
            ])
        }
        _ = try LiftCoreSuites.PlanAnswersTests.answer(app, "setAside") { $0.exerciseID = "plank" }
        return try Pages.page(app, "plank")
    }
}

extension ProgressScreen {
    private typealias Pages = LiftCoreSuites.ProgressScreenTests

    // As an exercise's page's: each is one the app gives, of records like a person's.

    /// The sample lifter's, three weeks in, over the year: `progress-screen.json`.
    static func contractYear() throws -> ProgressScreen { try Pages.progress(try LiftCoreSuites.PlanScreenTests.seeded(), "year") }

    /// Someone with one lift scored and nothing to measure a change from: `progress-screen-new.json`. The weakest lift named as what gets to
    /// the next level fastest is put in: with one to name, the engine has a reason to give in its place.
    static func contractNew() throws -> ProgressScreen {
        var screen = try Pages.progress(try LiftCoreSuites.ExerciseScreenTests.benching())
        screen.strength?.next?.weakest = "Overhead press"
        return screen
    }
}

extension ShapeScreen {
    /// The sample lifter's: `shape-screen.json`.
    static func contractMonth() throws -> ShapeScreen {
        try LiftCoreSuites.ProgressScreenTests.shape(try LiftCoreSuites.PlanScreenTests.seeded())
    }
}

extension ScoreScreen {
    private typealias Pages = LiftCoreSuites.ProgressScreenTests

    /// Little cardio and a second row faster than the first: `score-screen-endurance.json`. How the heart settles is put in: Android has no
    /// heart rate to tell it by.
    static func contractEndurance() throws -> ScoreScreen {
        var screen = try Pages.score(try Pages.rowing(), "endurance")
        screen.endurance?.recoveryImproving = true
        screen.endurance?.vo2Max = 47.5
        screen.endurance?.restingHeartRate = 52
        return screen
    }

    /// The ankles behind, and a test that hurt: `score-screen-agility.json`.
    static func contractAgility() throws -> ScoreScreen { try Pages.score(try Pages.tested(), "agility") }

    /// The sample lifter's: `score-screen-discipline.json`.
    static func contractDiscipline() throws -> ScoreScreen { try Pages.score(try LiftCoreSuites.PlanScreenTests.seeded(), "discipline") }
}

extension LifeModeDraftView {
    /// Every kind's part at once, which no real one has.
    fileprivate static let contractAll = LifeModeDraftView(
        id: "2C8B4F63-1D7E-4A9F-8B32-6E4D9C8A7F21", kind: "injury", start: "2026-12-10", end: "2026-12-20", openEnded: false,
        crunch: CrunchView(minutes: 30, equipment: "hotelGym", food: "eatingOut", exempt: true),
        injury: InjuryDraftView(
            parts: [InjuredPartView(joint: "knee", side: "left"), InjuredPartView(joint: "lowerBack", side: "both")], severity: "moderate",
            note: "Slipped on the stairs",
            changes: [InjuryChangeView(exerciseID: "leg-press", out: false), InjuryChangeView(exerciseID: "db-curl", out: true)]),
        illness: "aboveNeck")
}

extension LifeModeRequest {
    /// A request with every optional present, which no real one has: `life-mode-request.json`.
    static let contractAll = LifeModeRequest(
        action: "save", periodID: "2C8B4F63-1D7E-4A9F-8B32-6E4D9C8A7F21", choice: "injury", draft: .contractAll, moved: "end",
        change: InjuryChangeView(exerciseID: "barbell-back-squat", out: true), query: "squat")
}

extension LifeModeScreen {
    /// An injury that has just been saved, with a choice or two of each list: `life-mode-screen.json`.
    static let contractInjury: LifeModeScreen = {
        var draft = LifeModeDraftView.contractAll
        (draft.end, draft.openEnded, draft.crunch, draft.illness) = (nil, true, nil, nil)
        return LifeModeScreen(
            draft: draft, isNew: false, title: "Injury", allowsOpenEnd: true, until: "2026-12-16", canSave: true, canEnd: true, setAside: 42,
            exercises: [
                InjuryExerciseView(
                    exerciseID: "barbell-back-squat", name: "Barbell Back Squat",
                    loads: [
                        JointLoadView(joint: "Knee", stress: "high", stressLabel: "high"),
                        JointLoadView(joint: "Lower back", stress: "moderate", stressLabel: "moderate"),
                    ], out: true),
                InjuryExerciseView(exerciseID: "db-curl", name: "Dumbbell Curl", loads: [], out: true),
                InjuryExerciseView(
                    exerciseID: "leg-press", name: "Leg Press", loads: [JointLoadView(joint: "Knee", stress: "low", stressLabel: "low")], out: false),
            ],
            minutes: [0, 15, 20], equipment: [ChoiceOption(id: "hotelGym", label: "Hotel gym", detail: nil)],
            food: [ChoiceOption(id: "eatingOut", label: "Eating out", detail: nil)],
            joints: [JointOption(id: "lowerBack", label: "Lower back", paired: false), JointOption(id: "knee", label: "Knee", paired: true)],
            sides: [ChoiceOption(id: "left", label: "Left", detail: nil), ChoiceOption(id: "both", label: "Both", detail: nil)],
            severities: [ChoiceOption(id: "moderate", label: "Moderate", detail: nil)],
            illnesses: [ChoiceOption(id: "aboveNeck", label: "Head cold", detail: "Light training is usually fine.")], done: .contractOnboarded)
    }()
}

extension ActivityDraftView {
    /// A class with sparring in it.
    fileprivate static let contractSparring = ActivityDraftView(
        id: "5D0A3E71-8C64-4B1F-9E25-3F7B6A2C1D48", type: "bjj", startMillis: 1_797_418_800_000, minutes: 75, intensity: 9, classType: "sparring",
        rounds: 3, gassed: 2, note: "No gi", declaredID: "7C9E6679-7425-40DE-944B-E07FC1F90AE7")
}

extension ActivityRequest {
    /// A request with every optional present, which no real one has: `activity-request.json`.
    static let contractAll = ActivityRequest(
        save: true, declaredID: "7C9E6679-7425-40DE-944B-E07FC1F90AE7", startMillis: 1_797_418_800_000, week: "2026-12-07", draft: .contractSparring)
}

extension ActivityScreen {
    /// The class, just saved, with a choice or two of each list: `activity-screen.json`.
    static let contractSparring = ActivityScreen(
        draft: .contractSparring,
        activities: [ChoiceOption(id: "bjj", label: "BJJ", detail: nil), ChoiceOption(id: "running", label: "Running", detail: nil)],
        credits: ["Endurance"], effort: "allOut", martialArt: true,
        classTypes: [ChoiceOption(id: "technique", label: "Technique", detail: nil), ChoiceOption(id: "sparring", label: "Sparring", detail: nil)],
        gassedAfter: [1, 2, 3], minutes: Bounds(lower: 5, upper: 300, step: 5), intensity: Bounds(lower: 1, upper: 10, step: 1),
        rounds: Bounds(lower: 0, upper: 30, step: 1), latestStartMillis: 1_797_419_400_000, done: .contractOnboarded)
}

extension CheckInDraftView {
    /// Two of the six tests, the toe touch rated and the squat's hold as given, and a ride of 5,400.5 metres.
    fileprivate static func contractBike(_ hold: MobilityEntryView) -> CheckInDraftView {
        CheckInDraftView(
            tests: [MobilityEntryView(test: "toeTouch", rating: 1, startedMillis: nil, held: nil, painful: false), hold],
            ids: ["deepSquatHold": "0B7D2E94-6A1C-4F38-A5D0-9C4E8B73F162", "toeTouch": "E4C81F05-3B96-4D27-8A7E-51F0D6B92C3A"],
            benchmark: "bike12min", enteredFor: "bike12min", benchmarkValue: 5400.5, recordTime: true, minutes: 8, seconds: 0,
            benchmarkID: "93A6F1D8-27B4-4E5C-B0F9-6D1E7A84C250")
    }
}

extension CheckInRequest {
    /// A request with every optional present, which no real one has: `check-in-request.json`.
    static let contractAll = CheckInRequest(
        save: true, changed: "value", test: "deepSquatHold", text: "5400,5", benchmark: "bike12min",
        draft: .contractBike(MobilityEntryView(test: "deepSquatHold", rating: nil, startedMillis: 1_792_404_030_000, held: 35, painful: false)))
}

extension CheckInScreen {
    /// A hold running and the last number typed refused, and yet saved, which no real one is: `check-in-screen.json`.
    static let contractFull = CheckInScreen(
        draft: .contractBike(MobilityEntryView(test: "deepSquatHold", rating: nil, startedMillis: 1_792_404_030_000, held: nil, painful: true)),
        measured: "2026-10-15", tests: Array(MobilityTestView.contractTests.prefix(2)),
        benchmarks: [ChoiceOption(id: "bike12min", label: "12-minute bike", detail: "Ride as far as you can in 12 minutes.")],
        benchmarkMeasure: "distanceMeters", benchmarkRefused: true, refusedNews: 2, minutes: Bounds(lower: 3, upper: 29, step: 1),
        seconds: Bounds(lower: 0, upper: 59, step: 1), testsSettled: false, canSave: false, done: .contractOnboarded)
}

extension BodyScreen {
    private typealias Pages = LiftCoreSuites.BodyScreenTests

    /// Three check-ins, the left arm behind at two of them, and Physique's score kept in August: `body-screen.json`.
    static func contractFull() throws -> BodyScreen {
        func id(_ last: UInt8) -> UUID {
            UUID(uuid: (0x6C, 0x1D, 0x2E, 0x3F, 0x40, 0x51, 0x42, 0x63, 0x94, 0x75, 0x86, 0x97, 0xA8, 0xB9, 0xCA, last))
        }
        let app = try Pages.setUp(
            { _ in },
            [
                BodyMeasurements(
                    id: id(1), day: Day(year: 2026, month: 10, day: 1), weightKg: 84, neckCm: 40, shouldersCm: 112, chestCm: 100, waistCm: 98,
                    naturalWaistCm: 95, hipsCm: 96, armLeftCm: 31, armRightCm: 34),
                BodyMeasurements(
                    id: id(2), day: Day(year: 2026, month: 11, day: 12), shouldersCm: 112.5, waistCm: 97, armLeftCm: 31.2, armRightCm: 34.2),
                BodyMeasurements(
                    id: id(3), day: LiftCoreSuites.TodayScreenTests.december(13), weightKg: 82.5, bodyFatPercent: 22.5, shouldersCm: 113,
                    waistCm: 95.5,
                    armLeftCm: 31.5, armRightCm: 34.5, thighLeftCm: 58),
            ])
        let august = Day(year: 2026, month: 8, day: 20)
        try app.save([ScoreDayRecord(day: august, scores: [.physique: 20], updatedAt: Pages.date(Pages.now))])
        return try Pages.body(app)
    }
}

extension MeasurementDraftView {
    fileprivate static let contractArm = MeasurementDraftView(
        id: "3D816C0E-529B-4A77-9E10-642F8AB3C5D1", day: "2026-12-10", values: ["armCm": 36.5, "waistCm": 85.55, "weightKg": 80.25],
        opened: MeasurementOpenedView(day: "2026-12-09", values: ["armCm": 36.5, "waistCm": 86]))
}

extension MeasurementRequest {
    /// A request with every optional present, which no real one has: `measurement-request.json`.
    static let contractAll = MeasurementRequest(
        save: true, id: "3D816C0E-529B-4A77-9E10-642F8AB3C5D1", changed: "waistCm", text: "85,5", draft: .contractArm)
}

extension MeasurementScreen {
    /// A few of its fields, one of them refused, and yet saved, which no real one is: `measurement-screen.json`.
    static let contractFull = MeasurementScreen(
        draft: .contractArm, isNew: false,
        fields: [
            MeasurementFieldView(field: "neckCm", value: nil, refused: false), MeasurementFieldView(field: "waistCm", value: 85.6, refused: true),
            MeasurementFieldView(field: "armCm", value: 36.5, refused: false), MeasurementFieldView(field: "weightKg", value: 80.3, refused: false),
        ],
        refusedNews: 2, lengthUnit: "cm", weightUnit: "kg", latestDay: "2026-12-16", weightFromHealth: true, canSave: true,
        done: .contractOnboarded)
}

extension SettingsScreen {
    private typealias Pages = LiftCoreSuites.SettingsScreenTests

    /// Someone with a class outside the gym, two areas to bring up and no supersets, whom Stadig Macro has on a cut since they answered the
    /// question themselves: `settings-screen.json`.
    static func contractFull() throws -> SettingsScreen {
        let app = try Pages.Today.setUp(LiftCoreSuites.ProfileEditTests.answers)
        for area in ["chest", "shoulders"] { try Pages.set(app, "focus", on: true, area) }
        try Pages.set(app, "supersets", on: false)
        try Pages.set(app, "phase", "maintaining")
        try LiftCoreSuites.TodayAnswersTests.debug(app) { $0.macro = "cut" }
        return try Pages.settings(app)
    }

    /// Before setup, with nobody to be about: `settings-screen-empty.json`.
    static func contractEmpty() throws -> SettingsScreen { try Pages.settings(try LiftApp(path: "", inMemory: true)) }
}

extension ProfileEditRequest {
    private typealias Pages = LiftCoreSuites.ProfileEditTests

    /// A save with every optional present: `profile-edit-request.json`.
    static func contractAll() throws -> ProfileEditRequest {
        let page = try ProfileEditScreen.contractFull()
        return ProfileEditRequest(save: true, original: page.original, draft: page.draft, typing: page.typing)
    }
}

extension ProfileEditScreen {
    private typealias Pages = LiftCoreSuites.ProfileEditTests

    /// A day more and a height nobody has, and yet saved, which no real one is with something still to save: `profile-edit-screen.json`.
    static func contractFull() throws -> ProfileEditScreen {
        let app = try Pages.Today.setUp(Pages.answers)
        var page = try Pages.edit(app, Pages.open(app)) { page in
            page.draft.daysPerWeek = 5
            page.typing = ProfileTyping(birthYear: "19", height: "18", heightUnit: "cm")
        }
        page.activities.newActivity.id = "2C8B4F63-1D7E-4A9F-8B32-6E4D9C8A7F21"
        page.done = .contractOnboarded
        return page
    }
}

extension GymEditRequest {
    /// A tap with every optional present, which no real one has: `gym-edit-request.json`.
    static func contractAll() throws -> GymEditRequest {
        let page = try GymEditScreen.contractFull()
        return GymEditRequest(
            save: true, original: page.original, draft: page.draft, tap: GymTap(what: "equipment", id: "smith", on: false, up: true))
    }
}

extension GymEditScreen {
    private typealias Pages = LiftCoreSuites.GymEditTests

    /// A gym with a leg press in twenties and a sauna just put in, and yet saved, which no real one is with something still to save:
    /// `gym-edit-screen.json`.
    static func contractFull() throws -> GymEditScreen {
        let app = try Pages.Today.setUp()
        try Pages.elsewhere(app) { $0.exerciseSteps = ["leg-press": 20] }
        var page = try Pages.tap(app, Pages.open(app), "recovery", "sauna", on: true)
        page.done = .contractOnboarded
        return page
    }
}

extension HistoryScreen {
    private typealias Pages = LiftCoreSuites.HistoryScreenTests

    /// December's three, and one in November that's still to be asked for: `history-screen.json`.
    static func contractMore() throws -> HistoryScreen {
        try Pages.history(try Pages.contractApp(), 3)
    }
}

extension SessionDetailScreen {
    private typealias Pages = LiftCoreSuites.HistoryScreenTests

    /// One with everything there can be in it: `session-detail.json`.
    static func contractFull() throws -> SessionDetailScreen {
        try Pages.detail(try Pages.contractApp(), Pages.contractSession)
    }
}

extension RecordRequest {
    /// `record-request.json`.
    static let contractDelete = RecordRequest(action: "delete", kind: "session", id: LiftCoreSuites.HistoryScreenTests.contractSession.uuidString)
}

extension SummaryScreen {
    /// A session with every optional present: `summary-screen.json`.
    static let contractFull = SummaryScreen(
        id: "A09E7345-4F85-4730-A1D8-07CC4DE03565", title: "Upper A", day: "2026-10-19", minutes: 50, underPlan: -1, sets: 8,
        plannedSets: 9, exercises: 3, everySet: true, lifted: LiftedView(amount: 1.105, unit: "t", digits: 1), liftedChange: 12, disciplineRate: 0.9,
        moved: [
            MovedView(name: "Bench press", before: 80, after: 82.5, bestAmount: 82.5, bestReps: 5),
            MovedView(name: "Row", before: 60, after: 62.5, bestAmount: nil, bestReps: nil),
        ],
        strength: StrengthMoveView(
            before: 41, after: 43, gain: 2, level: "Novice", points: 43, nextLevel: "Intermediate", lowerName: "Squat", lowerScore: 38,
            upperName: "Bench press", upperScore: 47, fromFraction: 0.41, toFraction: 0.43),
        lessons: [
            LessonView(kind: "found", tone: "good", title: "Bench press: working weight found", detail: "45 kg for 2"),
            LessonView(kind: "rest", tone: "accent", title: "Rest ran short and you were ready", detail: nil),
        ], unit: "kg", nextDay: "2026-10-20", nextName: "Lower A")
}
