import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension ProfileEditScreen {
    /// As Kotlin tells that there's something to save.
    fileprivate var isChanged: Bool { draft != original }
}

extension LiftCoreSuites {
    /// About you and Outside the gym as Kotlin edits them: it holds both halves of the page's copy and what's typed, and sends them back
    /// with every change. What a save merges is LiftEngine's (`SettingsEditsTests`). At noon on Wednesday 2026-12-16 in Oslo.
    @Suite("The profile's pages")
    struct ProfileEditTests: SheetSuite {
        typealias Plan = PlanScreenTests

        @discardableResult
        static func page(_ app: LiftApp, _ request: ProfileEditRequest, at millis: Int64 = now) throws -> ProfileEditScreen {
            try decoded(app.profileEditJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: Today.oslo))
        }

        static let nothingTyped = ProfileTyping(birthYear: nil, height: nil, heightUnit: nil)

        static func open(_ app: LiftApp) throws -> ProfileEditScreen {
            try page(app, ProfileEditRequest(save: false, original: nil, draft: nil, typing: nothingTyped))
        }

        /// The page as Kotlin has it after `change`, sent back.
        @discardableResult
        static func edit(
            _ app: LiftApp, _ on: ProfileEditScreen, save: Bool = false, at millis: Int64 = now,
            _ change: (inout ProfileEditScreen) -> Void = { _ in }
        ) throws -> ProfileEditScreen {
            let sent = with(on, change)
            return try page(app, ProfileEditRequest(save: save, original: sent.original, draft: sent.draft, typing: sent.typing), at: millis)
        }

