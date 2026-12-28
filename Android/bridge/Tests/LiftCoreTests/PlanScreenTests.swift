import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// Plan, a day of the block and a lift's swaps through the bridge, asked as Kotlin asks. The rules are LiftEngine's, with tests of
    /// their own: these are which records, day and gym they're asked about, and what crosses. At noon on Wednesday 2026-12-16 in Oslo,
    /// over the sample lifter, three weeks into the assessment, unless a test says otherwise.
    @Suite("Plan's screens")
    struct PlanScreenTests: SheetSuite {
        // MARK: Asking

        static func plan(_ app: LiftApp, at millis: Int64 = now, _ zone: String = Today.oslo) throws -> PlanScreen {
            try decoded(app.planJSON(nowMillis: millis, zoneID: zone))
        }

        /// The running block's card.
        static func card(_ app: LiftApp, at millis: Int64 = now, _ zone: String = Today.oslo) throws -> PlanBlockView {
            let block = try plan(app, at: millis, zone).block
            return try #require(block)
        }

        static func day(_ app: LiftApp, _ mesocycle: String, _ day: String, at millis: Int64 = now) throws -> PlanDayView? {
            let screen: PlanDayScreen = try decoded(app.planDayJSON(mesocycleID: mesocycle, dayID: day, nowMillis: millis, zoneID: Today.oslo))
            return screen.day
        }

        /// The page of the day that comes next.
        static func nextDay(_ app: LiftApp) throws -> PlanDayView {
            let block = try card(app)
            let next = try #require(block.nextDayID)
            let page = try day(app, block.id, next)
            return try #require(page)
        }

        static func swap(_ app: LiftApp, _ mesocycle: String, _ day: String, _ slot: String) throws -> ProgramSwapScreen {
            let request = ProgramSwapRequest(mesocycleID: mesocycle, dayID: day, slotID: slot)
            return try decoded(app.programSwapJSON(requestJSON: BridgeJSON.string(request), nowMillis: now, zoneID: Today.oslo))
        }

        // MARK: Whose plan

        static func seeded(_ ask: (inout DebugSession) -> Void = { _ in }) throws -> LiftApp {
            let app = try LiftApp(path: "", inMemory: true)
            try TodayAnswersTests.debug(app) {
                $0.seedSampleData = true
                ask(&$0)
            }
            return app
        }

        static func block(_ app: LiftApp) throws -> Mesocycle { try #require(app.read?.analysis?.mesocycle) }

        /// The stored block with something changed.
        static func edit(_ app: LiftApp, _ change: (inout Mesocycle) throws -> Void) throws {
            var block = try block(app)
            try change(&block)
            block.updatedAt = date(now)
            try app.save([block])
        }

        /// A training block from `start`, in the assessment's place when that's still running, as iOS's app accepts one.
        static func addTrainingBlock(_ app: LiftApp, from start: Day) throws {
            _ = try plan(app)
            let state = try #require(app.read)
            var next = try #require(state.snapshot).generate(kind: .standard, start: start)
            // Never at the instant the one it follows was made, as a test that has only just set up would have it: which of two that start
            // the same day counts would then turn on their random ids.
            next.createdAt = date(now).addingTimeInterval(1)
            try app.save(Replan.stamped(Replan.records(next: next, current: state.analysis?.mesocycle), now: date(now)))
            _ = try plan(app)
        }

        /// One more day a week to train than the plan was made for.
        static func addADay(_ app: LiftApp) throws {
            var profile = try #require(app.read?.profile)
            profile.schedule.daysPerWeek += 1
            profile.updatedAt = date(now)
            try app.save([ProfileRecord(profile)])
        }

        static let hotel = LifeModeKind.crunch(CrunchDials(minutesAvailable: 60, equipment: .hotelGym))

        // MARK: The block

        @Test func theSeededPlanIsAnAssessment() throws {
            let app = try Self.seeded()
            let plan = try Self.plan(app)
            let block = try #require(plan.block)
            #expect(block.phase == nil && block.kind == "Assessment" && block.split == "Upper / lower")
            #expect(block.start == "2026-11-26" && block.week == 3)
            let shown = try #require(app.read?.analysis?.block)
            #expect(block.end == shown.end.iso && block.weeks == shown.weeksTotal && block.weeks == block.bars.count)
            #expect(block.bars.filter(\.current).map(\.number) == [3] && block.bars.map(\.state).prefix(3) == ["done", "done", "now"])
            #expect(block.days.count == 4 && block.minutes == 60 && block.deloadReason == shown.deloadReason)
            let rationale = try Self.block(app).rationale
            #expect(block.headline == rationale.headline && block.reasons == rationale.reasons && block.confidence == rationale.confidence)
            #expect(!block.headline.isEmpty && !block.reasons.isEmpty)
            // It favours one thing, scored, and an assessment isn't rebuilt.
            let reason = "Your aerobic base is light, so cardio can run five minutes longer."
            #expect(plan.priorities == [PriorityView(label: "Conditioning", reason: reason, less: false, score: 100)])
            #expect(plan.replan == nil && plan.options.replan == nil)
            #expect(!plan.canStartAssessment && plan.life.isEmpty)
        }

        @Test func aTrainingBlockGoesByItsPhaseAndWhatItFavours() throws {
            let app = try Self.seeded()
            try Self.addTrainingBlock(app, from: Today.december(16))
            let engine = TrainingPriority(target: .conditioning, emphasis: 1, reason: "Your engine lags", source: .endurance)
            let pull = TrainingPriority(target: .region(.upperPull), emphasis: -1, reason: "Your pull leads", source: .strength)
            try Self.edit(app) { $0.priorities = [engine, pull] }
            let plan = try Self.plan(app)
            let block = try #require(plan.block)
            #expect(block.phase == "Maintenance" && block.kind == "Training block" && block.start == "2026-12-16" && block.week == 1)
            #expect(block.bars.last?.deload == true && block.bars.first?.state == "now" && block.bars.contains { $0.state == "heaviest" })
            let endurance = try #require(app.read?.analysis?.endurance.score)
            #expect(
                plan.priorities == [
                    PriorityView(label: engine.label, reason: "Your engine lags", less: false, score: Int(endurance.rounded())),
                    PriorityView(label: pull.label, reason: "your pull leads", less: true, score: nil),
                ])
            // Nothing favoured is a card that says so, except on an assessment.
            try Self.edit(app) { $0.priorities = [] }
            #expect(try Self.plan(app).priorities == [])
            try Self.edit(app) { $0.block.kind = .assessment }
            #expect(try Self.plan(app).priorities == nil)
        }

        /// A trip early in the block ends it there and counts as its deload: twelve days with the ones to the Sunday, and one bar.
        /// The block as stored isn't changed by it.
        @Test func aVacationMovesTheBlocksEnd() throws {
            let app = try Self.seeded()
            try Self.addTrainingBlock(app, from: Today.december(16))
            let before = try Self.card(app)
            #expect(before.end == "2027-01-24" && before.weeks == 6 && !before.bars.contains(where: \.away))
            try app.save([Today.lifeMode(.vacation, 23, 29)])
            let plan = try Self.plan(app)
            let after = try #require(plan.block)
            #expect(after.end == "2027-01-03" && after.weeks == 2 && after.deloadReason?.hasPrefix("Your vacation comes early") == true)
            #expect(after.bars.map(\.away) == [false, true] && after.bars.map(\.state) == ["now", "away"])
            #expect(try Self.block(app).block.end.iso == before.end)
            let away = try #require(plan.life.first)
            #expect(plan.life.count == 1 && away.kind == "vacation" && away.start == "2026-12-23" && away.end == "2026-12-29")
        }

        @Test func aDeloadSaysWhyItCame() throws {
            let app = try Self.seeded()
            try Self.edit(app) { $0.block.deloadReason = "Five sessions in a row felt hard." }
            #expect(try Self.plan(app).block?.deloadReason == "Five sessions in a row felt hard.")
        }

        // MARK: What's offered

        @Test func aPlanOutOfStepOffersItsReplan() throws {
            let app = try Self.seeded()
            try Self.addTrainingBlock(app, from: Today.december(16))
            #expect(try Self.plan(app).options.replan == "thisBlock", "offered for what Stadig Lift can't tell")
            #expect(try Self.plan(app).replan == nil)
            try Self.addADay(app)
            let plan = try Self.plan(app)
            #expect(plan.replan == ReplanPromptView(waiting: false, fromToday: true, reasons: ["Planned for 4 days a week; you now train 5."]))
            #expect(plan.options.replan == "thisBlock" && !plan.options.planNextBlock && plan.prompt == nil)

            // Today's session done, what's rebuilt starts tomorrow.
            var done = try Today.session(16, "Upper A")
            done.mesocycleID = try Self.block(app).id
            try app.save([done])
            #expect(try Self.plan(app, at: Today.decemberAt(16, 20)).replan?.fromToday == false)
        }

        /// The session is saved to the block it started in, so there's nothing to rebuild until it's over.
        @Test func aSessionRunningHoldsTheReplan() throws {
            let app = try Self.seeded()
            try Self.addTrainingBlock(app, from: Today.december(16))
            try Self.addADay(app)
            _ = try LiveSessionTests.send(app, LiveSessionTests.request("start"), at: Self.now)
            let running = try Self.plan(app)
            #expect(running.replan == nil && running.options.replan == nil && running.block != nil)
            _ = try LiveSessionTests.send(app, LiveSessionTests.discard(app), at: Self.now)
            #expect(try Self.plan(app).replan != nil)
        }

        @Test func aBlockWaitingForItsStartIsTheOneRebuilt() throws {
            let app = try Self.seeded()
            try Self.addTrainingBlock(app, from: Today.december(16))
            let start = try Self.block(app).block.end.adding(days: 1)
            try Self.addTrainingBlock(app, from: start)
            try Self.addADay(app)
            let plan = try Self.plan(app)
            let upcoming = try #require(app.read?.analysis?.upcoming)
            #expect(plan.prompt == NextBlockPromptView(kind: "waiting", start: start.iso, headline: upcoming.rationale.headline))
            #expect(plan.replan?.waiting == true && plan.replan?.reasons.count == 1 && plan.options.replan == "waiting")
            #expect(plan.block?.start == "2026-12-16" && !plan.options.planNextBlock)
        }

        /// In the deload a replan starts the next block. Once that's offered by its own name, the menu has it once.
        @Test func aDeloadStartsTheNextBlock() throws {
            let app = try Self.seeded()
            try Self.addTrainingBlock(app, from: Today.december(16))
            let deload = try #require(try Self.block(app).block.deloadRange)
            func at(_ day: Day) throws -> Int64 {
                let zone = try #require(TimeZone(identifier: Today.oslo))
                return Int64(day.at(hour: 12, minute: 0, timeZone: zone).timeIntervalSince1970 * 1000)
            }
            let first = try Self.plan(app, at: try at(deload.start))
            #expect(first.options.replan == "startNext" && !first.options.planNextBlock && first.prompt == nil)
            let last = try Self.plan(app, at: try at(deload.end))
            #expect(last.options.replan == nil && last.options.planNextBlock)
            #expect(last.prompt == NextBlockPromptView(kind: "wrappingUp", start: nil, headline: nil))
        }

        @Test func anAssessmentOffersTheNextBlockOnceItHasLearnedEnough() throws {
            let app = try Self.seeded()
            let running = try Self.plan(app)
            #expect(running.prompt == nil && !running.options.planNextBlock)
            // Ratings proven early, which takes more checks than the sample's three weeks have.
            app.read?.analysis?.assessment?.canFinishEarly = true
            let early = try Self.plan(app)
            #expect(early.prompt == NextBlockPromptView(kind: "assessmentEarly", start: nil, headline: nil) && early.options.planNextBlock)
            let over = try Self.plan(app, at: Self.now + 26 * 86_400_000)
            #expect(over.prompt == NextBlockPromptView(kind: "assessmentDone", start: nil, headline: nil) && over.options.planNextBlock)
        }

        @Test func prioritiseAutomaticallyIsTheSettings() throws {
            let app = try Self.seeded()
            let before = try Self.plan(app).options.autoPrioritise
            var settings = try #require(app.read).settings
            #expect(before == settings.autoPrioritise)
            settings.autoPrioritise.toggle()
            settings.updatedAt = Self.date(Self.now)
            try app.save([settings])
            #expect(try Self.plan(app).options.autoPrioritise == !before)
        }

        // MARK: The days

        @Test func theDayMarkedNextIsTodaysAnswer() throws {
            let app = try Self.seeded()
            func check(_ comment: Comment) throws -> String {
                let block = try Self.card(app)
                let next = try #require(block.days.first { $0.next }, comment)
                #expect(block.days.filter(\.next).count == 1 && block.nextDayID == next.dayID, comment)
                let session = try #require(Today.today(app, Self.now).session, comment)
                #expect(next.name == session.title, comment)
                #expect(next.lifts.count == session.liftNames.count + session.moreLifts, comment)
                return next.dayID
            }
            let first = try check("three rounds of the four days are done, so it's the first")
            // One more session moves both on to the second day.
            var done = try Today.session(15, "Upper A")
            done.mesocycleID = try Self.block(app).id
            try app.save([done])
            let second = try check("a round's first is done, so it's the second")
            #expect(second != first && second == app.read?.analysis?.mesocycle?.days[1].id.uuidString)
        }

        /// A day stored before the session's order changed begins with a warm-up and drills. The session has neither, so Plan hasn't.
        @Test func aDayShowsWhatItsSessionRuns() throws {
            let app = try Self.seeded()
            func slot(_ id: String, _ role: SlotRole) -> SlotPlan {
                SlotPlan(exerciseID: id, role: role, sets: [2], repRange: RepRange(8, 8), restSeconds: 0, seconds: 60)
            }
            try Self.edit(app) {
                $0.days[0].blocks.insert(
                    contentsOf: [
                        SessionBlockPlan(kind: .warmup, minutes: 6, slots: [slot("bike-zone-2", .warmup)]),
                        SessionBlockPlan(kind: .limiter, minutes: 5, slots: [slot("couch-stretch", .mobility)]),
                    ], at: 0)
            }
            let stored = try #require(app.database.all(Mesocycle.self).first?.days.first)
            #expect(stored.blocks.first?.kind == .warmup)
            let day = try Self.nextDay(app)
            #expect(day.dayID == stored.id.uuidString)
            let session = try #require(app.read?.snapshot?.plan())
            #expect(day.blocks.map(\.label) == ["Main lifts", "Accessories", "Conditioning", "Mobility"])
            #expect(day.blocks.flatMap(\.slots).map(\.slotID) == session.items.compactMap { $0.slotID?.uuidString })
            #expect(day.blocks.flatMap(\.slots).map(\.exerciseID) == session.items.map(\.exerciseID))
            // The card is the same day: its time leaves out mobility, and what isn't lifted is named beside it.
            let card = try #require(Self.card(app).days.first)
            #expect(card.minutes == day.minutes && card.mobilityMinutes == day.mobilityMinutes && card.name == day.name)
            #expect(card.minutes == day.blocks.filter { !$0.optional }.map(\.minutes).reduce(0, +))
            #expect(card.lifts.map(\.name) == day.blocks.prefix(2).flatMap(\.slots).map(\.name) && card.lifts.count == day.liftCount)
            #expect(card.extras.map(\.label) == ["Conditioning"] && card.extras.map(\.minutes) == [day.blocks[2].minutes])
        }

        @Test func mobilityIsOptionalAndHiddenAtZero() throws {
            let app = try Self.seeded()
            let offered = try Self.nextDay(app)
            #expect(offered.blocks.filter(\.optional).map(\.label) == ["Mobility"])
            #expect(offered.mobilityMinutes == offered.blocks.last?.minutes && (offered.mobilityMinutes ?? 0) > 0)

            var settings = try #require(app.read).settings
            settings.offersMobility = false
            settings.updatedAt = Self.date(Self.now)
            try app.save([settings])
            let off = try Self.nextDay(app)
            #expect(off.mobilityMinutes == nil && off.blocks.map(\.label) == offered.blocks.map(\.label).dropLast())
            #expect(off.minutes == offered.minutes, "it's after the session's time either way")
            #expect(try Self.card(app).days.allSatisfy { $0.mobilityMinutes == nil })
        }

        @Test func theSaunaShowsWhereTheGymHasOne() throws {
            let sauna = PlanHeatView(exerciseID: "sauna", name: "Sauna", minutes: 10)
            let app = try Self.seeded { $0.gymSauna = true }
            #expect(try Self.card(app).days.map(\.heat) == [sauna, sauna, sauna, sauna])
            let day = try Self.nextDay(app)
            #expect(day.heat == sauna && day.recoveryLabel == "Recovery")
            // Not in the hotel the person is in this week, though it's their own gym's still.
            try app.save([Today.lifeMode(Self.hotel, 14, 20)])
            #expect(try Self.nextDay(app).heat == nil)

            #expect(try Self.nextDay(try Self.seeded()).heat == nil)
            // Too short a session to end in one.
            var short = Today.answers
            (short.minutesPerSession, short.rooms, short.weightUnit) = (45, ["sauna"], "lb")
            let brief = try Today.setUp(short)
            #expect(try Self.nextDay(brief).heat == nil && Self.plan(brief).block?.days.contains { $0.heat != nil } == false)
            // It's there all the same, read on the thermometer of someone who lifts in pounds.
            #expect(brief.read?.heatOffer?.plan.temperatureC == HeatDose.usualTemperatureC("sauna", fahrenheit: true))
        }

        /// A day made by hand, each slot asking for something else.
        @Test func aSlotSaysWhatItAsks() throws {
            let app = try Self.seeded()
            let ride = ConditioningPlan(minutes: 20, zones: 2...3, style: .steady)
            let squat = SlotPlan(
                exerciseID: "barbell-back-squat", role: .main, sets: [3, 3, 4, 2], repRange: RepRange(5, 8), restSeconds: 150,
                restFiller: "couch-stretch", reason: "Your legs lag", fastSets: 2)
            let raise = SlotPlan(
                exerciseID: "db-lateral-raise", role: .accessory, sets: [3, 3, 3, 3], repRange: RepRange(12, 20), restSeconds: 75)
            let bike = SlotPlan(
                exerciseID: "bike-zone-2", role: .conditioning, sets: [1], repRange: RepRange(1, 1), restSeconds: 0, seconds: 1200, conditioning: ride
            )
            let hold = SlotPlan(
                exerciseID: "couch-stretch", role: .mobility, sets: [1], repRange: RepRange(1, 1), restSeconds: 0, seconds: 45)
            try Self.edit(app) {
                $0.days[0].blocks = [
                    SessionBlockPlan(kind: .main, minutes: 24, slots: [squat]), SessionBlockPlan(kind: .accessory, minutes: 9, slots: [raise, hold]),
                    SessionBlockPlan(kind: .conditioning, minutes: 20, slots: [bike]),
                ]
                $0.days[0].overflow = [OverflowItem(kind: .conditioning, title: "Easy cardio, 20 min", minutes: 20, stat: .endurance)]
            }
            let day = try Self.nextDay(app)
            func view(_ slot: SlotPlan, _ name: String, _ amount: SlotAmountView?, _ change: (inout PlanSlotView) -> Void) -> PlanSlotView {
                var view = PlanSlotView(
                    slotID: slot.id.uuidString, exerciseID: slot.exerciseID, name: name, swaps: false, weekSets: nil, restSeconds: nil, safety: nil,
                    line: nil, reason: nil, filler: nil, amount: amount)
                change(&view)
                return view
            }
            #expect(
                day.blocks == [
                    PlanDayBlock(
                        label: "Main lifts", minutes: 24, optional: false,
                        slots: [
                            view(squat, "Barbell Back Squat", SlotAmountView(text: nil, low: 2, high: 4, reps: "5–8", seconds: nil)) {
                                // The rest is the squat's own, whichever the block was stored with.
                                ($0.swaps, $0.weekSets, $0.restSeconds, $0.safety) = (true, [3, 3, 4, 2], 120, "fail with setup")
                                ($0.line, $0.reason, $0.filler) = ("Then 2 fast sets of 3", "Your legs lag", "Couch Stretch")
                            }
                        ]),
                    PlanDayBlock(
                        label: "Accessories", minutes: 9, optional: false,
                        slots: [
                            view(raise, "Dumbbell Lateral Raise", SlotAmountView(text: nil, low: 3, high: 3, reps: "12–20", seconds: nil)) {
                                ($0.swaps, $0.restSeconds, $0.safety) = (true, 75, "safe to fail")
                            },
                            view(hold, "Couch Stretch", SlotAmountView(text: nil, low: nil, high: nil, reps: nil, seconds: 45)) { _ in },
                        ]),
                    PlanDayBlock(
                        label: "Conditioning", minutes: 20, optional: false,
                        slots: [view(bike, "Bike", SlotAmountView(text: ride.summary, low: nil, high: nil, reps: nil, seconds: nil)) { _ in }]),
                ])
            #expect(day.minutes == 53 && day.mobilityMinutes == nil && day.overflow == ["Easy cardio, 20 min"])
            let card = try #require(Self.card(app).days.first)
            #expect(
                card.lifts.prefix(2) == [
                    PlanLiftView(name: "Barbell Back Squat", sets: 3, reps: "5–8", line: "Then 2 fast sets of 3"),
                    PlanLiftView(name: "Dumbbell Lateral Raise", sets: 3, reps: "12–20", line: nil),
                ])
            #expect(card.extras == [PlanExtraView(label: "Conditioning", minutes: 20)])
        }

        @Test func aLiftSwapsAndADrillDoesnt() throws {
            let app = try Self.seeded()
            let day = try Self.nextDay(app)
            for block in day.blocks {
                for slot in block.slots {
                    let lift = ["Main lifts", "Accessories"].contains(block.label)
                    #expect(slot.swaps == lift && (slot.restSeconds != nil) == lift && (slot.safety != nil) == lift, "\(slot.name)")
                    let screen = try Self.swap(app, day.mesocycleID, day.dayID, slot.slotID)
                    #expect(screen.current == (lift ? slot.name : nil) && screen.options.isEmpty == !lift, "\(slot.name)")
                    #expect(!screen.options.contains { $0.exerciseID == slot.exerciseID }, "\(slot.name)")
                }
            }
        }

        // MARK: What has gone

        @Test func aGoneDayAnswersNil() throws {
            let app = try Self.seeded()
            let block = try Self.card(app)
            let day = try #require(block.days.first).dayID
            #expect(try Self.day(app, block.id, day) != nil)
            #expect(try Self.day(app, block.id, UUID().uuidString) == nil)
            #expect(try Self.day(app, UUID().uuidString, day) == nil)
            // A block another has taken over from is still there to read.
            try Self.addTrainingBlock(app, from: Today.december(16))
            #expect(try Self.plan(app).block?.id != block.id && Self.day(app, block.id, day)?.dayID == day)
        }

        @Test func anUnknownIdIsNilNotAnError() throws {
            let app = try Self.seeded()
            let day = try Self.nextDay(app)
            let slot = try #require(day.blocks.first?.slots.first).slotID
            #expect(try Self.swap(app, day.mesocycleID, day.dayID, slot).current != nil)
            let gone = ProgramSwapScreen(current: nil, options: [])
            #expect(try Self.swap(app, day.mesocycleID, day.dayID, UUID().uuidString) == gone)
            #expect(try Self.swap(app, day.mesocycleID, UUID().uuidString, slot) == gone)
            #expect(try Self.swap(app, UUID().uuidString, day.dayID, slot) == gone)
        }

        @Test func aMalformedIdIsAnInvalidRequest() throws {
            let app = try Self.seeded()
            let id = UUID().uuidString
            try Self.expectInvalid(
                app,
                [
                    ("a day of no block", { _ = try Self.day(app, "block", id) }), ("no day", { _ = try Self.day(app, id, "day") }),
                    ("a swap in no block", { _ = try Self.swap(app, "", id, id) }), ("a swap on no day", { _ = try Self.swap(app, id, "1", id) }),
                    ("a swap of no slot", { _ = try Self.swap(app, id, id, "slot") }),
                    ("not a request", { _ = try app.programSwapJSON(requestJSON: "{}", nowMillis: Self.now, zoneID: Today.oslo) }),
                ])
        }

        // MARK: This week

        @Test func doneSessionsCarryTheirRecord() throws {
            let app = try Self.seeded()
            // Thursday, before its session: Monday's and Tuesday's are done, and Friday's is to come.
            let week = try #require(Self.plan(app, at: Today.decemberAt(17)).week)
            let state = try #require(app.read)
            let done = state.sessions.suffix(2)
            let days = try Self.block(app).days
            #expect(week.done == 2 && week.planned == 4)
            #expect(
                week.rows
                    == done.map {
                        PlanSessionRow(
                            day: $0.day.iso, title: $0.title, minutes: $0.minutes, state: "done", dayID: nil, sessionID: $0.id.uuidString)
                    }
                    + [("2026-12-17", "today", days[0]), ("2026-12-18", "planned", days[1])].map { day, state, planned in
                        PlanSessionRow(
                            day: day, title: planned.name, minutes: planned.minutes, state: state, dayID: planned.id.uuidString, sessionID: nil)
                    })
            #expect(week.rows.map(\.day) == ["2026-12-14", "2026-12-15", "2026-12-17", "2026-12-18"])
        }

        /// One in the morning on Thursday in Kiritimati, while it's Wednesday noon in Oslo. The block began on a Thursday.
        @Test func aDayInAnotherZone() throws {
            let app = try Self.seeded()
            let oslo = try Self.plan(app)
            let away = try Self.plan(app, at: Self.now, "Pacific/Kiritimati")
            #expect(oslo.block?.week == 3 && oslo.block?.bars.firstIndex(where: \.current) == 2)
            #expect(away.block?.week == 4 && away.block?.bars.firstIndex(where: \.current) == 3)
            #expect(oslo.week?.rows.map(\.state) == ["done", "done", "planned", "planned"])
            #expect(away.week?.rows.map(\.state) == ["done", "done", "today", "planned"])
            #expect(try Self.plan(app) == oslo)
        }

        // MARK: Life

        @Test func lifeRowsHoldAnOpenInjury() throws {
            let app = try Self.seeded()
            let knee = Injury(parts: [InjuredPart(.knee, side: .left)], severity: .mild)
            let open = Today.lifeMode(.injury(knee), 10, nil)
            try app.save([open, Today.lifeMode(.illness(.aboveNeck), 1, 4), Today.lifeMode(Self.hotel, 21, 27)])
            #expect(
                Set(try Self.plan(app).life.map(\.kind)) == ["injury", "crunch"], "the illness is over, and the crunch is still to come")
            #expect(
                try Self.plan(app).life.first { $0.kind == "injury" }
                    == PlanLifeRow(periodID: open.period.id.uuidString, kind: "injury", start: "2026-12-10", end: nil))
        }

        @Test func lifeRowsShowWithNoBlock() throws {
            let app = try Today.beforeTheQuestion(savingGym: true, planned: false)
            try app.save([Today.lifeMode(.vacation, 14, 20)])
            let plan = try Self.plan(app)
            #expect(plan.block == nil && plan.week == nil && plan.prompt == nil && plan.replan == nil && plan.priorities == nil)
            #expect(plan.life.map(\.kind) == ["vacation"] && plan.life.map(\.end) == ["2026-12-20"])
        }

        // MARK: No block

        @Test func beforeOnboardingThereIsNothingToStart() throws {
            let plan = try Self.plan(try LiftApp(path: "", inMemory: true))
            #expect(plan.block == nil && !plan.canStartAssessment && plan.life.isEmpty)
            #expect(!plan.options.planNextBlock && plan.options.replan == nil && plan.options.autoPrioritise == LiftSettings().autoPrioritise)
        }

        @Test func settingsWithNoBlockCanStart() throws {
            #expect(try Self.plan(try Today.beforeTheQuestion(savingGym: true, planned: false)).canStartAssessment)
            #expect(try !Self.plan(try Today.beforeTheQuestion(savingGym: true)).canStartAssessment)
        }

        /// What's kept beside the analysis, the replan and the sauna, is cleared with the profile. The block and the settings are still in
        /// the store, so keeping either would go on offering it to nobody.
        @Test func aDeletedProfileLeavesNothingOffered() throws {
            let app = try Self.seeded { $0.gymSauna = true }
            try Self.addTrainingBlock(app, from: Today.december(16))
            let before = try Self.plan(app)
            let day = try #require(before.block?.nextDayID)
            let block = try #require(before.block?.id)
            #expect(before.options.replan == "thisBlock" && app.read?.heatOffer != nil)
            try app.delete(ProfileRecord.self, ids: try app.database.all(ProfileRecord.self).map(\.id), now: Self.date(Self.now))
            let after = try Self.plan(app)
            #expect(after.block == nil && after.options.replan == nil && !after.canStartAssessment && app.read?.heatOffer == nil)
            #expect(try Self.day(app, block, day) == nil)
        }

        // MARK: A swap

        /// The session's own list goes by the hotel's gym. This one is for the rest of the block, which outlasts the trip.
        @Test func theSwapListIsTheUsualGyms() throws {
            let app = try Self.seeded()
            let day = try Self.nextDay(app)
            let slot = try #require(day.blocks.first?.slots.first)
            let usual = try Self.swap(app, day.mesocycleID, day.dayID, slot.slotID)
            try app.save([Today.lifeMode(Self.hotel, 14, 20)])
            #expect(try Self.swap(app, day.mesocycleID, day.dayID, slot.slotID) == usual)
            #expect(usual.options.count == 20 && usual.current == slot.name)

            let snapshot = try #require(app.read?.snapshot)
            let hotels = Substitutions.candidates(
                for: app.catalog.resolve(slot.exerciseID), in: app.catalog.all, availability: snapshot.gymForToday.availability, injuries: [],
                avoid: [], limit: 20)
            #expect(usual.options.map(\.exerciseID) != hotels.map(\.id), "the hotel's list is another")
        }

        @Test func aSwapSaysWhyItFits() throws {
            let app = try Self.seeded()
            let day = try Self.nextDay(app)
            let slot = try #require(day.blocks.first?.slots.first)
            let shoulder = Injury(parts: [InjuredPart(.shoulder, side: .left)], severity: .mild)
            try app.save([Today.lifeMode(.injury(shoulder), 14, nil)])
            let options = try Self.swap(app, day.mesocycleID, day.dayID, slot.slotID).options
            let current = app.catalog.resolve(slot.exerciseID)
            #expect(
                options.map(\.reason)
                    == options.map { SwapReason.line(for: app.catalog.resolve($0.exerciseID), replacing: current, injuries: [shoulder]) })
            #expect(options.contains { $0.reason?.contains("Easier on your shoulder") == true })
            // What the person has set aside isn't offered.
            var settings = try #require(app.read).settings
            let first = try #require(options.first).exerciseID
            settings.avoid.insert(first)
            settings.updatedAt = Self.date(Self.now)
            try app.save([settings])
            #expect(try !Self.swap(app, day.mesocycleID, day.dayID, slot.slotID).options.contains { $0.exerciseID == first })
        }

        // MARK: The call

        /// Any of the three can be the process's first call, and that is the one that closes a session left open for hours.
        @Test func theFirstCallClosesAnOldSession() throws {
            let late = LiveSessionTests.at(10 + 7 * 3600)
            let id = UUID().uuidString
            let request = BridgeJSON.string(ProgramSwapRequest(mesocycleID: id, dayID: id, slotID: id))
            let calls: [(String, (LiftApp) throws -> Void)] = [
                ("Plan", { _ = try $0.planJSON(nowMillis: late, zoneID: Today.oslo) }),
                ("a day", { _ = try $0.planDayJSON(mesocycleID: id, dayID: id, nowMillis: late, zoneID: Today.oslo) }),
                ("a swap", { _ = try $0.programSwapJSON(requestJSON: request, nowMillis: late, zoneID: Today.oslo) }),
            ]
            for (what, call) in calls {
                let folder = try Today.makeFolder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let (app, start) = try LiveSessionTests.started(in: folder)
                let logger = try LiveSessionTests.logger(start)
                _ = try LiveSessionTests.send(app, LiveSessionTests.request("log", set: logger.setID), at: LiveSessionTests.at(10))
                let reopened = try LiveSessionTests.openApp(folder)
                try call(reopened)
                #expect(try LiveSessionTests.records(reopened).count == 1 && reopened.live == nil, "\(what)")
                #expect(!FileManager.default.fileExists(atPath: LiveSessionTests.liveFile(folder).path), "\(what)")
                // And it's in this week's rows.
                #expect(try Self.plan(reopened, at: late).week?.rows.first?.sessionID == start.live?.id, "\(what)")
            }
        }

        @Test func askingSavesNothing() throws {
            let app = try Self.seeded()
            let day = try Self.nextDay(app)
            let before = app.revision
            _ = try Self.plan(app)
            _ = try Self.nextDay(app)
            let slot = try #require(day.blocks.first?.slots.first)
            _ = try Self.swap(app, day.mesocycleID, day.dayID, slot.slotID)
            #expect(app.revision == before)
        }
    }
}
