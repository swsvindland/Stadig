import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension GymEditScreen {
    /// As Kotlin tells that there's something to save.
    fileprivate var isChanged: Bool { draft != original }
}

extension LiftCoreSuites {
    /// The gym's page as Kotlin edits it: it holds both halves of the page's copy, changes the name itself and sends every tap. What a tap
    /// does and what a save merges are LiftEngine's (`GymEditingTests`, `GymTests`). At noon on Wednesday 2026-12-16 in Oslo.
    @Suite("The gym's page")
    struct GymEditTests: SheetSuite {
        @discardableResult
        static func page(_ app: LiftApp, _ request: GymEditRequest) throws -> GymEditScreen {
            try decoded(app.gymEditJSON(requestJSON: BridgeJSON.string(request), nowMillis: now, zoneID: Today.oslo))
        }

        static func open(_ app: LiftApp) throws -> GymEditScreen {
            try page(app, GymEditRequest(save: false, original: nil, draft: nil, tap: nil))
        }

        static func tap(_ app: LiftApp, _ on: GymEditScreen, _ what: String, _ id: String? = nil, on has: Bool? = nil, up: Bool? = nil) throws
            -> GymEditScreen
        {
            let tap = GymTap(what: what, id: id, on: has, up: up)
            return try page(app, GymEditRequest(save: false, original: on.original, draft: on.draft, tap: tap))
        }

        @discardableResult
        static func save(_ app: LiftApp, _ on: GymEditScreen) throws -> GymEditScreen {
            try page(app, GymEditRequest(save: true, original: on.original, draft: on.draft, tap: nil))
        }

        static func stored(_ app: LiftApp) throws -> Gym {
            let all = try app.database.all(Gym.self)
            #expect(all.count == 1)
            return try #require(all.first)
        }

        /// The gym changed by something else meanwhile.
        static func elsewhere(_ app: LiftApp, _ change: (inout Gym) -> Void) throws {
            var gym = try stored(app)
            change(&gym)
            gym.updatedAt = date(now)
            try app.save([gym])
        }

        // MARK: The page

        @Test func thePageOpensOnTheGym() throws {
            let app = try Today.setUp()
            let page = try Self.open(app)
            let gym = try Self.stored(app)
            #expect(page.original == page.draft && page.draft == GymDraft(gym) && !page.isChanged && page.done == nil)
            #expect(page.kinds.map(\.id) == EquipmentAccess.allCases.map(\.rawValue) && page.equipment.count == Equipment.allCases.count)
            // Rooms aren't fixtures.
            #expect(page.recovery.map(\.id) == ["sauna", "steamRoom"] && page.fixtures.count == Apparatus.allCases.count - 2)
            #expect(page.draft.equipment == page.equipment.map(\.id), "a full gym has all of it, in the chips' order")
            #expect(page.draft.bar == 20 && page.draft.plates == gym.plates && page.ownSteps.isEmpty)
        }

        @Test func thePageFollowsTheGymUntilItsChanged() throws {
            let app = try Today.setUp()
            let page = try Self.open(app)
            try Self.elsewhere(app) { $0.name = "The other one" }
            let followed = try Self.page(app, GymEditRequest(save: false, original: page.original, draft: page.draft, tap: nil))
            #expect(followed.draft.name == "The other one" && !followed.isChanged)
            let changed = try Self.tap(app, followed, "fixture", "rack", on: false)
            try Self.elsewhere(app) { $0.name = "A third" }
            let kept = try Self.page(app, GymEditRequest(save: false, original: changed.original, draft: changed.draft, tap: nil))
            #expect(kept.isChanged && kept.draft == changed.draft && kept.original.name == "The other one")
        }

        /// A tap on a page that's behind is on the gym as it is: put on the older one, a save would undo what changed since.
        @Test func aTapIsOnTheGymAsItIs() throws {
            let app = try Today.setUp()
            let page = try Self.open(app)
            try Self.elsewhere(app) { $0.machineStep = 7.5 }
            let tapped = try Self.tap(app, page, "dumbbellMax", up: true)
            #expect(tapped.original.machineStep == 7.5 && tapped.draft.machineStep == 7.5 && tapped.isChanged)
            try Self.save(app, tapped)
            #expect(try Self.stored(app).machineStep == 7.5 && Self.stored(app).dumbbellMax == tapped.draft.dumbbellMax)
            // And one that takes the page's only change back has it follow the gym again.
            let without = try Self.tap(app, Self.open(app), "fixture", "rack", on: false)
            try Self.elsewhere(app) { $0.name = "The other one" }
            let back = try Self.tap(app, without, "fixture", "rack", on: true)
            #expect(back.draft.name == "The other one" && !back.isChanged)
        }

