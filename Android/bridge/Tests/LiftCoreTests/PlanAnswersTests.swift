import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// What a tap on Plan or an exercise's page saves, and the session's bar. Each answer says what should be true, so the revision is what
    /// tells a second one that wrote from one that didn't. At noon on Wednesday 2026-12-16 in Oslo, over the sample lifter, unless a test
    /// says otherwise.
    @Suite("Plan's answers")
    struct PlanAnswersTests: SheetSuite {
        typealias Plan = PlanScreenTests
        static let nobody = "11111111-1111-4111-8111-111111111111"

        @discardableResult
        static func answer(_ app: LiftApp, _ action: String, _ fill: (inout PlanAnswer) -> Void = { _ in }) throws -> AppStatus {
            var request = PlanAnswer(action: action, mesocycleID: nil, dayID: nil, slotID: nil, exerciseID: nil, periodID: nil, on: nil)
            fill(&request)
            return try decoded(app.planAnswerJSON(requestJSON: BridgeJSON.string(request), nowMillis: now, zoneID: Today.oslo))
        }

        // MARK: A swap for the block

        /// The next day's first lift, and what it's swapped for first.
        static func firstSwap(_ app: LiftApp) throws -> (PlanDayView, PlanSlotView, SwapOption) {
            let day = try Plan.nextDay(app)
            let slot = try #require(day.blocks.first?.slots.first)
            let option = try #require(Plan.swap(app, day.mesocycleID, day.dayID, slot.slotID).options.first)
            return (day, slot, option)
        }

        @Test func aSwapLastsAndSaysWhy() throws {
            let folder = try Today.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try LiveSessionTests.openApp(folder)
            try TodayAnswersTests.debug(app) { $0.seedSampleData = true }
            let (day, slot, option) = try Self.firstSwap(app)
            try Self.answer(app, "swap") {
                ($0.mesocycleID, $0.dayID, $0.slotID, $0.exerciseID) = (day.mesocycleID, day.dayID, slot.slotID, option.exerciseID)
            }
            let relaunched = try LiveSessionTests.openApp(folder)
            let page = try Plan.day(relaunched, day.mesocycleID, day.dayID)
            let swapped = try #require(page?.blocks.first?.slots.first)
            #expect(swapped.slotID == slot.slotID && swapped.exerciseID == option.exerciseID && swapped.name == option.name)
            #expect(swapped.reason == "You swapped this in for \(slot.name).")
            #expect(try Plan.block(relaunched).updatedAt == Self.date(Self.now))
        }

        @Test func aRepeatedSwapWritesNothing() throws {
            let app = try Plan.seeded()
            let (day, slot, option) = try Self.firstSwap(app)
            let before = app.revision
            func swap() throws -> Int {
                try Self.answer(app, "swap") {
                    ($0.mesocycleID, $0.dayID, $0.slotID, $0.exerciseID) = (day.mesocycleID, day.dayID, slot.slotID, option.exerciseID)
                }.revision
            }
            #expect(try swap() == before + 1)
            #expect(try swap() == before + 1)
        }

        /// A swap that failed and is tried again once its block has been rebuilt: there's nothing to put it in, and the person is told.
        @Test func aSwapInWhatHasGoneIsNotSaved() throws {
            let app = try Plan.seeded()
            let (day, slot, option) = try Self.firstSwap(app)
            let before = app.revision
            let gone = [
                (Self.nobody, day.dayID, slot.slotID), (day.mesocycleID, Self.nobody, slot.slotID), (day.mesocycleID, day.dayID, Self.nobody),
            ]
            for (block, of, at) in gone {
                let error = #expect(throws: LiftCoreError.self) {
                    try Self.answer(app, "swap") { ($0.mesocycleID, $0.dayID, $0.slotID, $0.exerciseID) = (block, of, at, option.exerciseID) }
                }
                guard case .invalidRequest = error else {
                    Issue.record("Expected .invalidRequest, got \(String(describing: error))")
                    continue
                }
            }
            #expect(app.revision == before)
        }

        // MARK: An exercise

        @Test func setAsideLeavesTheSwapList() throws {
            let app = try Plan.seeded()
            let (day, slot, option) = try Self.firstSwap(app)
            func offered() throws -> Bool {
                try Plan.swap(app, day.mesocycleID, day.dayID, slot.slotID).options.contains { $0.exerciseID == option.exerciseID }
            }
            let before = app.revision
            #expect(try Self.answer(app, "allowBack") { $0.exerciseID = option.exerciseID }.revision == before, "it isn't set aside")
            #expect(try Self.answer(app, "setAside") { $0.exerciseID = option.exerciseID }.revision == before + 1)
            #expect(try !offered())
            #expect(try Self.answer(app, "setAside") { $0.exerciseID = option.exerciseID }.revision == before + 1)
            #expect(try !offered())
            #expect(try Self.answer(app, "allowBack") { $0.exerciseID = option.exerciseID }.revision == before + 2)
            #expect(try offered())
        }

        static let knee = Injury(parts: [InjuredPart(.knee, side: .left)], severity: .mild)

        /// The injury as it's stored.
        static func injury(_ app: LiftApp, _ id: UUID) throws -> Injury {
            let period = try #require(app.database.all(LifeModeRecord.self).map(\.period).first { $0.id == id })
            guard case .injury(let injury) = period.kind else { throw LiftCoreError.storage("not an injury") }
            return injury
        }

        @Test func ruleOutTwiceStaysOut() throws {
            let app = try Plan.seeded()
            let period = Today.lifeMode(.injury(Self.knee), 10, nil)
            try app.save([period])
            let exercise = try #require(app.catalog.of(kind: .strength).first { !Self.knee.excludes($0) })
            func say(_ action: String) throws -> Int {
                try Self.answer(app, action) { ($0.periodID, $0.exerciseID) = (period.period.id.uuidString, exercise.id) }.revision
            }
            let before = app.revision
            #expect(try say("allow") == before, "it's allowed already")
            #expect(try say("ruleOut") == before + 1)
            #expect(try Self.injury(app, period.period.id).excludes(exercise))
            #expect(try say("ruleOut") == before + 1)
            #expect(try Self.injury(app, period.period.id).excludes(exercise))
            #expect(try say("allow") == before + 2)
            #expect(try !Self.injury(app, period.period.id).excludes(exercise))
        }

        /// The page is behind: its injury ended or was deleted elsewhere, or is no injury. There's nothing left for the tap to change, so it's
        /// refused and the person is told, as with a swap in what has gone. So is one that would change nothing: what it says isn't so.
        @Test func anInjuryThatIsOverHasNoSay() throws {
            let app = try Plan.seeded()
            let over = Today.lifeMode(.injury(Self.knee), 1, 10)
            let vacation = Today.lifeMode(.vacation, 14, 20)
            try app.save([over, vacation])
            let ruledOut = try #require(app.catalog.of(kind: .strength).first { Self.knee.excludes($0) })
            let allowed = try #require(app.catalog.of(kind: .strength).first { !Self.knee.excludes($0) })
            var calls: [(String, () throws -> Void)] = []
            for (which, id) in [("over", over.period.id.uuidString), ("a vacation", vacation.period.id.uuidString), ("gone", Self.nobody)] {
                for action in ["allow", "ruleOut"] {
                    for exercise in [ruledOut, allowed] {
                        calls.append(
                            (
                                "\(action) \(exercise.id), \(which)",
                                { _ = try Self.answer(app, action) { ($0.periodID, $0.exerciseID) = (id, exercise.id) } }
                            ))
                    }
                }
            }
            try Self.expectInvalid(app, calls)
            #expect(try Self.injury(app, over.period.id) == Self.knee)
        }

        // MARK: Prioritise automatically

        @Test func prioritiseIsSaved() throws {
            let app = try Plan.seeded()
            #expect(try Plan.plan(app).options.autoPrioritise)
            let before = app.revision
            #expect(try Self.answer(app, "prioritise") { $0.on = true }.revision == before)
            #expect(try Self.answer(app, "prioritise") { $0.on = false }.revision == before + 1)
            #expect(try !Plan.plan(app).options.autoPrioritise)
            #expect(try Self.answer(app, "prioritise") { $0.on = false }.revision == before + 1)
        }

        /// Settings saved for nobody would be there when somebody sets up.
        @Test func nobodyHasSettingsToChange() throws {
            let app = try LiftApp(path: "", inMemory: true)
            try Self.answer(app, "prioritise") { $0.on = false }
            try Self.answer(app, "setAside") { $0.exerciseID = "barbell-bench-press" }
            #expect(try NextBlockTests.ask(app, "phase", phase: "cutting").kind == "nothing")
            #expect(try app.revision == 0 && app.database.all(LiftSettings.self).isEmpty)
        }

        // MARK: A save that fails

        /// It's said, nothing is kept of it, and the same tap works the next time.
        @Test func aTapThatFailsCanBeTakenAgain() throws {
            let app = try Plan.seeded()
            let period = Today.lifeMode(.injury(Self.knee), 10, nil)
            try app.save([period])
            let (day, slot, option) = try Self.firstSwap(app)
            let allowed = try #require(app.catalog.of(kind: .strength).first { !Self.knee.excludes($0) })
            let taps: [(String, (inout PlanAnswer) -> Void)] = [
                ("swap", { ($0.mesocycleID, $0.dayID, $0.slotID, $0.exerciseID) = (day.mesocycleID, day.dayID, slot.slotID, option.exerciseID) }),
                ("prioritise", { $0.on = false }), ("setAside", { $0.exerciseID = option.exerciseID }),
                ("ruleOut", { ($0.periodID, $0.exerciseID) = (period.period.id.uuidString, allowed.id) }),
            ]
            for (action, fill) in taps {
                let before = app.revision
                app.database.nextCommitFailure = .database(code: 13, message: "disk full")
                #expect(throws: LiftCoreError.self, "\(action)") { try Self.answer(app, action, fill) }
                #expect(app.revision == before, "\(action)")
                #expect(try Self.answer(app, action, fill).revision == before + 1, "\(action): it wasn't kept, so there's still something to save")
            }
        }

        // MARK: A clock that was set back

        /// The block, the settings and the injury were each saved a minute later than the clock says it is now.
        @Test func aTapBeatsACopyFromAheadOfTheClock() throws {
            let app = try Plan.seeded()
            let ahead = Self.date(Self.now + 60_000)
            _ = try NextBlockTests.savedAhead(app)
            var settings = try #require(app.read).settings
            settings.updatedAt = ahead
            try app.save([settings])
            var period = Today.lifeMode(.injury(Self.knee), 10, nil).period
            period.updatedAt = ahead
            try app.save([LifeModeRecord(period)])

            let (day, slot, option) = try Self.firstSwap(app)
            try Self.answer(app, "swap") {
                ($0.mesocycleID, $0.dayID, $0.slotID, $0.exerciseID) = (day.mesocycleID, day.dayID, slot.slotID, option.exerciseID)
            }
            #expect(try Plan.nextDay(app).blocks.first?.slots.first?.exerciseID == option.exerciseID)
            try Self.answer(app, "prioritise") { $0.on = false }
            #expect(try !Plan.plan(app).options.autoPrioritise)
            let exercise = try #require(app.catalog.of(kind: .strength).first { !Self.knee.excludes($0) })
            try Self.answer(app, "ruleOut") { ($0.periodID, $0.exerciseID) = (period.id.uuidString, exercise.id) }
            #expect(try Self.injury(app, period.id).excludes(exercise))
            // The period has a time of its own, which is the one Stadig Macro's copy of it is merged by.
            let stored = try #require(app.database.all(LifeModeRecord.self).first { $0.id == period.id })
            #expect(stored.updatedAt > ahead && stored.period.updatedAt == stored.updatedAt)
        }

        @Test func settingsThisHandleNeverReadAreKept() throws {
            let app = try Plan.seeded()
            var newer = try #require(app.read).settings
            newer.avoid = ["barbell-bench-press"]
            newer.updatedAt = Self.date(Self.now + 60_000)
            try app.database.save([newer])
            #expect(throws: LiftCoreError.self) { try Self.answer(app, "prioritise") { $0.on = false } }
            #expect(try app.database.all(LiftSettings.self) == [newer])
            // Read again since, so the same tap changes that copy.
            try Self.answer(app, "prioritise") { $0.on = false }
            let settings = try #require(app.database.all(LiftSettings.self).first)
            #expect(settings.avoid == newer.avoid && !settings.autoPrioritise)
        }

        // MARK: No block

        /// A phone whose setup saved its settings, nine days ago, and died before the block.
        static func deadFinish() throws -> LiftApp {
            let app = try Today.beforeTheQuestion(savingGym: true, planned: false)
            _ = try Plan.plan(app)
            var settings = try #require(app.read).settings
            settings.assessmentStart = Today.december(7)
            try app.save([settings])
            return app
        }

        @Test func aDeadFinishCanStartItsAssessment() throws {
            let app = try Self.deadFinish()
            #expect(try Plan.plan(app).canStartAssessment)
            #expect(app.read?.analysis?.adherence.isEmpty == false, "the days since setup, each a session missed")
            let first = try Self.answer(app, "startAssessment")
            #expect(first.onboarded)
            #expect(try !Plan.plan(app).canStartAssessment)
            #expect(app.read?.settings.assessmentStart == Today.december(16))
            #expect(app.read?.analysis?.adherence.isEmpty == true, "nothing was planned before it")
            let block = try #require(NextBlockTests.blocks(app).first)
            #expect(block.block.kind == .assessment && block.block.start == Today.december(16) && block.createdAt == Self.date(Self.now))
            #expect(try Self.answer(app, "startAssessment").revision == first.revision)
            #expect(try NextBlockTests.blocks(app).count == 1)
            // Nobody has set up here, so there's nobody to assess.
            let empty = try LiftApp(path: "", inMemory: true)
            #expect(try !Self.answer(empty, "startAssessment").onboarded)
            #expect(try NextBlockTests.blocks(empty).isEmpty)
        }

        /// Two saves, the day it starts and the block: whichever fails, the same tap finishes it.
        @Test func anAssessmentThatFailsCanBeStartedAgain() throws {
            for kind in [LiftSettings.kind, Mesocycle.kind] {
                let app = try Self.deadFinish()
                app.beforeSave = { type in
                    if type.kind == kind { app.database.nextCommitFailure = .database(code: 13, message: "disk full") }
                }
                #expect(throws: LiftCoreError.self, "\(kind)") { try Self.answer(app, "startAssessment") }
                app.beforeSave = nil
                #expect(try Plan.plan(app).canStartAssessment, "\(kind)")
                try Self.answer(app, "startAssessment")
                #expect(try NextBlockTests.blocks(app).count == 1 && Plan.plan(app).canStartAssessment == false, "\(kind)")
                #expect(app.read?.settings.assessmentStart == Today.december(16), "\(kind)")
            }
        }

        /// The handle that ran setup went on taking an empty store for a finish it was in the middle of.
        @Test func finishingClearsTheHalfDoneFlag() throws {
            let app = try Today.setUp()
            try app.delete(Mesocycle.self, ids: NextBlockTests.blocks(app).map(\.id), now: Self.date(Self.now))
            #expect(try LiftAppTests.status(app.statusJSON(nowMillis: Self.now, zoneID: Today.oslo)).onboarded)
            #expect(try Plan.plan(app).canStartAssessment)
            #expect(try Self.answer(app, "startAssessment").onboarded)
            #expect(try NextBlockTests.blocks(app).count == 1)
        }

        // MARK: Out of step

        @Test func outOfStepSaysSoOnTodayAndPlan() throws {
            let app = try Plan.seeded { $0.outOfStep = true }
            let card = try #require(Plan.plan(app).replan)
            let row = try Today.today(app, Self.now).replan
            #expect(row == TodayReplanView(waiting: false, reason: "Planned for 4 days a week; you now train 5."))
            #expect(row?.reason == card.reasons.first && !card.waiting && card.fromToday)
            #expect(try Today.today(Plan.seeded(), Self.now).replan == nil)

            // The next block, waiting: the row says it's that one.
            let planned = try Plan.seeded()
            try Plan.addTrainingBlock(planned, from: Today.december(16))
            #expect(try Today.today(planned, Self.now).replan == nil, "a replan is there, with nothing out of step")
            try Plan.addTrainingBlock(planned, from: Day(year: 2027, month: 1, day: 25))
            try Plan.addADay(planned)
            #expect(try Today.today(planned, Self.now).replan?.waiting == true)
        }

        @Test func noReplanWhileASessionRuns() throws {
            let app = try Plan.seeded { ($0.outOfStep, $0.startSession) = (true, true) }
            #expect(app.live != nil && app.read?.replanFound?.outOfStep == true)
            #expect(try Today.today(app, Self.now).replan == nil)
            let plan = try Plan.plan(app)
            #expect(plan.replan == nil && plan.options.replan == nil)
            #expect(try NextBlockTests.ask(app, replan: true).kind == "nothing")
        }

        // MARK: The debug launches

        @Test func aStrengthBlockTakesTheAssessmentsPlace() throws {
            let app = try Plan.seeded { ($0.strengthBlock, $0.startSession) = (true, true) }
            let blocks = try NextBlockTests.blocks(app)
            #expect(blocks.map(\.block.kind) == [.assessment, .standard] && blocks.last?.block.start == Today.december(16))
            #expect(app.read?.profile?.goals == [.stronger] && blocks.last?.strengthEffort == true)
            #expect(app.live?.plan.mesocycleID == blocks.last?.id, "the session is the new block's")
            // Only in an assessment's place.
            try TodayAnswersTests.debug(app) { ($0.strengthBlock, $0.outOfStep) = (true, true) }
            #expect(try NextBlockTests.blocks(app).count == 2 && app.read?.profile?.schedule.daysPerWeek == 4)
        }

        // MARK: The session's bar

        static func bar(_ app: LiftApp, at millis: Int64 = now) throws -> LiveBarView? {
            let screen: LiveBarScreen = try decoded(app.liveBarJSON(nowMillis: millis, zoneID: Today.oslo))
            return screen.live
        }

        @Test func theBarSaysTheRestThenTheExercise() throws {
            let app = try Plan.seeded { ($0.startSession, $0.sessionAt) = (true, "rest") }
            let live = try #require(app.live)
            let name = try #require(live.current.map { app.catalog.resolve(live.items[$0.item].exerciseID).name })
            let rest = try #require(LiveSessionTests.send(app, LiveSessionTests.request("show"), at: Self.now).live?.dock.rest)
            #expect(rest.endsAtMillis > Self.now)
            #expect(try Self.bar(app) == LiveBarView(restEndsAtMillis: rest.endsAtMillis, next: name))
            #expect(try Self.bar(app, at: rest.endsAtMillis - 1)?.restEndsAtMillis == rest.endsAtMillis)
            // Its end is a moment between two milliseconds, so it's over by the next.
            #expect(try Self.bar(app, at: rest.endsAtMillis + 1) == LiveBarView(restEndsAtMillis: nil, next: name))
        }

        @Test func theBarSaysFinish() throws {
            let app = try Plan.seeded { $0.startSession = true }
            for index in try #require(app.live).items.indices { app.live?.items[index].skipped = true }
            #expect(try Self.bar(app) == LiveBarView(restEndsAtMillis: nil, next: nil))
        }

        @Test func noSessionNoBar() throws {
            #expect(try Self.bar(Plan.seeded()) == nil)
            #expect(try Self.bar(LiftApp(path: "", inMemory: true)) == nil)
        }

        // MARK: What's refused

        @Test func anAnswerThatSaysTooLittleIsRefused() throws {
            let app = try Plan.seeded()
            let (day, slot, option) = try Self.firstSwap(app)
            func swap(_ change: @escaping (inout PlanAnswer) -> Void) -> () throws -> Void {
                {
                    try Self.answer(app, "swap") {
                        ($0.mesocycleID, $0.dayID, $0.slotID, $0.exerciseID) = (day.mesocycleID, day.dayID, slot.slotID, option.exerciseID)
                        change(&$0)
                    }
                }
            }
            try Self.expectInvalid(
                app,
                [
                    ("no such action", { try Self.answer(app, "delete") }), ("neither on nor off", { try Self.answer(app, "prioritise") }),
                    ("a swap in no block", swap { $0.mesocycleID = nil }), ("a swap on no day", swap { $0.dayID = "1" }),
                    ("a swap of no slot", swap { $0.slotID = nil }), ("a swap for nothing", swap { $0.exerciseID = nil }),
                    ("a swap for no exercise", swap { $0.exerciseID = "no-such-lift" }),
                    ("nothing to set aside", { try Self.answer(app, "setAside") }),
                    ("no injury", { try Self.answer(app, "allow") { $0.exerciseID = option.exerciseID } }),
                    ("not an answer", { _ = try app.planAnswerJSON(requestJSON: "{}", nowMillis: Self.now, zoneID: Today.oslo) }),
                ])
        }
    }
}
