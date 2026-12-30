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
    /// Holds Swift and Kotlin to one shape for Stadig Macro's screens, as LiftCore's ContractTests does for Stadig Lift's: the
    /// files `macro-*.json` in `Android/bridge/Contract` are what the bridge writes for the fixtures below, and `:macro:shared`'s
    /// MacroContractTest reads the same files on the JVM.
    ///
    /// They change only one way: change the types in `MacroContract.swift`, `LogContract.swift` and the other contract files, run
    /// `UPDATE_CONTRACT=1 Scripts/build.sh android-bridge-test`, read the diff, and change Kotlin's types to match (the files of
    /// the same names).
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

        @Test func theLogsRequestsMatchTheContract() throws {
            try check(MacroLogRequest.contractYesterday, against: "macro-log-request.json")
            try check(MacroAgainRequest.contractFood, against: "macro-again-request.json")
            try check(MacroFoodsRequest.contractTwo, against: "macro-foods-request.json")
        }

        @Test func todaysLogMatchesTheContract() throws {
            let day = try MacroLogDay.contractToday()
            // The Now row's three kinds of chip, open hours on both sides, and food for later.
            #expect(day.items.map(\.kind) == ["hours", "meal", "hours", "now", "hours", "meal", "hours"])
            #expect(day.items.flatMap(\.chips).prefix(3).map(\.kind) == ["sameAs", "meal", "food"])
            #expect(day.summary.planned != nil && day.summary.fraction != nil && day.summary.protein != nil)
            try check(day, against: "macro-log-day.json")
        }

        @Test func aPastDaysLogMatchesTheContract() throws {
            let day = try MacroLogDay.contractYesterday()
            #expect(day.catchUpAll != nil && day.items.flatMap(\.usual).count == 2 && day.dayState != nil)
            try check(day, against: "macro-log-day-past.json")
        }

        @Test func theReceiptsMatchTheContract() throws {
            try check(MacroReceipt.contractEveryField, against: "macro-receipt.json")
            let all = try keys("macro-receipt.json")
            #expect(all.count == Mirror(reflecting: MacroReceipt.contractEveryField).children.count, "every field is in the file")
            try check(MacroReceipt.contractDeleted, against: "macro-receipt-deleted.json")
            #expect(try keys("macro-receipt-deleted.json")["toDay"] == nil, "left out, not null")
            try check(MacroReceipt.contractWater, against: "macro-receipt-water.json")
            try check(MacroReceipt.contractFast, against: "macro-receipt-fast.json")
        }

        @Test func todaysRestMatchesTheContract() throws {
            try check(MacroTodayMoreRequest.contractPutAway, against: "macro-today-more-request.json")
            try check(MacroFitsRequest.contractRow, against: "macro-fits-request.json")
            try check(MacroDayStateRequest.contractPartial, against: "macro-day-state-request.json")
            let more = MacroTodayMore.contractEveryField
            try check(more, against: "macro-today-more.json")
            try check(MacroTodayMore.contractOverLimit, against: "macro-today-more-over-limit.json")
            // A row has what its kind has, so they name every field between them.
            let rows = try ["macro-today-more.json", "macro-today-more-over-limit.json"].flatMap {
                try #require(try keys($0)["upNext"] as? [[String: Any]])
            }
            #expect(Set(rows.flatMap(\.keys)) == Set(Mirror(reflecting: more.upNext[0]).children.compactMap(\.label)))
            for child in [more.weight as Any, more.dayState as Any].flatMap({ Mirror(reflecting: $0).children }).flatMap({
                Mirror(reflecting: $0.value).children
            }) {
                #expect(!"\(child.value)".hasPrefix("nil"), "\(child.label ?? "")")
            }
            // Away, on a day with nothing in it.
            let nothing = MacroTodayMore(revision: 1, upNext: [], shape: MacroShapeRow(axes: [], known: []))
            #expect(BridgeJSON.string(nothing) == #"{"revision":1,"shape":{"axes":[],"known":[]},"upNext":[]}"#)
            // What changes the plan goes by the change's own name.
            let changes = MacroUpNextAction.allCases.map(\.rawValue).filter { MacroPlanChangeKind(rawValue: $0) != nil }
            #expect(changes == ["keepCutting", "changeGoal", "notNow", "gotIt"])
        }

        @Test func theWeighInMatchesTheContract() throws {
            try check(MacroWeighInRequest.contractStep, against: "macro-weigh-in-request.json")
            try check(MacroWeighInScreen.contractEveryField, against: "macro-weigh-in-screen.json")
            try check(MacroWeighInSave.contractEveryField, against: "macro-weigh-in-save.json")
            for name in ["request", "screen", "save"] {
                let fixture: Any =
                    switch name {
                    case "request": MacroWeighInRequest.contractStep
                    case "screen": MacroWeighInScreen.contractEveryField
                    default: MacroWeighInSave.contractEveryField
                    }
                #expect(try keys("macro-weigh-in-\(name).json").count == Mirror(reflecting: fixture).children.count, "every field of \(name)")
            }
        }

        @Test func theComposersRequestsMatchTheContract() throws {
            try check(MacroComposerRequest.contractTypedOn, against: "macro-composer-request.json")
            try check(MacroComposerLog.contractEveryField, against: "macro-composer-log.json")
            let all = try keys("macro-composer-log.json")
            #expect(all.count == Mirror(reflecting: MacroComposerLog.contractEveryField).children.count, "every field is in the file")
        }

        @Test func whatsTypedMatchesTheContract() throws {
            let typed = MacroComposerScreen.contractTyped
            try check(typed, against: "macro-composer.json")
            // Every field of each type has a value somewhere in it, so the file names them all.
            let types: [Any] = [typed, typed.matches[0], typed.earlier[0], typed.tiles[0], typed.header]
            for child in types.flatMap({ Mirror(reflecting: $0).children }) { #expect(!"\(child.value)".hasPrefix("nil"), "\(child.label ?? "")") }
            try check(MacroComposerLogged.contractEveryField, against: "macro-composer-logged.json")
        }

        @Test func anEmptyFieldMatchesTheContract() throws {
            let screen = try MacroComposerScreen.contractEmpty()
            #expect(screen.tiles.count == 2 && screen.goesWith == nil && screen.header.after == nil)
            try check(screen, against: "macro-composer-empty.json")
        }

        @Test func anAmountsRequestsMatchTheContract() throws {
            try check(MacroAmountRequest.contractFraction, against: "macro-amount-request.json")
            try check(MacroAmountSave.contractAdd, against: "macro-amount-save.json")
            try check(MacroAmountKeyKind.allCases.map(\.rawValue), against: "macro-amount-keys.json")
        }

        @Test func anAmountMatchesTheContract() throws {
            let cups = MacroAmountScreen.contractCups
            try check(cups, against: "macro-amount-screen.json")
            let times = try MacroAmountScreen.contractTimes()
            try check(times, against: "macro-amount-screen-times.json")
            // It's counted in a unit or in times what was logged, so the two files together name every field.
            let amounts = try [#require(cups.amount), #require(times.amount)]
            let named = try ["macro-amount-screen.json", "macro-amount-screen-times.json"].flatMap {
                try #require(keys($0)["amount"] as? [String: Any]).keys
            }
            #expect(Set(named) == Set(Mirror(reflecting: amounts[0]).children.compactMap(\.label)))
            #expect(amounts[1].times != nil && amounts[1].ruler == nil && amounts[1].units.isEmpty)
        }

        @Test func aFoodsNumbersAndItsStarMatchTheContract() throws {
            try check(MacroFoodEditorRequest.contractEveryField, against: "macro-food-editor-request.json")
            try check(MacroFoodEditorScreen(editor: .contractTyped), against: "macro-food-editor.json")
            try check(MacroFoodEditorScreen.contractOwn(), against: "macro-food-editor-own.json")
            try check(MacroFoodEditorScreen(), against: "macro-food-editor-gone.json")
            try check(MacroFoodSave.contractTyped, against: "macro-food-save.json")
            try check(MacroFoodSaved.contractSaved, against: "macro-food-saved.json")
            try check(MacroFoodSaved.contractLate, against: "macro-food-saved-late.json")
            try check(MacroFavoriteChange(food: "usda:173944", on: true), against: "macro-favorite-change.json")
            try check(MacroFavorite(food: "usda:173944", on: true, status: .contractOnboarded), against: "macro-favorite.json")
            try check(MacroFoodSavedKind.allCases.map(\.rawValue), against: "macro-food-saved-kinds.json")
            try check(MacroFoodField.allCases.map(\.rawValue), against: "macro-food-fields.json")
        }

        @Test func backupsMatchTheContract() throws {
            let day = Day(year: 2026, month: 12, day: 14)
            let name = NutritionExport.backupName(on: day)
            let made = MacroBackupMade(path: "/cache/share/backup/\(name)", name: name, bytes: 1_048_576, records: 412)
            try check(made, against: "macro-backup-made.json")
            let status = MacroAppStatus(onboarded: true, revision: 8, analysis: 3, today: day.iso, supplements: false)
            try check(MacroRestoreAnswer(refused: nil, records: 412, status: status), against: "macro-restore-answer.json")
            try check(MacroRestoreAnswer(refused: nil, records: 412, status: nil), against: "macro-restore-unread.json")
            let refused = MacroRestoreAnswer(
                refused: SystemStoreError.backupFromOtherApp(.liftTrack).errorDescription, records: 0,
                status: MacroAppStatus(onboarded: false, revision: 0, analysis: 1, today: day.iso, supplements: false))
            try check(refused, against: "macro-restore-refused.json")
            let folder = "/cache/share/\(NutritionExport.folderName(on: day))"
            let files = ["diary.csv", "weight.csv"].map { MacroCSVFile(name: $0, path: "\(folder)/\($0)") }
            try check(MacroCSVMade(files: files), against: "macro-csv-made.json")
        }

        @Test func aQuickAddMatchesTheContract() throws {
            try check(MacroQuickAdd.contractLunch, against: "macro-quick-add.json")
            try check(MacroQuickAddSave.contractLunch, against: "macro-quick-add-save.json")
            try check(MacroQuickAddScreen.contractYesterday(), against: "macro-quick-add-screen.json")
        }

        @Test func movesAndMealsMatchTheContract() throws {
            try check(MacroPlaceRequest.contractEveryField, against: "macro-place-request.json")
            try check(MacroMealRequest.contractEveryField, against: "macro-meal-request.json")
            try check(MacroMealScreen.contractSaved, against: "macro-meal-saved.json")
            try check(MacroMealScreen.contractSoFar, against: "macro-meal-so-far.json")
            try check(MacroMealSave.contractSaved, against: "macro-meal-save.json")
            try check(MacroMealChange.contractEveryField, against: "macro-meal-change.json")
            // A meal that has gone.
            #expect(BridgeJSON.string(MacroMealScreen()) == "{}")
        }

        @Test func theLoggersRequestsMatchTheContract() throws {
            try check(MacroLoggerRequest.contractPicked, against: "macro-logger-request.json")
            try check(MacroLoggerAdd.contractEveryField, against: "macro-logger-add.json")
            try check(MacroPickedTime.contractEveryField, against: "macro-picked-time.json")
            try check(MacroLoggerTime.contractAgo, against: "macro-logger-time.json")
        }

        @Test func whatsTypedInTheLoggerMatchesTheContract() throws {
            let typed = MacroLoggerScreen.contractTyped
            try check(typed, against: "macro-logger.json")
            // Every field is in the file: the first group's and its row's, and the rest that aren't in every answer.
            let group = try #require(typed.groups.first)
            let named: [Any] = try [group, #require(group.rows.first), #require(typed.quickAdd), #require(typed.tray)]
            for child in named.flatMap({ Mirror(reflecting: $0).children }) { #expect(!"\(child.value)".hasPrefix("nil"), "\(child.label ?? "")") }
            #expect(Set(typed.groups.flatMap(\.rows).map(\.kind)) == Set(MacroLoggerRowKind.allCases.map(\.rawValue)))
        }

        @Test func theLoggersSuggestionsMatchTheContract() throws {
            let screen = try MacroLoggerScreen.contractSuggested()
            #expect(screen.groups.map(\.kind) == ["sameAs", "myMeals", "logAgain"] && screen.tray == nil)
            try check(screen, against: "macro-logger-suggested.json")
        }

        /// Plan at the five times there are: in the assessment, ready to start, in a cut's decision week on its Sunday, in a slow gain
        /// under the person's own targets with a change to it found, and ill the day after the plan is over.
        @Test func planMatchesTheContract() throws {
            let assessment = try MacroPlanScreen.contractAssessment()
            #expect(assessment.place.kind == "assessment" && assessment.recommendation?.kind == "early")
            try check(assessment, against: "macro-plan-assessment.json")

            let ready = try MacroPlanScreen.contractReady()
            #expect(ready.place.kind == "plan" && ready.recommendation?.kind == "recommended" && ready.maintenance?.basis == "data")
            try check(ready, against: "macro-plan-ready.json")

            let running = try MacroPlanScreen.contractRunning()
            #expect(running.goals != nil && running.decision != nil && running.phase?.next != nil && running.phase?.progress != nil)
            #expect(running.targets?.nextWeek?.carbs != nil && running.targets?.trend.verdict != nil && running.year?.until != nil)
            #expect(running.finishLine != nil && running.life == [])
            try check(running, against: "macro-plan-running.json")
            #expect(try keys("macro-plan-running.json")["check"] == nil, "left out, not null")

            let own = try MacroPlanScreen.contractOwn()
            #expect(own.check != nil && own.targets?.own?.since != nil && own.targets?.own?.protein != nil && own.targets?.trend.aim != nil)
            try check(own, against: "macro-plan-own.json")

            let finished = try MacroPlanScreen.contractFinished()
            #expect(finished.next != nil && finished.targets?.note != nil)
            #expect(finished.life?.map { $0.end != nil } == [false, true], "until it's better, and until a day")
            try check(finished, against: "macro-plan-finished.json")
        }

        @Test func replanAndTheListOfPhasesMatchTheContract() throws {
            try check(MacroReplanRequest.contractHeld, against: "macro-replan-request.json")
            let replan = try MacroReplanScreen.contractReplan()
            #expect(replan.offer?.goals != nil)
            try check(replan, against: "macro-replan.json")
            try check(MacroChooserRequest.contractOver, against: "macro-chooser-request.json")
            try check(try MacroChooserScreen.contract(trip: false), against: "macro-chooser.json")
            let trip = try MacroChooserScreen.contract(trip: true)
            #expect(trip.lengths.first?.trip == true)
            try check(trip, against: "macro-chooser-trip.json")
        }

        /// Starting a phase over an offer, and what it comes to. An offer started itself has no `choice` at all.
        @Test func startMatchesTheContract() throws {
            try check(MacroPlanStart.contractMiniCut, against: "macro-plan-start.json")
            let offer = MacroPlanStart(action: "a", offer: "b")
            #expect(BridgeJSON.string(offer) == #"{"action":"a","offer":"b"}"#)
            try check(MacroPlanResult.contractSaved, against: "macro-plan-result.json")
        }

        /// A button on one of Plan's cards, and an answer to the week. One taken back has no `choice` at all.
        @Test func changesAndAnswersMatchTheContract() throws {
            try check(MacroPlanChange.contractKeepPlan, against: "macro-plan-change.json")
            try check(MacroWeekAnswer.contractHunger, against: "macro-week-answer.json")
            let back = MacroWeekAnswer(action: "a", checkIn: "b", question: "hunger")
            #expect(BridgeJSON.string(back) == #"{"action":"a","checkIn":"b","question":"hunger"}"#)
        }

        /// The person's own targets: over the plan's as the calories are typed, ones that can't be saved, and setup's.
        @Test func ownTargetsMatchTheContract() throws {
            try check(MacroTargetsRequest.contractTyping, against: "macro-targets-request.json")
            let app = try HandPlan.cutting()
            #expect(try HandTargets.save(app, HandTargets.coach) == "saved")
            let opened = try HandTargets.sheet(app)
            let typed = try HandTargets.sheet(app, opened.draft, HandTargets.type("kcal", "2400"))
            #expect(typed.draft.base != nil && typed.canGoBack && typed.canStartFrom)
            try check(typed, against: "macro-targets.json")
            let refused = try HandTargets.sheet(app, opened.draft, HandTargets.type("kcal", "900"))
            #expect(refused.problem != nil && !refused.canSave)
            try check(refused, against: "macro-targets-refused.json")
            try check(try HandTargets.sheet(app, setup: .contractPerson), against: "macro-targets-setup.json")
            try check(MacroTargetsSave.contractCoach, against: "macro-targets-save.json")
            #expect(BridgeJSON.string(MacroTargetsSave(action: "a", numbers: nil)) == #"{"action":"a"}"#)
            try check(MacroOnboardingFinish.contractCoach, against: "macro-onboarding-finish.json")
            try check(MacroTargetsEditKind.allCases.map(\.rawValue), against: "macro-targets-edits.json")
            try check(TargetsDraft.Field.allCases.map(\.rawValue), against: "macro-targets-fields.json")
            try check([OwnTargets.Source.plan, .maintenance, .startingPoint].map(\.rawValue), against: "macro-targets-sources.json")
        }

        /// The finish line's sheet: the default, a person's own in inches as they're typing, and a waist nobody has.
        @Test func theFinishLineMatchesTheContract() throws {
            let app = try HandPlan.deciding()
            try check(try HandFinishLine.sheet(app), against: "macro-finish-line.json")
            #expect(try HandFinishLine.save(app, "86") == "saved")
            let refused = try HandFinishLine.sheet(app, "8")
            #expect(!refused.canSave && !refused.line.isDefault)
            try check(refused, against: "macro-finish-line-refused.json")
            try check(MacroFinishLineRequest(text: "32,75"), against: "macro-finish-line-request.json")
            try check(MacroFinishLineSave(action: contractAction, text: "32,75", unit: "in"), against: "macro-finish-line-save.json")
            #expect(BridgeJSON.string(MacroFinishLineSave(action: "a", text: nil, unit: "cm")) == #"{"action":"a","unit":"cm"}"#)
            try check(LengthUnit.allCases.map(\.symbol), against: "macro-length-units.json")
        }

        /// A new vacation and an illness that runs, as their sheets have them.
        @Test func lifeModesMatchTheContract() throws {
            let app = try HandPlan.cutting()
            var away = try HandLife.sheet(app, start: "vacation")
            #expect(away.isNew && away.canSave && !away.allowsOpenEnd)
            away.draft.id = contractAction
            try check(MacroLifeAnswer(screen: away), against: "macro-life-new.json")
            #expect(BridgeJSON.string(MacroLifeAnswer(screen: nil)) == "{}")
            let ill = LifeModePeriod(
                id: try #require(UUID(uuidString: contractAction)), kind: .illness(.systemic), start: HandPlan.day(-2), createdBy: .macroTrack,
                updatedAt: MacroAppTests.date(HandLog.now))
            try app.database.save([LifeModeRecord(ill)])
            app.records = nil
            let opened = try HandLife.sheet(app, id: contractAction)
            #expect(opened.canEndToday && opened.allowsOpenEnd && opened.draft.openEnded)
            try check(MacroLifeAnswer(screen: opened), against: "macro-life-ill.json")
            let moved = MacroLifeRequest(id: contractAction, choice: "vacation", draft: away.draft, moved: "start")
            try check(moved, against: "macro-life-request.json")
            try check(MacroLifeSave(action: contractAction, kind: "endToday", draft: away.draft), against: "macro-life-save.json")
            try check(MacroLifeSaveKind.allCases.map(\.rawValue), against: "macro-life-saves.json")
            try check(MacroLifeModes.allCases.map(\.rawValue), against: "macro-life-choices.json")
            try check(MacroLifeDate.allCases.map(\.rawValue), against: "macro-life-dates.json")
            let kinds: [LifeModeKind] = [
                .vacation, .crunch(CrunchDials()), .injury(Injury(parts: [], severity: .mild)), .illness(.systemic),
            ]
            try check(kinds.map(\.name), against: "macro-life-kinds.json")
        }

        @Test func checkInsMatchTheContract() throws {
            let page = try MacroCheckInsScreen.contractAsking()
            #expect(page.maintenance != nil && page.rows.contains { $0.own } && page.rows.contains { $0.said != nil })
            #expect(page.rows.first?.questions?.questions.contains { $0.chosen != nil } == true)
            try check(page, against: "macro-check-ins.json")
        }

        /// The names each case goes by, which Kotlin picks words and colours by: its constants are held to the same file.
        ///
        /// `OwnTargets.Source` has a third case that isn't here. `startingPoint` is where setup's own sheet of targets starts, and
        /// what's analysed never has it (`MacroAnalyst` sets the plan's or the assessment's). The line under the person's own
        /// targets is an `OwnTargetsLine`, which can't say it.
        @Test func plansNamesMatchTheContract() throws {
            func cases<Case>(from first: Case, _ next: @escaping (Case) -> Case?, _ name: (Case) -> String) -> [String] {
                sequence(first: first, next: next).map(name)
            }
            let places = cases(from: .phase(start: HandPlan.day(0), end: HandPlan.day(6)), Self.following) { MacroPlanPlace($0).kind }
            let trends = cases(from: TrendLine.none, Self.following) { MacroTrend($0, in: .kg).kind }
            let own = cases(from: .plan(kcal: 2_000, protein: 150), Self.following) { MacroOwnLine($0, since: nil).source }
            let names = [
                "places": places, "offers": PlansOnOffer.Kind.allCases.map(\.rawValue),
                "energies": cases(from: PhaseKind.Energy.deficit, Self.following, \.rawValue), "trends": trends,
                "verdicts": cases(from: PhasePace.Verdict.onPace, Self.following, \.rawValue),
                "sureness": cases(from: MaintenanceEstimate.Sureness.good, Self.following, \.rawValue),
                "bases": cases(from: MaintenanceEstimate.Basis.formula, Self.following, \.rawValue),
                "nextCheckIns": cases(from: NextCheckInFacts.When.today, Self.following, \.rawValue), "ownSources": own,
                "results": MacroPlanResultKind.allCases.map(\.rawValue), "changes": MacroPlanChangeKind.allCases.map(\.rawValue),
            ]
            try check(names, against: "macro-plan-names.json")
            #expect(names.values.allSatisfy { Set($0).count == $0.count }, "no two share a name")
        }

        /// Between the four every optional is present, so Kotlin's mirror has to name each of them.
        @Test func progressMatchesTheContract() throws {
            try check(MacroProgressRequest(range: 182), against: "macro-progress-request.json")
            try check(MacroProgressScreen.contractCut, against: "macro-progress.json")
            try check(MacroProgressScreen.contractAssessment, against: "macro-progress-assessment.json")
            try check(MacroProgressScreen.contractFirstDay, against: "macro-progress-first-day.json")
            try check(MacroProgressScreen.contractOwn, against: "macro-progress-own.json")
            func has(_ names: [String], _ card: String, _ part: String? = nil, in file: String = "macro-progress.json") throws {
                var object = try #require(try keys(file)[card] as? [String: Any], "\(card)")
                if let part { object = try #require(object[part] as? [String: Any], "\(card).\(part)") }
                for name in names { #expect(object[name] != nil, "\(card).\(part ?? "").\(name)") }
            }
            try has(["label", "n", "of"], "place")
            try has(["latest", "weekly", "verdict", "sentence", "chart"], "weight")
            try has(["target", "day", "phase"], "weight", "sentence")
            try has(["rate"], "weight", "sentence", in: "macro-progress-own.json")
            try has(["target", "targetY", "began"], "calories")
            try has(["percent", "band", "logged"], "discipline")
            try has(["ultra", "fiber"], "quality")
            try has(["mealsADay", "gap", "overnight", "window", "toBed", "proteinGrams", "proteinMeals", "advice"], "mealTiming")
        }

        /// Between the two nutrients that are off their target every optional of one is present.
        @Test func nutrientsMatchTheContract() throws {
            try check(MacroNutrientsScreen.contractAll, against: "macro-nutrients.json")
            let bands = try #require(try keys("macro-nutrients.json")["bands"] as? [[String: Any]])
            let named = bands.flatMap { $0["rows"] as? [[String: Any]] ?? [] }.reduce(into: Set<String>()) { $0.formUnion($1.keys) }
            #expect(named.isSuperset(of: ["amount", "target", "upper", "listed", "supplements"]))
        }

        @Test func theWeeksFoodMatchesTheContract() throws {
            let away = [MacroPutAway(key: "sodium", untilMillis: 1_797_500_000_000)]
            try check(MacroWeekFoodRequest(hidden: away, search: true), against: "macro-week-food-request.json")
            try check(MacroWeekFood.contractShort, against: "macro-week-food.json")
            try check(MacroWeekFood.contractFinding, against: "macro-week-food-finding.json")
            try check(MacroWeekFood.contractSwap, against: "macro-week-food-swap.json")
            let fix = try #require(try keys("macro-week-food.json")["fix"] as? [String: Any])
            #expect(["nutrient", "food", "says"].allSatisfy { fix[$0] != nil } && (fix["food"] as? [String: Any])?["adds"] != nil)
            let numbers = try #require(try keys("macro-week-food.json")["numbers"] as? [String: Any])
            #expect(numbers["ultra"] != nil && numbers["fiber"] != nil)
            try check(MacroFixRequest(action: contractAction, id: "usda:170556|oz|1.0"), against: "macro-fix-request.json")
            try check(MacroPutAwayRequest(key: "magnesium", hidden: away), against: "macro-put-away-request.json")
            let both = MacroPutAwayList(hidden: away + [MacroPutAway(key: "magnesium", untilMillis: 1_797_512_400_000)])
            try check(both, against: "macro-put-away.json")
        }

        /// Between the two glasses, and in the one advice, every optional of each is present in today's file.
        @Test func trackersMatchTheContract() throws {
            try check(MacroTrackers.contractEveryField, against: "macro-trackers.json")
            func has(_ names: [String], _ parts: String...) throws {
                var object = try keys("macro-trackers.json")
                for part in parts { object = try #require(object[part] as? [String: Any]) }
                #expect(names.allSatisfy { object[$0] != nil }, "\(parts)")
            }
            try has(["asksAgainMillis", "drinks", "doses", "lastMeal", "overnight"])
            try has(["fromDrinks", "caffeine", "caffeineTaken", "advice"], "drinks")
            try has(["lastMillis", "atBedtime"], "drinks", "caffeine")
            try has(["goal", "day", "bedtimeMillis", "cutoffMillis"], "drinks", "advice")
            try has(["lasted", "fraction", "goal", "meal"], "lastMeal")
            try has(["days", "hours", "minutes"], "lastMeal", "lasted")
            try has(["days"], "lastMeal", "goal")
            let glasses = try #require((try keys("macro-trackers.json")["drinks"] as? [String: Any])?["glasses"] as? [[String: Any]])
            #expect(glasses.contains { $0["name"] != nil } && glasses.contains { $0["size"] != nil })

            try check(MacroTrackers.contractYesterday, against: "macro-trackers-past.json")
            #expect(try keys("macro-trackers-past.json")["asksAgainMillis"] == nil, "left out, not null")
        }

        @Test func theTapsOnTrackersMatchTheContract() throws {
            try check(MacroTrackersRequest(day: "2026-12-13"), against: "macro-trackers-request.json")
            let doses = [1, 2].map { MacroDoseID(supplement: contractID($0).uuidString, dose: contractID($0 + 10).uuidString) }
            try check(
                MacroDoseMark(action: contractAction, day: "2026-12-14", state: "taken", doses: doses, time: "morning"),
                against: "macro-dose-mark.json")
            try check(
                MacroExtraRequest(action: contractAction, day: "2026-12-14", supplement: contractID(1).uuidString),
                against: "macro-extra-request.json")
            try check(MacroDosesRequest(action: contractAction, ids: [contractID(3).uuidString]), against: "macro-doses-request.json")
            try check(MacroWaterRequest(action: contractAction, day: "2026-12-14", ml: 236.6), against: "macro-water-request.json")
            // One of the two is sent; this has both, so that the file names them.
            try check(
                MacroDrinkRequest(action: contractAction, day: "2026-12-14", quick: "coffee", usual: "cold brew"),
                against: "macro-drink-request.json")
        }

        /// Between the three, every optional of a fast's page is present, and a goal of over a day has its notes to read in place of the
        /// caution.
        @Test func aFastsPageMatchesTheContract() throws {
            try check(MacroFastScreen.contractNew, against: "macro-fast-new.json")
            try check(MacroFastScreen.contractLong, against: "macro-fast-long.json")
            try check(MacroFastScreen.contractRunning, against: "macro-fast-running.json")
            var (pages, parts): (Set<String>, [String: Set<String>]) = ([], [:])
            for name in ["new", "long", "running"] {
                let page = try keys("macro-fast-\(name).json")
                pages.formUnion(page.keys)
                for part in ["new", "running"] {
                    if let object = page[part] as? [String: Any] { parts[part, default: []].formUnion(object.keys) }
                }
            }
            func fields(_ value: Any) -> Set<String> { Set(Mirror(reflecting: value).children.compactMap(\.label)) }
            #expect(pages == fields(MacroFastScreen.contractNew))
            #expect(parts["new"] == fields(try #require(MacroFastScreen.contractNew.new)))
            #expect(parts["running"] == fields(try #require(MacroFastScreen.contractRunning.running)))
            #expect(try keys("macro-fast-long.json")["running"] == nil, "left out, not null")
        }

        @Test func theTapsOnAFastMatchTheContract() throws {
            try check(MacroFastRequests.contractEach, against: "macro-fast-requests.json")
        }

        /// Every optional is in one of the files, so Kotlin's mirror has to name each of them.
        @Test func theStackMatchesTheContract() throws {
            try check(MacroSupplementsScreen.contractThree, against: "macro-supplements.json")
            let editor = try MacroSupplementEditorScreen.contractTyped()
            try check(editor, against: "macro-supplement-editor.json")
            try check(MacroSupplementEditorScreen(), against: "macro-supplement-editor-gone.json")
            try check(MacroSupplementRequests.contractEach, against: "macro-supplement-requests.json")
            try check(MacroSupplementLabelContract.contractEach, against: "macro-supplement-labels.json")
            // One of each note, and of each kind of days but rest days, which are said as training days are.
            let open = try #require(editor.editor)
            #expect(Set(open.lineNotes.map(\.kind)) == Set(MacroLineNoteKind.allCases.map(\.rawValue)))
            #expect(Set(open.draft.doses.map(\.days.kind)) == Set(MacroDoseDaysKind.allCases.map(\.rawValue)).subtracting(["restDays"]))
            #expect(open.kcal != nil && !open.counted.isEmpty && !open.canSave && open.usesTrainingDays)
        }

        @Test func whatsTrackedMatchesTheContract() throws {
            try check(MacroCaffeineScreen.contractNew, against: "macro-caffeine.json")
            try check(MacroCaffeineScreen.contractRunning, against: "macro-caffeine-running.json")
            try check(MacroTracking.contractOn, against: "macro-tracking.json")
            try check(MacroTracking.contractOff, against: "macro-tracking-off.json")
            try check(MacroTrackingRequests.contractEach, against: "macro-tracking-requests.json")
        }

        /// Every optional is in one of the files, and nothing is left out of the morning that a page has.
        @Test func whatsOutsideTheWindowMatchesTheContract() throws {
            let morning = try MacroOutside.contractMorning()
            try check(morning, against: "macro-outside.json")
            #expect(morning.reminders.doses.count == 4 && morning.reminders.fast.map(\.hour) == ["phase-24"])
            #expect(
                morning.fast?.faces.map(\.next) == ["Ketosis", "Deep ketosis"] && morning.widgets.fast.map(\.kind) == ["fasting", "fasting", "since"])
            #expect(morning.widgets.today.readings.count == 2 && morning.widgets.today.readings[0].macros.count == 3)
            try check(MacroFastReading.contractLast, against: "macro-fast-reading-last.json")
            var empty = try HandOutside.page(try MacroApp(path: "", catalogPath: "", inMemory: true))
            empty.revision = 0
            try check(empty, against: "macro-outside-empty.json")
        }

        @Test func theRemindersMatchTheContract() throws {
            try check(MacroReminderSettings.contractDoses, against: "macro-reminder-settings.json")
            try check(MacroReminderRequests.contractEach, against: "macro-reminder-requests.json")
        }

        @Test func theBigCatalogsMatchTheContract() throws {
            try check(MacroCatalogsContract.contractBoth, against: "macro-catalogs.json")
            try check(MacroCatalogName.allCases.map(\.rawValue), against: "macro-catalog-names.json")
        }

        @Test func whatABarcodeIsMatchesTheContract() throws {
            try check(MacroBarcodeContract.contractEach, against: "macro-barcode.json")
            try check(MacroBarcodeMeaning.allCases.map(\.rawValue), against: "macro-barcode-meanings.json")
            try check([PackageScan.Kind.food, .supplement].map(\.rawValue), against: "macro-package-kinds.json")
            let all = try keys("macro-barcode.json")
            #expect(Set(all.keys) == Set(MacroBarcodeMeaning.allCases.map(\.rawValue) + ["ask", "label"]), "an answer of each meaning")
            let answers = all.values.compactMap { $0 as? [String: Any] }
            let supplements = answers.compactMap { $0["supplement"] as? [String: Any] }
            let supplement = try #require(MacroBarcodeContract.contractEach.supplement.supplement)
            #expect(Set(supplements.flatMap(\.keys)) == Set(Mirror(reflecting: supplement).children.compactMap(\.label)))
        }

        @Test func aScanMatchesTheContract() throws {
            try check(MacroScanContract.contractEach, against: "macro-scan.json")
            try check(MacroScanHintKind.allCases.map(\.rawValue), against: "macro-scan-hints.json")
            try check(MacroSymbology.allCases.map(\.rawValue), against: "macro-symbologies.json")
            #expect(MacroSymbology.allCases.allSatisfy { Barcode.Symbology(rawValue: $0.rawValue) != nil })
            try check(LiveLabel.core + LiveLabel.secondary, against: "macro-label-values.json")
            let screens = try keys("macro-scan.json").values.compactMap { $0 as? [String: Any] }
            #expect(Set(screens.flatMap(\.keys)).isSuperset(of: Self.names(MacroScanContract.contractEach.food)), "every field has a value")
        }

        @Test func aLabelMatchesTheContract() throws {
            try check(MacroLabelContract.contractEach, against: "macro-label.json")
            try check(MacroLabelNoteKind.allCases.map(\.rawValue), against: "macro-label-notes.json")
            #expect(MacroLabelContract.contractEach.food.review?.notes.map(\.kind) == MacroLabelNoteKind.allCases.map(\.rawValue))
            // The review's own words on it are what Swift says of the same draft.
            let app = try HandLog.app()
            var said = try HandLabel.check(app, MacroLabelContract.contractDraft)
            said.draft = MacroLabelContract.contractDraft
            #expect(said == MacroLabelContract.contractEach.food.review)
        }

        private static func names(_ value: Any) -> Set<String> { Set(Mirror(reflecting: value).children.compactMap(\.label)) }

        @Test func theShapeMatchesTheContract() throws {
            try check(MacroShapeScreen.contractFood, against: "macro-shape.json")
            try check(MacroShapeScreen.contractFirstDay, against: "macro-shape-first-day.json")
            try check(MacroShapeScreen.contractWhole, against: "macro-shape-whole.json")
            #expect(["known", "earlier"].allSatisfy { ((try? keys("macro-shape.json")) ?? [:])[$0] != nil })
            #expect(try keys("macro-shape-first-day.json")["known"] as? Int == 0 && keys("macro-shape-whole.json")["known"] == nil)
        }

        @Test func theSourcesMatchTheContract() throws { try check(SourcesView.contractTwo, against: "macro-sources.json") }

        @Test func theSettingsMatchTheContract() throws {
            try check(MacroSettingsScreen.contractChanged, against: "macro-settings-screen.json")
            // Every optional is present in the file, so Kotlin's mirror has to name each of them.
            #expect(["firstHour", "lastHour"].allSatisfy { ((try? keys("macro-settings-screen.json")) ?? [:])[$0] != nil })
            try check(MacroSettingChange(name: "lately", on: true, choice: "longCut", hour: 22), against: "macro-setting-change.json")
            try check(MacroSettingName.allCases.map(\.rawValue), against: "macro-setting-names.json")
        }

        @Test func theFoodDataMatchesTheContract() throws {
            try check(MacroFoodData.contractBoth, against: "macro-food-data.json")
            try check(MacroFoodData(sources: [], packagedFoods: false), against: "macro-food-data-none.json")
        }

        /// Every name in Progress's and Your shape's answers, as Kotlin's constants have them.
        @Test func progressNamesMatchTheContract() throws {
            func cases<Case>(from first: Case, _ next: @escaping (Case) -> Case?, _ name: (Case) -> String) -> [String] {
                sequence(first: first, next: next).map(name)
            }
            let month = HandPlan.day(0)
            let names = [
                "places": cases(from: ProgressPlace.phase(.cut, week: 1, weeks: 4), Self.following) { MacroProgressPlace($0).kind },
                "ranges": ProgressRange.allCases.map { String($0.days) }, "sentences": PaceSentence.Kind.allCases.map(\.rawValue),
                "began": cases(from: CalorieFacts.Began.When.today, Self.following, \.rawValue),
                "periods": sequence(first: ScoreChange.Period.thisMonth) { Self.following($0, month: month) }.compactMap {
                    MacroScoreChange.said($0)?.period
                },
                "apps": [AppID.macroTrack, .liftTrack].map(MacroShapeLine.app), "stats": ShapeFacts.corners.map(\.rawValue),
                "standings": cases(from: NutrientReading.Standing.low, Self.following, \.rawValue),
                "nutrients": cases(from: NutrientReading.Status.low, Self.following, \.rawValue),
                "qualities": cases(from: QualityReport.Status.good, Self.following, \.rawValue),
                "timing": cases(from: MealTimingAdvice.Kind.grazing, Self.following, \.rawValue),
                "groups": Processing.allCases.map(\.name), "fixes": MacroWeekFixKind.allCases.map(\.rawValue),
            ]
            try check(names, against: "macro-progress-names.json")
            #expect(names.values.allSatisfy { Set($0).count == $0.count }, "no two share a name")
        }

        // As with Today's places, a new case stops these compiling until it has its turn.

        static func following(_ place: ProgressPlace) -> ProgressPlace? {
            switch place {
            case .phase: .assessment(day: 1, of: 21)
            case .assessment: .trend
            case .trend: nil
            }
        }

        static func following(_ standing: NutrientReading.Standing) -> NutrientReading.Standing? {
            switch standing {
            case .low: .overLimit
            case .overLimit: .over
            case .over: .fine
            case .fine: .unknown
            case .unknown: nil
            }
        }

        static func following(_ status: NutrientReading.Status) -> NutrientReading.Status? {
            switch status {
            case .low: .high
            case .high: .ok
            case .ok: .unknown
            case .unknown: nil
            }
        }

        static func following(_ status: QualityReport.Status) -> QualityReport.Status? {
            switch status {
            case .good: .fair
            case .fair: .off
            case .off: .unknown
            case .unknown: nil
            }
        }

        static func following(_ kind: MealTimingAdvice.Kind) -> MealTimingAdvice.Kind? {
            switch kind {
            case .grazing: .proteinMeals
            case .proteinMeals: .shortOvernight
            case .shortOvernight: .lateLastMeal
            case .lateLastMeal: nil
            }
        }

        static func following(_ when: CalorieFacts.Began.When) -> CalorieFacts.Began.When? {
            switch when {
            case .today: .yesterday
            case .yesterday: .weekday
            case .weekday: .date
            case .date: nil
            }
        }

        static func following(_ period: ScoreChange.Period, month: Day) -> ScoreChange.Period? {
            switch period {
            case .thisMonth: .since(month: month, withYear: false)
            case .since: .thisYear
            case .thisYear: .sinceCheckIn
            case .sinceCheckIn: nil
            }
        }

        static func following(_ place: PlanPlace) -> PlanPlace? {
            switch place {
            case .phase: .assessment(day: 1, of: 21)
            case .assessment: .plan
            case .plan: nil
            }
        }

        static func following(_ trend: TrendLine) -> TrendLine? {
            switch trend {
            case .none: .change(0, nil, own: false)
            case .change: .aims(0, 0)
            case .aims: nil
            }
        }

        static func following(_ line: OwnTargetsLine) -> OwnTargetsLine? {
            switch line {
            case .plan: .maintenance(kcal: 2_600)
            case .maintenance: nil
            }
        }

        static func following(_ energy: PhaseKind.Energy) -> PhaseKind.Energy? {
            switch energy {
            case .deficit: .maintenance
            case .maintenance: .surplus
            case .surplus: nil
            }
        }

        static func following(_ verdict: PhasePace.Verdict) -> PhasePace.Verdict? {
            switch verdict {
            case .onPace: .faster
            case .faster: .slower
            case .slower: .offCourse
            case .offCourse: nil
            }
        }

        static func following(_ sureness: MaintenanceEstimate.Sureness) -> MaintenanceEstimate.Sureness? {
            switch sureness {
            case .good: .fair
            case .fair: .wide
            case .wide: nil
            }
        }

        static func following(_ basis: MaintenanceEstimate.Basis) -> MaintenanceEstimate.Basis? {
            switch basis {
            case .formula: .blended
            case .blended: .data
            case .data: nil
            }
        }

        static func following(_ when: NextCheckInFacts.When) -> NextCheckInFacts.When? {
            switch when {
            case .today: .week
            case .week: .later
            case .later: nil
            }
        }

        /// Every kind there is, under the names Kotlin reads and sends them by: its MacroContractTest holds the same files to
        /// `MacroReceipts`, `MacroAgain`, `MacroRelativeDays`, `MacroNamedDays`, `MacroPlacedDays`, `MacroPlaceIntents`, `MacroMealStates`,
        /// `MacroMealChanges`, `MacroAmountKeys`, `MacroLoggerTimes`, `MacroLoggerGroups`, `MacroLoggerRows`, `MacroUpNextKinds`,
        /// `MacroUpNextActions`, `MacroWeightTiles` and `MacroWeighIns`.
        @Test func theKindsMatchTheContract() throws {
            try check(RelativeDay.allCases.map(\.rawValue), against: "macro-relative-days.json")
            try check(NearDay.allCases.map(\.rawValue), against: "macro-named-days.json")
            try check(PlacedDay.allCases.map(\.rawValue), against: "macro-placed-days.json")
            try check(FoodMove.Intent.allCases.map(\.rawValue), against: "macro-place-intents.json")
            try check(MacroMealState.allCases.map(\.rawValue), against: "macro-meal-states.json")
            try check(MacroMealChangeKind.allCases.map(\.rawValue), against: "macro-meal-changes.json")
            try check(MacroReceiptKind.allCases.map(\.rawValue), against: "macro-receipt-kinds.json")
            // Kotlin's ReceiptTextTest has words for all but these.
            try check(MacroReceiptKind.allCases.filter(MacroReceiptKind.unsent.contains).map(\.rawValue), against: "macro-receipt-kinds-unsent.json")
            try check(MacroAgainKind.allCases.map(\.rawValue), against: "macro-again-kinds.json")
            try check(MacroLoggerTimeKind.allCases.map(\.rawValue), against: "macro-logger-times.json")
            try check(MacroLoggerGroupKind.allCases.map(\.rawValue), against: "macro-logger-groups.json")
            try check(MacroLoggerRowKind.allCases.map(\.rawValue), against: "macro-logger-rows.json")
            try check(MacroUpNextKind.allCases.map(\.rawValue), against: "macro-up-next-kinds.json")
            try check(MacroUpNextAction.allCases.map(\.rawValue), against: "macro-up-next-actions.json")
            try check(CheckInNote.When.allCases.map(\.rawValue), against: "macro-check-in-days.json")
            try check(MacroWeightTileKind.allCases.map(\.rawValue), against: "macro-weight-tiles.json")
            try check(MacroWeighInKind.allCases.map(\.rawValue), against: "macro-weigh-in-kinds.json")
            try check(MacroAdviceKind.allCases.map(\.rawValue), against: "macro-caffeine-advice.json")
            try check(DoseTime.allCases.map(\.rawValue), against: "macro-dose-times.json")
            try check(MacroDoseState.allCases.map(\.rawValue), against: "macro-dose-states.json")
            try check(MacroMealClock.allCases.map(\.rawValue), against: "macro-meal-clocks.json")
            try check(MacroPhaseState.allCases.map(\.rawValue), against: "macro-fast-phases.json")
            try check(MacroFastEditKind.allCases.map(\.rawValue), against: "macro-fast-edits.json")
            try check(MacroFastChangeKind.allCases.map(\.rawValue), against: "macro-fast-changes.json")
            try check(GapBand.allCases.map(\.rawValue), against: "macro-gap-bands.json")
            try check(MacroSupplementEditKind.allCases.map(\.rawValue), against: "macro-supplement-edits.json")
            try check(MacroLineNoteKind.allCases.map(\.rawValue), against: "macro-line-notes.json")
            try check(MacroDoseDaysKind.allCases.map(\.rawValue), against: "macro-dose-days.json")
            try check(MacroTrackingKind.allCases.map(\.rawValue), against: "macro-tracking-kinds.json")
            try check(MacroLeftKind.allCases.map(\.rawValue), against: "macro-left-kinds.json")
            try check(MacroFastReadingKind.allCases.map(\.rawValue), against: "macro-fast-reading-kinds.json")
            try check(MacroReminderChangeKind.allCases.map(\.rawValue), against: "macro-reminder-kinds.json")
            try check(QuickDrink.standard.map(\.id), against: "macro-quick-drinks.json")
        }

        @Test func theDebugSeedMatchesTheContract() throws {
            try check(MacroDebugSeed.contractPlanInPounds, against: "macro-debug-seed.json")
        }
    }
}

// MARK: - The fixtures

extension MacroAppStatus {
    /// A person who has set up, three writes in: `macro-app-status.json`, and Kotlin's fixture too.
    static let contractOnboarded = MacroAppStatus(onboarded: true, revision: 3, analysis: 2, today: "2026-12-14", supplements: false)
}

extension MacroDebugSeed {
    /// `-seedSampleData -seedPlan -imperial -sampleNoMeals -seedUpcoming -seedOwnFoods -seedPhase leanBulk -remindersAt 2 -seedLongHistory 5`:
    /// `macro-debug-seed.json`, and Kotlin's fixture too. No launch asks for both people; this one does so that the file names every
    /// field.
    static let contractPlanInPounds = MacroDebugSeed(
        sample: true, plan: true, today: false, ownTargets: false, imperial: true, processed: false, emptyYesterday: false, noMeals: true,
        upcoming: true, ownFoods: true, checkIn: false, managedCut: false, cutDecision: false, finishLine: false, goalsChanged: false,
        planCheck: false, trip: false, phase: "leanBulk", supplements: true, overLimit: false, mealTiming: true, fast: false, reminders: true,
        remindersAt: 2,
        longHistoryYears: 5)
}

extension MacroLogRequest {
    /// Yesterday, on the fourth visit: `macro-log-request.json`, and Kotlin's fixture too.
    static let contractYesterday = MacroLogRequest(day: "2026-12-13", visit: 4)
}

extension MacroAgainRequest {
    /// A food again, at one yesterday: `macro-again-request.json`, and Kotlin's fixture too.
    static let contractFood = MacroAgainRequest(
        action: "0B9A2C7E-5D1F-4E86-9C3A-7F20D4B1E6A5", day: "2026-12-13", visit: 4, kind: "food", ids: [contractID(1).uuidString],
        toMillis: HandLog.at(13, daysAgo: 1))
}

extension MacroFoodsRequest {
    /// Two foods to delete: `macro-foods-request.json`, and Kotlin's fixture too.
    static let contractTwo = MacroFoodsRequest(
        action: "3E8D5F10-2B7C-4A94-8E61-C5A90F7D3B28", ids: [contractID(1).uuidString, contractID(2).uuidString])
}

extension MacroTodayMoreRequest {
    /// Zinc put away until Thursday: `macro-today-more-request.json`, and Kotlin's fixture too.
    static let contractPutAway = MacroTodayMoreRequest(hidden: [MacroPutAway(key: "zinc", untilMillis: HandLog.at(9, daysAgo: -3))])
}

extension MacroFitsRequest {
    /// `macro-fits-request.json`, and Kotlin's fixture too.
    static let contractRow = MacroFitsRequest(action: "B3E1D7C4-0A52-4F6B-9D18-62F5A7C09E34", id: "1")
}

extension MacroDayStateRequest {
    /// `macro-day-state-request.json`, and Kotlin's fixture too.
    static let contractPartial = MacroDayStateRequest(day: "2026-12-13", state: "partial")
}

extension MacroTodayMore {
    /// `macro-today-more.json`, and Kotlin's fixture too. A tile with today's reading has no day of an earlier one; this one does, so that
    /// the file names every field.
    static let contractEveryField = MacroTodayMore(
        revision: 12,
        upNext: [
            MacroUpNextItem(
                id: "yesterday-2026-12-13", kind: "catchUp", actions: ["catchUp"], title: "Yesterday is empty",
                detail: "An unlogged day is unknown, not a miss, but the estimate learns from every full day.", day: "2026-12-13", foods: [],
                onTarget: false),
            MacroUpNextItem(
                id: "1", kind: "whatFits", actions: ["log"],
                foods: [
                    MacroUpNextFood(title: "Greek yogurt", short: "Greek yogurt, nonfat", fullName: "Yogurt, Greek, plain, nonfat"),
                    MacroUpNextFood(title: "Blueberries", short: "Blueberries", fullName: "Blueberries, raw"),
                ], kcal: 225, leaves: 1_035, onTarget: true),
            MacroUpNextItem(
                id: "decision.2026-12-14", kind: "decision", actions: ["changeGoal", "notNow"], title: "You're there",
                detail: "Your waist is at the finish line.", of: contractID(3).uuidString, foods: [], onTarget: false),
            MacroUpNextItem(
                id: "checkIn.\(contractID(4).uuidString)", kind: "checkIn", actions: ["gotIt"],
                detail: "You're losing slower than planned, so calories come down a little.", of: contractID(4).uuidString, day: "2026-12-14",
                said: "today", foods: [], kcal: 2_340, change: -100,
                questions: MacroWeekQuestions(
                    checkIn: contractID(4).uuidString,
                    questions: [
                        MacroWeekQuestion(
                            id: "hunger", text: "How hungry were you?", spoken: "How hungry",
                            choices: [MacroChoice(id: "some", label: "Some"), MacroChoice(id: "aLot", label: "A lot")], chosen: "aLot")
                    ]), onTarget: false),
        ],
        weight: MacroWeightTile(
            kind: "weighed", weight: MacroWeight(text: "81.4", unit: "kg"), day: MacroRelativeDay(day: "2026-12-12", said: "date"),
            weekly: MacroWeight(text: "-0.45", unit: "kg"), verdict: "slower", pace: "slower than planned", paceShort: "slower"),
        dayState: MacroDayState(
            day: "2026-12-14", chosen: "partial",
            choices: [MacroChoice(id: "complete", label: "Complete"), MacroChoice(id: "partial", label: "Partly logged")]),
        shape: .contractFood)

    /// `macro-today-more-over-limit.json`, and Kotlin's fixture too.
    static let contractOverLimit = MacroTodayMore(
        revision: 12,
        upNext: [
            MacroUpNextItem(
                id: "overLimit.zinc", kind: "overLimit", actions: ["putAway"], foods: [],
                overLimit: MacroOverLimit(key: "zinc", label: "Zinc", source: "Zinc 50", upper: MacroQuantity(value: 40, unit: "mg")),
                onTarget: false)
        ], shape: .contractNone)
}

extension MacroWeighInRequest {
    /// A step down from what's typed, for yesterday: `macro-weigh-in-request.json`, and Kotlin's fixture too.
    static let contractStep = MacroWeighInRequest(day: "2026-12-13", text: "82,4", nudge: -1, dateMillis: HandLog.at(7, daysAgo: 1))
}

extension MacroWeighInScreen {
    /// `macro-weigh-in-screen.json`, and Kotlin's fixture too.
    static let contractEveryField = MacroWeighInScreen(
        text: "82.3", unit: "kg", dateMillis: HandLog.at(7, daysAgo: 1), canSave: true, later: false, refused: false,
        recent: [
            MacroWeighInRow(
                id: contractID(1).uuidString, day: "2026-12-12", weight: MacroWeight(text: "81.4", unit: "kg"), health: false, ignored: false,
                canDelete: true),
            MacroWeighInRow(
                id: contractID(2).uuidString, day: "2026-12-10", weight: MacroWeight(text: "86", unit: "kg"), health: true, ignored: true,
                canDelete: false),
        ])
}

extension MacroWeighInSave {
    /// `macro-weigh-in-save.json`, and Kotlin's fixture too. A save has no `id` and the others have only that; this one has them all.
    static let contractEveryField = MacroWeighInSave(
        action: "5C0A8E26-91D3-4B7F-A6E4-3F18D25B70C9", kind: "save", record: "E47B1C93-2F60-4D8A-B5C1-08A9F6D3E712", day: "2026-12-13",
        text: "82,3", dateMillis: HandLog.at(7, daysAgo: 1), unit: "kg", id: contractID(1).uuidString)
}

extension MacroReceipt {
    /// `macro-receipt.json`, and Kotlin's fixture too. No action's receipt has every field; this one does, so that the file names
    /// them all.
    static let contractEveryField = MacroReceipt(
        kind: "copied", name: "Greek yogurt", foods: 2, of: 3, unsaved: 1, meals: 1, kcal: 165, caffeine: 63,
        toDay: MacroRelativeDay(day: "2026-12-15", said: "tomorrow"), toMillis: HandLog.at(13, daysAgo: -1), toNow: false, toDays: 2,
        left: [contractID(2).uuidString], weight: MacroWeight(text: "81.4", unit: "kg"), tracker: .contractEveryField,
        fast: MacroFastChange(kind: "ended", lasted: MacroDuration(hours: 14)), dayLeft: -120, undo: 7, canRetry: false,
        repeated: true, status: .contractOnboarded)

    /// A glass of water: `macro-receipt-water.json`, and Kotlin's fixture too.
    static let contractWater = MacroReceipt(
        kind: "water", foods: 0, kcal: 0, toNow: false, tracker: MacroTrackerNews(volume: MacroQuantity(value: 250, unit: "ml")), undo: 9,
        repeated: false, status: .contractOnboarded)

    /// Oatmeal, which ended a fast of fourteen hours: `macro-receipt-fast.json`, and Kotlin's fixture too.
    static let contractFast = MacroReceipt(
        kind: "logged", name: "Oatmeal", foods: 1, kcal: 320, toNow: false,
        fast: MacroFastChange(kind: "ended", lasted: MacroDuration(hours: 14, minutes: 20)), undo: 10, repeated: false,
        status: .contractOnboarded)

    /// One food deleted: `macro-receipt-deleted.json`, and Kotlin's fixture too.
    static let contractDeleted = MacroReceipt(
        kind: "deleted", name: "Yogurt, Greek, plain, nonfat", foods: 1, kcal: 165, toNow: false, undo: 8, repeated: false,
        status: .contractOnboarded)
}

extension MacroPlaceRequest {
    /// `macro-place-request.json`, and Kotlin's fixture too. Foods go to one of the three; this names them all.
    static let contractEveryField = MacroPlaceRequest(
        action: "6A1F0D83-7C49-4B2E-95D6-0E8B3C5F7A21", ids: [contractID(1).uuidString, contractID(2).uuidString], intent: "copy", now: false,
        toMillis: HandLog.at(13), days: ["2026-12-15", "2026-12-16"])
}

extension MacroMealRequest {
    /// A saved meal for one yesterday, without a food of it: `macro-meal-request.json`, and Kotlin's fixture too.
    static let contractEveryField = MacroMealRequest(
        saved: contractID(20).uuidString, day: "2026-12-13", pickedMillis: HandLog.at(13, daysAgo: 1), skipping: [contractID(2).uuidString])
}

extension MacroMealScreen {
    private static let turkey = MacroFoodRow(
        id: contractID(1).uuidString, name: "Turkey", fullName: "Turkey, sliced", caption: "Corner Dairy · 85 g", marker: "🦃", kcal: 120,
        estimate: false, later: false, leadMacro: "protein", leadGrams: 22, timeMillis: HandLog.at(12, 30, daysAgo: 1))
    private static let bread = MacroFoodRow(
        id: contractID(2).uuidString, name: "Bread", fullName: "Bread, rye", caption: "2 slices", marker: "🍞", kcal: 160, estimate: false,
        later: false, leadMacro: "carbs", leadGrams: 31, timeMillis: HandLog.at(12, 31, daysAgo: 1))

    /// A saved meal's page with a food left out: `macro-meal-saved.json`, and Kotlin's fixture too.
    static let contractSaved = MacroMealScreen(
        meal: MacroMeal(
            name: "Sandwich", foods: [MacroMealFood(food: turkey, kept: true), MacroMealFood(food: bread, kept: false)], kept: 1, kcal: 120,
            protein: 22, carbs: 2, fat: 2,
            time: MacroLoggerTime(
                kind: "onDay", millis: HandLog.at(13, daysAgo: 1), day: MacroRelativeDay(day: "2026-12-13", said: "yesterday"), away: false)))

    /// Foods logged that are that meal, with an amount changed: `macro-meal-so-far.json`, and Kotlin's fixture too.
    static let contractSoFar = MacroMealScreen(
        meal: MacroMeal(
            name: "Sandwich", startMillis: HandLog.at(12, 30, daysAgo: 1), foods: [turkey, bread].map { MacroMealFood(food: $0, kept: true) },
            kept: 2, kcal: 280, protein: 28, carbs: 33, fat: 4,
            save: MacroMealSave(state: "changed", meal: contractID(20).uuidString, name: "Sandwich", suggestedName: "Turkey and bread")))
}

extension MacroMealSave {
    /// Foods logged that are a saved meal as it was saved: `macro-meal-save.json`, and Kotlin's fixture too.
    static let contractSaved = MacroMealSave(
        state: "saved", meal: contractID(20).uuidString, name: "Sandwich", suggestedName: "Turkey and bread")
}

extension MacroMealChange {
    /// `macro-meal-change.json`, and Kotlin's fixture too. No change has every field; this one does, so that the file names them all.
    static let contractEveryField = MacroMealChange(
        action: "D2B75E90-4F1C-4A68-8B37-91C6E0A3F5D4", kind: "log", meal: contractID(20).uuidString,
        record: "17C8F4A2-6E3B-4D95-A0B1-5F7D2C9E8364", foods: [contractID(2).uuidString], name: "Sandwich", day: "2026-12-13",
        pickedMillis: HandLog.at(13, daysAgo: 1), amount: .contractFraction)
}

extension MacroComposerRequest {
    /// Typed on for yesterday while two foods were logged, one of them nothing: `macro-composer-request.json`, and Kotlin's fixture too.
    static let contractTypedOn = MacroComposerRequest(
        text: "2 eggs, flurbx, ban", day: "2026-12-13", search: true, submitted: "2 eggs, flurbx", keeping: "flurbx")
}

extension MacroComposerLog {
    /// `macro-composer-log.json`, and Kotlin's fixture too. No tap is on a match and a tile; this one is, so that the file names every
    /// field.
    static let contractEveryField = MacroComposerLog(
        action: "5C0E7B1A-94D2-4F3B-8A6E-1D2F60C9B7E4", text: "300 kcal, greek", day: "2026-12-13", pick: "7F2A9C10-3B5E-4D61-9A84-C0E1B2D3F465",
        tile: "00000000-0000-0000-0000-000000000001-1765537500000")
}

extension MacroComposerLogged {
    /// `macro-composer-logged.json`, and Kotlin's fixture too.
    static let contractEveryField = MacroComposerLogged(receipt: .contractEveryField, keeping: "t", find: "flurbx")
}

extension MacroComposerScreen {
    /// A match and a food before it of each kind, and tiles: `macro-composer.json`, and Kotlin's fixture too. No answer has all of this;
    /// this one does, so that the file names every field.
    static let contractTyped = MacroComposerScreen(
        text: "2 eggs, 300 kcal, flurbx, toast, greek", searching: true, hasCatalog: true,
        matches: [
            MacroMatch(
                id: "7F2A9C10-3B5E-4D61-9A84-C0E1B2D3F465", kind: "food", name: "Greek yogurt, lowfat", rest: "plain",
                fullName: "Yogurt, Greek, plain, lowfat", amount: "1 container · 200 g", kcal: 146, protein: 20, marker: "🥣"),
            MacroMatch(id: "2C9D4E77-61B0-4F0A-8E35-A7D1C6B09F12", kind: "quickAdd", name: "Quick add", fullName: "Quick add", kcal: 90, protein: 0),
            MacroMatch(id: "E05B8A3D-9F46-4C2B-B1D7-3A6C8E4F7012", kind: "unmatched", name: "flurbx", fullName: "flurbx", kcal: 0, protein: 0),
        ],
        earlier: [
            MacroComposerPart(text: "2 eggs", name: "Eggs", amount: "2 eggs", marker: "🥚", kcal: 180, unmatched: false),
            MacroComposerPart(text: "300 kcal", kcal: 300, unmatched: false),
            MacroComposerPart(text: "flurbx", unmatched: true),
            MacroComposerPart(text: "toast", unmatched: false),
        ],
        tiles: [
            MacroTile(
                id: "00000000-0000-0000-0000-000000000001-1765537500000", name: "Apples", spokenName: "Apples, raw", fullName: "Apples, raw",
                amount: "1 apple", kcal: 95, marker: "🍎")
        ],
        goesWith: "chicken",
        header: MacroTypingHeader(reading: "left", now: 1_601, after: 975, fraction: 0.5625, protein: 82, carbs: 168, fat: 54), foods: 3)

    /// Nothing typed on Monday, December 14, 2026 at 09:00, with what's usual then to tap: `macro-composer-empty.json`, and Kotlin's
    /// fixture too.
    static func contractEmpty() throws -> MacroComposerScreen {
        var usual = (2...6).map { HandLog.food("Oatmeal", 320, at: HandLog.at(9, daysAgo: $0), id: contractID($0)) }
        usual.append(HandLog.food("Apples, raw", 95, at: HandLog.at(9, 5, daysAgo: 6), id: contractID(7)))
        return try HandLog.compose(try HandLog.app(usual), "")
    }
}

extension MacroAmountRequest {
    /// ½ pressed on a cup of rice: `macro-amount-request.json`, and Kotlin's fixture too. No key has a value and a number, and no request
    /// a food logged and one to log; this one has, so that the file names every field.
    static let contractFraction = MacroAmountRequest(
        entry: contractID(1).uuidString, food: "usda:168878", meal: contractID(20).uuidString, state: .contractCups,
        key: MacroAmountKey(kind: "fraction", value: "½", number: 1.5))
}

extension MacroAmountState {
    /// A cup and a half of rice that was logged as one.
    static let contractCups = MacroAmountState(
        text: "1½", unit: "cup", selected: false, typed: true, base: 1, openedUnit: "cup", openedCount: 1,
        copy: "00000000-0000-0000-0000-000000000001-1797260400000", sheet: contractID(30).uuidString)
}

extension MacroAmountScreen {
    /// `macro-amount-screen.json`, and Kotlin's fixture too.
    static let contractCups = MacroAmountScreen(
        amount: MacroAmount(
            state: .contractCups, name: "Rice, white, cooked", brand: "Corner Kitchen", marker: "🍚", source: "usda",
            corrected: true, favorite: true, shown: "1½",
            unitLabel: "cup",
            units: [MacroChoice(id: "cup", label: "cup"), MacroChoice(id: "g", label: "g")], unit: "cup",
            choices: [
                MacroAmountChoice(value: 0.5, text: "½", unit: "cup", chosen: false),
                MacroAmountChoice(value: 1.5, text: "1½", unit: "cups", chosen: true),
            ],
            ruler: MacroAmountRuler(value: 1.5, most: 4, step: 0.5, text: "1½", unit: "cups"), kcal: 308, protein: 6, carbs: 67, fat: 1,
            nutrients: MacroPortionNutrients(
                rows: [
                    MacroPortionNutrient(key: "iron", label: "Iron", value: MacroQuantity(value: 2.8, unit: "mg"), percent: 35),
                    MacroPortionNutrient(key: "omega6", label: "Omega-6", value: MacroQuantity(value: 0.15, unit: "g")),
                ], sugar: MacroQuantity(value: 0.12, unit: "g")),
            canSave: true, canEdit: true, fractions: true, changed: true, timeMillis: HandLog.at(8)), letGo: true)

    /// A food that's in no catalog, opened: `macro-amount-screen-times.json`, and Kotlin's fixture too.
    static func contractTimes() throws -> MacroAmountScreen {
        let pasta = HandLog.food("Restaurant pasta", 800, at: HandLog.at(8), id: contractID(2))
        let request = MacroAmountRequest(entry: pasta.id.uuidString)
        var screen = try HandLog.amountScreen(try HandLog.app([pasta]), request)
        screen.amount?.state.sheet = contractID(30).uuidString
        return screen
    }
}

extension MacroAmountSave {
    /// `macro-amount-save.json`, and Kotlin's fixture too.
    static let contractAdd = MacroAmountSave(
        action: "3B9F6C52-0D7E-4A18-8C45-E2A1F7D06B93", request: .contractFraction, record: "A4D81E07-5C2B-4F96-B3E0-7D19C6F2A548",
        toMillis: HandLog.at(12, 30), day: "2026-12-14", source: "search")
}

extension MacroFoodTyped {
    /// Typed on a Norwegian phone, with a word for the fat.
    static let contractNorwegian = MacroFoodTyped(
        name: "Bananas, small", brand: "Corner Kitchen", kcal: "120", protein: "1,5", carbs: "", fat: "none", mark: ",")
}

extension MacroFoodEditorRequest {
    /// `macro-food-editor-request.json`, and Kotlin's fixture too.
    static let contractEveryField = MacroFoodEditorRequest(
        amount: MacroAmountRequest(food: "usda:173944", state: .contractCups), copy: "usda:173944-1797260400000", typed: .contractNorwegian)
}

extension MacroFoodEditor {
    /// `macro-food-editor.json`, and Kotlin's fixture too. Nothing is refused and too much at once; this one is, so that no field has what
    /// a mirror without it would.
    static let contractTyped = MacroFoodEditor(
        copy: "usda:173944-1797260400000", typed: .contractNorwegian, short: "Bananas", marker: "🍌", per: "1 medium · 118 g", own: false,
        catalog: "usda", refused: ["fat"], tooMuch: true, canSave: false)
}

extension MacroFoodEditorScreen {
    /// One of the person's own as it opens: `macro-food-editor-own.json`, and Kotlin's fixture too.
    static func contractOwn() throws -> MacroFoodEditorScreen {
        let app = try HandLog.app()
        let granola = HandLog.granola(id: contractID(5))
        try app.put([granola], try HandLog.moment())
        return MacroFoodEditorScreen(editor: try HandLog.editor(app, MacroFoodEditorRequest(amount: MacroAmountRequest(food: granola.food.id))))
    }
}

extension MacroFoodSave {
    /// `macro-food-save.json`, and Kotlin's fixture too.
    static let contractTyped = MacroFoodSave(
        action: "6D0C4B1E-93A7-4F58-A2E6-1B7C5F80D9A3", amount: MacroAmountRequest(food: "usda:173944", state: .contractCups),
        copy: "usda:173944-1797260400000", typed: .contractNorwegian)
}

extension MacroFoodSaved {
    /// `macro-food-saved.json`, and Kotlin's fixture too.
    static let contractSaved = MacroFoodSaved(kind: "saved", amount: MacroAmountScreen.contractCups.amount, status: .contractOnboarded)

    /// `macro-food-saved-late.json`, and Kotlin's fixture too.
    static let contractLate = MacroFoodSaved(
        kind: "tooLate", amount: MacroAmountScreen.contractCups.amount, editor: .contractTyped, status: .contractOnboarded)
}

extension MacroQuickAdd {
    /// `macro-quick-add.json`, and Kotlin's fixture too.
    static let contractLunch = MacroQuickAdd(
        kcal: "1,200", protein: "40.5", carbs: "1½", fat: "", name: "Airport lunch", mark: ".", day: "2026-12-13",
        toMillis: HandLog.at(12, 30, daysAgo: 1))
}

extension MacroQuickAddSave {
    /// `macro-quick-add-save.json`, and Kotlin's fixture too.
    static let contractLunch = MacroQuickAddSave(
        action: "3B9F6C52-0D7E-4A18-8C45-E2A1F7D06B93", record: "A4D81E07-5C2B-4F96-B3E0-7D19C6F2A548", typed: .contractLunch)
}

extension MacroQuickAddScreen {
    /// What `MacroQuickAdd.contractLunch` comes to: `macro-quick-add-screen.json`, and Kotlin's fixture too.
    static func contractYesterday() throws -> MacroQuickAddScreen { try HandLog.quick(try HandLog.app(), .contractLunch) }
}

extension MacroLoggerRequest {
    /// Typed for one yesterday: `macro-logger-request.json`, and Kotlin's fixture too.
    static let contractPicked = MacroLoggerRequest(text: "greek yog 200", day: "2026-12-13", pickedMillis: HandLog.at(13, daysAgo: 1), search: true)
}

extension MacroLoggerAdd {
    /// `macro-logger-add.json`, and Kotlin's fixture too. No tap is Return's and a row's; this one is, so that the file names every field.
    static let contractEveryField = MacroLoggerAdd(
        action: "9D4B7E20-1A6C-4C58-B7F3-60E2A8D5C914", text: "greek yog 200", row: "B81F6C3E-7D05-4E92-A1C4-2F9E50D7836B/3", day: "2026-12-13",
        pickedMillis: HandLog.at(13, daysAgo: 1))
}

extension MacroPickedTime {
    /// `macro-picked-time.json`, and Kotlin's fixture too. No time is one on the clock and a while ago; this one is.
    static let contractEveryField = MacroPickedTime(day: "2026-12-13", hour: 12, minute: 30, ago: 60)
}

extension MacroLoggerTime {
    /// `macro-logger-time.json`, and Kotlin's fixture too.
    static let contractAgo = MacroLoggerTime(
        kind: "ago", minutes: 60, millis: HandLog.at(8), day: MacroRelativeDay(day: "2026-12-14", said: "today"), away: false)
}

extension MacroLoggerScreen {
    /// A row of each kind: `macro-logger.json`, and Kotlin's fixture too. No answer has all of this, nor a row every field; this one has,
    /// so that the file names them all.
    static let contractTyped = MacroLoggerScreen(
        text: "greek 90 kcal", searching: true, day: MacroRelativeDay(day: "2026-12-14", said: "today"),
        time: MacroLoggerTime(
            kind: "onDay", millis: HandLog.at(23, 30, daysAgo: 1), day: MacroRelativeDay(day: "2026-12-13", said: "yesterday"), away: true),
        clockShows: true, recent: [30, 60, 120], usualTimes: [HandLog.at(8)],
        header: MacroTypingHeader(reading: "left", now: 1_601, after: 1_455, fraction: 0.3125, protein: 82, carbs: 168, fat: 54),
        groups: [
            MacroLoggerGroup(
                kind: "sameAs", day: MacroRelativeDay(day: "2026-12-12", said: "date"),
                rows: [
                    MacroLoggerRow(
                        id: "B81F6C3E-7D05-4E92-A1C4-2F9E50D7836B/0", key: "food.usda:170903", kind: "food", name: "Greek yogurt, lowfat",
                        rest: "plain", fullName: "Yogurt, Greek, plain, lowfat", brand: "Corner Dairy", amount: "1 container · 200 g", kcal: 146,
                        protein: 20, foods: 1, timeMillis: HandLog.at(8, daysAgo: 2), marker: "🥣", food: "usda:170903",
                        meal: contractID(20).uuidString, best: true, starred: true)
                ]),
            MacroLoggerGroup(
                rows: zip(1..., ["quickAdd", "usual", "meal", "again", "favorite", "mine"]).map { place, kind in
                    MacroLoggerRow(
                        id: "B81F6C3E-7D05-4E92-A1C4-2F9E50D7836B/\(place)", key: kind, kind: kind, name: "Greek bowl", fullName: "Greek bowl",
                        kcal: 90, best: false, starred: false)
                }),
        ],
        noMatches: false, packagedFoods: true, completions: ["greek yogurt"], quickAdd: MacroQuickAddDraft(name: "Greek", kcal: "90"),
        tray: MacroMealTray(
            name: "Porridge", startMillis: HandLog.at(8), names: ["Oats", "Milk"], fullNames: ["Oats, rolled", "Milk, whole"], kcal: 320))

    /// Nothing typed on Monday, December 14, 2026 at 09:00: `macro-logger-suggested.json`, and Kotlin's fixture too.
    static func contractSuggested() throws -> MacroLoggerScreen {
        var usual = (2...4).map { HandLog.food("Oatmeal", 320, at: HandLog.at(9, daysAgo: $0), id: contractID($0)) }
        usual.append(HandLog.food("Apples, raw", 95, at: HandLog.at(9, 5, daysAgo: 2), id: contractID(7)))
        let porridge = SavedMeal(
            id: contractID(8), name: "Porridge",
            foods: [HandLog.food("Oats", 300, at: HandLog.at(8), id: contractID(9)), HandLog.food("Milk", 60, at: HandLog.at(8), id: contractID(10))])
        var screen = try HandLog.logger(try HandLog.app(usual, meals: [porridge]))
        // An answer's own id is another each time.
        let answer = try #require(screen.groups.first?.rows.first?.id.split(separator: "/").first)
        for group in screen.groups.indices {
            for row in screen.groups[group].rows.indices {
                screen.groups[group].rows[row].id = screen.groups[group].rows[row].id
                    .replacingOccurrences(of: answer, with: "B81F6C3E-7D05-4E92-A1C4-2F9E50D7836B")
            }
        }
        return screen
    }
}

/// An id that's the same in every run: "00000000-0000-0000-0000-000000000001".
func contractID(_ number: Int) -> UUID {
    UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, UInt8(number)))
}

extension MacroLogDay {
    private static func food(
        _ number: Int, _ name: String, _ kcal: Double, _ amount: String, at millis: Int64, logged: Int64? = nil
    ) -> FoodEntry {
        var food = HandLog.food(name, kcal, at: millis, id: contractID(number), logged: logged)
        food.amountLabel = amount
        return food
    }

    /// Monday, December 14, 2026 at 09:00 under a coach's targets: breakfast eaten, dinner logged for later, and a chip of each kind.
    /// `macro-log-day.json`, and Kotlin's fixture too.
    static func contractToday() throws -> MacroLogDay {
        let wrap = [
            food(5, "Tortillas, ready-to-bake or -fry, flour", 220, "1 tortilla", at: HandLog.at(9, 20, daysAgo: 5)),
            food(6, "Egg, whole, cooked, scrambled", 140, "2 eggs", at: HandLog.at(9, 21, daysAgo: 5)),
        ]
        var meal = SavedMeal(name: "Breakfast wrap", from: wrap, updatedAt: wrap[1].date)
        meal.id = contractID(20)
        var dinner = food(3, "Salmon and rice", 650, "1 serving", at: HandLog.at(19), logged: HandLog.at(8))
        dinner.confidence = 0.6
        let app = try HandLog.app(
            [
                dinner, food(1, "Yogurt, Greek, plain, nonfat", 165, "170 g", at: HandLog.at(7)),
                food(2, "Blueberries, raw", 60, "100 g", at: HandLog.at(7, 1)),
                food(4, "Oatmeal", 320, "1 bowl", at: HandLog.at(8, 50, daysAgo: 2)),
                food(7, "Milk, whole", 120, "1 cup", at: HandLog.at(8, 51, daysAgo: 2)),
            ] + wrap, meals: [meal])
        let moment = try HandLog.moment()
        let analysis = try #require(app.analysed(at: moment).analysed.analysis)
        var own = OwnTargets.record(MacroTargets.grams(protein: 180, carbs: 210, fat: 60), analysis, today: moment.today)
        own.updatedAt = moment.now
        try app.put([own], moment)
        var day = try HandLog.day(app)
        // Breakfast has none before it. This one does, so that the file names it.
        let breakfast = try #require(day.items.firstIndex { $0.meal != nil })
        day.items[breakfast].meal?.gap = MacroGap(lasted: MacroDuration(hours: 3, minutes: 20), band: "spaced", label: "3–5 h")
        return day
    }

    /// The Sunday before, with its usual breakfast and lunch still to catch up: `macro-log-day-past.json`, and Kotlin's fixture too.
    static func contractYesterday() throws -> MacroLogDay {
        let usual = (2...6).flatMap { ago in
            [
                food(ago * 10, "Oatmeal", 320, "1 bowl", at: HandLog.at(8, daysAgo: ago)),
                food(ago * 10 + 1, "Soup, lentil", 310, "1 bowl", at: HandLog.at(12, 30, daysAgo: ago)),
                food(ago * 10 + 2, "Bread, rye", 90, "1 slice", at: HandLog.at(12, 31, daysAgo: ago)),
            ]
        }
        let snack = food(1, "Apples, raw", 95, "1 apple", at: HandLog.at(15, 10, daysAgo: 1))
        let app = try HandLog.app(usual + [snack])
        // With carbs and fat hidden, which leaves them out of the file.
        var settings = try #require(try app.database.all(MacroSettings.self).first)
        settings.showAllMacros = false
        settings.updatedAt = MacroCoreSuites.MacroAppTests.date(HandLog.now)
        try app.put([settings], try HandLog.moment())
        return try HandLog.day(app, HandLog.yesterday)
    }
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

// MARK: Plan

extension MacroReplanRequest {
    /// The sheet turned round with the offer it had: `macro-replan-request.json`, and Kotlin's fixture too.
    static let contractHeld = MacroReplanRequest(held: contractID(1).uuidString)
}

extension MacroChooserRequest {
    /// `macro-chooser-request.json`, and Kotlin's fixture too.
    static let contractOver = MacroChooserRequest(over: contractID(1).uuidString)
}

extension MacroPlanStart {
    /// Four weeks of mini-cut over an offer: `macro-plan-start.json`, and Kotlin's fixture too.
    static let contractMiniCut = MacroPlanStart(action: contractID(4).uuidString, offer: contractID(1).uuidString, choice: "weeks.4")
}

extension MacroPlanResult {
    /// `macro-plan-result.json`, and Kotlin's fixture too.
    static let contractSaved = MacroPlanResult(
        result: MacroPlanResultKind.saved.rawValue, finished: [contractID(4).uuidString], status: .contractOnboarded)
}

extension MacroPlanChange {
    /// Keep my plan: `macro-plan-change.json`, and Kotlin's fixture too.
    static let contractKeepPlan = MacroPlanChange(
        action: contractID(4).uuidString, kind: MacroPlanChangeKind.keepPlan.rawValue, of: HandPlan.checkInID())
}

extension MacroWeekAnswer {
    /// `macro-week-answer.json`, and Kotlin's fixture too.
    static let contractHunger = MacroWeekAnswer(
        action: contractID(4).uuidString, checkIn: HandPlan.checkInID(), question: "hunger", choice: "aLot")
}

extension MacroCheckInsScreen {
    /// The third week of a cut, on a coach's numbers since the Tuesday, with last week answered and one question of this one's:
    /// `macro-check-ins.json`, and Kotlin's fixture too.
    static func contractAsking() throws -> MacroCheckInsScreen {
        let app = try HandPlan.cutting(own: true)
        var last = try #require(try PlanStored(app).checkIns(on: HandPlan.day(-7)).last)
        last.answers = WeekAnswers(hunger: .aLot, keepGoing: .yes)
        last.updatedAt = HandPlan.MacroAppTests.date(HandLog.now - 1)
        try app.database.save([last])
        _ = try HandPlan.checkIns(app)
        _ = try HandPlan.answer(app, "tiredness", "fine")
        return try HandPlan.checkIns(app)
    }
}

extension MacroOffer {
    /// The offer under an id that's the same in every run.
    fileprivate func pinned() -> MacroOffer {
        var offer = self
        offer.id = contractID(1).uuidString
        return offer
    }
}

extension MacroPlanScreen {
    /// The page with its offers' ids pinned; a plan's own is given where it's made. No page has two offers.
    private func pinned() -> MacroPlanScreen {
        var screen = self
        screen.check = check?.pinned()
        screen.next = next?.pinned()
        screen.recommendation = recommendation?.pinned()
        return screen
    }

    /// The ninth day of the assessment: `macro-plan-assessment.json`, and Kotlin's fixture too.
    static func contractAssessment() throws -> MacroPlanScreen {
        try HandPlan.plan(try MacroCoreSuites.MacroTodayTests.setUp(at: HandLog.at(9, daysAgo: 8))).pinned()
    }

    /// The sample person on the Monday evening, their assessment over: `macro-plan-ready.json`, and Kotlin's fixture too.
    static func contractReady() throws -> MacroPlanScreen {
        let app = try MacroCoreSuites.MacroSampleTests.app()
        try MacroCoreSuites.MacroSampleTests.run(MacroCoreSuites.MacroSampleTests.seed(), on: app)
        return try HandPlan.plan(app, at: MacroCoreSuites.MacroSampleTests.evening).pinned()
    }

    /// Sunday, December 20, 2026, the last day of the week a cut was decided in, made for goals the person has changed since, with
    /// Monday's numbers there: `macro-plan-running.json`, and Kotlin's fixture too. The page was read on the Monday before, which
    /// made that week's check-in; Sunday's then is next week's.
    static func contractRunning() throws -> MacroPlanScreen {
        let app = try HandPlan.deciding(goals: [.leaner, .stronger], id: contractID(2), through: 6)
        _ = try HandPlan.plan(app)
        return try HandPlan.sixCentimetresToGo(app, at: HandLog.at(9, daysAgo: -6)).pinned()
    }

    /// A slow gain on a coach's numbers, going up too fast: `macro-plan-own.json`, and Kotlin's fixture too.
    static func contractOwn() throws -> MacroPlanScreen { try HandPlan.plan(try HandPlan.gainingFast(own: true)).pinned() }

    /// Ill, the day after a plan's last phase: `macro-plan-finished.json`, and Kotlin's fixture too.
    static func contractFinished() throws -> MacroPlanScreen {
        let app = try HandPlan.app(HandPlan.made([(.maintenance, 4)], from: -28))
        let ill = LifeModePeriod(
            id: contractID(3), kind: .illness(.aboveNeck), start: HandPlan.day(-1), createdBy: .macroTrack,
            updatedAt: HandPlan.MacroAppTests.date(HandLog.now))
        let away = LifeModePeriod(
            id: contractID(4), kind: .vacation, start: HandPlan.day(21), end: HandPlan.day(27), createdBy: .macroTrack,
            updatedAt: HandPlan.MacroAppTests.date(HandLog.now))
        try app.database.save([LifeModeRecord(ill), LifeModeRecord(away)])
        return try HandPlan.plan(app).pinned()
    }
}

extension MacroReplanScreen {
    /// Replan in the second week of a cut: `macro-replan.json`, and Kotlin's fixture too.
    static func contractReplan() throws -> MacroReplanScreen {
        let app = try HandPlan.app(HandPlan.made([(.cut, 8)], from: -7, managed: true, goals: [.leaner]))
        return MacroReplanScreen(offer: try HandPlan.replan(app)?.pinned())
    }
}

extension MacroChooserScreen {
    /// The phases over the recommendation, and with a `trip` a vacation three weeks out: `macro-chooser.json` and
    /// `macro-chooser-trip.json`, and Kotlin's fixtures too.
    static func contract(trip: Bool) throws -> MacroChooserScreen {
        let app = try HandPlan.app()
        if trip {
            let away = LifeModePeriod(
                id: contractID(3), kind: .vacation, start: HandPlan.day(21), end: HandPlan.day(28), createdBy: .macroTrack,
                updatedAt: HandPlan.MacroAppTests.date(HandLog.now))
            try app.database.save([LifeModeRecord(away)])
        }
        let offer = try #require(try HandPlan.plan(app).recommendation)
        var screen = try HandPlan.chooser(app, over: offer.id)
        screen.over = contractID(1).uuidString
        return screen
    }
}

extension MacroTargetsRequest {
    static let contractTyping = MacroTargetsRequest(
        setup: .contractPerson,
        draft: MacroTargetsDraft(
            numbers: MacroTargetNumbers(kcal: 2_460, protein: 180, carbs: 285, fat: 67), base: HandTargets.coach, field: "kcal", text: "2460"),
        edit: MacroTargetsEdit(kind: "nudge", field: "protein", text: "178", direction: -1))
}

extension MacroTargetsSave {
    static let contractCoach = MacroTargetsSave(action: "0C1F6A92-7B1E-4E0B-8E57-3D3B1C6E9A21", numbers: HandTargets.coach)
}

extension MacroOnboardingFinish {
    static let contractCoach = MacroOnboardingFinish(answers: .contractPerson, own: HandTargets.coach)
}

/// The id of an action, and of what it's for, in the files.
let contractAction = "0C1F6A92-7B1E-4E0B-8E57-3D3B1C6E9A21"

extension MacroShapeRow {
    /// Vitality and Discipline, which Stadig Macro measures, and Stadig Lift's four with no score.
    static let contractFood = MacroShapeRow(
        axes: MacroShapeAxis.contract(vitality: 92, discipline: 28),
        known: [MacroShapeScore(label: "Vitality", score: 92), MacroShapeScore(label: "Discipline", score: 28)])

    /// Before there's a score.
    static let contractNone = MacroShapeRow(axes: MacroShapeAxis.contract(vitality: nil, discipline: nil), known: [])
}

extension MacroShapeAxis {
    static func contract(vitality: Int?, discipline: Int?, earlier: (vitality: Int, discipline: Int)? = nil) -> [MacroShapeAxis] {
        [
            MacroShapeAxis(stat: "strength", label: "Strength", app: "lift"), MacroShapeAxis(stat: "endurance", label: "Endurance", app: "lift"),
            MacroShapeAxis(stat: "agility", label: "Agility", app: "lift"),
            MacroShapeAxis(stat: "vitality", label: "Vitality", score: vitality, earlier: earlier?.vitality, app: "macro"),
            MacroShapeAxis(
                stat: "discipline", label: "Discipline", score: discipline, earlier: earlier?.discipline, app: discipline == nil ? "lift" : "macro"),
            MacroShapeAxis(stat: "physique", label: "Physique", app: "lift"),
        ]
    }
}

extension MacroProgressScreen {
    /// In a cut that began last Monday and goes the wrong way, over two months, with a day that had no reading: `macro-progress.json`.
    static let contractCut = MacroProgressScreen(
        revision: 12, analysis: 7, today: "2026-12-14", range: 60, place: MacroProgressPlace(kind: "phase", label: "Cut", n: 2, of: 4),
        shape: .contractFood,
        weight: MacroWeightCard(
            latest: MacroWeight(text: "82.3", unit: "kg"), weekly: MacroWeight(text: "+0.20", unit: "kg"), verdict: "offCourse",
            sentence: MacroPaceSentence(kind: "offCourse", target: MacroWeight(text: "80.5", unit: "kg"), day: "2027-01-03", phase: "cut"),
            chart: MacroWeightChart(
                points: [
                    MacroWeightPoint(x: 0, trend: 0.25, scale: 0.375), MacroWeightPoint(x: 0.5, trend: 0.5),
                    MacroWeightPoint(x: 1, trend: 0.75, scale: 0.625),
                ],
                marks: [MacroChartMark(y: 0.25, text: "81.5"), MacroChartMark(y: 0.5, text: "82"), MacroChartMark(y: 0.75, text: "82.5")],
                first: "2026-10-15", middle: "2026-11-14", from: MacroWeight(text: "81.5", unit: "kg"), to: MacroWeight(text: "82.5", unit: "kg")),
            misreads: 2),
        calories: MacroCaloriesCard(
            days: [
                MacroCalorieDay(full: false), MacroCalorieDay(full: true), MacroCalorieDay(share: 1, full: true),
                MacroCalorieDay(share: 0.25, full: false),
            ], full: 1, partial: 1, maintenance: 2_540, maintenanceY: 0.8125, target: 2_040, targetY: 0.625,
            began: MacroPhaseBegan(phase: "Cut", kind: "date", day: "2026-12-07")),
        discipline: MacroDisciplineCard(
            percent: 92, share: 0.92, mark: 0.8, below: false, band: "In the zone", note: "Steady. There's no extra credit past 90%.", logged: 96),
        quality: .contractOver, mealTiming: .contractWeek, nutrients: .contractReady)

    /// The ninth day of the assessment, with weigh-ins and no phase: `macro-progress-assessment.json`.
    static let contractAssessment = MacroProgressScreen(
        revision: 5, analysis: 4, today: "2026-12-14", range: 30, place: MacroProgressPlace(kind: "assessment", n: 9, of: 21),
        shape: .contractFood,
        weight: MacroWeightCard(
            latest: MacroWeight(text: "181.4", unit: "lb"), weekly: MacroWeight(text: "-0.40", unit: "lb"),
            sentence: MacroPaceSentence(kind: "swings"), misreads: 0),
        calories: MacroCaloriesCard(
            days: [MacroCalorieDay(share: 0.5, full: true), MacroCalorieDay(full: false)], full: 1, partial: 0, maintenance: 2_670, maintenanceY: 1),
        discipline: MacroDisciplineCard(
            percent: 55, share: 0.55, mark: 0.8, below: true, band: "Below the zone", note: "Below the zone.", logged: 32),
        quality: .contractUnknown, mealTiming: .contractWaiting, nutrients: .contractWaiting)

    /// Just set up: `macro-progress-first-day.json`.
    static let contractFirstDay = MacroProgressScreen(
        revision: 2, analysis: 1, today: "2026-12-14", range: 60, place: MacroProgressPlace(kind: "assessment", n: 1, of: 21), shape: .contractNone,
        weight: MacroWeightCard(latest: MacroWeight(text: "82", unit: "kg"), misreads: 0),
        calories: MacroCaloriesCard(days: [MacroCalorieDay(full: false)], full: 0, partial: 0, maintenance: 2_670, maintenanceY: 1),
        discipline: MacroDisciplineCard(share: 0, mark: 0.8, below: false, note: "Nothing planned yet."), quality: .contractWaiting,
        nutrients: .contractWaiting)

    /// On targets of their own, losing at the pace they aim for: `macro-progress-own.json`.
    static let contractOwn = MacroProgressScreen(
        revision: 31, analysis: 20, today: "2026-12-14", range: 365, place: MacroProgressPlace(kind: "trend"), shape: .contractFood,
        weight: MacroWeightCard(
            latest: MacroWeight(text: "82.3", unit: "kg"), weekly: MacroWeight(text: "-0.45", unit: "kg"), verdict: "onPace",
            sentence: MacroPaceSentence(kind: "ownOnPace", rate: MacroWeight(text: "-0.40", unit: "kg")), misreads: 1),
        calories: MacroCaloriesCard(
            days: [MacroCalorieDay(share: 0.75, full: true)], full: 1, partial: 0, maintenance: 2_540, maintenanceY: 1, target: 2_100, targetY: 0.875,
            began: MacroPhaseBegan(phase: "Lean bulk", kind: "yesterday", day: "2026-12-13")),
        discipline: MacroDisciplineCard(percent: 80, share: 0.8, mark: 0.8, below: false, band: "In the zone", note: "In the zone.", logged: 100))
}

extension MacroMealTimingCard {
    /// A week of a lean bulk with everything there is to say, its last meal after bedtime as often as not.
    fileprivate static let contractWeek = MacroMealTimingCard(
        ready: true,
        bands: [
            MacroGapCount(band: "close", label: "Under 2 h", count: 1, share: 0.125),
            MacroGapCount(band: "spaced", label: "3–5 h", count: 7, share: 0.875),
        ], mealsADay: "3.4", gap: MacroDuration(hours: 3, minutes: 50), overnight: MacroDuration(hours: 12, minutes: 30),
        window: MacroDuration(hours: 10, minutes: 5), toBed: MacroDuration(minutes: 40), isAfterBed: true, proteinGrams: 35,
        proteinMeals: "2.6",
        advice: MacroTimingAdvice(
            kind: "proteinMeals", title: "Spread protein over more meals", detail: "Muscle answers each meal's protein for a few hours."),
        fasts: [
            MacroPastFast(
                id: "3F2504E0-4F89-41D3-9A0C-0305E82C3301", lasted: MacroDuration(days: 2, hours: 4), goal: MacroGoal(hours: 48, days: 2),
                start: MacroMoment(millis: 1_796_600_000_000, onToday: false), day: "2026-12-06", reached: true)
        ])

    /// Two days that count, and no fast yet.
    fileprivate static let contractWaiting = MacroMealTimingCard(ready: false, bands: [], isAfterBed: false, fasts: [])
}

extension MacroShapeScreen {
    /// Two scores since October, one up and one down: `macro-shape.json`.
    static let contractFood = MacroShapeScreen(
        revision: 12, analysis: 7, today: "2026-12-14", known: 2,
        axes: MacroShapeAxis.contract(vitality: 92, discipline: 28, earlier: (vitality: 71, discipline: 40)),
        rows: [
            MacroShapeLine(
                stat: "vitality", label: "Vitality", score: 92, app: "macro", lifts: false, says: "Logged 96% of days",
                change: MacroScoreChange(points: 12, period: "since", since: MacroSince(month: "2025-10-01", withYear: true))),
            MacroShapeLine(
                stat: "discipline", label: "Discipline", score: 28, app: "macro", lifts: false, says: "Nutrition 28%",
                change: MacroScoreChange(points: -1, period: "thisMonth")),
            MacroShapeLine(
                stat: "strength", label: "Strength", app: "lift", lifts: true, says: "Nothing from Stadig Lift yet"),
        ], earlier: MacroSince(month: "2026-10-01", withYear: false))

    /// Just set up: `macro-shape-first-day.json`.
    static let contractFirstDay = MacroShapeScreen(
        revision: 2, analysis: 1, today: "2026-12-14", known: 0, axes: MacroShapeAxis.contract(vitality: nil, discipline: nil),
        rows: [
            MacroShapeLine(stat: "vitality", label: "Vitality", app: "macro", lifts: false, says: "Nothing from Stadig Macro yet")
        ])

    /// All six known, so that none is counted, as nobody's are until Stadig Lift's are read here: `macro-shape-whole.json`.
    static let contractWhole = MacroShapeScreen(
        revision: 12, analysis: 7, today: "2026-12-14",
        axes: MacroShapeAxis.contract(vitality: 92, discipline: 81).map { axis in
            var axis = axis
            axis.score = axis.score ?? 60
            return axis
        },
        rows: [
            MacroShapeLine(
                stat: "strength", label: "Strength", score: 60, app: "lift", lifts: false, says: "Intermediate",
                change: MacroScoreChange(points: 0, period: "thisMonth"))
        ])
}

extension MacroSettingsScreen {
    /// With every setting changed, Log's hours the wrong way round, and a bedtime at eleven: `macro-settings-screen.json`, and Kotlin's fixture
    /// too.
    static let contractChanged: MacroSettingsScreen = {
        var settings = MacroSettings(dietHistory: .longCut, showAllMacros: false)
        settings.logFirstHour = 22
        settings.logLastHour = 5
        settings.doseTimes = [.bedtime: 23 * 60]
        return MacroSettingsScreen(settings, status: .contractOnboarded)
    }()
}

extension MacroFoodData {
    /// Two lists, one with an address in its notice and one with two: `macro-food-data.json`.
    static let contractBoth = MacroFoodData(
        sources: [
            MacroFoodSource(
                name: "USDA FoodData Central", foods: 7_834, license: "Public domain", attribution: "A list of foods. example.org/foods",
                links: [MacroLink(title: "Foods", url: "https://example.org/foods")]),
            MacroFoodSource(
                name: "Open Food Facts", foods: 120_000, license: "An open licence", attribution: "Packaged foods, from their labels.",
                links: [
                    MacroLink(title: "Packaged foods", url: "https://example.org/packaged"),
                    MacroLink(title: "Licence", url: "https://example.org/licence"),
                ]),
        ],
        packagedFoods: true,
        labels: MacroLabelSource(
            name: "NIH Dietary Supplement Label Database", labels: 127_659, license: "Public domain", attribution: "Labels of supplements.",
            links: [MacroLink(title: "Labels", url: "https://example.org/labels")]))
}

extension SourcesView {
    /// A page's topic with two studies, one with no year, and another the rest of the list has: `macro-sources.json`.
    static let contractTwo = SourcesView(
        topics: [
            SourceTopicView(
                title: "Calorie targets", summary: "Your maintenance, from what you eat and weigh.",
                citations: [
                    CitationView(title: "Energy at rest", authors: "Hansen et al.", published: "J Nutrition, 2018", url: "https://example.org/rest"),
                    CitationView(title: "Guidelines", authors: "A health body", published: "example.org", url: "https://example.org/guidelines"),
                ])
        ],
        others: [
            SourceTopicView(
                title: "Caffeine", summary: "How long it stays with you.",
                citations: [
                    CitationView(title: "Caffeine and sleep", authors: "Berg", published: "Sleep Rev, 2020", url: "https://example.org/sleep")
                ])
        ])
}

extension MacroTrackerNews {
    /// In `macro-receipt.json`. A receipt says one thing of what's tracked; this has them all, so that the file names every field.
    static let contractEveryField = MacroTrackerNews(
        volume: MacroQuantity(value: 8, unit: "fl oz"), doses: 2, time: "morning", serving: MacroServing(count: 0.5, unit: "tsp"),
        from: MacroMoment(millis: HandLog.at(20, 5, daysAgo: 1), onToday: false), goal: MacroGoal(hours: 16),
        lasted: MacroDuration(hours: 14, minutes: 20))
}

/// One of each tap on a fast's page: `macro-fast-requests.json`, and Kotlin's fixture too.
private struct MacroFastRequests: Codable, Equatable {
    var page: MacroFastRequest
    var start: MacroFastStart
    var end: MacroFastEnd
    var goal: MacroFastEdit
    var begin: MacroFastEdit
    var read: MacroFastEdit
    var delete: MacroFastDelete

    static let contractEach: MacroFastRequests = {
        let fast = contractID(30).uuidString
        let long = MacroFastDraft(goalHours: 36, fromLastMeal: false, startMillis: HandLog.at(23, 15, daysAgo: 1), read: true)
        return MacroFastRequests(
            page: MacroFastRequest(draft: MacroFastDraft(goalHours: 18, fromLastMeal: true, read: false)),
            start: MacroFastStart(action: contractAction, draft: long, atMillis: HandLog.now),
            end: MacroFastEnd(action: contractAction, id: fast, atMillis: HandLog.now),
            goal: MacroFastEdit(action: contractAction, id: fast, kind: "goal", goalHours: 18),
            begin: MacroFastEdit(action: contractAction, id: fast, kind: "start", startMillis: HandLog.at(20, 30, daysAgo: 1)),
            read: MacroFastEdit(action: contractAction, kind: "read"), delete: MacroFastDelete(action: contractAction, id: fast))
    }()
}

extension MacroFastScreen {
    private static func phases(_ present: Int?) -> [MacroFastPhase] {
        FastPhase.allCases.map { MacroFastPhase($0, in: present.flatMap(FastPhase.init)) }
    }

    private static let past = [
        MacroPastFast(
            id: contractID(31).uuidString, lasted: MacroDuration(hours: 16, minutes: 5), goal: MacroGoal(hours: 16),
            start: MacroMoment(millis: HandLog.at(19, 30, daysAgo: 3), onToday: false), day: "2026-12-11", reached: true),
        MacroPastFast(
            id: contractID(32).uuidString, lasted: MacroDuration(hours: 11), goal: MacroGoal(hours: 16),
            start: MacroMoment(millis: HandLog.at(20, daysAgo: 5), onToday: false), day: "2026-12-09", reached: false),
    ]

    /// Monday at 09:00, as it opens after a dinner at eight for somebody who weighs too little to be offered more than a day:
    /// `macro-fast-new.json`, and Kotlin's fixture too. The sentences are the engine's own, in all three.
    static let contractNew = MacroFastScreen(
        today: "2026-12-14", revision: 3, analysis: 2, asksAgainMillis: HandLog.at(20) + 1,
        new: MacroNewFast(
            draft: MacroFastDraft(goalHours: 16, fromLastMeal: true, startMillis: HandLog.now, read: false), goal: MacroGoal(hours: 16),
            chips: [13, 16, 18, 24].map { MacroGoal(hours: $0) }, less: 15, more: 17, hasMeal: true,
            start: MacroMoment(millis: HandLog.at(20, daysAgo: 1), onToday: false), earliestMillis: HandLog.at(20, daysAgo: 1), notes: [],
            caution: FastSafety.caution, canStart: true),
        block: FastSafety.Block.underweight(bmi: 17.9).reason(locale: MacroApp.plain), phases: phases(nil), caveat: FastPhase.caveat, past: past)

    /// One of four days in a lean bulk, from a start picked by hand, before the notes are read: `macro-fast-long.json`, and Kotlin's fixture
    /// too.
    static let contractLong = MacroFastScreen(
        today: "2026-12-14", revision: 3, analysis: 2, asksAgainMillis: HandLog.at(20) + 1,
        new: MacroNewFast(
            draft: MacroFastDraft(goalHours: 96, fromLastMeal: false, startMillis: HandLog.at(23, 15, daysAgo: 1), read: false),
            goal: MacroGoal(hours: 96, days: 4), chips: Fasting.presets.map { MacroGoal(hours: $0) }, less: 84, more: 108, hasMeal: true,
            start: MacroMoment(millis: HandLog.at(23, 15, daysAgo: 1), onToday: false), earliestMillis: HandLog.at(20, daysAgo: 1),
            notes: FastSafety.notes(goalHours: 96, phase: .leanBulk), salt: FastSafety.electrolytes(hours: 96), canStart: false),
        safety: .notes, phases: phases(nil), caveat: FastPhase.caveat, past: [])

    /// Forty hours into one of two days: `macro-fast-running.json`, and Kotlin's fixture too.
    static let contractRunning = MacroFastScreen(
        today: "2026-12-14", revision: 3, analysis: 2, asksAgainMillis: HandLog.at(9, 1),
        running: MacroRunningFast(
            id: contractID(30).uuidString, lasted: MacroDuration(hours: 40), fraction: 0.8333333333333334, goal: MacroGoal(hours: 48, days: 2),
            toGo: MacroDuration(hours: 8), less: 36, more: 60, start: MacroMoment(millis: HandLog.at(17, daysAgo: 2), onToday: false),
            earliestMillis: HandLog.at(17, daysAgo: 2), breaking: FastSafety.refeed(hours: 48), salt: FastSafety.electrolytes(hours: 40)),
        phases: phases(3), caveat: FastPhase.caveat, past: past)
}

extension MacroTrackers {
    /// A Monday morning in a long fast, with coffee, two doses taken and one skipped: `macro-trackers.json`, and Kotlin's fixture too. No
    /// day says all of this at once (a past day's caffeine beside today's, advice of every kind, a fast and a last meal); this one does so
    /// that the file names every field.
    static let contractEveryField = MacroTrackers(
        revision: 3, analysis: 2, today: "2026-12-14", day: "2026-12-14", past: false, asksAgainMillis: HandLog.at(9, 1),
        drinks: MacroDrinks(
            total: MacroQuantity(value: 1.1, unit: "L"), target: MacroQuantity(value: 3, unit: "L"),
            fromDrinks: MacroQuantity(value: 330, unit: "ml"), fraction: 0.36, tileTotal: 1.08, tileTarget: 3, tileUnit: "L",
            glasses: [
                MacroGlass(ml: 250, name: "Glass", volume: MacroQuantity(value: 250, unit: "ml")),
                MacroGlass(ml: 236.6, size: MacroQuantity(value: 8, unit: "oz"), volume: MacroQuantity(value: 8, unit: "fl oz")),
            ],
            caffeine: MacroCaffeineDay(total: 285, limit: 320, fraction: 0.890625, over: false, lastMillis: HandLog.at(8, 40), atBedtime: 51),
            caffeineTaken: 190,
            advice: MacroCaffeineAdvice(
                kind: "step", mg: 320, goal: 100, day: "2027-01-04", bedtimeMillis: HandLog.at(22, 30), cutoffMillis: HandLog.at(14, 30)),
            cuttingBack: true, quick: [MacroQuickDrink(id: "green-tea", kind: "green-tea", name: "Green tea")],
            usual: [MacroUsualDrink(id: "cold brew", name: "Cold brew", amount: "1 can")]),
        doses: MacroDoses(
            taken: 2, skipped: 1, open: 1, allMarked: false, count: 1,
            times: [
                MacroDoseTime(
                    time: "morning", label: "Morning", isNow: true, done: 1, total: 1, open: 0,
                    doses: [
                        MacroDueDose(
                            supplement: contractID(1).uuidString, dose: contractID(11).uuidString, name: "Fish oil",
                            serving: MacroServing(count: 2, unit: "softgels"), state: "taken", takenMillis: HandLog.at(8, 5))
                    ]),
                MacroDoseTime(
                    time: "bedtime", label: "Bedtime", isNow: false, done: 0, total: 1, open: 1,
                    doses: [
                        MacroDueDose(
                            supplement: contractID(2).uuidString, dose: contractID(12).uuidString, name: "Magnesium",
                            serving: MacroServing(count: 0.5, unit: "tsp"), state: "open")
                    ]),
            ],
            extras: [
                MacroExtraDose(
                    id: contractID(3).uuidString, name: "Vitamin C", serving: MacroServing(count: 1, unit: "tablet"),
                    takenMillis: HandLog.at(8, 50))
            ],
            openNames: ["Magnesium"], names: ["Fish oil", "Magnesium"],
            canTake: [MacroStackName(id: contractID(1).uuidString, name: "Fish oil", form: "softgel")]),
        lastMeal: MacroLastMeal(
            kind: "fasting", lasted: MacroDuration(days: 1, hours: 13, minutes: 10), fraction: 0.774, goal: MacroGoal(hours: 48, days: 2),
            goalReached: false, meal: "dinner", isNamed: true),
        overnight: MacroOvernight(
            lasted: MacroDuration(hours: 11, minutes: 30), from: MacroMoment(millis: HandLog.at(21, 10, daysAgo: 1), onToday: false),
            toMillis: HandLog.at(8, 40)))

    /// The day before, all of its doses marked and nothing drunk but water: `macro-trackers-past.json`, and Kotlin's fixture too.
    static let contractYesterday = MacroTrackers(
        revision: 3, analysis: 2, today: "2026-12-14", day: "2026-12-13", past: true,
        drinks: MacroDrinks(
            total: MacroQuantity(value: 500, unit: "ml"), target: MacroQuantity(value: 3, unit: "L"), fraction: 0.167, tileTotal: 0.5,
            tileTarget: 3, tileUnit: "L",
            glasses: [
                MacroGlass(ml: 250, name: "Glass", volume: MacroQuantity(value: 250, unit: "ml")),
                MacroGlass(ml: 500, name: "Bottle", volume: MacroQuantity(value: 500, unit: "ml")),
            ],
            cuttingBack: false, quick: [], usual: []),
        doses: MacroDoses(
            taken: 0, skipped: 1, open: 0, allMarked: true, count: 0,
            times: [
                MacroDoseTime(
                    time: "morning", label: "Morning", isNow: false, done: 1, total: 1, open: 0,
                    doses: [
                        MacroDueDose(
                            supplement: contractID(1).uuidString, dose: contractID(11).uuidString, name: "Fish oil",
                            serving: MacroServing(count: 2, unit: "softgels"), state: "skipped")
                    ])
            ],
            extras: [], openNames: [], names: ["Fish oil"],
            canTake: [MacroStackName(id: contractID(1).uuidString, name: "Fish oil", form: "softgel")]))
}