        /// The system ends the app as it's left. The page was held before that save was answered, and is made again from it. The tap that
        /// takes the change back can be the first that's asked of it.
        @Test(arguments: [true, false]) func whatWasSavedAfterThePageWasHeldCanBeTakenBack(asked: Bool) throws {
            let app = try Today.setUp()
            var page = try Self.tap(app, Self.open(app), "fixture", "rack", on: false)
            try Self.save(app, page)
            if asked {
                page = try Self.page(app, GymEditRequest(save: false, original: page.original, draft: page.draft, tap: nil))
                #expect(!page.isChanged && !page.draft.apparatus.contains("rack"))
            }
            page = try Self.tap(app, page, "fixture", "rack", on: true)
            #expect(page.isChanged && page.draft.apparatus.contains("rack"))
            try Self.save(app, page)
            #expect(try Self.stored(app).apparatus.contains(.rack))
        }

        // MARK: Taps

        @Test func changingTheUnitBringsItsPlates() throws {
            let app = try Today.setUp()
            try Self.elsewhere(app) { $0.exerciseSteps = ["leg-press": 15] }
            let page = try Self.tap(app, Self.open(app), "unit", "lb")
            #expect(page.draft.unit == "lb" && page.draft.bar == 45 && page.draft.plates == Gym.preset(.fullGym, unit: .lb).plates)
            // 15 kg is no step a machine in pounds has.
            #expect(page.draft.ownSteps.isEmpty && page.ownSteps.isEmpty && page.isChanged)
            #expect(try !Self.tap(app, page, "unit", "kg").draft.plates.contains(45))
        }

        @Test func changingTheKindKeepsTheNameAndTheSauna() throws {
            let app = try Today.setUp()
            try Self.elsewhere(app) {
                $0.name = "The cellar"
                $0.apparatus.insert(.sauna)
                $0.exerciseSteps = ["leg-press": 15]
            }
            let page = try Self.tap(app, Self.open(app), "kind", "homeGym")
            #expect(page.draft.kind == "homeGym" && page.draft.name == "The cellar" && page.draft.apparatus.contains("sauna"))
            #expect(page.draft.equipment.count < Equipment.allCases.count && page.ownSteps.map(\.step) == [15])
        }

        /// Said as it should be: the same twice is one tap.
        @Test func aTapSaysWhatTheGymHas() throws {
            let app = try Today.setUp()
            let page = try Self.open(app)
            let without = try Self.tap(app, page, "equipment", "barbell", on: false)
            #expect(!without.draft.equipment.contains("barbell") && without.draft.equipment.count == page.draft.equipment.count - 1)
            #expect(try Self.tap(app, without, "equipment", "barbell", on: false).draft == without.draft)
            #expect(try Self.tap(app, without, "equipment", "barbell", on: true).draft == page.draft)
            #expect(try !Self.tap(app, without, "equipment", "barbell", on: true).isChanged)
            #expect(try !Self.tap(app, page, "fixture", "rack", on: false).draft.apparatus.contains("rack"))
        }

        @Test func dumbbellsStopAtTwoHundred() throws {
            let app = try Today.setUp()
            try Self.elsewhere(app) { ($0.dumbbellMax, $0.dumbbellStep) = (199, 2) }
            var page = try Self.open(app)
            #expect(page.dumbbellMax == StepperEnds(canLower: true, canRaise: true))
            page = try Self.tap(app, page, "dumbbellMax", up: true)
            #expect(page.draft.dumbbellMax == 200 && page.dumbbellMax == StepperEnds(canLower: true, canRaise: false))
            page = try Self.tap(app, page, "dumbbellMax", up: false)
            #expect(page.draft.dumbbellMax == 198)
            // And no lower than one step.
            try Self.elsewhere(app) { $0.dumbbellMax = 3 }
            page = try Self.tap(app, Self.open(app), "dumbbellMax", up: false)
            #expect(page.draft.dumbbellMax == 2 && page.dumbbellMax == StepperEnds(canLower: false, canRaise: true))
        }

