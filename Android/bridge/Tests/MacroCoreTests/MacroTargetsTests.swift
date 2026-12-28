import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

/// The targets sheet as Kotlin asks for it.
enum HandTargets {
    static func sheet(
        _ app: MacroApp, _ draft: MacroTargetsDraft? = nil, _ edit: MacroTargetsEdit? = nil, setup: MacroOnboardingAnswers? = nil,
        at millis: Int64 = HandLog.now
    ) throws -> MacroTargetsScreen {
        let request = BridgeJSON.string(MacroTargetsRequest(setup: setup, draft: draft, edit: edit))
        return try HandLog.decode(app.targetsJSON(requestJSON: request, nowMillis: millis, zoneID: HandLog.newYork))
    }

    static func save(
        _ app: MacroApp, _ numbers: MacroTargetNumbers?, action: String = UUID().uuidString, at millis: Int64 = HandLog.now
    ) throws -> String {
        let request = BridgeJSON.string(MacroTargetsSave(action: action, numbers: numbers))
        let result: MacroPlanResult = try HandLog.decode(app.saveTargetsJSON(requestJSON: request, nowMillis: millis, zoneID: HandLog.newYork))
        return result.result
    }

    static func type(_ field: String, _ text: String) -> MacroTargetsEdit { MacroTargetsEdit(kind: "type", field: field, text: text, direction: 0) }
    static func enter(_ field: String) -> MacroTargetsEdit { MacroTargetsEdit(kind: "enter", field: field, text: nil, direction: 0) }
    static func nudge(_ field: String, _ direction: Int) -> MacroTargetsEdit {
        MacroTargetsEdit(kind: "nudge", field: field, text: nil, direction: direction)
    }
    static let leave = MacroTargetsEdit(kind: "leave", field: nil, text: nil, direction: 0)
    static let reference = MacroTargetsEdit(kind: "reference", field: nil, text: nil, direction: 0)

    /// What the sheet has, as the numbers beside it are written.
    static func whole(_ sheet: MacroTargetsScreen) -> MacroWholeTargets { MacroWholeTargets(MacroTargets(sheet.draft.numbers)) }

    /// A coach's 180 g protein, 210 g carbs and 60 g fat.
    static let coach = MacroTargetNumbers(kcal: 2_100, protein: 180, carbs: 210, fat: 60)
}

extension MacroCoreSuites {
    /// The person's own targets, set on Plan and at the end of setup. What they do to each day is NutritionEngine's (`OwnTargetsTests`), and
    /// so is how the numbers follow each other (`TargetsDraftTests`).
    @Suite("Own targets on Android")
    struct MacroTargetsTests {
        static let sunday = HandLog.at(9, daysAgo: -6)
        static let monday = HandLog.at(9, daysAgo: -7)

        private func own(_ app: MacroApp) throws -> [CheckIn] { try PlanStored(app).checkIns.filter(\.isOwn) }

        // MARK: The sheet

        @Test func itOpensOnThePlansWithNothingToGoBackTo() throws {
            let app = try HandPlan.cutting()
            let plan = try #require(try HandPlan.plan(app).targets)
            let sheet = try HandTargets.sheet(app)
            #expect(sheet.source == "plan" && HandTargets.whole(sheet) == sheet.reference && sheet.reference.kcal == plan.kcal)
            #expect(sheet.gap == 0 && !sheet.canStartFrom && sheet.canSave && !sheet.canGoBack && sheet.problem == nil)
            #expect(sheet.fields.map(\.id) == ["kcal", "protein", "carbs", "fat"])
            #expect(sheet.fields.map(\.amount).dropFirst() == [try #require(plan.protein), try #require(plan.carbs), try #require(plan.fat)])
            #expect(sheet.fields[0].share == nil && sheet.fields[0].percent == nil)
            #expect((99...101).contains(sheet.fields.compactMap(\.percent).reduce(0, +)))
        }

        /// 57.5%, 20% and 22.5%: a half goes to the even percent, as the iPhone's sheet has it. The first is a hair less when it's
        /// multiplied out.
        @Test func aHalfPercentGoesToTheEvenOne() throws {
            let app = try HandPlan.cutting()
            var draft = try HandTargets.sheet(app).draft
            draft.numbers = MacroTargetNumbers(kcal: 1_600, protein: 230, carbs: 80, fat: 40)
            #expect(try HandTargets.sheet(app, draft).fields.map(\.percent) == [nil, 58, 20, 22])
        }

