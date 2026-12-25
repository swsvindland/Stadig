import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// A vacation, crunch mode, an injury or an illness, opened, changed, saved, ended and deleted (`SheetSuite`).
    @Suite("Today's life mode sheet")
    struct LifeModeSheetTests: SheetSuite {
        @discardableResult
        static func lifeMode(
            _ app: LiftApp, _ action: String = "show", period: String? = nil, choice: String? = nil, draft: LifeModeDraftView? = nil,
            moved: String? = nil, change: InjuryChangeView? = nil, query: String? = nil, at millis: Int64 = now
        ) throws -> LifeModeScreen {
            let request = LifeModeRequest(
                action: action, periodID: period, choice: choice, draft: draft, moved: moved, change: change, query: query)
            return try decoded(app.lifeModeJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: Today.oslo))
        }

        static func periods(_ app: LiftApp) throws -> [LifeModePeriod] { try app.database.all(LifeModeRecord.self).map(\.period) }

        /// An app with one period in it, and that period's sheet.
        static func opened(_ kind: LifeModeKind, _ start: Int, _ end: Int?) throws -> (app: LiftApp, stored: LifeModePeriod, sheet: LifeModeScreen) {
            let record = Today.lifeMode(kind, start, end)
            let app = try Today.setUp { try $0.save([record]) }
            return (app, record.period, try lifeMode(app, period: record.id.uuidString))
        }

        static let knee = Injury(parts: [InjuredPart(.knee, side: .left)], severity: .moderate)

        @Test func aNewVacationOpensAWeekOut() throws {
            let app = try Today.setUp()
            let before = app.revision
            let sheet = try Self.lifeMode(app, choice: "vacation")
            #expect(sheet.draft.kind == "vacation" && sheet.draft.start == "2026-12-23" && sheet.draft.end == "2026-12-29")
            #expect(sheet.until == "2026-12-29" && !sheet.draft.openEnded && !sheet.allowsOpenEnd)
            #expect(sheet.isNew && sheet.canSave && !sheet.canEnd && sheet.setAside == nil && sheet.done == nil)
            #expect(sheet.title == LifeModeKind.vacation.label)
            #expect(sheet.draft.crunch == nil && sheet.draft.injury == nil && sheet.draft.illness == nil)
            #expect(try app.revision == before && Self.periods(app).isEmpty, "opening it saves nothing")
        }

        @Test func eachKindOpensOnItsOwnPart() throws {
            let app = try Today.setUp()
            let crunch = try Self.lifeMode(app, choice: "crunch")
            #expect(crunch.draft.crunch == CrunchView(minutes: 20, equipment: "hotelGym", food: "mixed", exempt: false))
            #expect(
                crunch.draft.start == "2026-12-16" && crunch.draft.end == "2026-12-22" && !crunch.canEnd, "it isn't saved, so there's no end to it")
            let injury = try Self.lifeMode(app, choice: "injury")
            #expect(injury.draft.injury == InjuryDraftView(parts: [], severity: "mild", note: "", changes: []))
            #expect(injury.draft.openEnded && injury.allowsOpenEnd && injury.draft.end == nil && injury.until == "2026-12-22")
            let illness = try Self.lifeMode(app, choice: "illness")
            #expect(illness.draft.illness == "aboveNeck" && illness.canSave && illness.draft.openEnded)
        }

        @Test func theSheetsChoicesAreTheEngines() throws {
            let sheet = try Self.lifeMode(try Today.setUp(), choice: "injury")
            #expect(sheet.minutes == LifeModeChoice.crunchMinutes)
            #expect(sheet.equipment == EquipmentAccess.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) })
            #expect(sheet.food == FoodControl.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) })
            #expect(sheet.joints == Joint.allCases.map { JointOption(id: $0.rawValue, label: $0.label, paired: $0.isPaired) })
            #expect(sheet.sides == BodySide.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) })
            #expect(sheet.severities == InjurySeverity.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) })
            #expect(sheet.illnesses == IllnessKind.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: $0.detail) })
        }

        @Test func movingTheStartPastTheEndTakesTheEndAlong() throws {
            let app = try Today.setUp()
            let draft = try Self.lifeMode(app, choice: "vacation").draft
            let moved = try Self.lifeMode(app, draft: Self.with(draft) { $0.start = "2026-12-31" }, moved: "start")
            #expect(moved.draft.start == "2026-12-31" && moved.draft.end == "2026-12-31" && moved.until == "2026-12-31" && moved.canSave)
        }

        @Test func movingTheEndBeforeTheStartStopsAtTheStart() throws {
            let app = try Today.setUp()
            let draft = try Self.lifeMode(app, choice: "vacation").draft
            let moved = try Self.lifeMode(app, draft: Self.with(draft) { $0.end = "2026-12-20" }, moved: "end")
            #expect(moved.draft.start == "2026-12-23" && moved.draft.end == "2026-12-23")
        }

        @Test func anInjuryNeedsAPart() throws {
            let app = try Today.setUp()
            let empty = try Self.lifeMode(app, choice: "injury")
            #expect(!empty.canSave && empty.setAside == nil)
            // Asked to save it all the same, nothing is saved and the sheet stays.
            let refused = try Self.lifeMode(app, "save", draft: empty.draft)
            #expect(try refused.done == nil && Self.periods(app).isEmpty)
            let draft = Self.with(empty.draft) { $0.injury?.parts = [InjuredPartView(joint: "knee", side: "left")] }
            let hurt = try Self.lifeMode(app, draft: draft)
            #expect(hurt.canSave && (hurt.setAside ?? 0) > 0)
            #expect(hurt.setAside == Injury(parts: [InjuredPart(.knee, side: .left)], severity: .mild).setAside(from: app.catalog).count)
            // There's one lower back, whichever side is said.
            let back = try Self.lifeMode(app, draft: Self.with(draft) { $0.injury?.parts = [InjuredPartView(joint: "lowerBack", side: "left")] })
            #expect(back.draft.injury?.parts == [InjuredPartView(joint: "lowerBack", side: "both")])
        }

        /// "Until it's better", off and on again: the end picked in between is still there, and only the switch says whether it counts.
        @Test func openEndedKeepsTheEndForLater() throws {
            let app = try Today.setUp()
            let opened = try Self.lifeMode(app, choice: "illness")
            let until = try Self.lifeMode(app, draft: Self.with(opened.draft) { $0.openEnded = false })
            #expect(!until.draft.openEnded && until.draft.end == nil && until.until == "2026-12-22" && until.canSave)
            let picked = try Self.lifeMode(app, draft: Self.with(until.draft) { $0.end = "2026-12-18" }, moved: "end")
            let open = try Self.lifeMode(app, draft: Self.with(picked.draft) { $0.openEnded = true })
            #expect(open.draft.openEnded && open.draft.end == "2026-12-18")
            #expect(try Self.lifeMode(app, "save", draft: open.draft).done != nil)
            #expect(try Self.periods(app).map(\.end) == [nil])
            // A vacation can't be: said or not, it has the end its picker shows.
            let vacation = try Self.lifeMode(app, choice: "vacation").draft
            #expect(try !Self.lifeMode(app, draft: Self.with(vacation) { $0.openEnded = true }).draft.openEnded)
        }

        @Test func savingTwiceKeepsOnePeriod() throws {
            let app = try Today.setUp()
            let opened = try Self.lifeMode(app, choice: "crunch")
            let draft = Self.with(opened.draft) {
                $0.crunch = CrunchView(minutes: 30, equipment: "homeGym", food: "eatingOut", exempt: true)
                $0.end = "2026-12-20"
            }
            let first = try #require(try Self.lifeMode(app, "save", draft: draft, at: Self.now + 1_000).done)
            #expect(first.onboarded && first.revision == app.revision)
            #expect(try Self.lifeMode(app, "save", draft: draft, at: Self.now + 1_300).done != nil)
            let saved = try #require(try Self.periods(app).first)
            #expect(try Self.periods(app).count == 1)
            let dials = CrunchDials(minutesAvailable: 30, equipment: .homeGym, food: .eatingOut, exemptFromDiscipline: true)
            #expect(saved.kind == .crunch(dials) && saved.start == Today.december(16) && saved.end == Today.december(20))
            #expect(saved.createdBy == .liftTrack && saved.updatedAt == Self.date(Self.now + 1_300) && saved.id.uuidString == draft.id)
            let banners = try Today.today(app, Self.now + 2_000).banners
            #expect(banners.map(\.id) == [draft.id] && banners.first?.crunchMinutes == 30)
            // Opened again from its banner, it's no longer new.
            let again = try Self.lifeMode(app, period: draft.id)
            #expect(!again.isNew && again.canEnd && again.draft == draft)
        }

        // MARK: The injury's exercises

        static let squat = "barbell-back-squat"

        static func row(_ screen: LifeModeScreen, _ id: String = squat) throws -> InjuryExerciseView {
            let rows = try #require(screen.exercises)
            return try #require(rows.first { $0.exerciseID == id })
        }

        /// The list over a draft, which has to be there.
        static func rows(_ app: LiftApp, _ draft: LifeModeDraftView, _ query: String = "") throws -> [InjuryExerciseView] {
            let screen = try lifeMode(app, draft: draft, query: query)
            return try #require(screen.exercises)
        }

        @Test func theListOpensWithAQuery() throws {
            let (app, _, sheet) = try Self.opened(.injury(Self.knee), 10, nil)
            #expect(sheet.exercises == nil)
            let open = try Self.lifeMode(app, draft: sheet.draft, query: "")
            let rows = try #require(open.exercises)
            #expect(rows.map(\.exerciseID) == Self.knee.exercises(in: app.catalog, matching: "").map(\.exercise.id))
            #expect(rows.filter(\.out).count == open.setAside && rows.contains { !$0.out })
            #expect(
                try Self.row(open)
                    == InjuryExerciseView(
                        exerciseID: Self.squat, name: "Barbell Back Squat",
                        loads: [JointLoadView(joint: "Knee", stress: "high", stressLabel: "high")], out: true))
            let found = try Self.rows(app, sheet.draft, "BACK squat")
            #expect(found.contains { $0.exerciseID == Self.squat } && found.count < rows.count)
            #expect(try Self.lifeMode(app, draft: sheet.draft, query: "curling stone").exercises == [])
            #expect(try Self.lifeMode(app, draft: sheet.draft).exercises == nil, "closed, it isn't worked out")
            // Only an injury has one.
            let trip = try Self.lifeMode(app, choice: "vacation").draft
            #expect(try Self.lifeMode(app, draft: trip, query: "").exercises == nil)
        }

        @Test func aTapGoesIntoTheDraftOnly() throws {
            let (app, stored, sheet) = try Self.opened(.injury(Self.knee), 10, nil)
            let before = app.revision
            let allowed = try Self.tapped(app, sheet.draft, out: false)
            #expect(allowed.draft.injury?.changes == [InjuryChangeView(exerciseID: Self.squat, out: false)])
            #expect(try !Self.row(allowed).out && allowed.setAside == sheet.setAside.map { $0 - 1 })
            // Tapped again it's set aside, by hand now.
            let removed = try Self.tapped(app, allowed.draft, out: true)
            #expect(removed.draft.injury?.changes == [InjuryChangeView(exerciseID: Self.squat, out: true)])
            #expect(try Self.row(removed).out && removed.setAside == sheet.setAside)
            #expect(try app.revision == before && Self.periods(app) == [stored], "nothing is saved until Save")
            #expect(try Self.lifeMode(app, period: stored.id.uuidString).draft == sheet.draft, "and closed without one, it's gone")
        }

        /// A tap on a row of the list, which says what the row didn't: allowed for one that's set aside, and set aside for one that's allowed.
        static func tapped(_ app: LiftApp, _ draft: LifeModeDraftView, _ id: String = squat, out: Bool) throws -> LifeModeScreen {
            try lifeMode(app, draft: draft, change: InjuryChangeView(exerciseID: id, out: out), query: "")
        }

        /// A tap that failed goes again later, and the exercise's own page may have answered the same by then: it's still what was tapped,
        /// and never the other way round.
        @Test(arguments: [true, false]) func aTapThatComesLateIsWhatWasTapped(out: Bool) throws {
            let before = Self.with(Self.knee) { $0.allowed = out ? [Self.squat] : [] }
            let (app, stored, sheet) = try Self.opened(.injury(before), 10, nil)
            #expect(try Self.row(Self.lifeMode(app, draft: sheet.draft, query: "")).out == !out)
            try Self.onItsPage(app, out ? "ruleOut" : "allow", Self.squat, stored)
            let tapped = try Self.tapped(app, sheet.draft, out: out)
            #expect(tapped.draft.injury?.changes == [InjuryChangeView(exerciseID: Self.squat, out: out)])
            #expect(try Self.row(tapped).out == out)
            #expect(try Self.lifeMode(app, "save", draft: tapped.draft).done != nil)
            let after = Self.with(Self.knee) { ($0.allowed, $0.removed) = out ? ([], [Self.squat]) : ([Self.squat], []) }
            #expect(try Self.periods(app).map(\.kind) == [.injury(after)])
        }

        /// The same tap twice: over the draft that has it, and over a store that has had it from the Save sent behind it.
        @Test(arguments: [true, false]) func aTapThatComesTwiceIsMadeOnce(out: Bool) throws {
            let (app, _, sheet) = try Self.opened(.injury(Self.with(Self.knee) { $0.allowed = out ? [Self.squat] : [] }), 10, nil)
            let once = try Self.tapped(app, sheet.draft, out: out)
            #expect(try Self.tapped(app, once.draft, out: out) == once)
            #expect(try Self.lifeMode(app, "save", draft: once.draft).done != nil)
            let late = try Self.tapped(app, sheet.draft, out: out)
            #expect(late.draft == once.draft && late.exercises == once.exercises && late.setAside == once.setAside)
        }

        /// One set aside by hand stays in the list when nothing that hurts loads it any more, so it can be allowed again.
        @Test func oneSetAsideByHandStaysInTheList() throws {
            let (app, _, sheet) = try Self.opened(.injury(Self.with(Self.knee) { $0.removed = [Self.squat] }), 10, nil)
            let wrist = try Self.lifeMode(
                app, draft: Self.with(sheet.draft) { $0.injury?.parts = [InjuredPartView(joint: "wrist", side: "left")] }, query: "")
            #expect(try Self.row(wrist).out && Self.row(wrist).loads.isEmpty)
        }

        @Test func savingKeepsTheOverrides() throws {
            let (app, stored, sheet) = try Self.opened(.injury(Self.knee), 10, nil)
            let allowed = try Self.tapped(app, sheet.draft, out: false)
            #expect(try Self.lifeMode(app, "save", draft: allowed.draft).done != nil)
            #expect(try Self.periods(app).map(\.kind) == [.injury(Self.with(Self.knee) { $0.allowed = [Self.squat] })])
            // Opened again, it's the injury's own and no change to it.
            let again = try Self.lifeMode(app, period: stored.id.uuidString, query: "")
            #expect(try !Self.row(again).out && again.draft == sheet.draft && again.setAside == allowed.setAside)
            // The exercise's own page says the same.
            let page = try LiftCoreSuites.ExerciseScreenTests.page(app, Self.squat)
            #expect(page.standing?.injuries.map(\.out) == [false])
        }

        /// The list is one page of the editor: what was tapped there is still in the draft when the editor changes something else.
        @Test func aTapThenAnotherPartThenSaveKeepsBoth() throws {
            let (app, _, sheet) = try Self.opened(.injury(Self.knee), 10, nil)
            let allowed = try Self.tapped(app, sheet.draft, out: false).draft
            let wrist = InjuredPartView(joint: "wrist", side: "right")
            let both = try Self.lifeMode(app, draft: Self.with(allowed) { $0.injury?.parts.append(wrist) }).draft
            #expect(try Self.lifeMode(app, "save", draft: both).done != nil)
            #expect(
                try Self.periods(app).map(\.kind) == [
                    .injury(
                        Self.with(Self.knee) {
                            $0.parts.append(InjuredPart(.wrist, side: .right))
                            $0.allowed = [Self.squat]
                        })
                ])
        }

        /// There's no stored period to take them from yet: what was tapped in a new injury's list is saved with it.
        @Test func aNewInjuryKeepsItsOverrides() throws {
            let app = try Today.setUp()
            let new = Self.with(try Self.lifeMode(app, choice: "injury").draft) {
                $0.injury?.parts = [InjuredPartView(joint: "knee", side: "left")]
                $0.injury?.severity = "moderate"
            }
            let spared = try #require(try Self.rows(app, new).first { !$0.out }).exerciseID
            let allowed = try Self.tapped(app, new, out: false)
            let both = try Self.tapped(app, allowed.draft, spared, out: true)
            #expect(try !Self.row(both).out && Self.row(both, spared).out && Self.periods(app).isEmpty)
            #expect(try Self.lifeMode(app, "save", draft: both.draft).done != nil)
            #expect(
                try Self.periods(app).map(\.kind) == [
                    .injury(Self.with(Self.knee) { ($0.allowed, $0.removed) = ([Self.squat], [spared]) })
                ])
        }

        /// What else changes while the list is open is answered with the list, as it is then.
        @Test func anEditWithTheListOpenKeepsTheList() throws {
            let (app, _, sheet) = try Self.opened(.injury(Self.knee), 10, nil)
            let open = try Self.rows(app, sheet.draft)
            let mild = Self.with(sheet.draft) { $0.injury?.severity = "mild" }
            let after = try Self.rows(app, mild)
            #expect(after.map(\.exerciseID) == open.map(\.exerciseID) && after.filter(\.out).count < open.filter(\.out).count)
            let moved = try Self.lifeMode(app, draft: Self.with(sheet.draft) { $0.start = "2026-12-11" }, moved: "start", query: "")
            #expect(moved.exercises == open)
            // A Save that can't be: the sheet stays, and so does its list.
            let nowhere = Self.with(sheet.draft) { $0.injury?.parts = [] }
            let refused = try Self.lifeMode(app, "save", draft: nowhere, query: "")
            #expect(refused.done == nil && refused.exercises != nil)
        }

        /// The store fails the first save of a draft, which is tried again as it was.
        static func savedAgain(_ app: LiftApp, _ draft: LifeModeDraftView, after change: () throws -> Void) throws {
            app.database.nextCommitFailure = .database(code: 13, message: "disk full")
            #expect(throws: LiftCoreError.self) { try lifeMode(app, "save", draft: draft) }
            try change()
            #expect(try lifeMode(app, "save", draft: draft).done != nil)
        }

        /// "Allow It Anyway" and "Rule It Out" on an exercise's own page.
        static func onItsPage(_ app: LiftApp, _ action: String, _ id: String, _ period: LifeModePeriod) throws {
            _ = try LiftCoreSuites.PlanAnswersTests.answer(app, action) { ($0.exerciseID, $0.periodID) = (id, period.id.uuidString) }
        }

        /// An injury's save that failed, an answer on the page of an exercise it rules out, and the save again: neither undoes the other.
        @Test func aSaveTriedAgainKeepsWhatAPageAnsweredSince() throws {
            let (app, stored, sheet) = try Self.opened(.injury(Self.knee), 10, nil)
            let tapped = try Self.tapped(app, sheet.draft, out: false).draft
            let draft = Self.with(tapped) { $0.injury?.note = "Stairs" }
            try Self.savedAgain(app, draft) { try Self.onItsPage(app, "allow", "leg-extension", stored) }
            guard case .injury(let kept) = try #require(try Self.periods(app).first).kind else { return #expect(Bool(false)) }
            #expect(Set(kept.allowed) == [Self.squat, "leg-extension"] && kept.removed == [] && kept.note == "Stairs")
        }

        /// The list and the page about the same exercise: the save was asked for again, so what it says is what's wanted.
        @Test func aSaveTriedAgainWinsOverItsPage() throws {
            let (app, stored, sheet) = try Self.opened(.injury(Self.with(Self.knee) { $0.allowed = [Self.squat] }), 10, nil)
            let draft = try Self.tapped(app, sheet.draft, out: true).draft
            try Self.savedAgain(app, draft) {
                try Self.onItsPage(app, "ruleOut", Self.squat, stored)
                try Self.onItsPage(app, "allow", Self.squat, stored)
            }
            #expect(try Self.periods(app).map(\.kind) == [.injury(Self.with(Self.knee) { $0.removed = [Self.squat] })])
        }

        /// A sheet whose list was never opened has nothing to say of the exercises, whatever they were when it opened.
        @Test func anEditWithoutTheListLeavesWhatAPageAnsweredSince() throws {
            let (app, stored, sheet) = try Self.opened(.injury(Self.with(Self.knee) { $0.removed = ["db-curl"] }), 10, nil)
            try Self.onItsPage(app, "allow", Self.squat, stored)
            #expect(try Self.lifeMode(app, "save", draft: Self.with(sheet.draft) { $0.injury?.severity = "severe" }).done != nil)
            let kept = Self.with(Self.knee) { ($0.severity, $0.allowed, $0.removed) = (.severe, [Self.squat], ["db-curl"]) }
            #expect(try Self.periods(app).map(\.kind) == [.injury(kept)])
        }

        /// What an edit made with the list closed says nothing about: the exercises allowed and set aside by hand, and the app that made
        /// the period.
        @Test func anEditKeepsTheInjurysOverrides() throws {
            var injury = Self.knee
            injury.allowed = ["a"]
            injury.removed = ["b"]
            let stored = LifeModePeriod(kind: .injury(injury), start: Today.december(10), createdBy: .macroTrack, updatedAt: Today.noonDate)
            let app = try Today.setUp { try $0.save([LifeModeRecord(stored)]) }
            let sheet = try Self.lifeMode(app, period: stored.id.uuidString)
            #expect(
                sheet.draft.injury
                    == InjuryDraftView(
                        parts: [InjuredPartView(joint: "knee", side: "left")], severity: "moderate", note: "", changes: []))
            let draft = Self.with(sheet.draft) {
                $0.injury?.severity = "severe"
                $0.injury?.note = "Slipped"
            }
            #expect(try Self.lifeMode(app, "save", draft: draft).done != nil)
            let saved = try #require(try Self.periods(app).first)
            injury.severity = .severe
            injury.note = "Slipped"
            #expect(saved.kind == .injury(injury) && saved.createdBy == .macroTrack && saved.updatedAt == Self.date(Self.now))
        }

        @Test func endingAVacationOnItsFirstDayCallsItOff() throws {
            let (app, stored, sheet) = try Self.opened(.vacation, 16, 20)
            #expect(sheet.canEnd && !sheet.isNew)
            #expect(try Today.today(app, Self.now).banners.count == 1)
            let done = try #require(try Self.lifeMode(app, "end", draft: sheet.draft).done)
            let kept = try #require(try Self.periods(app).first)
            #expect(kept.id == stored.id && kept.deletedAt == Self.date(Self.now))
            #expect(try Today.today(app, Self.now).banners.isEmpty)
            // Tapped twice: it's off already, so the sheet closes and nothing more is written.
            #expect(try Self.lifeMode(app, "end", draft: sheet.draft, at: Self.now + 300).done == done)
        }

        @Test func endingAnInjuryOnItsFirstDayKeepsToday() throws {
            let (app, _, sheet) = try Self.opened(.injury(Self.knee), 16, nil)
            #expect(try Self.lifeMode(app, "end", draft: sheet.draft).done != nil)
            let kept = try #require(try Self.periods(app).first)
            #expect(kept.end == Today.december(16) && !kept.isDeleted)
        }

        @Test func endingOneThatStartedEarlierEndsYesterday() throws {
            let (app, _, sheet) = try Self.opened(.injury(Self.knee), 10, nil)
            // With what was changed before it, as iOS ends the period in its sheet.
            #expect(try Self.lifeMode(app, "end", draft: Self.with(sheet.draft) { $0.injury?.severity = "severe" }).done != nil)
            let kept = try #require(try Self.periods(app).first)
            #expect(kept.end == Today.december(15) && kept.updatedAt == Self.date(Self.now))
            #expect(kept.kind == .injury(Self.with(Self.knee) { $0.severity = .severe }))
        }

        /// "It's better", with the joint that hurt unticked first: the injury in the sheet says nowhere, which can't be kept, so the stored
        /// one ends. On iOS nothing happens, and nothing says so.
        @Test(arguments: [(10, 15), (16, 16)]) func anInjuryWithNoPartLeftStillEnds(start: Int, end: Int) throws {
            let (app, stored, sheet) = try Self.opened(.injury(Self.knee), start, nil)
            let draft = Self.with(sheet.draft) {
                $0.injury?.parts = []
                $0.injury?.severity = "severe"
            }
            let shown = try Self.lifeMode(app, draft: draft)
            #expect(!shown.canSave && shown.canEnd)
            #expect(try Self.lifeMode(app, "end", draft: draft).done != nil)
            let kept = try #require(try Self.periods(app).first)
            #expect(kept.end == Today.december(end) && !kept.isDeleted && kept.updatedAt == Self.date(Self.now))
            #expect(kept.kind == stored.kind && kept.start == stored.start)
        }

        /// An End that arrives twice, as a tap made again does: the second finds the injury over already, and the sheet closes all the same,
        /// whether or not there's a joint left in it.
        @Test(arguments: [(10, 15, true), (10, 15, false), (16, 16, true), (16, 16, false)])
        func endingTwiceIsOneEnd(start: Int, end: Int, ticked: Bool) throws {
            let (app, stored, sheet) = try Self.opened(.injury(Self.knee), start, nil)
            let draft = ticked ? sheet.draft : Self.with(sheet.draft) { $0.injury?.parts = [] }
            #expect(try Self.lifeMode(app, "end", draft: draft).done != nil)
            #expect(try Self.lifeMode(app, "end", draft: draft, at: Self.now + 300).done != nil)
            let kept = try #require(try Self.periods(app).first)
            #expect(kept.end == Today.december(end) && !kept.isDeleted)
            #expect(kept.kind == stored.kind && kept.start == stored.start)
        }

        /// "End it now" is only offered where it does something: with nothing in the sheet to keep, and a stored one still to come.
        @Test func noEndIsOfferedThatWouldDoNothing() throws {
            let (app, stored, sheet) = try Self.opened(.injury(Self.knee), 20, nil)
            let draft = Self.with(sheet.draft) { $0.start = "2026-12-16" }
            #expect(try Self.lifeMode(app, draft: draft, moved: "start").canEnd)
            let nowhere = Self.with(draft) { $0.injury?.parts = [] }
            #expect(try !Self.lifeMode(app, draft: nowhere).canEnd)
            #expect(try Self.lifeMode(app, "end", draft: nowhere).done == nil)
            #expect(try Self.periods(app) == [stored])
        }

        @Test func oneStillToComeHasNothingToEnd() throws {
            let (app, stored, sheet) = try Self.opened(.vacation, 20, 24)
            #expect(!sheet.canEnd)
            #expect(try Self.lifeMode(app, "end", draft: sheet.draft).done == nil)
            #expect(try Self.periods(app).map(\.end) == [stored.end])
        }

        @Test func deleteLeavesATombstone() throws {
            let (app, stored, sheet) = try Self.opened(.illness(.systemic), 14, nil)
            // As it was stored: what was changed in the sheet goes with it.
            let draft = Self.with(sheet.draft) { $0.illness = "aboveNeck" }
            let done = try #require(try Self.lifeMode(app, "delete", draft: draft).done)
            #expect(try Self.periods(app) == [stored.deleted(at: Self.date(Self.now))])
            #expect(try Self.lifeMode(app, "delete", draft: draft, at: Self.now + 300).done == done)
        }

        /// A Save or an End that was already on its way when the period was deleted, or called off by its End: it stays deleted, and the sheet
        /// closes.
        @Test(arguments: ["delete", "end"]) func nothingBringsADeletedPeriodBack(_ off: String) throws {
            let (app, stored, sheet) = try Self.opened(.vacation, 16, 20)
            let done = try #require(try Self.lifeMode(app, off, draft: sheet.draft).done)
            for (index, action) in ["save", "end", "delete"].enumerated() {
                let late = try Self.lifeMode(app, action, draft: sheet.draft, at: Self.now + Int64(index + 1) * 300)
                #expect(late.done == done, "\(action): closed, with nothing written")
            }
            #expect(try Self.periods(app) == [stored.deleted(at: Self.date(Self.now))])
        }

        /// A new period isn't stored either, and isn't one that was deleted: its first Save is what stores it.
        @Test func aNewPeriodSavesBesideADeletedOne() throws {
            let (app, stored, sheet) = try Self.opened(.vacation, 16, 20)
            try Self.lifeMode(app, "delete", draft: sheet.draft)
            let new = try Self.lifeMode(app, choice: "illness").draft
            // Nothing to end until it's saved.
            #expect(try Self.lifeMode(app, "end", draft: new).done == nil)
            #expect(try Self.lifeMode(app, "save", draft: new).done != nil)
            let periods = try Self.periods(app)
            #expect(periods.count == 2 && periods.first { $0.id == stored.id }?.isDeleted == true)
            #expect(periods.first { $0.id.uuidString == new.id }?.isDeleted == false)
        }

        @Test func aLifeModeRequestThatSaysTooLittleIsRefused() throws {
            let app = try Today.setUp()
            let draft = try Self.lifeMode(app, choice: "injury").draft
            let trip = try Self.lifeMode(app, choice: "vacation").draft
            let tap = InjuryChangeView(exerciseID: Self.squat, out: false)
            func refused(_ what: String, moved: String? = nil, _ change: @escaping (inout LifeModeDraftView) -> Void) -> (String, () throws -> Void) {
                (what, { try Self.lifeMode(app, draft: Self.with(draft, change), moved: moved) })
            }
            try Self.expectInvalid(
                app,
                [
                    ("no kind", { try Self.lifeMode(app) }), ("an unknown kind", { try Self.lifeMode(app, choice: "holiday") }),
                    ("no such period", { try Self.lifeMode(app, period: UUID().uuidString) }),
                    ("not an id", { try Self.lifeMode(app, period: "one") }),
                    ("an unknown action", { try Self.lifeMode(app, "pause", draft: draft) }),
                    ("nothing to save", { try Self.lifeMode(app, "save", choice: "vacation") }),
                    refused("an unknown date", moved: "middle", { _ in }), refused("no end to move", moved: "end", { _ in }),
                    refused("a draft's id", { $0.id = "one" }), refused("a draft's day", { $0.start = "Monday" }),
                    refused("a draft's kind", { $0.kind = "holiday" }), refused("no injury", { $0.injury = nil }),
                    refused("no dials", { $0.kind = "crunch" }), refused("no illness", { $0.kind = "illness" }),
                    refused("a joint", { $0.injury?.parts = [InjuredPartView(joint: "tail", side: "both")] }),
                    refused("a severity", { $0.injury?.severity = "awful" }),
                    // A tap in the injury's list is one thing, about an exercise there is and an injury.
                    (
                        "a tap on no exercise",
                        { try Self.lifeMode(app, draft: draft, change: InjuryChangeView(exerciseID: "no-such-lift", out: true)) }
                    ),
                    ("a tap with a save", { try Self.lifeMode(app, "save", draft: draft, change: tap) }),
                    ("a tap with a date", { try Self.lifeMode(app, draft: draft, moved: "start", change: tap) }),
                    ("a tap in no sheet", { try Self.lifeMode(app, choice: "injury", change: tap) }),
                    ("a tap in a trip", { try Self.lifeMode(app, draft: trip, change: tap) }),
                ])
        }
    }
}