        @Test(arguments: [("dumbbellStep", 0.5, 10.0), ("machineStep", 1, 20)])
        func theStepsMoveByAHalf(what: String, least: Double, most: Double) throws {
            func value(_ page: GymEditScreen) -> Double { what == "machineStep" ? page.draft.machineStep : page.draft.dumbbellStep }
            func ends(_ page: GymEditScreen) -> StepperEnds { what == "machineStep" ? page.machineStep : page.dumbbellStep }
            let app = try Today.setUp()
            let open = try Self.open(app)
            #expect(try value(Self.tap(app, open, what, up: true)) == value(open) + 0.5)
            #expect(try value(Self.tap(app, open, what, up: false)) == value(open) - 0.5)
            for (end, up) in [(least, false), (most, true)] {
                try Self.elsewhere(app) { if what == "machineStep" { $0.machineStep = end } else { $0.dumbbellStep = end } }
                let page = try Self.tap(app, Self.open(app), what, up: up)
                #expect(value(page) == end && ends(page) == StepperEnds(canLower: up, canRaise: !up) && !page.isChanged)
            }
        }

        @Test func clearingAStepGoesBackToTheGyms() throws {
            let app = try Today.setUp()
            try Self.elsewhere(app) { $0.exerciseSteps = ["leg-press": 20, "lat-pulldown": 2.27] }
            let page = try Self.open(app)
            // By name on the page.
            #expect(page.ownSteps.map(\.exerciseID) == ["lat-pulldown", "leg-press"] && page.ownSteps.map(\.step) == [2.27, 20])
            #expect(page.ownSteps.map(\.name) == ["lat-pulldown", "leg-press"].map { app.catalog.resolve($0).name })
            try Self.save(app, Self.tap(app, page, "clearStep", "leg-press"))
            #expect(try Self.stored(app).exerciseSteps == ["lat-pulldown": 2.27])
        }

        // MARK: Saving

        @Test func aSaunaAddedMeanwhileSurvivesADumbbellRackHere() throws {
            let app = try Today.setUp()
            let page = try Self.tap(app, Self.open(app), "equipment", "dumbbell", on: false)
            try Self.elsewhere(app) {
                $0.apparatus.insert(.sauna)
                $0.recoveryAnswered = true
            }
            let saved = try Self.save(app, page)
            let gym = try Self.stored(app)
            #expect(gym.apparatus.contains(.sauna) && gym.recoveryAnswered && !gym.equipment.contains(.dumbbell))
            #expect(saved.draft == GymDraft(gym) && saved.original == saved.draft && !saved.isChanged && saved.done?.revision == app.revision)
        }

        /// Said to have failed, the change would stay made though the person then took it back.
        @Test func aSaveThatWasMadeIsDone() throws {
            let app = try Today.setUp()
            let page = try Self.tap(app, Self.open(app), "equipment", "dumbbell", on: false)
            app.beforeSave = { _ in app.beforeReadOf = { _ in .storage("gone") } }
            let saved = try Self.save(app, page)
            #expect(saved.done?.revision == app.revision && !saved.draft.equipment.contains("dumbbell") && !saved.isChanged)
            #expect(throws: LiftCoreError.self) { try Self.open(app) }
        }

        /// They're in the unit, so half of one gym's with half of another's would be nonsense.
        @Test func theLoadsGoAsOne() throws {
            let app = try Today.setUp()
            let page = try Self.tap(app, Self.open(app), "unit", "lb")
            try Self.elsewhere(app) { ($0.machineStep, $0.barWeight) = (7.5, 15) }
            try Self.save(app, page)
            let gym = try Self.stored(app)
            #expect(gym.unit == .lb && gym.barWeight == 45 && gym.machineStep == Gym.preset(.fullGym, unit: .lb).machineStep)
        }

        @Test func takingTheSaunaOutIsAnAnswer() throws {
            let app = try TodayAnswersTests.unasked()
            #expect(try Today.today(app, Self.now).recovery != nil)
            // Never asked, and put in and taken out here.
            let put = try Self.tap(app, Self.open(app), "recovery", "sauna", on: true)
            let taken = try Self.tap(app, put, "recovery", "sauna", on: false)
            #expect(taken.draft.recoveryAnswered && taken.isChanged)
            try Self.save(app, taken)
            #expect(try Self.stored(app).recoveryAnswered && Today.today(app, Self.now).recovery == nil)
        }