        /// The calories keep where the split was as they're typed, a keystroke at a time.
        @Test func typingGoesToSwiftAndBack() throws {
            let app = try HandPlan.cutting()
            let opened = try HandTargets.sheet(app)
            var sheet = try HandTargets.sheet(app, opened.draft, HandTargets.enter("kcal"))
            #expect(sheet.draft.field == "kcal" && sheet.draft.text == String(opened.fields[0].amount) && sheet.draft.numbers == opened.draft.numbers)
            for text in ["2", "24", "240", "2400"] { sheet = try HandTargets.sheet(app, sheet.draft, HandTargets.type("kcal", text)) }
            #expect(sheet.draft.text == "2400" && sheet.fields[0].amount == 2_400 && sheet.draft.base == opened.draft.numbers)
            // Straight there from the start is the same: a run of typing may skip to its last text.
            let atOnce = try HandTargets.sheet(app, opened.draft, HandTargets.type("kcal", "2400"))
            #expect(atOnce == sheet)
            #expect(sheet.fields[1].amount == opened.fields[1].amount, "protein stays")
            #expect(sheet.gap == 2_400 - sheet.reference.kcal && sheet.canStartFrom)

            sheet = try HandTargets.sheet(app, sheet.draft, HandTargets.leave)
            #expect(sheet.draft.field == nil && sheet.draft.text == nil && sheet.fields[0].amount == 2_400)
            sheet = try HandTargets.sheet(app, sheet.draft, HandTargets.reference)
            #expect(HandTargets.whole(sheet) == sheet.reference && sheet.draft.base == nil && !sheet.canStartFrom)
        }

        @Test func lettersLeaveTheNumbers() throws {
            let app = try HandPlan.cutting()
            let opened = try HandTargets.sheet(app)
            for (field, text) in [("protein", "lots"), ("kcal", ""), ("fat", "-5"), ("carbs", "1e3")] {
                let sheet = try HandTargets.sheet(app, opened.draft, HandTargets.type(field, text))
                #expect(sheet.draft.numbers == opened.draft.numbers && sheet.draft.text == text && sheet.canSave, "\(field) \(text)")
            }
        }

        @Test func aNorwegianCommaReads() throws {
            let app = try HandPlan.cutting()
            let opened = try HandTargets.sheet(app)
            let sheet = try HandTargets.sheet(app, opened.draft, HandTargets.type("fat", "62,5"))
            #expect(sheet.draft.numbers.fat == 62.5)
            // A grouping mark in the calories is no decimal one.
            #expect(try HandTargets.sheet(app, opened.draft, HandTargets.type("kcal", "2.400")).fields[0].amount == 2_400)
        }

        @Test func aStepGoesOntoRoundNumbers() throws {
            let app = try HandPlan.cutting()
            var draft = try HandTargets.sheet(app).draft
            draft.numbers = HandTargets.coach
            draft.numbers.protein = 178
            draft.field = "protein"
            draft.text = "178"
            let sheet = try HandTargets.sheet(app, draft, HandTargets.nudge("protein", 1))
            #expect(sheet.fields[1].amount == 180 && sheet.draft.field == nil && sheet.draft.text == nil)
            #expect(try HandTargets.sheet(app, sheet.draft, HandTargets.nudge("kcal", -1)).fields[0].amount == 2_050)
        }

        @Test func numbersThatCantBeSayWhy() throws {
            let app = try HandPlan.cutting()
            let opened = try HandTargets.sheet(app)
            let few = try HandTargets.sheet(app, opened.draft, HandTargets.type("kcal", "900"))
            #expect(few.problem == "At least 1,000 kcal a day." && !few.canSave)
            let before = try PlanStored(app)
            for numbers in [
                few.draft.numbers, MacroTargetNumbers(kcal: 2_100, protein: 180, carbs: 100, fat: 60),
                MacroTargetNumbers(kcal: 2_100, protein: -20, carbs: 410, fat: 60),
            ] {
                let error = #expect(throws: MacroCoreError.self) { try HandTargets.save(app, numbers) }
                guard case .invalidRequest(let said) = error else {
                    Issue.record("Expected .invalidRequest, got \(String(describing: error))")
                    return
                }
                #expect(!said.contains("2100") && !said.contains("900"), "the log isn't the place for them")
            }
            #expect(try PlanStored(app) == before)
        }

        /// The same calories with other grams are "the same as these", and there's still something to start again from.
        @Test func sameCaloriesOtherGramsStillOffersThem() throws {
            let app = try HandPlan.cutting()
            var draft = try HandTargets.sheet(app).draft
            draft.numbers.carbs -= 9
            draft.numbers.fat += 4
            let sheet = try HandTargets.sheet(app, draft)
            #expect(sheet.gap == 0 && sheet.canStartFrom)
        }

        // MARK: Saving

