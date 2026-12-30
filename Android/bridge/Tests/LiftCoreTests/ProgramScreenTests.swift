import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// Program's desk, the block with nothing selected and the next one beside it, asked as Kotlin asks. What's laid out is LiftEngine's
    /// (`ProgramDeskFacts`, with tests of its own that hold it to iOS's desk): these are which block, day and zone it's asked about, and what
    /// crosses. At noon on Wednesday 2026-12-16 in Oslo, over the sample lifter, three weeks into the assessment, unless a test says
    /// otherwise.
    @Suite("Program's desk")
    struct ProgramScreenTests: SheetSuite {
        typealias Plan = PlanScreenTests

        // MARK: Asking

        static func screen(
            _ app: LiftApp, _ pane: String = "this", selected: String? = nil, at millis: Int64 = now, _ zone: String = Today.oslo
        ) throws -> DeskScreen {
            let request = BridgeJSON.string(DeskRequest(pane: pane, selected: selected))
            return try decoded(app.programJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
        }

        static func desk(_ app: LiftApp, _ pane: String = "this", at millis: Int64 = now, _ zone: String = Today.oslo) throws -> DeskView {
            let desk = try screen(app, pane, at: millis, zone).desk
            return try #require(desk)
        }

        static func overview(_ app: LiftApp, at millis: Int64 = now, _ zone: String = Today.oslo) throws -> BlockOverviewView? {
            let screen: BlockOverviewScreen = try decoded(app.overviewJSON(nowMillis: millis, zoneID: zone))
            return screen.block
        }

        static func column(_ app: LiftApp, at millis: Int64 = now) throws -> NextBlockColumnScreen {
            try decoded(app.offeredBlockJSON(nowMillis: millis, zoneID: Today.oslo))
        }

        /// Noon on a day in Oslo.
        static func noon(_ day: Day) throws -> Int64 {
            let zone = try #require(TimeZone(identifier: Today.oslo))
            return Int64(day.at(hour: 12, minute: 0, timeZone: zone).timeIntervalSince1970 * 1000)
        }

        /// A training block in its last deload day, when the next one is offered, and that moment.
        static func wrappingUp() throws -> (app: LiftApp, millis: Int64) {
            let app = try Plan.seeded()
            try Plan.addTrainingBlock(app, from: Today.december(16))
            let deload = try #require(try Plan.block(app).block.deloadRange)
            return (app, try noon(deload.end))
        }

        /// The sample with Tuesday's session still to do, so that it comes next on Wednesday. As the sample has them the week's four are done, and
        /// then none does until the next week begins.
        static func midweek() throws -> LiftApp {
            let app = try Plan.seeded()
            _ = try Plan.plan(app)
            let state = try #require(app.read)
            let last = try #require(state.sessions.max { $0.start < $1.start })
            try #require(last.day == Today.december(15))
            try app.delete(SessionRecord.self, ids: [last.id], now: date(now))
            return app
        }

        // MARK: The block running now

        /// As the block goes on, noon on the first day of each of its weeks: one column is lit, the ones before it are done, and a session
        /// not done in its week is missed there.
        @Test func eachWeekOfTheSeed() throws {
            let app = try Self.midweek()
            _ = try Self.screen(app)
            let mesocycle = try Plan.block(app)
            let sessions = try #require(app.read).sessions.filter { $0.mesocycleID == mesocycle.id }
            #expect(sessions.count == 11, "three of the third week's four are done")
            let weeks = try #require(app.read?.analysis?.block).weeksTotal
            #expect(weeks == 4)
            for week in 0..<weeks {
                let desk = try Self.desk(app, at: try Self.noon(mesocycle.block.start.adding(weeks: week)))
                #expect(desk.weeks.map(\.number) == [1, 2, 3, 4] && desk.weeks.firstIndex(where: \.current) == week)
                #expect(desk.weeks.filter(\.current).count == 1 && desk.weeks.map(\.done) == (0..<weeks).map { $0 < week })
                #expect(desk.weeks[week].state == "now" && desk.weeks.prefix(week).allSatisfy { $0.state == "done" })
            }

            let desk = try Self.desk(app)
            #expect(desk.mesocycleID == mesocycle.id.uuidString && desk.kind == "Assessment" && desk.split == "Upper / lower")
            #expect(desk.start == "2026-11-26" && desk.minutes == 60 && desk.editable && desk.starts == nil && desk.heat == nil)
            #expect(desk.headline == mesocycle.rationale.headline && desk.days.map(\.dayID) == mesocycle.days.map(\.id.uuidString))
            #expect(desk.weeks[0].start == "2026-11-26" && desk.weeks[1].start == "2026-12-03" && desk.weeks[0].end == "2026-12-02")
            for (day, planned) in zip(desk.days, mesocycle.days) {
                for (index, week) in day.weeks.enumerated() {
                    let done = sessions.first {
                        $0.dayID == planned.id && $0.day.iso >= desk.weeks[index].start && $0.day.iso <= desk.weeks[index].end
                    }
                    #expect(week.done == done?.day.iso, "\(day.name), week \(index + 1)")
                    #expect(day.rows.allSatisfy { ($0.cells[index].state == "done") == (done != nil) }, "\(day.name), week \(index + 1)")
                    #expect(!week.missed || index < 2)
                }
                #expect(day.lifts == day.rows.count && day.rows.allSatisfy { $0.cells.count == 4 && $0.bars.count == 4 })
                #expect(day.minutes <= 60 && day.workSets == day.rows.reduce(0) { sum, row in sum + (row.cells.last?.sets ?? 0) })
            }
            // The next session's column is lit on one day alone, and that's the one Today has.
            let next = try #require(desk.days.first { $0.next != nil })
            #expect(desk.days.filter { $0.next != nil }.count == 1 && desk.days.filter { $0.nextMinutes != nil }.count == 1)
            #expect(next.weeks.map(\.next) == [false, false, true, false] && next.rows.allSatisfy { $0.cells[2].state == "next" })
            let session = try #require(try Today.today(app, Self.now).session)
            #expect(next.name == session.title && next.nextMinutes == session.minutes)
        }

        /// The sample trains on Mondays, Tuesdays, Thursdays and Fridays: on Wednesday its session is only next, and on Thursday it's today's.
        @Test func theNextSessionIsTodaysOnItsDay() throws {
            let app = try Self.midweek()
            #expect(try Self.desk(app).days.compactMap(\.next) == ["next"])
            #expect(try Self.desk(app, at: Today.decemberAt(17)).days.compactMap(\.next) == ["today"])
            #expect(try Self.desk(Plan.seeded()).days.compactMap(\.next).isEmpty, "the week is done")
        }

        /// One in the morning on Thursday in Kiritimati, while it's Wednesday noon in Oslo. The block began on a Thursday.
        @Test func theWeekIsTheOneWhereThePersonIs() throws {
            let app = try Plan.seeded()
            #expect(try Self.desk(app).weeks.firstIndex(where: \.current) == 2)
            #expect(try Self.desk(app, at: Self.now, "Pacific/Kiritimati").weeks.firstIndex(where: \.current) == 3)
        }

        /// An estimate is the best of a lift's last three days, and which days those are is the person's zone's: half past eleven in the evening
        /// and seven the next morning in Oslo are one day in Los Angeles, and then the heavy one three days before still counts.
        @Test func anEstimateIsOfTheDaysWhereThePersonIs() throws {
            let app = try Plan.seeded()
            try Plan.addTrainingBlock(app, from: Today.december(16))
            let lift = try #require(try Self.desk(app).days.first?.rows.first)
            for (day, hour, minute, kg) in [(17, 18, 0, 200), (18, 18, 0, 50), (19, 23, 30, 50), (20, 7, 0, 50)] as [(Int, Int, Int, Double)] {
                try app.save([try ExerciseScreenTests.session(lift.exerciseID, day, hour: hour, minute: minute, kg)])
            }
            func estimate(_ zone: String) throws -> Double {
                let row = try Self.desk(app, at: Today.decemberAt(21), zone).days.first?.rows.first
                return try #require(row?.estimate?.amount)
            }
            #expect(try estimate("America/Los_Angeles") > 2 * estimate(Today.oslo))
        }

        /// The thirteen states iOS's own desk is held to, by the data LiftEngine's tests hold its facts to: a pair, a hold, a day not done, a
        /// lift left out, a deload that came early, a lift set aside, a gym in pounds with a sauna.
        @Test func aDeskIsItsFactsInEveryStateOfABlock() throws {
            struct Desks: Decodable {
                struct State: Decodable {
                    var name: String
                    var today: Day
                    var blocks: [String]
                    var shows: String
                    var settings: String
                    var gym: String
                    var trip: DayRange?
                }
                var profile: SharedProfile
                var settings: [String: LiftSettings]
                var gyms: [String: Gym]
                var blocks: [String: Mesocycle]
                var sessions: [SessionRecord]
                var states: [State]
            }
            let file = URL(fileURLWithPath: #filePath)
                .appendingPathComponent("../../../../../Packages/LiftEngine/Tests/LiftEngineTests/Fixtures/program-desk.json").standardizedFileURL
            let desks = try SystemJSON.decoder().decode(Desks.self, from: Data(contentsOf: file))
            #expect(desks.states.count == 13)
            var seen: Set<String> = []
            for state in desks.states {
                let app = try LiftApp(path: "", inMemory: true)
                try app.save([ProfileRecord(desks.profile)])
                try app.save([try #require(desks.settings[state.settings])])
                try app.save([try #require(desks.gyms[state.gym])])
                try app.save(try state.blocks.map { try #require(desks.blocks[$0]) })
                try app.save(desks.sessions.filter { $0.day < state.today })
                if let trip = state.trip {
                    let made = Self.date(Self.now)
                    let away = LifeModePeriod(kind: .vacation, start: trip.start, end: trip.end, createdBy: .liftTrack, updatedAt: made)
                    try app.save([LifeModeRecord(away)])
                }
                let current = state.shows != "upcoming"
                let comment = Comment(rawValue: state.name)
                let screen = try Self.screen(app, current ? "this" : "next", at: try Self.noon(state.today))
                let desk = try #require(screen.desk, comment)
                let read = try #require(app.read)
                let (snapshot, analysis) = (try #require(read.snapshot), try #require(read.analysis))
                let mesocycle = try #require(current ? analysis.next?.mesocycle : analysis.upcoming, comment)
                let facts = ProgramDeskFacts(
                    mesocycle, current: current, in: snapshot, sessions: read.sessions, timeZone: try #require(TimeZone(identifier: Today.oslo)))
                #expect(screen.kind == (current ? "this" : "next") && desk.mesocycleID == mesocycle.id.uuidString, comment)
                #expect(desk.order == facts.order.map(\.uuidString) && desk.weeks.firstIndex(where: \.current) == facts.nowIndex, comment)
                #expect(desk.weeks.map(\.load) == facts.weeks.map(\.load) && desk.weeks.map(\.done) == facts.weeks.map(\.isDone), comment)
                #expect(desk.weeks.map { $0.kind == "deload" } == facts.weeks.map(\.isDeload), comment)
                #expect(desk.weeks.map(\.number) == facts.weeks.map(\.number), comment)
                #expect(desk.weeks.contains { $0.kind == "after" } == (state.name == "trained on after a trip"), comment)
                #expect(desk.weeks.map { $0.state ?? "nil" } == facts.weeks.map { $0.state.map { "\($0)" } ?? "nil" }, comment)
                #expect(desk.weeks.map(\.start) == facts.weeks.map(\.range.start.iso) && desk.weeks.map(\.end) == facts.weeks.map(\.range.end.iso))
                #expect(desk.heat.map { "\($0.exerciseID) \($0.minutes)" } == (state.gym == "sauna" ? "sauna 10" : nil), comment)
                try #require(desk.days.count == facts.days.count, comment)
                for (day, fact) in zip(desk.days, facts.days) {
                    let comment = Comment(rawValue: "\(state.name), \(fact.name)")
                    #expect(day.dayID == fact.id.uuidString && day.name == fact.name && day.lifts == fact.lifts.count, comment)
                    #expect(day.workSets == fact.workSets && day.minutes == fact.minutes, comment)
                    #expect(day.mobilityMinutes ?? 0 == fact.mobilityMinutes && day.mobilityMinutes != 0, comment)
                    #expect(day.weeks == fact.weeks.map { DeskDayWeekView(done: $0.done?.iso, next: $0.isNext, missed: $0.missed) }, comment)
                    #expect((day.next != nil) == fact.weeks.contains(where: \.isNext) && (day.nextMinutes != nil) == (day.next != nil), comment)
                    #expect(day.nextMinutes == nil || day.nextMinutes == fact.nextMinutes, comment)
                    #expect(day.cardio.map(\.slotID) == fact.conditioning.map(\.id.uuidString), comment)
                    #expect(day.cardio.map(\.name) == fact.conditioning.map(\.exercise), comment)
                    #expect(day.cardio.map { $0.summary ?? "" } == fact.conditioning.map(\.sets), comment)
                    #expect(day.extras.map(\.label) == fact.extras.map(\.kind.label), comment)
                    #expect(day.extras.map(\.optional) == fact.extras.map { $0.kind == .cooldown || $0.kind == .recovery }, comment)
                    #expect(day.extras.map { $0.slots.map(\.name) } == fact.extras.map { $0.rows.map(\.exercise) }, comment)
                    #expect(day.extras.flatMap(\.slots).allSatisfy { $0.summary == nil && $0.short == nil }, comment)
                    try #require(day.rows.count == fact.lifts.count, comment)
                    for (row, lift) in zip(day.rows, fact.lifts) {
                        try Self.expect(row, is: lift, unit: snapshot.gym.unit, "\(state.name), \(fact.name), \(lift.exercise.id)")
                        if row.pair != nil { seen.insert("pair") }
                        if row.aside { seen.insert("aside") }
                        if row.score != nil, row.estimate != nil { seen.insert("numbers") }
                        for cell in row.cells {
                            seen.insert(cell.state)
                            if cell.sets == 0 { seen.insert("left out") }
                            if cell.seconds != nil { seen.insert("hold") }
                            if let tag = cell.styleTag { seen.insert(tag) }
                            if let change = cell.change { seen.insert(change.same ? "same" : change.more ? "more" : "less") }
                            if cell.share != nil { seen.insert("share") }
                        }
                    }
                }
            }
            // Every kind of thing a cell can say is in the data, so a wrong one shows.
            let all: Set = [
                "pair", "aside", "numbers", "done", "next", "planned", "missed", "left out", "hold", "pause", "drop", "same", "more", "less", "share",
            ]
            #expect(seen == all, "not in the data: \(all.subtracting(seen).sorted()), not expected: \(seen.subtracting(all).sorted())")
        }

        private static func expect(_ row: DeskLiftView, is lift: ProgramDeskFacts.Lift, unit: WeightUnit, _ what: String) throws {
            let comment = Comment(rawValue: what)
            #expect(row.slotID == lift.id.uuidString && row.exerciseID == lift.exercise.id && row.name == lift.exercise.name, comment)
            #expect(row.pair ?? "" == lift.row.superset && row.pair != "" && row.aside == lift.row.setAside && row.bars == lift.volume, comment)
            #expect(row.score == lift.score.map { Int($0.rounded()) }, comment)
            #expect(row.estimate == (try lift.estimateKg.map { try LoadView(kg: $0, basis: .external, unit: unit) }), comment)
            try #require(row.cells.count == lift.cells.count, comment)
            // A plank's load isn't shown, whatever was logged with it: its seconds are.
            let basis = lift.exercise.loadBasis
            for (cell, fact) in zip(row.cells, lift.cells) {
                #expect(cell.state == "\(fact.state)" && cell.sets == fact.sets && cell.reps == fact.reps, comment)
                let load = basis.showsLoad ? fact.loadKg : nil
                #expect(cell.load == (try load.map { try LoadView(kg: $0, basis: basis, unit: unit) }), comment)
                #expect(cell.seconds == (load == nil ? fact.seconds : nil) && cell.ratings == fact.ratings.map(\.rawValue), comment)
                #expect(cell.style == fact.style?.label, comment)
                #expect(cell.styleTag == [.restPause: "pause", .dropSet: "drop"][fact.style ?? .restPause] || cell.style == nil, comment)
                #expect((cell.styleTag == nil) == (cell.style == nil), comment)
                #expect((cell.change == nil) == (fact.changeKg == nil), comment)
                if let change = cell.change, let kg = fact.changeKg {
                    #expect(change.same == (change.amount == nil) && change.more == (kg > 0 && !change.same), comment)
                    if let amount = change.amount { #expect(amount == (try LoadView(kg: abs(kg), basis: .external, unit: unit)), comment) }
                }
                #expect(cell.share == fact.share(ofEstimateKg: lift.estimateKg, basis: basis), comment)
            }
        }

        /// A weighted hold or a carry can have both, and a cell has room for one: it says the load, as iOS's does.
        @Test func aCellSaysALoadBeforeATime() throws {
            let app = try Plan.seeded()
            _ = try Plan.plan(app)
            var sessions = try #require(app.read).sessions
            for s in sessions.indices {
                sessions[s].updatedAt = Self.date(Self.now)
                for e in sessions[s].exercises.indices {
                    for i in sessions[s].exercises[e].sets.indices { sessions[s].exercises[e].sets[i].seconds = 40 }
                }
            }
            try app.save(sessions)
            let done = try Self.desk(app).days.flatMap(\.rows).flatMap(\.cells).filter { $0.state == "done" }
            #expect(done.contains { $0.load != nil } && done.allSatisfy { $0.seconds == ($0.load == nil ? 40 : nil) })
        }

        /// A trip from the 23rd to the 29th ends a block that began on the 16th, and is its deload to the Sunday. Every call goes by it, as
        /// Plan does: iOS's desk runs on to 24 January under a heading that ends on the 3rd, and has its second week lit in the deload.
        @Test func aTripReshapesTheBlockInEveryCall() throws {
            let app = try Plan.seeded()
            try Plan.addTrainingBlock(app, from: Today.december(16))
            let (before, planned) = (try Self.desk(app), try Plan.block(app).block)
            #expect(before.end == "2027-01-24" && before.weeks.count == 6 && before.weeks.last?.start == "2027-01-18")
            try app.save([Today.lifeMode(.vacation, 23, 29)])

            let (desk, card) = (try Self.desk(app), try Plan.card(app))
            #expect(desk.start == "2026-12-16" && desk.end == "2027-01-03" && card.end == desk.end && desk.kind == "Training block")
            #expect(desk.deloadReason == card.deloadReason && desk.deloadReason?.hasPrefix("Your vacation comes early") == true)
            // Two columns, as Plan has two bars: the four weeks it never gets to are gone.
            #expect(desk.weeks.map(\.kind) == ["week", "deload"] && desk.weeks.map(\.number) == [1, nil] && card.bars.count == 2)
            #expect(desk.weeks.map(\.start) == ["2026-12-16", "2026-12-23"] && desk.weeks.map(\.end) == ["2026-12-22", "2027-01-03"])
            #expect(desk.weeks.map(\.current) == [true, false])
            // While they're away the deload is lit, on the desk and in the session.
            let away = try Self.desk(app, at: Today.decemberAt(24))
            #expect(away.weeks.map(\.current) == [false, true] && away.weeks[0].done)
            #expect(away.days.flatMap(\.weeks).filter(\.next).count == 1 && away.days.compactMap { $0.weeks.last }.contains(where: \.next))

            let block = try #require(try Self.overview(app))
            #expect(block.start == desk.start && block.end == desk.end && block.deloadReason == desk.deloadReason)
            let days = block.calendar.flatMap(\.days)
            #expect(days.last(where: \.inBlock)?.day == desk.end && days.filter(\.deload).first?.day == "2026-12-23")
            #expect(days.filter(\.vacation).map(\.day) == (23...29).map { "2026-12-\($0)" })

            // The block that's stored is as it was planned.
            #expect(try Plan.block(app).block == planned)
        }

        /// A trip in the block's first days has it start after it, and nothing of it is lit before then. What was done of it already is there.
        @Test func aTripAtItsStartPushesTheBlockBack() throws {
            let app = try Plan.seeded()
            try Plan.addTrainingBlock(app, from: Today.december(16))
            let block = try Plan.block(app)
            var session = try Today.session(16, "Upper A")
            (session.mesocycleID, session.dayID) = (block.id, block.days[1].id)
            try app.save([session])
            try app.save([Today.lifeMode(.vacation, 17, 23)])
            let (desk, card) = (try Self.desk(app, at: Today.decemberAt(18)), try Plan.card(app))
            #expect(desk.start == "2026-12-24" && desk.start == card.start && desk.end == card.end && !desk.weeks.contains(where: \.current))
            let first = try #require(desk.weeks.first)
            #expect(first.kind == "before" && first.number == nil && first.state == "done")
            #expect(first.start == "2026-12-16" && first.end == "2026-12-16")
            #expect(desk.weeks[1].number == 1 && desk.weeks[1].start == desk.start && desk.weeks.filter(\.done).count == 1)
            #expect(desk.days.map { $0.weeks[0].done } == block.days.map { $0.id == block.days[1].id ? "2026-12-16" : nil })
            #expect(try Self.overview(app)?.start == desk.start && Plan.block(app).block.start == Today.december(16))
        }

        /// A trip over the first days of a next block that's planned, or on its way, and the days the block has then.
        struct Trips: Sendable, CustomTestStringConvertible {
            var testDescription: String
            var trips: [DayRange]
            var block: DayRange
        }

        private static func day(_ month: Int, _ day: Int) -> Day { Day(year: 2027, month: month, day: day) }

        /// The next one is planned for 25 January to 7 March.
        static let trips = [
            Trips(testDescription: "over its start", trips: [DayRange(day(1, 25), day(1, 31))], block: DayRange(day(2, 1), day(3, 14))),
            Trips(testDescription: "ending the day before it", trips: [DayRange(day(1, 18), day(1, 24))], block: DayRange(day(1, 25), day(3, 7))),
            Trips(testDescription: "inside its weeks", trips: [DayRange(day(2, 8), day(2, 14))], block: DayRange(day(1, 25), day(2, 14))),
            Trips(
                testDescription: "two", trips: [DayRange(day(1, 25), day(1, 31)), DayRange(day(2, 22), day(2, 28))],
                block: DayRange(day(2, 1), day(2, 28))),
        ]

        static func away(_ range: DayRange) -> LifeModeRecord {
            LifeModeRecord(LifeModePeriod(kind: .vacation, start: range.start, end: range.end, createdBy: .liftTrack, updatedAt: date(now)))
        }

        /// Plan's line, the desk, the column beside it, a replan's sheet and the calendar the other app reads say one date, the block's own
        /// once its trips have moved it. A swap and a replan are saved to the block as it was planned.
        @Test(arguments: trips) func aTripMovesTheNextBlockEverywhere(_ trip: Trips) throws {
            let (app, last) = try Self.wrappingUp()
            let plan = try #require(NextBlockTests.ask(app, at: last).plan)
            #expect(try NextBlockTests.ask(app, "start", plan: plan.previewID, at: last).done)
            func stored() throws -> Mesocycle { try #require(try NextBlockTests.blocks(app).last) }
            let planned = try stored()
            #expect(planned.block.range == DayRange(Self.day(1, 25), Self.day(3, 7)))
            try app.save(trip.trips.map(Self.away))

            let (start, end) = (trip.block.start.iso, trip.block.end.iso)
            func expectOneDate(_ when: String) throws {
                let (desk, column) = (try Self.desk(app, "next", at: last), try Self.column(app, at: last))
                #expect(desk.starts == start && desk.start == start && desk.end == end, "the desk, \(when)")
                #expect(desk.weeks.first?.start == start && desk.weeks.last?.end == end, "its columns, \(when)")
                #expect(column.title == "starts" && column.start == start, "the column, \(when)")
                let prompt = try Plan.plan(app, at: last).prompt
                #expect(prompt?.kind == "waiting" && prompt?.start == start, "Plan's line, \(when)")
                #expect(app.read?.analysis?.calendar.deloads.last?.end == trip.block.end, "the calendar, \(when)")
                let sheet = try NextBlockTests.ask(app, replan: true, at: last)
                #expect(sheet.replan?.effect == "waiting" && sheet.replan?.start == start, "a replan's sheet, \(when)")
            }
            try expectOneDate("planned")
            #expect(try stored() == planned)

            let (day, lift) = (try #require(planned.days.first), try #require(planned.days.first?.strengthSlots.first))
            let other = try #require(app.read?.snapshot?.swapCandidates(for: lift.exerciseID).first)
            try PlanAnswersTests.answer(app, "swap") {
                ($0.mesocycleID, $0.dayID) = (planned.id.uuidString, day.id.uuidString)
                ($0.slotID, $0.exerciseID) = (lift.id.uuidString, other.id)
            }
            let swapped = try stored()
            #expect(swapped.block == planned.block && swapped.days.first?.strengthSlots.first?.exerciseID == other.id)
            try expectOneDate("swapped")

            let rebuilt = try #require(try NextBlockTests.ask(app, replan: true, at: last).plan)
            #expect(try NextBlockTests.ask(app, "start", replan: true, plan: rebuilt.previewID, at: last).done)
            #expect(try stored().id == planned.id && stored().block.start == Self.day(1, 25))
            try expectOneDate("rebuilt")
        }

        /// To look at before it's planned, it has the days it will have once it is.
        @Test func anOfferedBlockHasTheDaysItsTripsLeaveIt() throws {
            let (app, last) = try Self.wrappingUp()
            try app.save([Self.away(Self.trips[0].trips[0])])
            let offered = try Self.desk(app, "next", at: last)
            #expect(offered.start == "2027-02-01" && offered.end == "2027-03-14" && offered.starts == nil)
            #expect(app.offered?.block?.block.start == Self.day(1, 25), "what's planned from here is planned for its own day")
            let plan = try #require(NextBlockTests.ask(app, at: last).plan)
            #expect(try NextBlockTests.ask(app, "start", plan: plan.previewID, at: last).done)
            let planned = try Self.desk(app, "next", at: last)
            #expect(planned.start == offered.start && planned.end == offered.end && planned.weeks == offered.weeks)
        }

        // MARK: What cardio asks for

        @Test func aNarrowWeekHasTheFirstPartOfCardiosWords() throws {
            let app = try Plan.seeded()
            let rows = try Self.desk(app).days.flatMap(\.cardio)
            try #require(!rows.isEmpty)
            #expect(rows.allSatisfy { $0.summary?.contains(" · ") == true && $0.short?.contains(" · ") == false })
            #expect(rows.allSatisfy { row in row.summary.flatMap { summary in row.short.map(summary.hasPrefix) } == true })
        }

        // MARK: No block

        @Test func noBlock() throws {
            let nobody = try LiftApp(path: "", inMemory: true)
            let unplanned = try Today.beforeTheQuestion(savingGym: true, planned: false)
            for app in [nobody, unplanned] {
                for pane in ["this", "next"] {
                    let none = DeskScreen(kind: "none", hasNext: false, nextPlanned: false, offersNextBlock: false, selected: nil, desk: nil)
                    #expect(try Self.screen(app, pane) == none)
                    #expect(try Self.screen(app, pane, selected: UUID().uuidString) == none)
                }
                #expect(try Self.overview(app) == nil)
                #expect(try Self.column(app) == NextBlockColumnScreen(title: nil, start: nil, block: nil, canPlan: false))
            }
        }

        // MARK: The next block

        /// Offered, it's as it would be planned now, to look at. Planned, it waits for its day and its lifts can be swapped.
        @Test func aNextBlockIsEditableOnceItsSaved() throws {
            let (app, last) = try Self.wrappingUp()
            #expect(try !Self.screen(app).hasNext && Self.screen(app, "next").kind == "this", "none is offered before the deload's end")
            #expect(try Self.column(app) == NextBlockColumnScreen(title: nil, start: nil, block: nil, canPlan: false))

            let offered = try Self.screen(app, "next", at: last)
            let desk = try #require(offered.desk)
            #expect(offered.kind == "next" && offered.hasNext && !offered.nextPlanned && offered.offersNextBlock)
            #expect(!desk.editable && desk.starts == nil && desk.start == "2027-01-25" && desk.kind == "Training block")
            #expect(!desk.weeks.contains { $0.current || $0.done } && desk.days.allSatisfy { $0.next == nil && $0.nextMinutes == nil })
            #expect(try Self.screen(app, at: last).kind == "this" && Self.screen(app, at: last).hasNext)
            let column = try Self.column(app, at: last)
            #expect(column.title == "offered" && column.start == nil && column.canPlan)
            let shown = try #require(column.block)
            #expect(shown.kind == "Training block" && shown.loadingWeeks == desk.weeks.filter { $0.kind == "week" }.count && shown.deload)
            #expect(shown.split == desk.split && shown.headline == desk.headline && !shown.reasons.isEmpty)
            #expect(shown.days.map(\.dayID) == desk.days.map(\.dayID) && !shown.days.contains(where: \.next), "the block on the desk")
            #expect(shown.days.map(\.lifts.count) == desk.days.map(\.lifts))
            #expect(try NextBlockTests.blocks(app).count == 2, "it's only looked at")

            let plan = try #require(NextBlockTests.ask(app, at: last).plan)
            #expect(try NextBlockTests.ask(app, "start", plan: plan.previewID, at: last).done)
            let planned = try Self.screen(app, "next", at: last)
            #expect(planned.kind == "next" && planned.hasNext && planned.nextPlanned && !planned.offersNextBlock)
            #expect(planned.desk?.mesocycleID == plan.previewID && planned.desk?.editable == true && planned.desk?.starts == "2027-01-25")
            let waiting = try Self.column(app, at: last)
            #expect(waiting.title == "starts" && waiting.start == "2027-01-25" && !waiting.canPlan)
            #expect(waiting.block?.days.map(\.dayID) == planned.desk?.days.map(\.dayID))
        }

        /// The slot selected in it has to be there the next time it's asked about.
        @Test func anOfferedBlockKeepsItsIdsUntilTheRecordsChange() throws {
            let (app, last) = try Self.wrappingUp()
            let first = try Self.desk(app, "next", at: last)
            #expect(try Self.desk(app, "next", at: last) == first)
            app.revision += 1
            #expect(try Self.desk(app, "next", at: last) == first, "a set logged in the session moves the revision, and nothing it's planned from")
            try Plan.addADay(app)
            let second = try Self.desk(app, "next", at: last)
            #expect(second.mesocycleID != first.mesocycleID && first.days.count == 4 && second.days.count == 5)
            let stored = try #require(app.offered?.block)
            #expect(stored.createdAt == Self.date(last) && stored.updatedAt == Self.date(last), "made at the moment asked, not the clock's")
        }

        /// The day's scores wait for a later hour when a clock that was wrong has kept some for it, and are read again then. Nothing the
        /// block is planned from has changed, and no page is told that anything has.
        @Test func anOfferedBlockStaysWhenOnlyTheScoresAreDue() throws {
            let (app, last) = try Self.wrappingUp()
            let today = Day(year: 2027, month: 1, day: 24)
            typealias Days = ScoreDaysTests
            try app.save([try Days.kept(today, 18, 1), try Days.kept(today.adding(days: 10), 12, 1)])
            let (first, revision) = (try Self.desk(app, "next", at: last), app.revision)
            #expect(try Days.days(app).first { $0.day == today }?.scores[.strength] == 1, "it still waits")
            let evening = try Days.oslo(today, 19)
            #expect(try Self.desk(app, "next", at: evening) == first && app.revision == revision)
            #expect(try Days.days(app).first { $0.day == today }?.scores[.strength] != 1, "they were read again")
            let london = try Self.desk(app, "next", at: evening, "Europe/London")
            #expect(london.mesocycleID != first.mesocycleID && app.revision > revision, "another zone may have a session on another day")
            #expect(try Self.desk(app, "next", at: try Days.oslo(today.adding(days: 1), 9)).mesocycleID != first.mesocycleID, "a day on")
        }

        /// Whoever hasn't said is asked first, so there's nothing to look at, and the way to be asked is still there.
        @Test func thePhaseIsAskedFirst() throws {
            let app = try Today.setUp(Self.with(Today.answers) { $0.phase = nil })
            _ = try Self.screen(app)
            app.read?.analysis?.assessment?.canFinishEarly = true
            let screen = try Self.screen(app, "next")
            #expect(screen.kind == "this" && !screen.hasNext && !screen.nextPlanned && screen.offersNextBlock)
            #expect(try Self.column(app) == NextBlockColumnScreen(title: nil, start: nil, block: nil, canPlan: false))
        }

        // MARK: What's selected

        @Test func anUnknownSlotIsNoSlot() throws {
            let (app, last) = try Self.wrappingUp()
            let (this, next) = (try Self.desk(app, at: last), try Self.desk(app, "next", at: last))
            let (mine, its) = (try #require(this.order.first), try #require(next.order.first))
            for pane in ["this", "next"] {
                #expect(try Self.screen(app, pane, selected: mine, at: last).selected == mine, "a slot of either block stays, whichever shows")
                #expect(try Self.screen(app, pane, selected: its, at: last).selected == its)
                #expect(try Self.screen(app, pane, selected: UUID().uuidString, at: last).selected == nil)
                #expect(try Self.screen(app, pane, at: last).selected == nil)
            }
            try Plan.addADay(app)
            #expect(try Self.screen(app, "next", selected: its, at: last).selected == nil, "the block it was in is no more")
        }

        // MARK: The block, with nothing selected

        @Test func theOverviewIsTheBlockAndItsCalendar() throws {
            let app = try Plan.seeded()
            try app.save([Today.lifeMode(.vacation, 21, 22)])
            let block = try #require(try Self.overview(app))
            let mesocycle = try #require(app.read?.analysis?.next?.mesocycle)
            #expect(block.kind == "Assessment" && block.start == "2026-11-26" && block.end == mesocycle.block.end.iso)
            #expect(block.headline == mesocycle.rationale.headline && block.reasons == mesocycle.rationale.reasons)
            #expect(block.confidence == mesocycle.rationale.confidence && block.deloadReason == mesocycle.block.deloadReason)
            let days = block.calendar.flatMap(\.days)
            #expect(block.calendar.allSatisfy { $0.days.count == 7 } && days.first?.day == "2026-11-26")
            #expect(days.filter(\.today).map(\.day) == ["2026-12-16"] && days.filter(\.vacation).map(\.day) == ["2026-12-21", "2026-12-22"])
            #expect(Set(days.filter(\.trained).map(\.day)) == Set(try #require(app.read).sessions.map(\.day.iso)))
            // Monday, Tuesday, Thursday and Friday are the sample's days, and one that's gone without a session isn't one any more.
            #expect(days.first { $0.day == "2026-12-17" }?.training == true && days.first { $0.day == "2026-12-16" }?.training == false)
            #expect(days.filter(\.inBlock).last?.day == block.end)
        }

        @Test func theOverviewSaysWhatItFavours() throws {
            let app = try Plan.seeded()
            try Plan.addTrainingBlock(app, from: Today.december(16))
            let engine = TrainingPriority(target: .conditioning, emphasis: 1, reason: "Your engine lags", source: .endurance)
            let pull = TrainingPriority(target: .region(.upperPull), emphasis: -1, reason: "Your pull leads", source: .strength)
            try Plan.edit(app) { $0.priorities = [engine, pull] }
            let block = try #require(try Self.overview(app))
            #expect(
                block.priorities == [
                    PriorityView(label: engine.label, reason: "Your engine lags", less: false, score: nil),
                    PriorityView(label: pull.label, reason: "Your pull leads", less: true, score: nil),
                ])
            #expect(block.calendar.map(\.number).prefix(2) == [1, 2] && block.calendar.contains { $0.deload && $0.number == nil })
            #expect(block.calendar.flatMap(\.days).contains { $0.checkIn && $0.deload })
        }

        // MARK: Damage

        /// The first lift of the block's first day, done with `kg` on the bar.
        static func lifted(_ app: LiftApp, _ kg: Double) throws {
            _ = try screen(app)
            let mesocycle = try Plan.block(app)
            let (day, slot) = (try #require(mesocycle.days.first), try #require(mesocycle.days.first?.strengthSlots.first))
            let start = Date(timeIntervalSince1970: Double(try Today.decemberAt(16, 8)) / 1000)
            let set = LoggedSet(
                exerciseID: slot.exerciseID, date: start.addingTimeInterval(600), kind: .working, loadKg: kg, reps: 5, targetReps: 5,
                rating: .orange, bodyweightKg: 80, stoppedAtFormBreakdown: false, restBeforeSeconds: nil, heartRatePeak: nil, seconds: nil,
                style: nil)
            try app.save([
                SessionRecord(
                    start: start, end: start.addingTimeInterval(3000), title: day.name, mesocycleID: mesocycle.id, dayID: day.id,
                    exercises: [ExerciseLog(slotID: slot.id, exerciseID: slot.exerciseID, sets: [set])], timeZoneID: Today.oslo)
            ])
        }

        /// A backup that was tampered with, or a sum gone wrong: a set's load is held at ten tonnes as it's read, in either unit.
        @Test func aDamagedLoadIsHeld() throws {
            let app = try Plan.seeded()
            try Self.lifted(app, 1e300)
            let row = try #require(try Self.desk(app).days.first?.rows.first)
            #expect(row.cells[2].state == "done" && row.cells[2].load?.amount == 10_000)
            #expect(row.estimate?.amount ?? 0 > 10_000 && row.score ?? 0 > 100)

            let pounds = try Plan.seeded()
            var gym = try #require(pounds.read).gym
            gym.unit = .lb
            gym.updatedAt = Self.date(Self.now)
            try pounds.save([gym])
            try Self.lifted(pounds, 1.5e308)
            let load = try #require(try Self.desk(pounds).days.first?.rows.first?.cells[2].load)
            #expect(load.unit == "lb" && (22_046...22_047).contains(load.amount ?? 0))
        }

        /// Two slots with one id, and a day with none.
        @Test func aDamagedBlockIsHeld() throws {
            let app = try Plan.seeded()
            try Plan.edit(app) { block in
                let first = try #require(block.days[0].blocks.firstIndex { $0.slots.contains(where: \.isLift) })
                block.days[0].blocks[first].slots.append(block.days[0].blocks[first].slots[0])
                block.days[1].blocks = []
            }
            let desk = try Self.desk(app)
            #expect(desk.days.count == 4 && desk.days[1].rows.isEmpty && desk.days[1].workSets == 0)
            #expect(try Plan.day(app, desk.mesocycleID, desk.days[0].dayID) != nil)
            #expect(try SlotScreenTests.ask(app, desk.mesocycleID, desk.days[0].dayID, desk.days[0].rows[0].slotID) != nil)
            #expect(try Self.overview(app) != nil)
            try Plan.edit(app) { $0.days = [] }
            #expect(try Self.desk(app).days.isEmpty)
        }

        // MARK: The call

        @Test func aRequestThatSaysTooLittleIsRefused() throws {
            let app = try Plan.seeded()
            try Self.expectInvalid(
                app,
                [
                    ("no such pane", { _ = try Self.screen(app, "both") }), ("a slot that isn't one", { _ = try Self.screen(app, selected: "slot") }),
                    ("not a request", { _ = try app.programJSON(requestJSON: "{}", nowMillis: Self.now, zoneID: Today.oslo) }),
                ])
            #expect(throws: LiftCoreError.unknownTimeZone("Mars/Base")) { try Self.overview(app, at: Self.now, "Mars/Base") }
        }

        @Test func theFirstCallClosesAnOldSession() throws {
            try Self.expectClosesAnOldSession([
                ("the desk", { _ = try Self.screen($0, at: $1) }), ("the overview", { _ = try Self.overview($0, at: $1) }),
                ("the next block", { _ = try Self.column($0, at: $1) }),
            ])
        }

        /// Every call there is, of either block, a slot of each and the library, over all that's in the store.
        @Test func askingSavesNothing() throws {
            let (app, last) = try Self.wrappingUp()
            _ = try Self.screen(app, at: last)
            let (before, store) = (app.revision, try DataTests.contents(app))
            for pane in ["this", "next"] {
                let desk = try Self.desk(app, pane, at: last)
                let (day, slot) = (try #require(desk.days.first), try #require(desk.order.first))
                #expect(try Self.screen(app, pane, selected: slot, at: last).selected == slot)
                #expect(try SlotScreenTests.ask(app, desk.mesocycleID, day.dayID, slot, minutes: 30, all: true, at: last) != nil)
            }
            _ = try Self.overview(app, at: last)
            _ = try Self.column(app, at: last)
            #expect(try !LibraryScreenTests.ask(app, at: last) { $0.query = "press" }.rows.isEmpty)
            #expect(try app.revision == before && DataTests.contents(app) == store && app.lastSwapped.held.isEmpty)
        }
    }
}