        /// The page has no say about them, so they don't cross.
        @Test func exceptionsAreNeverLost() throws {
            let app = try Today.setUp()
            try Self.elsewhere(app) { ($0.excluded, $0.included) = (["leg-press"], ["landmine-press"]) }
            for (what, id) in [("kind", "homeGym"), ("unit", "lb")] {
                try Self.save(app, Self.tap(app, Self.open(app), what, id))
                let gym = try Self.stored(app)
                #expect(gym.excluded == ["leg-press"] && gym.included == ["landmine-press"], "\(what)")
            }
        }

        /// None is saved yet, as on a phone that was restored from an old backup: the page shows the one there would be.
        @Test func aFirstGymIsSavedAndPointedAt() throws {
            let app = try Today.setUp()
            let first = try Self.stored(app)
            try app.delete(Gym.self, ids: [first.id], now: Self.date(Self.now))
            var page = try Self.open(app)
            #expect(try app.database.all(Gym.self).isEmpty)
            page.draft.name = "Home"
            try Self.save(app, page)
            let gym = try Self.stored(app)
            #expect(gym.name == "Home" && gym.id != first.id)
            #expect(try app.database.all(LiftSettings.self).first?.gymID == gym.id)
        }

        /// The gym went in and the settings that point at it didn't: the same save again finds nothing to change on the gym.
        @Test(arguments: [true, false]) func aSaveTriedAgainPointsAtTheGym(neverPointed: Bool) throws {
            let app = try Today.setUp()
            let first = try Self.stored(app)
            try app.delete(Gym.self, ids: [first.id], now: Self.date(Self.now))
            if neverPointed {
                var settings = try #require(app.read).settings
                (settings.gymID, settings.updatedAt) = (nil, Self.date(Self.now))
                try app.save([settings])
            }
            let page = Self.with(try Self.open(app)) { $0.draft.name = "Home" }
            app.beforeSave = { if $0 == LiftSettings.self { app.database.nextCommitFailure = RecordAnswerTests.diskFull } }
            #expect(throws: LiftCoreError.self) { try Self.save(app, page) }
            app.beforeSave = nil
            let gym = try Self.stored(app)
            #expect(try gym.name == "Home" && app.database.all(LiftSettings.self).first?.gymID != gym.id)
            #expect(try Self.save(app, page).done != nil)
            #expect(try app.database.all(LiftSettings.self).first?.gymID == gym.id)
            // And that's all there was to it.
            let before = app.revision
            #expect(try Self.save(app, page).done?.revision == before && Self.stored(app).id == gym.id)
        }

        @Test func savingNothingWritesNothing() throws {
            let app = try Today.setUp()
            let before = app.revision
            let page = try Self.open(app)
            #expect(try Self.save(app, page).done?.revision == before && app.revision == before)
            // The same save twice, when its answer never came.
            let renamed = Self.with(page) { $0.draft.name = "Home" }
            for _ in 1...2 { #expect(try Self.save(app, renamed).done?.revision == before + 1) }
            #expect(try Self.stored(app).updatedAt >= Self.date(Self.now))
        }

        @Test func whatMakesNoSenseIsRefused() throws {
            let app = try Today.setUp()
            let page = try Self.open(app)
            let taps = [
                GymTap(what: "walls", id: nil, on: nil, up: nil), GymTap(what: "unit", id: "stone", on: nil, up: nil),
                GymTap(what: "kind", id: nil, on: nil, up: nil), GymTap(what: "equipment", id: "barbell", on: nil, up: nil),
                GymTap(what: "fixture", id: "pool", on: true, up: nil), GymTap(what: "machineStep", id: nil, on: nil, up: nil),
                GymTap(what: "clearStep", id: nil, on: nil, up: nil),
            ]
            try Self.expectInvalid(
                app,
                taps.map { tap in (tap.what, { try Self.page(app, GymEditRequest(save: true, original: nil, draft: nil, tap: tap)) }) }
                    + [("half a copy", { try Self.page(app, GymEditRequest(save: true, original: page.original, draft: nil, tap: nil)) })])
        }

        @Test func anOldSessionIsClosedFirst() throws {
            try Self.expectClosesAnOldSession([
                (
                    "opened",
                    {
                        let request = GymEditRequest(save: false, original: nil, draft: nil, tap: nil)
                        _ = try $0.gymEditJSON(requestJSON: BridgeJSON.string(request), nowMillis: $1, zoneID: Today.oslo)
                    }
                )
            ])
        }
    }
}