        static func stored(_ app: LiftApp) throws -> SharedProfile { try #require(app.database.all(ProfileRecord.self).first).profile }

        /// The profile changed by something else meanwhile.
        static func elsewhere(_ app: LiftApp, _ change: (inout SharedProfile) -> Void) throws {
            var profile = try stored(app)
            change(&profile)
            profile.updatedAt = date(now)
            try app.save([ProfileRecord(profile)])
        }

        static let answers = with(Today.withBJJ) { ($0.birthYear, $0.heightCm, $0.lengthUnit, $0.weightUnit) = (1985, 180.34, "cm", "kg") }

        // MARK: The page's copy

        @Test func aPageOpensOnTheProfile() throws {
            let app = try Today.setUp(Self.answers)
            let page = try Self.open(app)
            #expect(try page.original == page.draft && page.draft == ProfileDraft(Self.stored(app)) && !page.isChanged && page.done == nil)
            #expect(page.draft.birthYear == 1985 && page.draft.heightCm == 180.34 && page.shownHeight == 180.3)
            #expect(page.birthYears == Bounds(lower: 1926, upper: 2016, step: 1) && page.heights == Bounds(lower: 50, upper: 300, step: 1))
            #expect(page.goals.map(\.id) == OutcomeGoal.cardOrder.map(\.rawValue) && page.dayOptions == OnboardingGuide.dayOptions)
            #expect(!page.sessionLength.isEmpty && page.activities.minutes == Bounds(lower: 15, upper: 240, step: 15))
        }

        @Test func aPageCatchesUpWhileNothingWaits() throws {
            let app = try Today.setUp(Self.answers)
            let page = try Self.open(app)
            try Self.elsewhere(app) { $0.schedule.daysPerWeek = 5 }
            let caughtUp = try Self.edit(app, page)
            #expect(caughtUp.original.daysPerWeek == 5 && caughtUp.draft.daysPerWeek == 5 && !caughtUp.isChanged)
        }

        /// The system ends the app as it's left. The page was held before that save was answered, and is made again from it.
        @Test func whatWasSavedAfterThePageWasHeldCanBeTakenBack() throws {
            let app = try Today.setUp(Self.answers)
            let opened = try Self.open(app)
            let held = try Self.edit(app, opened) { ($0.draft.daysPerWeek, $0.typing.birthYear) = (6, "1988") }
            try Self.edit(app, held, save: true)
            let again = try Self.edit(app, held)
            #expect(!again.isChanged && again.draft.daysPerWeek == 6 && again.draft.birthYear == 1988)
            let back = try Self.edit(app, again) { ($0.draft.daysPerWeek, $0.typing.birthYear) = (opened.draft.daysPerWeek, "1985") }
            #expect(back.isChanged && back.draft.daysPerWeek == opened.draft.daysPerWeek && back.draft.birthYear == 1985)
            try Self.edit(app, back, save: true) { $0.draft.experience = "experienced" }
            let profile = try Self.stored(app)
            #expect(profile.schedule.daysPerWeek == opened.draft.daysPerWeek && profile.birthYear == 1985 && profile.experience == .experienced)
        }

        @Test func aWaitingEditIsKeptWhenTheProfileMoves() throws {
            let app = try Today.setUp(Self.answers)
            let page = try Self.edit(app, Self.open(app)) { $0.draft.experience = "experienced" }
            #expect(page.isChanged)
            try Self.elsewhere(app) { $0.schedule.daysPerWeek = 5 }
            let kept = try Self.edit(app, page)
            #expect(kept.isChanged && kept.draft.experience == "experienced" && kept.draft.daysPerWeek == page.original.daysPerWeek)
        }

        @Test func savingTouchesOnlyWhatChanged() throws {
            let app = try Today.setUp(Self.answers)
            let page = try Self.open(app)
            try Self.elsewhere(app) { $0.heightCm = 176 }
            let before = try Self.stored(app)
            let saved = try Self.edit(app, page, save: true) { $0.draft.goals = ["leaner"] }
            let after = try Self.stored(app)
            #expect(after.goals == [.leaner] && after.heightCm == 176)
            var expected = before
            (expected.goals, expected.updatedAt) = ([.leaner], after.updatedAt)
            #expect(after == expected)
            // The page goes on from the profile as saved.
            #expect(saved.draft == ProfileDraft(after) && saved.original == saved.draft && !saved.isChanged && saved.done?.revision == app.revision)
        }

        @Test func savingNothingWritesNothing() throws {
            let app = try Today.setUp(Self.answers)
            let before = app.revision
            let saved = try Self.edit(app, Self.open(app), save: true)
            #expect(app.revision == before && saved.done?.revision == before && !saved.isChanged)
        }

        /// The same save again, when its answer never came.
        @Test func savingTwiceWritesOnce() throws {
            let app = try Today.setUp(Self.answers)
            let page = try Self.open(app)
            let before = app.revision
            for _ in 1...2 {
                let saved = try Self.edit(app, page, save: true) { $0.draft.minutesPerSession = 90 }
                #expect(saved.done?.revision == before + 1 && !saved.isChanged && saved.draft.minutesPerSession == 90)
            }
        }

        /// Said to have failed, the change would stay made though the person then took it back.
        @Test func aSaveThatWasMadeIsDone() throws {
            let app = try Today.setUp(Self.answers)
            let page = try Self.open(app)
            app.beforeSave = { _ in app.beforeReadOf = { _ in .storage("gone") } }
            let saved = try Self.edit(app, page, save: true) { $0.draft.daysPerWeek = 5 }
            #expect(saved.done?.revision == app.revision && saved.draft.daysPerWeek == 5 && !saved.isChanged)
            #expect(throws: LiftCoreError.self) { try Self.open(app) }
            app.beforeReadOf = nil
            #expect(try Self.open(app).draft.daysPerWeek == 5)
        }

        // MARK: Typing

        @Test func aHalfTypedYearKeepsTheStoredOne() throws {
            let app = try Today.setUp(Self.answers)
            let half = try Self.edit(app, Self.open(app)) { $0.typing.birthYear = "19" }
            #expect(half.typing.birthYear == "19" && half.refused == ["birthYear"] && half.draft.birthYear == 1985 && !half.isChanged)
            // Left like that: what else was changed is saved, and the field goes on saying what it can't be.
            let saved = try Self.edit(app, half, save: true) { $0.draft.goals = ["leaner"] }
            #expect(saved.done != nil && saved.typing.birthYear == "19" && saved.refused == ["birthYear"] && !saved.isChanged)
            #expect(try Self.stored(app).birthYear == 1985 && Self.stored(app).goals == [.leaner])
            let whole = try Self.edit(app, saved) { $0.typing.birthYear = "١٩٩٢" }
            #expect(whole.typing.birthYear == "١٩٩٢" && whole.refused.isEmpty && whole.draft.birthYear == 1992 && whole.isChanged)
        }

        /// How much of the typing was answered on the way is nothing the person can see: a year with a digit off, or a field emptied and begun
        /// again, is no year they meant.
        @Test(arguments: [["1992", "199"], ["", "19"], ["1992", "", "1"], ["1992", "1992x"]])
        func whatCantBeReadCountsAsWhatThePageOpenedOn(typed: [String]) throws {
            for steps in [typed, typed.suffix(1)] {
                let app = try Today.setUp(Self.answers)
                var page = try Self.open(app)
                for text in steps { page = try Self.edit(app, page) { $0.typing.birthYear = text } }
                #expect(page.draft.birthYear == 1985 && !page.isChanged)
                page = try Self.edit(app, page, save: true)
                #expect(try page.done?.revision == app.revision && page.refused == ["birthYear"] && Self.stored(app).birthYear == 1985)
            }
        }

        @Test func aHeightThatCantBeReadIsTheOneItOpenedOnToo() throws {
            let app = try Today.setUp(Self.answers)
            var page = try Self.edit(app, Self.open(app)) { $0.typing.height = "170" }
            #expect(page.draft.heightCm == 170 && page.shownHeight == 170 && page.isChanged)
            page = try Self.edit(app, page, save: true) { $0.typing.height = "17" }
            #expect(page.refused == ["height"] && page.draft.heightCm == 180.34 && page.done?.revision == app.revision)
            #expect(try Self.stored(app).heightCm == 180.34)
        }

        /// Read again with every change, it would be put back over what another device has said since.
        @Test func whatWasTypedGoesOnceTheProfileHasMoved() throws {
            let app = try Today.setUp(Self.answers)
            let page = try Self.edit(app, Self.open(app), save: true) { ($0.typing.birthYear, $0.typing.height) = ("1992", "170") }
            #expect(page.typing.birthYear == "1992" && page.typing.height == "170" && !page.isChanged)
            try Self.elsewhere(app) { ($0.birthYear, $0.heightCm) = (1990, 176) }
            let moved = try Self.edit(app, page)
            #expect(moved.typing == Self.nothingTyped && moved.draft.birthYear == 1990 && moved.shownHeight == 176 && !moved.isChanged)
            // Also where the page catches up by a save of something else.
            let same = try Self.edit(app, moved) { $0.typing.birthYear = "1990" }
            try Self.elsewhere(app) { $0.birthYear = 1991 }
            let saved = try Self.edit(app, same, save: true) { $0.draft.goals = ["leaner"] }
            #expect(saved.typing.birthYear == nil && saved.draft.birthYear == 1991)
            // What can't be read was never in the page, and is still to be put right.
            let half = try Self.edit(app, saved) { $0.typing.birthYear = "19" }
            try Self.elsewhere(app) { $0.birthYear = 1980 }
            let kept = try Self.edit(app, half)
            #expect(kept.typing.birthYear == "19" && kept.refused == ["birthYear"] && kept.draft.birthYear == 1980 && !kept.isChanged)
        }

        @Test func anEmptyYearClearsIt() throws {
            let app = try Today.setUp(Self.answers)
            let page = try Self.edit(app, Self.open(app), save: true) { ($0.typing.birthYear, $0.typing.height) = (" ", "") }
            #expect(page.refused.isEmpty && page.draft.birthYear == nil && page.draft.heightCm == nil && page.shownHeight == nil)
            #expect(try Self.stored(app).birthYear == nil && Self.stored(app).heightCm == nil)
        }

        @Test(arguments: ["1,9", "49.9", "300.1", "0", "tall", "1.8"])
        func aHeightNobodyHasIsRefused(text: String) throws {
            let app = try Today.setUp(Self.answers)
            let page = try Self.edit(app, Self.open(app), save: true) { $0.typing.height = text }
            #expect(page.typing.height == text && page.refused == ["height"] && page.draft.heightCm == 180.34)
            #expect(try Self.stored(app).heightCm == 180.34)
        }

        @Test func heightReadsInTheUnitShown() throws {
            let app = try Today.setUp(Self.answers)
            // What the field shows is less than what's stored, and typed again it's no change.
            let same = try Self.edit(app, Self.open(app)) { $0.typing.height = "180,3" }
            #expect(!same.isChanged && same.draft.heightCm == 180.34 && same.refused.isEmpty)
            // In centimetres nobody is 48. It's still in the field when the unit is changed, and then it's a height.
            let refused = try Self.edit(app, same) { ($0.typing.height, $0.typing.heightUnit) = ("48", "cm") }
            #expect(refused.refused == ["height"])
            let inches = try Self.edit(app, refused) { $0.draft.lengthUnit = "inch" }
            #expect(inches.refused.isEmpty && inches.typing.height == "48" && inches.typing.heightUnit == "inch")
            #expect(inches.shownHeight == 48 && inches.draft.heightCm == LengthUnit.inch.toCentimetres(48))
            #expect(inches.heights == Bounds(lower: 20, upper: 118, step: 1))
        }

        /// Typed in centimetres and shown in inches: it's the same height, whether or not the typing was answered first.
        @Test(arguments: [true, false]) func aHeightIsTheSameInTheOtherUnit(answered: Bool) throws {
            let app = try Today.setUp(Self.answers)
            var page = Self.with(try Self.open(app)) { ($0.typing.height, $0.typing.heightUnit) = ("170", "cm") }
            if answered { page = try Self.edit(app, page) }
            page = try Self.edit(app, page) { $0.draft.lengthUnit = "inch" }
            #expect(page.draft.heightCm == 170 && page.shownHeight == 66.9 && page.typing == Self.nothingTyped && page.refused.isEmpty)
            page = try Self.edit(app, page, save: true) { $0.draft.lengthUnit = "cm" }
            #expect(try page.shownHeight == 170 && Self.stored(app).heightCm == 170 && Self.stored(app).units.length == .cm)
        }

        /// It's answered with the unit it was read in. Without one it would be read in the page's unit of the next time, as another height.
        @Test func aHeightTypedWithoutAUnitIsSaidInOne() throws {
            let app = try Today.setUp(Self.with(Self.answers) { $0.lengthUnit = "inch" })
            var page = try Self.edit(app, Self.open(app), save: true) { $0.typing.height = "70" }
            #expect(page.typing.height == "70" && page.typing.heightUnit == "inch")
            page = try Self.edit(app, page, save: true) { $0.draft.lengthUnit = "cm" }
            #expect(try page.shownHeight == 177.8 && Self.stored(app).heightCm == 177.8 && page.typing == Self.nothingTyped)
        }

        /// The field says which unit it's in, and that's the profile's.
        @Test func whatWasTypedGoesOnceTheUnitHasMoved() throws {
            let app = try Today.setUp(Self.answers)
            let page = try Self.edit(app, Self.open(app), save: true) { ($0.typing.height, $0.typing.heightUnit) = ("170", "cm") }
            #expect(page.typing.height == "170" && !page.isChanged)
            try Self.elsewhere(app) { $0.units.length = .inch }
            let moved = try Self.edit(app, page)
            #expect(moved.typing == Self.nothingTyped && moved.draft.lengthUnit == "inch" && moved.shownHeight == 66.9 && !moved.isChanged)
        }

        /// The field says the number, its unit and that unit's limits, and all three are the page's.
        @Test func whatWasRefusedIsInTheUnitThereIsByNow() throws {
            let app = try Today.setUp(Self.answers)
            var page = try Self.edit(app, Self.open(app)) { ($0.typing.height, $0.typing.heightUnit) = ("18", "cm") }
            #expect(page.refused == ["height"] && page.typing.heightUnit == "cm" && page.shownUnit == "cm")
            try Self.elsewhere(app) { $0.units.length = .inch }
            page = try Self.edit(app, page)
            #expect(page.refused == ["height"] && page.typing.height == "18" && page.typing.heightUnit == "inch")
            #expect(page.shownUnit == "inch" && page.heights == Bounds(lower: 20, upper: 118, step: 1) && !page.isChanged)
        }

        // MARK: What a page can't say

        /// Values another app or an iPhone keeps, which no control here has: they're no change of this page's, and one next to them leaves
        /// them alone.
        @Test func whatThePageCantSetStaysAsItIs() throws {
            let app = try Today.setUp(Self.answers)
            let odd = RecurringActivity(activity: .yoga, weekdays: [.saturday], minutes: 50)
            try Self.elsewhere(app) {
                $0.schedule.daysPerWeek = 0
                $0.schedule.preferredDays = [.friday, .monday]
                $0.recurring.append(odd)
            }
            let opened = try Self.open(app)
            #expect(try !Self.edit(app, opened).isChanged)
            try Self.edit(app, opened, save: true) { $0.draft.recurring[0].minutes = 90 }
            let stored = try Self.stored(app)
            #expect(stored.recurring.count == 2 && stored.recurring[0].minutes == 90 && stored.recurring[1] == odd)
            #expect(stored.schedule.daysPerWeek == 0 && stored.schedule.preferredDays == [.friday, .monday])
        }

        @Test func anActivityIsAddedChangedAndTakenOut() throws {
            let app = try Today.setUp(Self.answers)
            var page = try Self.open(app)
            let new = page.activities.newActivity
            #expect(try UUID(uuidString: new.id) != nil && new.id != Self.open(app).activities.newActivity.id)
            page = try Self.edit(app, page, save: true) { $0.draft.recurring.append(new) }
            #expect(page.draft.recurring.map(\.id) == [Today.bjjID, new.id])
            // One with no days can't be saved, and to go is what it comes to.
            page = try Self.edit(app, page, save: true) { $0.draft.recurring[1].weekdays = [] }
            #expect(page.draft.recurring.map(\.id) == [Today.bjjID])
            try Self.edit(app, page, save: true) { $0.draft.recurring = [] }
            #expect(try Self.stored(app).recurring.isEmpty)
        }

        @Test func whatMakesNoSenseIsRefused() throws {
            let app = try Today.setUp(Self.answers)
            let page = try Self.open(app)
            func with(_ change: @escaping (inout ProfileEditScreen) -> Void) -> () throws -> Void {
                { try Self.edit(app, page, save: true, change) }
            }
            try Self.expectInvalid(
                app,
                [
                    (
                        "half a copy",
                        { try Self.page(app, ProfileEditRequest(save: true, original: nil, draft: page.draft, typing: Self.nothingTyped)) }
                    ), ("no such goal", with { $0.draft.goals = ["taller"] }), ("no such day", with { $0.draft.preferredDays = [8] }),
                    ("no such experience", with { $0.draft.experience = "some" }), ("no such sex", with { $0.draft.sex = "x" }),
                    ("no such unit", with { $0.draft.lengthUnit = "ell" }), ("no such activity", with { $0.draft.recurring[0].activity = "naps" }),
                ])
            let new = try LiftApp(path: "", inMemory: true)
            try Self.expectInvalid(new, [("nobody", { _ = try Self.open(new) })])
        }

        // MARK: What it does to the block

        @Test func moreDaysPutTheBlockOutOfStep() throws {
            let app = try Plan.seeded()
            try Plan.addTrainingBlock(app, from: Today.december(16))
            // What the next block goes by leaves this one as it is.
            try Self.edit(app, Self.open(app), save: true) { ($0.draft.goals, $0.draft.experience) = (["moreMobile"], "novice") }
            #expect(try Plan.plan(app).replan == nil && Today.today(app, Self.now).replan == nil)
            try Self.edit(app, Self.open(app), save: true) { $0.draft.daysPerWeek = 5 }
            #expect(try Plan.plan(app).replan?.reasons == ["Planned for 4 days a week; you now train 5."])
            #expect(try Today.today(app, Self.now).replan != nil)
        }

        @Test func theAssessmentIsNeverOutOfStep() throws {
            let app = try Plan.seeded()
            try Self.edit(app, Self.open(app), save: true) { ($0.draft.daysPerWeek, $0.draft.minutesPerSession) = (6, 90) }
            #expect(try Self.stored(app).schedule.daysPerWeek == 6)
            #expect(try Plan.plan(app).block?.kind == "Assessment" && Plan.plan(app).replan == nil)
        }

        @Test func anOldSessionIsClosedFirst() throws {
            try Self.expectClosesAnOldSession([
                (
                    "opened",
                    {
                        let request = ProfileEditRequest(save: false, original: nil, draft: nil, typing: Self.nothingTyped)
                        _ = try $0.profileEditJSON(requestJSON: BridgeJSON.string(request), nowMillis: $1, zoneID: Today.oslo)
                    }
                )
            ])
        }
    }
}