        @Test func savingPutsThemInForceTodayAndTheCheckInAway() throws {
            let app = try HandPlan.cutting()
            let plans = try HandTargets.sheet(app).reference
            #expect(try HandTargets.save(app, HandTargets.coach) == "saved")
            let page = try HandPlan.plan(app)
            #expect(page.targets?.kcal == 2_100 && page.targets?.own?.kcal == plans.kcal)
            let stored = try PlanStored(app)
            #expect(stored.checkIns(on: HandPlan.day(0)).map(\.kcal) == [2_100] && stored.settings?.checkInPutAway == HandPlan.day(0))
            #expect(try own(app).map(\.updatedAt) == [MacroAppTests.date(HandLog.now)])
            let sheet = try HandTargets.sheet(app)
            #expect(sheet.canGoBack && sheet.draft.numbers == HandTargets.coach && sheet.reference == plans && sheet.source == "plan")
        }

        /// On a Sunday the week's check-in is made already, dated Monday.
        @Test func onSundayMondaysFollows() throws {
            let app = try HandPlan.app(through: 6)
            let cut = HandPlan.made([(.cut, 12)], from: -14, managed: true, goals: [.leaner])
            try app.database.save([cut])
            try app.database.save([-14, -7, 0].map { HandPlan.checkIn($0, for: cut.phases[0]) })
            app.records = nil
            _ = try HandPlan.plan(app, at: Self.sunday)
            #expect(try !PlanStored(app).checkIns(on: HandPlan.day(7)).isEmpty, "made on the Sunday")
            #expect(try HandTargets.save(app, HandTargets.coach, at: Self.sunday) == "saved")
            let stored = try PlanStored(app)
            for day in [6, 7] { #expect(stored.checkIns(on: HandPlan.day(day)).map(\.kcal) == [2_100], "day \(day)") }
            #expect(stored.settings?.checkInPutAway == HandPlan.day(7))
            #expect(try HandPlan.plan(app, at: Self.monday).targets?.kcal == 2_100)
        }

        @Test func goingBackPutsThePlansInForce() throws {
            let app = try HandPlan.cutting()
            let plans = try HandTargets.sheet(app).reference
            _ = try HandTargets.save(app, HandTargets.coach)
            #expect(try HandTargets.save(app, nil) == "saved")
            let page = try HandPlan.plan(app)
            #expect(page.targets?.kcal == plans.kcal && page.targets?.own == nil)
            #expect(try own(app).isEmpty && !HandTargets.sheet(app).canGoBack)
            #expect(try HandTargets.save(app, nil) == "nothing", "they aren't on")
        }

        /// The assessment sets no calories, so theirs only go. The settings are as they were.
        @Test func goingBackInTheAssessmentLeavesNone() throws {
            let app = try HandLog.app()
            #expect(try HandTargets.sheet(app).source == "maintenance")
            _ = try HandTargets.save(app, HandTargets.coach)
            #expect(try own(app).count == 1)
            let settings = try PlanStored(app).settings
            #expect(try HandTargets.save(app, nil) == "saved")
            let stored = try PlanStored(app)
            #expect(stored.checkIns.isEmpty && stored.settings == settings)
            #expect(try HandTargets.sheet(app).source == "maintenance")
        }

        /// The one that went has a deletion of its own, from a clock ahead of this one.
        @Test func setAgainAfterGoingBackTheyLand() throws {
            let app = try HandLog.app()
            _ = try HandTargets.save(app, HandTargets.coach)
            let id = try #require(try own(app).first).id
            try app.database.delete(CheckIn.self, ids: [id], now: MacroAppTests.date(HandLog.now + MacroAppTests.day))
            app.records = nil
            #expect(try HandTargets.save(app, HandTargets.coach) == "saved")
            #expect(try own(app).map(\.kcal) == [2_100])
        }

        @Test func theWeeksCheckInKeepsThem() throws {
            let app = try HandPlan.cutting()
            _ = try HandTargets.save(app, HandTargets.coach)
            let page = try HandPlan.plan(app, at: Self.monday)
            #expect(page.targets?.kcal == 2_100)
            let week = try #require(try PlanStored(app).checkIns(on: HandPlan.day(7)).first)
            #expect(week.isOwn && week.plan != nil)
        }

        /// The targets are in and the settings aren't: the same tap finishes, and saves nothing twice.
        @Test func setTargetsThatFailedHalfWayAreFinished() throws {
            let app = try HandPlan.cutting()
            _ = try HandPlan.plan(app)
            let action = UUID().uuidString
            app.breakWrites(of: MacroSettings.self)
            #expect(throws: MacroCoreError.self) { try HandTargets.save(app, HandTargets.coach, action: action) }
            #expect(try own(app).count == 1 && PlanStored(app).settings?.checkInPutAway == nil)
            app.mend()
            #expect(try HandTargets.save(app, HandTargets.coach, action: action) == "saved")
            #expect(try own(app).count == 1 && PlanStored(app).settings?.checkInPutAway == HandPlan.day(0))
        }

        @Test func aDoubleTapSavesOnce() throws {
            let app = try HandPlan.cutting()
            let action = UUID().uuidString
            _ = try HandTargets.save(app, HandTargets.coach, action: action)
            let stored = try PlanStored(app)
            #expect(try HandTargets.save(app, HandTargets.coach, action: action, at: HandLog.now + 500) == "saved")
            #expect(try PlanStored(app) == stored)
        }

        // MARK: At the end of setup

        @Test func theSheetInSetupIsTheStartingPoint() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            let sheet = try HandTargets.sheet(app, setup: MacroAppTests.answers)
            #expect(sheet.source == "startingPoint" && HandTargets.whole(sheet) == sheet.reference && !sheet.canGoBack && sheet.canSave)
            var empty = MacroAppTests.answers
            empty.weightText = ""
            #expect(throws: MacroCoreError.self) { try HandTargets.sheet(app, setup: empty) }
            #expect(throws: MacroCoreError.self) { try HandTargets.sheet(app) }
        }

