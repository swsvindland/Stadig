import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

/// The life modes' calls as Kotlin makes them.
enum HandLife {
    static func sheet(
        _ app: MacroApp, start choice: String? = nil, id: String? = nil, _ draft: MacroLifeDraft? = nil, moved: String? = nil,
        at millis: Int64 = HandLog.now, zone: String = HandLog.newYork
    ) throws -> MacroLifeScreen {
        try #require(try answer(app, MacroLifeRequest(id: id, choice: choice, draft: draft, moved: moved), at: millis, zone: zone))
    }

    /// Nil for a period that has gone.
    static func answer(
        _ app: MacroApp, _ request: MacroLifeRequest, at millis: Int64 = HandLog.now, zone: String = HandLog.newYork
    ) throws -> MacroLifeScreen? {
        let json = try app.lifeModeJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: zone)
        let answer: MacroLifeAnswer = try HandLog.decode(json)
        return answer.screen
    }

    static func save(
        _ app: MacroApp, _ draft: MacroLifeDraft, _ kind: String = "save", action: String = UUID().uuidString, at millis: Int64 = HandLog.now,
        zone: String = HandLog.newYork
    ) throws -> String {
        let request = BridgeJSON.string(MacroLifeSave(action: action, kind: kind, draft: draft))
        let result: MacroPlanResult = try HandLog.decode(app.saveLifeModeJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
        return result.result
    }

    /// Every copy the store has, the deleted ones too.
    static func stored(_ app: MacroApp) throws -> [LifeModePeriod] { try app.database.all(LifeModeRecord.self).map(\.period) }

    /// Puts `period` in the store as another device would have.
    static func put(_ period: LifeModePeriod, in app: MacroApp) throws {
        try app.database.save([LifeModeRecord(period)])
        app.records = nil
    }
}

extension MacroCoreSuites {
    /// Away, ill or short of time, said on Plan. How a period's dates follow each other is SystemCore's (`LifeModeTests`), and what a day
    /// in one asks for is NutritionEngine's, so these are about whose period is changed, what of it, and that a page has it at once.
    @Suite("Life modes on Android")
    struct MacroLifeModeTests {
        private static let monday = HandLog.today

        private func period(_ kind: LifeModeKind, _ start: Int, _ end: Int?, by app: AppID = .macroTrack, at millis: Int64 = HandLog.now)
            -> LifeModePeriod
        {
            LifeModePeriod(
                kind: kind, start: HandPlan.day(start), end: end.map(HandPlan.day), createdBy: app, updatedAt: MacroAppTests.date(millis))
        }

        // MARK: The sheet

