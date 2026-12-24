import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// The next block's sheet over the bridge: what's planned and from when is LiftEngine's, with tests of its own. These are that the plan
    /// read is the plan saved, and saved once, whatever is sent twice or lost on the way. At noon on Wednesday 2026-12-16 in Oslo, over the
    /// sample lifter, three weeks into the assessment, unless a test says otherwise.
    @Suite("The next block's sheet")
    struct NextBlockTests: SheetSuite {
        typealias Plan = PlanScreenTests
        static let day: Int64 = 86_400_000

        static func ask(
            _ app: LiftApp, _ action: String = "show", replan: Bool = false, phase: String? = nil, plan: String? = nil, at millis: Int64 = now
        ) throws -> NextBlockScreen {
            let request = NextBlockRequest(action: action, replan: replan, phase: phase, previewID: plan)
            return try decoded(app.nextBlockJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: Today.oslo))
        }

        /// What a replan does, asked for now.
        static func effect(_ app: LiftApp, at millis: Int64 = now) throws -> ReplanEffectView {
            let replan = try ask(app, replan: true, at: millis).replan
            return try #require(replan)
        }

        static func blocks(_ app: LiftApp) throws -> [Mesocycle] {
            try app.database.all(Mesocycle.self).sorted { $0.block.start < $1.block.start }
        }

        // MARK: The question

        @Test func itAsksThePhaseOnce() throws {
            let app = try Today.setUp(Self.with(Today.answers) { $0.phase = nil })
            let question = try Self.ask(app)
            #expect(question.kind == "question" && question.plan == nil && question.reason == nil && !question.done)
            #expect(question.phases.map(\.id) == ["cutting", "maintaining", "bulking", "notSure"])
            #expect(question.phases.map(\.label) == ["Cutting", "Maintaining", "Bulking", "Not sure"])

            let answered = try Self.ask(app, "phase", phase: "cutting")
            #expect(answered.kind == "plan" && answered.plan != nil && answered.phases.isEmpty && !answered.done)
            #expect(answered.reason == "Planned for cutting, as you said.")
            #expect(answered.status.revision == question.status.revision + 1, "the answer is saved before there's a plan to start")
            let settings = try #require(app.database.all(LiftSettings.self).first)
            #expect(settings.selfReportedPhase == .cutting && settings.selfReportedPhaseSince == Today.december(16))

            // Its answer was lost, and it's sent again.
            #expect(try Self.ask(app, "phase", phase: "cutting").status.revision == answered.status.revision)
            #expect(try Self.ask(app).kind == "plan")
            #expect(try Self.blocks(app).map(\.block.kind) == [.assessment])
        }

        // MARK: Starting one

        @Test func whatIsShownIsWhatIsSaved() throws {
            let app = try Plan.seeded()
            let shown = try Self.ask(app)
            let plan = try #require(shown.plan)
            #expect(shown.kind == "plan" && !shown.done && shown.replan == nil && shown.reason == "Planned for maintaining, as you said.")
            let started = try Self.ask(app, "start", plan: plan.previewID)
            #expect(started.done && started.plan == plan && started.status.revision == shown.status.revision + 1)

            let stored = try #require(Self.blocks(app).last)
            #expect(stored.id.uuidString == plan.previewID && stored.block.kind == .standard)
            #expect(stored.createdAt == Self.date(Self.now) && stored.updatedAt == Self.date(Self.now))
            #expect(stored.split.label == plan.split && stored.block.loadingWeeks == plan.loadingWeeks && stored.minutesPerSession == plan.minutes)
            #expect(stored.rationale.headline == plan.headline && stored.rationale.reasons == plan.reasons)
            #expect(stored.rationale.confidence == plan.confidence && !plan.headline.isEmpty && !plan.reasons.isEmpty)
            #expect(stored.days.map(\.name) == plan.days.map(\.name) && plan.days.count == 4)
            #expect(stored.days.map { $0.strengthSlots.map { app.catalog.resolve($0.exerciseID).name } } == plan.days.map(\.lifts))
            // Plan's cards give the days the same times.
            let cards = try Plan.card(app).days
            #expect(cards.map(\.minutes) == plan.days.map(\.minutes) && cards.map(\.mobilityMinutes) == plan.days.map(\.mobilityMinutes))
        }

        /// Mobility is off, so no session of the block has any, though the block has it stored.
        @Test func aDayIsShownAsItsSessionsRun() throws {
            let app = try Plan.seeded()
            #expect(try #require(Self.ask(app).plan).days.allSatisfy { $0.mobilityMinutes != nil })
            var settings = try #require(app.read).settings
            settings.offersMobility = false
            settings.updatedAt = Self.date(Self.now)
            try app.save([settings])
            #expect(try #require(Self.ask(app).plan).days.allSatisfy { $0.mobilityMinutes == nil })
        }

        @Test func startingTwiceSavesOneBlock() throws {
            let app = try Plan.seeded()
            let plan = try #require(Self.ask(app).plan)
            let first = try Self.ask(app, "start", plan: plan.previewID)
            let second = try Self.ask(app, "start", plan: plan.previewID)
            #expect(first.done && second == first, "the revision too: nothing is written again")
            #expect(try Self.blocks(app).map(\.block.kind) == [.assessment, .standard])
        }

        /// The app was killed between the plan and Start: nobody starts a block they haven't seen.
        @Test func aLostPreviewSavesNothing() throws {
            let folder = try Today.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let first = try LiveSessionTests.openApp(folder)
            try TodayAnswersTests.debug(first) { $0.seedSampleData = true }
            let lost = try #require(Self.ask(first).plan)

            let app = try LiveSessionTests.openApp(folder)
            let again = try Self.ask(app, "start", plan: lost.previewID)
            let plan = try #require(again.plan)
            #expect(again.kind == "plan" && !again.done && plan.previewID != lost.previewID && app.revision == 0)
            #expect(try Self.blocks(app).map(\.block.kind) == [.assessment])
            #expect(try Self.ask(app, "start", plan: plan.previewID).done)
            #expect(try Self.blocks(app).count == 2)
        }

        /// Killed after the block was saved, before the answer arrived: the same id finds it.
        @Test func aStoredPreviewAnswersDone() throws {
            let folder = try Today.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let first = try LiveSessionTests.openApp(folder)
            try TodayAnswersTests.debug(first) { $0.seedSampleData = true }
            let plan = try #require(Self.ask(first).plan)
            _ = try Self.ask(first, "start", plan: plan.previewID)

            for action in ["start", "show"] {
                let app = try LiveSessionTests.openApp(folder)
                let again = try Self.ask(app, action, plan: plan.previewID)
                #expect(again.done && again.plan == plan && app.revision == 0, "\(action)")
                #expect(try Self.blocks(app).count == 2, "\(action)")
            }
        }

        /// As on iOS, where the sheet holds its plan: what's on screen doesn't change under the person's thumb.
        @Test func theSameIdShowsTheSamePlan() throws {
            let app = try Plan.seeded()
            let shown = try #require(Self.ask(app).plan)
            try Plan.addADay(app)
            let same = try Self.ask(app, plan: shown.previewID)
            #expect(same.plan == shown && !same.done)
            let new = try #require(Self.ask(app).plan)
            #expect(new.days.count == 5 && shown.days.count == 4 && new.previewID != shown.previewID)
        }

        /// Midnight with the sheet open: the plan is saved as it was shown, from the day it was made.
        @Test func aPlanStartsTheDayItWasMade() throws {
            let app = try Plan.seeded()
            let plan = try #require(Self.ask(app, at: Today.decemberAt(16, 23, 59)).plan)
            #expect(try Self.ask(app, "start", plan: plan.previewID, at: Today.decemberAt(17, 0, 1)).done)
            let blocks = try Self.blocks(app)
            #expect(blocks.map(\.block.end).first == Today.december(15) && blocks.last?.block.start == Today.december(16))
        }

        @Test func anAssessmentFinishedEarlyEndsYesterday() throws {
            let app = try Plan.seeded()
            let plan = try #require(Self.ask(app).plan)
            _ = try Self.ask(app, "start", plan: plan.previewID)
            let blocks = try Self.blocks(app)
            #expect(blocks.map(\.block.kind) == [.assessment, .standard])
            #expect(blocks.first?.block.end == Today.december(15) && blocks.last?.block.start == Today.december(16))
            #expect(Set(blocks.map(\.updatedAt)) == [Self.date(Self.now)], "saved together")
        }

        /// It's in the store by then: a read that failed would say it wasn't.
        @Test func aStartIsntReadBack() throws {
            let app = try Plan.seeded()
            let plan = try #require(Self.ask(app).plan)
            app.beforeRead = { .storage("no reading") }
            #expect(try Self.ask(app, "start", plan: plan.previewID).done)
        }

        /// Plan can be a moment behind, with its button still there.
        @Test func aBlockThatsWaitingIsntPlannedAgain() throws {
            let app = try Plan.seeded()
            try Plan.addTrainingBlock(app, from: Today.december(16))
            try Plan.addTrainingBlock(app, from: Day(year: 2027, month: 1, day: 25))
            let waiting = try #require(app.read?.analysis?.upcoming)
            let screen = try Self.ask(app)
            #expect(screen.done && screen.plan?.previewID == waiting.id.uuidString)
            #expect(try Self.blocks(app).count == 3)
        }

        /// The same, once the block that was started is the one running. When its own next block is due, that's planned as ever.
        @Test func aBlockJustStartedIsntFollowedByAnother() throws {
            let app = try Plan.seeded()
            let plan = try #require(Self.ask(app).plan)
            let started = try Self.ask(app, "start", plan: plan.previewID)
            #expect(try Self.ask(app) == started)
            #expect(app.preview?.block.id.uuidString == plan.previewID && app.preview?.saved == true)

            let lastDays = Self.now + 37 * Self.day
            #expect(try Plan.plan(app, at: lastDays).options.planNextBlock)
            let next = try Self.ask(app, at: lastDays)
            #expect(!next.done && next.plan != nil && next.plan?.previewID != plan.previewID)
        }

        /// As a tap on Today that fails: it's said, nothing is kept of it, and the same Start works the next time.
        @Test func aStartThatFailsCanBeMadeAgain() throws {
            let app = try Plan.seeded { $0.outOfStep = true }
            for replan in [true, false] {
                let plan = try #require(Self.ask(app, replan: replan).plan)
                let (before, revision) = (try Self.blocks(app), app.revision)
                app.database.nextCommitFailure = .database(code: 13, message: "disk full")
                #expect(throws: LiftCoreError.self) { try Self.ask(app, "start", replan: replan, plan: plan.previewID) }
                #expect(try Self.blocks(app) == before && app.revision == revision)
                let started = try Self.ask(app, "start", replan: replan, plan: plan.previewID)
                #expect(started.done && started.plan == plan && started.status.revision == revision + 1)
                #expect(try Self.blocks(app) != before)
            }
        }

        @Test func anAnswerThatFailsIsAskedForAgain() throws {
            let app = try Today.setUp(Self.with(Today.answers) { $0.phase = nil })
            #expect(try Self.ask(app).kind == "question")
            app.database.nextCommitFailure = .database(code: 13, message: "disk full")
            #expect(throws: LiftCoreError.self) { try Self.ask(app, "phase", phase: "cutting") }
            #expect(try Self.ask(app).kind == "question")
            #expect(try Self.ask(app, "phase", phase: "cutting").kind == "plan")
        }

        // MARK: A replan

        @Test func aReplanInPlaceKeepsTheId() throws {
            let app = try Plan.seeded { $0.outOfStep = true }
            let before = try #require(Self.blocks(app).last)
            let shown = try Self.ask(app, replan: true)
            let plan = try #require(shown.plan)
            #expect(shown.replan == ReplanEffectView(title: "thisBlock", effect: "inPlace", start: "2026-12-16", startsToday: true))
            #expect(shown.reason == nil && before.days.count == 4 && plan.days.count == 5)

            let started = try Self.ask(app, "start", replan: true, plan: plan.previewID)
            #expect(started.done && started.status.revision == shown.status.revision + 1)
            let blocks = try Self.blocks(app)
            #expect(blocks.count == 2 && blocks.last?.id == before.id && blocks.last?.days.count == 5)
            #expect(blocks.last?.rationale.reasons.first == Replan.reason)
            // It isn't in the store under the plan's own id, so the handle has to remember that it was saved.
            #expect(try Self.ask(app, "start", replan: true, plan: plan.previewID) == started)
            #expect(try Plan.plan(app).replan == nil, "in step again")
        }

        /// The sample lifter wants size and strength, which take turns: the next block is the other one's, and this one rebuilt isn't.
        @Test func aReplanKeepsTheBlocksTurn() throws {
            let app = try Plan.seeded { $0.outOfStep = true }
            let before = try #require(Self.blocks(app).last)
            _ = try Self.ask(app, replan: true)
            #expect(app.preview?.block.focus == before.focus)
            _ = try Self.ask(app)
            #expect(app.preview?.block.focus != before.focus)
        }

        @Test func aReplanFromTodayCutsTheOldBlock() throws {
            let app = try Plan.seeded { $0.outOfStep = true }
            let later = Self.now + Self.day
            let old = try #require(Self.blocks(app).last)
            let shown = try Self.ask(app, replan: true, at: later)
            #expect(shown.replan == ReplanEffectView(title: "thisBlock", effect: "cutShort", start: "2026-12-17", startsToday: true))
            _ = try Self.ask(app, "start", replan: true, plan: shown.plan?.previewID, at: later)
            let blocks = try Self.blocks(app)
            try #require(blocks.count == 3)
            #expect(blocks[1].id == old.id && blocks[1].block.end == Today.december(16))
            #expect(blocks[2].block.start == Today.december(17) && blocks[2].days.count == 5)
            #expect(blocks[1].updatedAt == Self.date(later) && blocks[2].updatedAt == Self.date(later))
        }

        /// The other two effects. In place and cut short are above.
        @Test func theEffectNamesItsStart() throws {
            let app = try Plan.seeded()
            try Plan.addTrainingBlock(app, from: Today.december(16))
            // Its deload's Tuesday, then the Monday it began.
            #expect(
                try Self.effect(app, at: Self.now + 34 * Self.day)
                    == ReplanEffectView(title: "startNext", effect: "afterDeload", start: "2027-01-25", startsToday: false))
            #expect(
                try Self.effect(app, at: Self.now + 33 * Self.day)
                    == ReplanEffectView(title: "startNext", effect: "afterDeload", start: "2027-01-18", startsToday: true))

            try Plan.addTrainingBlock(app, from: Day(year: 2027, month: 1, day: 25))
            try Plan.addADay(app)
            let waiting = try #require(Self.blocks(app).last)
            let shown = try Self.ask(app, replan: true)
            #expect(shown.replan == ReplanEffectView(title: "waiting", effect: "waiting", start: "2027-01-25", startsToday: false))
            _ = try Self.ask(app, "start", replan: true, plan: shown.plan?.previewID)
            let blocks = try Self.blocks(app)
            #expect(blocks.count == 3 && blocks.last?.id == waiting.id && blocks.last?.days.count == 5 && waiting.days.count == 4)
        }

        @Test func theBlockAfterADeloadEndsItOnTheSunday() throws {
            let app = try Plan.seeded()
            try Plan.addTrainingBlock(app, from: Today.december(16))
            let inTheDeload = Self.now + 34 * Self.day
            let plan = try #require(Self.ask(app, replan: true, at: inTheDeload).plan)
            #expect(try Self.ask(app, "start", replan: true, plan: plan.previewID, at: inTheDeload).done)
            let blocks = try Self.blocks(app)
            try #require(blocks.count == 3)
            #expect(blocks[1].block.end == Day(year: 2027, month: 1, day: 24) && blocks[2].block.start == Day(year: 2027, month: 1, day: 25))
        }

        /// `theEffectNamesItsStart` is what says there's ever anything else.
        @Test func replanningAnAssessmentIsNothing() throws {
            let app = try Plan.seeded()
            let screen = try Self.ask(app, replan: true)
            #expect(screen.kind == "nothing" && screen.plan == nil && screen.replan == nil && !screen.done && screen.status.onboarded)
            #expect(try Self.ask(try LiftApp(path: "", inMemory: true)).kind == "nothing", "nobody to plan for")
        }

        // MARK: A clock that was set back

        /// The last block as it was saved a minute later than `millis`: the phone's clock has been set back since.
        static func savedAhead(_ app: LiftApp, of millis: Int64 = now) throws -> Mesocycle {
            var block = try #require(blocks(app).last)
            block.updatedAt = date(millis + 60_000)
            try app.save([block])
            return try #require(blocks(app).last)
        }

        @Test func aReplanInPlaceBeatsACopyFromAheadOfTheClock() throws {
            let app = try Plan.seeded { $0.outOfStep = true }
            let old = try Self.savedAhead(app)
            let plan = try #require(Self.ask(app, replan: true).plan)
            #expect(try Self.ask(app, "start", replan: true, plan: plan.previewID).done)
            let blocks = try Self.blocks(app)
            #expect(blocks.count == 2 && blocks.last?.id == old.id && blocks.last?.days.count == 5)
            #expect(blocks.last?.updatedAt == Self.date(Self.now + 60_001), "past the copy it replaces, by no more than it takes")
        }

        @Test func aCutBeatsACopyFromAheadOfTheClock() throws {
            let app = try Plan.seeded { $0.outOfStep = true }
            let later = Self.now + Self.day
            let old = try Self.savedAhead(app, of: later)
            let plan = try #require(Self.ask(app, replan: true, at: later).plan)
            #expect(try Self.ask(app, "start", replan: true, plan: plan.previewID, at: later).done)
            let blocks = try Self.blocks(app)
            try #require(blocks.count == 3)
            #expect(blocks[1].id == old.id && blocks[1].block.end == Today.december(16) && blocks[2].block.start == Today.december(17))
        }

        /// A copy that came from elsewhere since the store was read, which the plan on screen knows nothing of: it stays, whole, and
        /// Start says it failed. The next one is over a plan made from it.
        @Test func aCopyThisHandleNeverReadIsKept() throws {
            let app = try Plan.seeded { $0.outOfStep = true }
            let later = Self.now + Self.day
            let plan = try #require(Self.ask(app, replan: true, at: later).plan)
            let before = app.revision
            var newer = try #require(Self.blocks(app).last)
            newer.rationale.headline = "Changed elsewhere"
            newer.updatedAt = Self.date(later + 60_000)
            try app.database.save([newer])
            let error = #expect(throws: LiftCoreError.self) { try Self.ask(app, "start", replan: true, plan: plan.previewID, at: later) }
            guard case .storage = error else {
                Issue.record("It was \(String(describing: error))")
                return
            }
            #expect(try Self.blocks(app).count == 2 && Self.blocks(app).last == newer, "neither block is written without the other")

            let again = try Self.ask(app, "start", replan: true, plan: plan.previewID, at: later)
            let next = try #require(again.plan)
            #expect(!again.done && next.previewID != plan.previewID && again.status.revision != before, "what the pages show is behind")
            #expect(try Self.ask(app, "start", replan: true, plan: next.previewID, at: later).done)
            let blocks = try Self.blocks(app)
            #expect(blocks.count == 3 && blocks[1].rationale.headline == "Changed elsewhere" && blocks[1].block.end == Today.december(16))
        }

        /// The waiting block brought forward to the end of the deload, whose own block has changed since the plan was made.
        @Test func aDeloadThatChangedIsntCutAsItWas() throws {
            let app = try Plan.seeded()
            try Plan.addTrainingBlock(app, from: Today.december(16))
            try Plan.addTrainingBlock(app, from: Day(year: 2027, month: 2, day: 1))
            let inTheDeload = Self.now + 34 * Self.day
            let plan = try #require(Self.ask(app, replan: true, at: inTheDeload).plan)
            var deload = try Self.blocks(app)[1]
            deload.rationale.headline = "Changed since"
            try app.save([deload])
            #expect(try !Self.ask(app, "start", replan: true, plan: plan.previewID, at: inTheDeload).done)
            #expect(try Self.blocks(app).map(\.rationale.headline).contains("Changed since"))
        }

        // MARK: What's refused

        @Test func aRequestThatSaysTooLittleIsRefused() throws {
            let app = try Plan.seeded()
            try Self.expectInvalid(
                app,
                [
                    ("no such action", { _ = try Self.ask(app, "stop") }), ("a start of nothing", { _ = try Self.ask(app, "start") }),
                    ("a plan that isn't one", { _ = try Self.ask(app, plan: "plan") }), ("no phase", { _ = try Self.ask(app, "phase") }),
                    ("no such phase", { _ = try Self.ask(app, "phase", phase: "resting") }),
                    ("not a request", { _ = try app.nextBlockJSON(requestJSON: "{}", nowMillis: Self.now, zoneID: Today.oslo) }),
                ])
        }
    }
}