        @Test func setInSetupTheAssessmentRunsUnderThem() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            #expect(try MacroAppTests.finish(app, own: HandTargets.coach).onboarded)
            let only = try #require(try own(app).first)
            #expect(only.day == HandPlan.day(0) && only.kcal == 2_100 && only.plan == nil && only.updatedAt == MacroAppTests.date(HandLog.now))
            #expect(only.expenditure == (try HandTargets.sheet(app, setup: MacroAppTests.answers).draft.numbers.kcal))
            #expect(try HandPlan.plan(app).targets?.kcal == 2_100)
        }

        @Test func aFinishThatFailedIsTriedAgainWithOthers() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            app.beforeRead = { .storage("disk I/O error") }
            #expect(throws: MacroCoreError.self) { try MacroAppTests.finish(app, own: HandTargets.coach) }
            #expect(try own(app).map(\.kcal) == [2_100])
            app.beforeRead = nil
            let other = MacroTargetNumbers(kcal: 2_460, protein: 180, carbs: 300, fat: 60)
            #expect(try MacroAppTests.finish(app, MacroAppTests.answers, HandLog.now + 60_000, own: other).onboarded)
            #expect(try own(app).map(\.kcal) == [2_460])
        }

        /// The answers are in and the targets aren't. The same tap finishes, and so does the page's own button, which sends none.
        @Test(arguments: [HandTargets.coach, nil]) func aFinishThatFailedAtTheTargetsIsTriedAgain(own again: MacroTargetNumbers?) throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            app.breakWrites(of: CheckIn.self)
            #expect(throws: MacroCoreError.self) { try MacroAppTests.finish(app, own: HandTargets.coach) }
            #expect(try own(app).isEmpty && app.database.all(ProfileRecord.self).count == 1)
            app.mend()
            #expect(try MacroAppTests.finish(app, MacroAppTests.answers, HandLog.now + 60_000, own: again).onboarded)
            #expect(try own(app).map(\.kcal) == (again == nil ? [] : [2_100]))
            #expect(try HandPlan.plan(app).targets?.kcal == (again == nil ? nil : 2_100) && app.database.all(WeighIn.self).count == 1)
        }

        /// They backed out of the sheet and tapped the page's own button.
        @Test func backingOutOfThemAfterAFailureLeavesNone() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            app.beforeRead = { .storage("disk I/O error") }
            #expect(throws: MacroCoreError.self) { try MacroAppTests.finish(app, own: HandTargets.coach) }
            app.beforeRead = nil
            #expect(try MacroAppTests.finish(app, MacroAppTests.answers, HandLog.now + 60_000).onboarded)
            #expect(try own(app).isEmpty)
        }

        @Test func finishingTwiceSavesOnce() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try MacroAppTests.finish(app, own: HandTargets.coach)
            let stored = try PlanStored(app)
            try MacroAppTests.finish(app, MacroAppTests.answers, HandLog.now + 60_000)
            #expect(try PlanStored(app) == stored)
        }

        @Test func setupTakesNoTargetsTheSheetWouldnt() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            #expect(throws: MacroCoreError.self) {
                try MacroAppTests.finish(app, own: MacroTargetNumbers(kcal: 900, protein: 90, carbs: 80, fat: 24))
            }
            #expect(try !MacroAppTests.status(app).onboarded && app.database.all(ProfileRecord.self).isEmpty)
        }
    }
}