        @Test func aVacationRunsAWeekFromToday() throws {
            let app = try HandPlan.cutting()
            let away = try HandLife.sheet(app, start: "vacation")
            #expect(away.draft.start == Self.monday && away.draft.end == "2026-12-20" && away.until == "2026-12-20" && !away.draft.openEnded)
            #expect(away.kind == "vacation" && away.isNew && away.canSave && !away.allowsOpenEnd && !away.canEndToday)
            let ill = try HandLife.sheet(app, start: "ill")
            #expect(ill.kind == "illness" && ill.draft.end == nil && ill.draft.openEnded && ill.allowsOpenEnd && ill.until == "2026-12-20")
            let crunch = try HandLife.sheet(app, start: "crunch")
            #expect(crunch.kind == "crunch" && crunch.draft.end == "2026-12-20" && !crunch.allowsOpenEnd)
            #expect(Set([away, ill, crunch].map(\.draft.id)).count == 3)
            #expect(try HandLife.stored(app).isEmpty, "nothing keeps one until it's saved")
            for choice in ["injury", "illness", ""] { #expect(throws: MacroCoreError.self) { try HandLife.sheet(app, start: choice) } }
        }

        /// The day is the one where the person is, at an hour when it's another in UTC.
        @Test func todayIsWhereThePersonIs() throws {
            let app = try HandPlan.cutting()
            #expect(try HandLife.sheet(app, start: "vacation", at: HandLog.at(21)).draft.start == Self.monday)
            #expect(try HandLife.sheet(app, start: "vacation", zone: "Pacific/Auckland").draft.start == "2026-12-15")
        }

        @Test func movingTheStartPastTheEndTakesItAlong() throws {
            let app = try HandPlan.cutting()
            var sheet = try HandLife.sheet(app, start: "vacation")
            sheet.draft.start = "2026-12-28"
            sheet = try HandLife.sheet(app, sheet.draft, moved: "start")
            #expect(sheet.draft.start == "2026-12-28" && sheet.draft.end == "2026-12-28" && sheet.until == "2026-12-28" && sheet.canSave)
            sheet.draft.end = "2026-12-01"
            sheet = try HandLife.sheet(app, sheet.draft, moved: "end")
            #expect(sheet.draft.start == "2026-12-28" && sheet.draft.end == "2026-12-28", "never before the start")
            sheet.draft.end = "2027-01-03"
            #expect(try HandLife.sheet(app, sheet.draft, moved: "end").until == "2027-01-03")
            for moved in ["middle", ""] { #expect(throws: MacroCoreError.self) { try HandLife.sheet(app, sheet.draft, moved: moved) } }
        }

        /// The switch gives an illness the end its picker shows, and puts it away again without losing the day picked.
        @Test func anIllnessCanHaveAnEnd() throws {
            let app = try HandPlan.cutting()
            var sheet = try HandLife.sheet(app, start: "ill")
            sheet.draft.openEnded = false
            sheet = try HandLife.sheet(app, sheet.draft)
            #expect(sheet.canSave && sheet.until == "2026-12-20" && !sheet.draft.openEnded)
            sheet.draft.end = "2026-12-16"
            sheet = try HandLife.sheet(app, sheet.draft, moved: "end")
            sheet.draft.openEnded = true
            sheet = try HandLife.sheet(app, sheet.draft)
            #expect(sheet.draft.openEnded && sheet.until == "2026-12-16")
            sheet.draft.openEnded = false
            #expect(try HandLife.save(app, sheet.draft) == "saved")
            #expect(try HandLife.stored(app).map(\.end) == [HandPlan.day(2)])
            // A vacation can't be without one, whatever is sent.
            var away = try HandLife.sheet(app, start: "vacation").draft
            away.openEnded = true
            #expect(try !HandLife.sheet(app, away).draft.openEnded)
        }

        // MARK: Saving

        @Test func savingTwiceSavesOne() throws {
            let app = try HandPlan.cutting()
            let draft = try HandLife.sheet(app, start: "vacation").draft
            let action = UUID().uuidString
            #expect(try HandLife.save(app, draft, action: action) == "saved" && HandLife.save(app, draft, action: action) == "saved")
            #expect(try HandLife.save(app, draft) == "saved")
            let stored = try HandLife.stored(app)
            #expect(stored.map(\.id.uuidString) == [draft.id] && stored.first?.createdBy == .macroTrack)
            #expect(try HandPlan.plan(app).life == [MacroLifeRow(id: draft.id, kind: "vacation", label: "Vacation", end: "2026-12-20")])
        }

        @Test func oneThatFailedIsTriedAgain() throws {
            let app = try HandPlan.cutting()
            let draft = try HandLife.sheet(app, start: "ill").draft
            _ = try HandPlan.plan(app)
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLife.save(app, draft) }
            #expect(try HandPlan.plan(app).life == [])
            #expect(try HandLife.save(app, draft) == "saved")
            #expect(try HandPlan.plan(app).life?.map(\.end) == [nil])
        }

        @Test func endingTodayKeepsToday() throws {
            let app = try HandPlan.cutting()
            try HandLife.put(period(.vacation, -3, 4), in: app)
            let id = try #require(try HandPlan.plan(app).life?.first).id
            let sheet = try HandLife.sheet(app, id: id)
            #expect(!sheet.isNew && sheet.canEndToday && sheet.draft.choice == nil)
            #expect(try HandLife.save(app, sheet.draft, "endToday") == "saved")
            #expect(try HandLife.stored(app).map(\.end) == [HandPlan.day(0)])
            #expect(try HandPlan.plan(app).life?.map(\.end) == [Self.monday] && MacroTodayTests.today(app, HandLog.now).place.kind == "vacation")
            let tomorrow = HandLog.at(9, daysAgo: -1)
            #expect(try HandPlan.plan(app, at: tomorrow).life == [] && MacroTodayTests.today(app, tomorrow).place.kind != "vacation")
        }

        @Test func aPeriodAheadCanOnlyBeDeleted() throws {
            let app = try HandPlan.cutting()
            try HandLife.put(period(.vacation, 7, 13), in: app)
            let id = try #require(try HandPlan.plan(app).life?.first).id
            let sheet = try HandLife.sheet(app, id: id)
            #expect(!sheet.canEndToday)
            #expect(try HandLife.save(app, sheet.draft, "endToday") == "changed")
            #expect(try HandLife.stored(app).map(\.end) == [HandPlan.day(13)])
            #expect(try HandLife.save(app, sheet.draft, "delete") == "saved" && HandPlan.plan(app).life == [])
            #expect(try HandLife.stored(app).map(\.isDeleted) == [true], "the copy that says so stays, to reach the other devices")
            #expect(try HandLife.save(app, sheet.draft, "delete") == "nothing")
        }

        /// The Save was sent before the delete was answered, or the period was deleted elsewhere with its sheet open here.
        @Test func aLateSaveDoesntBringADeletedOneBack() throws {
            let app = try HandPlan.cutting()
            let new = try HandLife.sheet(app, start: "ill").draft
            #expect(try HandLife.save(app, new) == "saved")
            let there = try HandLife.sheet(app, id: new.id).draft
            #expect(try HandLife.save(app, there, "delete") == "saved")
            for (draft, kind) in [(new, "save"), (there, "save"), (new, "endToday"), (there, "endToday")] {
                #expect(try HandLife.save(app, draft, kind) == "nothing", "\(kind)")
            }
            #expect(try HandLife.stored(app).map(\.isDeleted) == [true] && HandPlan.plan(app).life == [])
            // A sheet that's open on it closes, and a row that was tapped as it went opens none.
            for request in [
                MacroLifeRequest(id: new.id, choice: nil, draft: nil, moved: nil), MacroLifeRequest(id: nil, choice: nil, draft: there, moved: nil),
                MacroLifeRequest(id: nil, choice: nil, draft: new, moved: "start"),
            ] {
                #expect(try HandLife.answer(app, request) == nil)
            }
        }

        @Test func aCopyStampedAheadIsStillChanged() throws {
            let app = try HandPlan.cutting()
            try HandLife.put(period(.illness(.systemic), -1, nil, at: HandLog.now + HandLog.hour), in: app)
            let id = try #require(try HandPlan.plan(app).life?.first).id
            #expect(try HandLife.save(app, HandLife.sheet(app, id: id).draft, "endToday") == "saved")
            #expect(try HandLife.stored(app).map(\.end) == [HandPlan.day(0)])
            #expect(try HandLife.save(app, HandLife.sheet(app, id: id).draft, "delete") == "saved")
            // When it was deleted is when the copy that says so was made, though the clock is behind the one it takes the place of.
            let gone = try #require(try HandLife.stored(app).first)
            #expect(gone.deletedAt == gone.updatedAt && gone.updatedAt > MacroAppTests.date(HandLog.now + HandLog.hour))
        }

        /// Only the dates are the sheet's: which illness it is, a crunch's dials and whose it is were set in Stadig Lift.
        @Test func theRestOfAPeriodSurvivesAnEdit() throws {
            let app = try HandPlan.cutting()
            let dials = CrunchDials(minutesAvailable: 20, equipment: .bodyweightOnly, food: .eatingOut, exemptFromDiscipline: true)
            let injury = Injury(parts: [InjuredPart(.knee, side: .left)], severity: .moderate, note: "Stairs", allowed: ["squat"])
            for kind in [LifeModeKind.illness(.aboveNeck), .crunch(dials), .injury(injury)] {
                let made = period(kind, -1, 6, by: .liftTrack)
                try HandLife.put(made, in: app)
                var sheet = try HandLife.sheet(app, id: made.id.uuidString)
                #expect(sheet.label == kind.label && sheet.draft.end == "2026-12-20")
                sheet.draft.end = "2026-12-22"
                sheet = try HandLife.sheet(app, sheet.draft, moved: "end")
                #expect(try HandLife.save(app, sheet.draft) == "saved")
                let kept = try #require(try HandLife.stored(app).first { $0.id == made.id })
                #expect(kept.kind == kind && kept.createdBy == .liftTrack)
                #expect(kept.start == HandPlan.day(-1) && kept.end == HandPlan.day(8))
            }
            #expect(try HandPlan.plan(app).life?.count == 3)
        }

        @Test func datesThatCantBeAreRefused() throws {
            let app = try HandPlan.cutting()
            var draft = try HandLife.sheet(app, start: "vacation").draft
            draft.end = "soon"
            #expect(throws: MacroCoreError.self) { try HandLife.save(app, draft) }
            draft.end = "2026-12-20"
            #expect(throws: MacroCoreError.self) { try HandLife.save(app, draft, "forget") }
            draft.id = "mine"
            #expect(throws: MacroCoreError.self) { try HandLife.save(app, draft) }
            #expect(try HandLife.stored(app).isEmpty)
        }

        // MARK: What it does

        @Test func anIllDayHasNoCalories() throws {
            let app = try HandPlan.cutting()
            #expect(try HandPlan.plan(app).targets?.kcal != nil)
            #expect(try HandLife.save(app, HandLife.sheet(app, start: "ill").draft) == "saved")
            let targets = try #require(try HandPlan.plan(app).targets)
            #expect(targets.kcal == nil && (targets.protein ?? 0) > 0)
            #expect(try MacroTodayTests.today(app, HandLog.now).place.kind == "ill")
        }

        @Test func aCrunchIsAtMaintenance() throws {
            let app = try HandPlan.cutting()
            #expect(try HandLife.save(app, HandLife.sheet(app, start: "crunch").draft) == "saved")
            let page = try HandPlan.plan(app)
            #expect(page.targets?.kcal != nil && page.targets?.kcal == page.maintenance?.kcal)
        }

        @Test func aVacationThreeWeeksOutIsATrip() throws {
            let app = try HandPlan.app()
            var sheet = try HandLife.sheet(app, start: "vacation")
            sheet.draft.start = HandPlan.day(21).iso
            sheet = try HandLife.sheet(app, sheet.draft, moved: "start")
            #expect(try HandLife.save(app, sheet.draft) == "saved")
            let offer = try #require(try HandPlan.plan(app).recommendation)
            let first = try #require(try HandPlan.chooser(app, over: offer.id).lengths.first)
            #expect(first.trip && first.chosen && first.end == HandPlan.day(20).iso)
        }
    }
}
