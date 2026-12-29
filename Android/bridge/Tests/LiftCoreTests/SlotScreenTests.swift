import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// A slot in full, beside the desk. Its facts are LiftEngine's (`SlotFacts`, `ProgramLayout`, `ExercisePage`), with tests of their own:
    /// these are whose slot it is, which lines it has, and what crosses. At noon on Wednesday 2026-12-16 in Oslo, over the sample lifter,
    /// unless a test says otherwise.
    @Suite("Program's inspector")
    struct SlotScreenTests: SheetSuite {
        typealias Plan = PlanScreenTests
        typealias Program = ProgramScreenTests

        static func ask(
            _ app: LiftApp, _ mesocycle: String, _ day: String, _ slot: String, minutes: Int? = nil, all: Bool = false, at millis: Int64 = now
        ) throws -> SlotView? {
            let request = SlotRequest(mesocycleID: mesocycle, dayID: day, slotID: slot, minutes: minutes, all: all)
            let screen: SlotScreen = try decoded(
                app.programSlotJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: Today.oslo))
            return screen.slot
        }

        /// The first lift of the day that comes next, as the desk has it.
        static func nextLift(_ app: LiftApp) throws -> (block: String, day: DeskDayView, lift: DeskLiftView) {
            let desk = try Program.desk(app)
            let day = try #require(desk.days.first { $0.next != nil })
            return (desk.mesocycleID, day, try #require(day.rows.first))
        }

        static func lift(_ app: LiftApp, minutes: Int? = nil, all: Bool = false) throws -> SlotView {
            let (block, day, lift) = try nextLift(app)
            let slot = try ask(app, block, day.dayID, lift.slotID, minutes: minutes, all: all)
            return try #require(slot)
        }

        // MARK: What's on the desk

        /// Whatever a row or a chip says, what it opens says too, and it stays selected: in both blocks, in every state of them. A session's
        /// mobility is worked out for today, so the program's own drill in that place is another, and with a test offered each is one on.
        @Test func everyRowAndChipOpensItsOwn() throws {
            let (offered, last) = try Program.wrappingUp()
            let planned = try Program.wrappingUp().app
            let plan = try #require(NextBlockTests.ask(planned, at: last).plan)
            #expect(try NextBlockTests.ask(planned, "start", plan: plan.previewID, at: last).done)
            try planned.save(Program.trips[0].trips.map(Program.away))
            let away = try Plan.seeded()
            try Plan.addTrainingBlock(away, from: Today.december(16))
            try away.save([Today.lifeMode(.vacation, 23, 29)])
            let states: [(name: String, app: LiftApp, millis: Int64)] = [
                ("the assessment", try Plan.seeded(), Self.now), ("a session to do", try Program.midweek(), Self.now), ("one offered", offered, last),
                ("one planned, with a trip over its start", planned, last), ("a trip in the block", away, Self.now),
            ]
            var (panes, tests, others) = (0, 0, 0)
            for (name, app, millis) in states {
                for pane in ["this", "next"] {
                    let screen = try Program.screen(app, pane, at: millis)
                    guard let desk = screen.desk, screen.kind == pane else { continue }
                    panes += 1
                    let blocks = try #require(app.read).mesocycles + [app.offered?.block].compactMap(\.self)
                    let stored = Dictionary(
                        blocks.flatMap(\.days).flatMap(\.slots).map { ($0.id.uuidString, $0.exerciseID) }, uniquingKeysWith: { first, _ in first })
                    for day in desk.days {
                        let shown = day.rows.map { ($0.slotID, $0.name) } + (day.cardio + day.extras.flatMap(\.slots)).map { ($0.slotID, $0.name) }
                        for (id, said) in shown {
                            let slot = try Self.ask(app, desk.mesocycleID, day.dayID, id, at: millis)
                            #expect(slot?.name == said && slot?.dayName == day.name, "\(name), \(pane): \(day.name)'s \(said)")
                            #expect(try Program.screen(app, pane, selected: id, at: millis).selected == id, "\(name), \(pane): \(said)")
                            guard let slot else { continue }
                            if MobilityTest(exerciseID: slot.exerciseID) != nil { tests += 1 }
                            if stored[id] != slot.exerciseID { others += 1 }
                        }
                    }
                }
            }
            #expect(panes == 7, "two blocks where there's a next one")
            #expect(tests > 0 && others > tests, "a test is offered, and the program's own drills aren't these")
        }

        // MARK: A lift

        @Test func aLiftOfTheNextSessionInFull() throws {
            let app = try Program.midweek()
            let (block, day, lift) = try Self.nextLift(app)
            let slot = try #require(try Self.ask(app, block, day.dayID, lift.slotID))
            let planned = try #require(try Plan.block(app).days.flatMap(\.slots).first { $0.id.uuidString == lift.slotID })
            let exercise = app.catalog.resolve(planned.exerciseID)
            #expect(slot.exerciseID == lift.exerciseID && slot.name == lift.name && slot.dayName == day.name && slot.lift && !slot.aside)
            #expect(slot.kindLine == exercise.kindLine)
            // As its cell on the desk has it, and as Today's session does.
            let (cell, next) = (try #require(lift.cells.first { $0.state == "next" }), try #require(slot.next))
            #expect(!next.today && next.sets == cell.sets && "\(next.reps)" == cell.reps && next.load == cell.load && next.load?.amount != nil)
            #expect(slot.weeks == [1, 2, 3, 4].map { WeekSetsView(number: $0, deload: false, sets: planned.sets(week: $0 - 1)) })
            #expect(slot.reps == planned.repRange.label && slot.rest == planned.startingRest(exercise))
            // The estimate is its own page's.
            let page = try ExerciseScreenTests.page(app, exercise.id)
            #expect(slot.estimate == page.estimate && slot.estimate != nil && slot.facts == page.facts)
            #expect(slot.reason == planned.reason ?? "A main lift: the day's heaviest work, progressed first.")
            let onTheDay = try #require(try Self.ask(app, block, day.dayID, lift.slotID, at: Today.decemberAt(17)))
            #expect(onTheDay.next?.today == true)
        }

        /// A day made by hand: two lifts in turn, one in a rest-pause's place, cardio and a drill.
        @Test func whatIsSaidOfEachKindOfSlot() throws {
            let app = try Plan.seeded()
            try Plan.addTrainingBlock(app, from: Today.december(16))
            var squat = SlotPlan(
                exerciseID: "barbell-back-squat", role: .main, sets: [3, 3, 4, 4, 5], repRange: RepRange(5, 8), restSeconds: 150,
                restFiller: "couch-stretch", reason: "Your legs lag", fastSets: 2)
            var raise = SlotPlan(
                exerciseID: "db-lateral-raise", role: .accessory, sets: [3, 3, 3, 3, 3], repRange: RepRange(12, 20), restSeconds: 75)
            (squat.supersetGroup, raise.supersetGroup) = (1, 1)
            let ride = ConditioningPlan(minutes: 20, zones: 2...3, style: .steady)
            let bike = SlotPlan(
                exerciseID: "bike-zone-2", role: .conditioning, sets: [1], repRange: RepRange(1, 1), restSeconds: 0, seconds: 1200, conditioning: ride
            )
            let hold = SlotPlan(exerciseID: "couch-stretch", role: .mobility, sets: [1], repRange: RepRange(1, 1), restSeconds: 0, seconds: 45)
            let slots = [squat, raise, bike, hold]
            try Plan.edit(app) {
                $0.days[0].blocks = [
                    SessionBlockPlan(kind: .main, minutes: 24, slots: [squat]), SessionBlockPlan(kind: .accessory, minutes: 9, slots: [raise]),
                    SessionBlockPlan(kind: .conditioning, minutes: 20, slots: [bike]), SessionBlockPlan(kind: .cooldown, minutes: 5, slots: [hold]),
                ]
            }
            let block = try Plan.block(app)
            let dayID = block.days[0].id.uuidString
            #expect(try Self.ask(app, block.id.uuidString, dayID, hold.id.uuidString) == nil, "the session has today's drills in its place")
            // The last of them, which is a drill whether or not a test comes first.
            let extras = try #require(try Program.desk(app).days.first { $0.dayID == dayID }).extras
            let drill = try #require(extras.first { $0.label == SessionBlockKind.cooldown.label }?.slots.last)
            let ids = slots.dropLast().map(\.id.uuidString) + [drill.slotID]
            let views = try ids.map { try #require(try Self.ask(app, block.id.uuidString, dayID, $0)) }
            #expect(views.map(\.lift) == [true, true, false, false] && views.map(\.canSwap) == [true, true, false, false])
            #expect(views.map(\.reps) == ["5–8", "12–20", nil, nil] && views.map(\.fastLine) == ["Then 2 fast sets of 3", nil, nil, nil])
            #expect(views.map(\.rest) == [120, 75, nil, nil] && views.map(\.filler) == ["Couch Stretch", nil, nil, nil])
            #expect(views.map(\.partners) == [["Dumbbell Lateral Raise"], ["Barbell Back Squat"], [], []])
            #expect(views.map(\.reason).prefix(2) == ["Your legs lag", ProgramRows.defaultReason(.accessory)])
            #expect(views[2].reason == ProgramRows.defaultReason(.conditioning) && views[3].name == drill.name && !views[3].reason.isEmpty)
            #expect(views.suffix(2).allSatisfy { $0.estimate == nil && $0.weeks.isEmpty && $0.swaps.isEmpty && !$0.moreSwaps })
            #expect(views[0].weeks.map(\.deload) == [false, false, false, false, false, true] && views[0].weeks.map(\.number) == [1, 2, 3, 4, 5, 6])
            #expect(views[0].weeks.map(\.sets) == [3, 3, 4, 4, 5, 3])
            // The styles are the desk's: what its cells have, week by week.
            let row = try #require(try Program.desk(app).days[0].rows.last)
            #expect((views[1].styleLine != nil) == row.cells.contains { $0.style != nil })
        }

        /// The raise ends its hard weeks in drop sets, for someone who isn't new to it.
        @Test func theStyledWeeksAreSaid() throws {
            let app = try Plan.seeded()
            try Plan.addTrainingBlock(app, from: Today.december(16))
            let desk = try Program.desk(app)
            let styled = desk.days.flatMap { day in day.rows.filter { $0.cells.contains { $0.style != nil } }.map { (day.dayID, $0) } }
            let (day, row) = try #require(styled.first, "a block of the sample's has a styled lift")
            let slot = try #require(try Self.ask(app, desk.mesocycleID, day, row.slotID))
            let line = try #require(slot.styleLine)
            let first = try #require(row.cells.firstIndex { $0.style != nil })
            #expect(line.hasPrefix("Week") && line.contains("\(first + 1)") && slot.weeks.map(\.sets) == row.cells.map(\.sets))
        }

        @Test func aLiftSetAsideSaysSo() throws {
            let app = try Program.midweek()
            let (block, day, lift) = try Self.nextLift(app)
            try PlanAnswersTests.answer(app, "setAside") { $0.exerciseID = lift.exerciseID }
            let slot = try #require(try Self.ask(app, block, day.dayID, lift.slotID))
            #expect(slot.aside && slot.next == nil, "the session has another in its place")
            let now = try #require(try Program.desk(app).days.first { $0.dayID == day.dayID }?.rows.first { $0.slotID == lift.slotID })
            let (cell, was) = (now.cells[2], lift.cells[2])
            #expect(was.state == "next" && was.load != nil && now.aside && cell.state == "planned" && cell.load == nil && cell.change == nil)
        }

        /// The sample's assessment has no deload until a trip gives it one: then its slots have a deload's sets, as the desk's column has, and
        /// they're what the next session asks once the trip has begun.
        @Test func aSlotsWeeksGoByTheTrip() throws {
            let app = try Program.midweek()
            #expect(try Self.lift(app).weeks.map(\.deload) == [false, false, false, false])
            try app.save([Today.lifeMode(.vacation, 17, 23)])
            #expect(try Self.lift(app).weeks.map(\.deload) == [false, false, false, true], "in its fourth week's place")
            let away = try Today.decemberAt(22)
            let desk = try Program.desk(app, at: away)
            let day = try #require(desk.days.first { $0.next != nil })
            let lift = try #require(day.rows.first)
            let slot = try #require(try Self.ask(app, desk.mesocycleID, day.dayID, lift.slotID, at: away))
            #expect(slot.next?.sets == slot.weeks[3].sets && slot.weeks[3].sets < slot.weeks[0].sets)
            #expect(slot.weeks.map(\.sets) == lift.cells.map(\.sets) && desk.weeks.map { $0.kind == "deload" } == slot.weeks.map(\.deload))
        }

        /// The next session is a day of this block's, and the next block's days have none.
        @Test func aNextBlocksSlotIsOnlyLookedAtUntilItsSaved() throws {
            let (app, last) = try Program.wrappingUp()
            func first() throws -> SlotView {
                let desk = try Program.desk(app, "next", at: last)
                let day = try #require(desk.days.first)
                let row = try #require(day.rows.first)
                let slot = try Self.ask(app, desk.mesocycleID, day.dayID, row.slotID, all: true, at: last)
                return try #require(slot)
            }
            let offered = try first()
            #expect(offered.next == nil && !offered.canSwap && offered.swaps.isEmpty && !offered.moreSwaps && !offered.weeks.isEmpty)
            #expect(!offered.refit.blocks.isEmpty)
            let plan = try #require(NextBlockTests.ask(app, at: last).plan)
            _ = try NextBlockTests.ask(app, "start", plan: plan.previewID, at: last)
            let planned = try first()
            #expect(planned.next == nil && planned.canSwap && planned.swaps.count > 3 && planned.moreSwaps)
        }

        // MARK: Swaps

        @Test func threeThenTwenty() throws {
            let app = try Program.midweek()
            let (block, day, lift) = try Self.nextLift(app)
            let options = try Plan.swap(app, block, day.dayID, lift.slotID).options
            #expect(options.count == 20)
            let (few, all) = (try Self.lift(app), try Self.lift(app, all: true))
            #expect(few.swaps.map(\.exerciseID) == options.prefix(3).map(\.exerciseID) && few.moreSwaps && few.canSwap)
            #expect(all.swaps.map(\.exerciseID) == options.map(\.exerciseID) && all.moreSwaps)
            let exercise = app.catalog.resolve(try #require(options.first).exerciseID)
            #expect(few.swaps.first == SubstituteView(exerciseID: exercise.id, name: exercise.name, kindLine: exercise.kindLine))
        }

        /// With three or fewer there's nothing to ask for, and with none the lift can still be swapped: the page says nothing fits.
        @Test func aBareGymOffersWhatItHas() throws {
            let app = try Program.midweek()
            _ = try Program.screen(app)
            let lift = try Self.nextLift(app).lift.exerciseID
            let options = try Self.lift(app, all: true).swaps
            for left in [3, 0] {
                var settings = try #require(app.read).settings
                // Each time more is set aside, the next in line would come up: all but the ones left are.
                let keep = Set(options.prefix(left).map(\.exerciseID) + [lift])
                settings.avoid = Set(app.catalog.all.map(\.id)).subtracting(keep)
                settings.updatedAt = Self.date(Self.now)
                try app.save([settings])
                let slot = try Self.lift(app)
                #expect(slot.swaps.count == left && !slot.moreSwaps && slot.canSwap)
            }
        }

        // MARK: Another length

        @Test func refitWritesNothing() throws {
            let app = try Program.midweek()
            let planned = try Self.lift(app)
            let (before, blocks) = (app.revision, try DataTests.contents(app))
            let short = try Self.lift(app, minutes: 30)
            #expect(try app.revision == before && DataTests.contents(app) == blocks)
            #expect(planned.refit.minutes == nil && short.refit.minutes == 30)
            func minutes(_ fit: DayFitView) -> Int {
                fit.blocks.filter { !["Mobility", "Recovery"].contains($0.label) }.reduce(0) { $0 + $1.minutes }
            }
            #expect(minutes(short.refit) <= 30 && minutes(planned.refit) > 40 && minutes(planned.refit) <= 60)
            #expect(short.refit != planned.refit && Self.with(short) { $0.refit = planned.refit } == planned, "only the look at its day")

            // As it's planned, it's the day on Plan's page.
            let page = try Plan.nextDay(app)
            #expect(planned.refit.blocks.flatMap(\.slots).map(\.name) == page.blocks.flatMap(\.slots).map(\.name))
            #expect(planned.refit.overflow == page.overflow && planned.refit.blocks.map(\.label) == page.blocks.map(\.label))
            let sets = try #require(try Plan.block(app).days.flatMap(\.slots).first { $0.exerciseID == planned.exerciseID })
            let slot = try #require(planned.refit.blocks.flatMap(\.slots).first { $0.name == planned.name })
            #expect(slot.sets == sets.sets(week: 0) && slot.reps == sets.repRange.label)
            #expect(planned.refit.blocks.first { $0.label == "Mobility" }?.slots.allSatisfy { $0.sets == nil && $0.reps == nil } == true)

            // Each length iOS offers, as the engine fits the day to it.
            let (block, day, _) = try Self.nextLift(app)
            let (mesocycle, snapshot) = (try Plan.block(app), try #require(app.read?.snapshot))
            let stored = try #require(mesocycle.days.first { $0.id.uuidString == day.dayID })
            #expect(block == mesocycle.id.uuidString)
            for length in [30, 45, 60, 90] {
                let fit = try Self.lift(app, minutes: length).refit
                let shown = snapshot.shown(try #require(snapshot.refitted(stored, of: mesocycle, minutes: length)), minutes: length)
                #expect(fit.minutes == length && fit.blocks.map(\.minutes) == shown.blocks.map(\.minutes), "\(length) min")
                #expect(fit.blocks.map { $0.slots.map(\.sets) } == shown.blocks.map { $0.slots.map { $0.isLift ? $0.sets(week: 0) : nil } })
                #expect(fit.overflow == shown.overflow.map(\.title), "\(length) min")
            }
            #expect(try app.revision == before && DataTests.contents(app) == blocks)
        }

        /// A block's sets grow week by week. A day at any length is shown as its first week has it, like the pages of Plan.
        @Test func aDaysSetsAreItsFirstWeeks() throws {
            let app = try Program.midweek()
            try Plan.edit(app) { block in
                for d in block.days.indices {
                    for b in block.days[d].blocks.indices {
                        for s in block.days[d].blocks[b].slots.indices where block.days[d].blocks[b].slots[s].isLift {
                            block.days[d].blocks[b].slots[s].sets = [2, 3, 4, 5]
                        }
                    }
                }
            }
            let sets = try Self.lift(app).refit.blocks.flatMap(\.slots).compactMap(\.sets)
            #expect(!sets.isEmpty && sets.allSatisfy { $0 == 2 })
        }

        @Test func aDayInTurnSaysSo() throws {
            let app = try Plan.seeded()
            try Plan.edit(app) { block in
                for at in block.days[0].blocks.indices where block.days[0].blocks[at].kind == .accessory {
                    for slot in block.days[0].blocks[at].slots.indices { block.days[0].blocks[at].slots[slot].supersetGroup = 1 }
                }
            }
            let block = try Plan.block(app)
            let day = block.days[0]
            let first = try #require(day.strengthSlots.first)
            let slot = try #require(try Self.ask(app, block.id.uuidString, day.id.uuidString, first.id.uuidString))
            #expect(slot.refit.blocks.filter { $0.slots.contains(where: \.superset) }.map(\.label) == ["Accessories"])
        }

        /// A damaged block with one lift's id on two of its days: each day's row opens its own.
        @Test func oneIdOnTwoDaysOpensEachDaysOwn() throws {
            let app = try Plan.seeded()
            try Plan.edit(app) {
                let id = try #require($0.days[0].strengthSlots.first).id
                let main = try #require($0.days[1].blocks.firstIndex { $0.kind == .main })
                $0.days[1].blocks[main].slots[0].id = id
            }
            let desk = try Program.desk(app)
            let rows = try desk.days.prefix(2).map { (day: $0, row: try #require($0.rows.first)) }
            #expect(rows[0].row.slotID == rows[1].row.slotID && rows[0].row.name != rows[1].row.name)
            for (day, row) in rows {
                let slot = try #require(try Self.ask(app, desk.mesocycleID, day.dayID, row.slotID), "\(day.name)'s \(row.name)")
                #expect(slot.name == row.name && slot.dayName == day.name)
            }
            #expect(try Self.ask(app, desk.mesocycleID, desk.days[2].dayID, rows[0].row.slotID) == nil, "a day without it")
        }

        // MARK: What has gone

        @Test func aGoneSlotIsNil() throws {
            let app = try Program.midweek()
            let (block, day, lift) = try Self.nextLift(app)
            let gone = UUID().uuidString
            #expect(try Self.ask(app, block, day.dayID, lift.slotID) != nil)
            #expect(try Self.ask(app, gone, day.dayID, lift.slotID) == nil && Self.ask(app, block, gone, lift.slotID) == nil)
            #expect(try Self.ask(app, block, day.dayID, gone) == nil)
            #expect(try Self.ask(try LiftApp(path: "", inMemory: true), block, day.dayID, lift.slotID) == nil)
            // Of a block that's over, it isn't on the desk.
            try Plan.addTrainingBlock(app, from: Today.december(16))
            #expect(try Self.ask(app, block, day.dayID, lift.slotID) == nil)
        }

        @Test func aRequestThatSaysTooLittleIsRefused() throws {
            let app = try Program.midweek()
            let (block, day, lift) = try Self.nextLift(app)
            try Self.expectInvalid(
                app,
                [
                    ("no block", { _ = try Self.ask(app, "block", day.dayID, lift.slotID) }),
                    ("no day", { _ = try Self.ask(app, block, "", lift.slotID) }), ("no slot", { _ = try Self.ask(app, block, day.dayID, "1") }),
                    ("no minutes", { _ = try Self.ask(app, block, day.dayID, lift.slotID, minutes: 0) }),
                    ("too many minutes", { _ = try Self.ask(app, block, day.dayID, lift.slotID, minutes: 601) }),
                    ("not a request", { _ = try app.programSlotJSON(requestJSON: "{}", nowMillis: Self.now, zoneID: Today.oslo) }),
                ])
        }

        @Test func theFirstCallClosesAnOldSession() throws {
            let id = UUID().uuidString
            try Self.expectClosesAnOldSession([("a slot", { _ = try Self.ask($0, id, id, id, at: $1) })])
        }
    }
}
