import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// The program desk's facts in the states a block goes through, held to the text iOS's own desk was written out as before its rules
/// moved here (`program-desk.txt`). Stadig Lift's `ProgramDeskTests` holds the desk itself to the same file, and says how it's written.
@Suite("The program desk's facts")
struct ProgramDeskFactsTests {
    /// `program-desk.json`: everything the states share, by the names each state has for its own.
    struct Desks: Decodable {
        struct State: Decodable {
            var name: String
            var today: Day
            var blocks: [String]
            var shows: String
            var settings: String
            var gym: String
            /// Days away, which move the block: "reshaped" shows it as they leave it.
            var trip: DayRange?
        }

        var profile: SharedProfile
        var settings: [String: LiftSettings]
        var gyms: [String: Gym]
        var blocks: [String: Mesocycle]
        var sessions: [SessionRecord]
        var states: [State]
    }

    @Test func theDeskAsItWas() throws {
        let desks = try desks()
        #expect(desks.states.count == 13)
        let lines = try desks.states.flatMap { try text($0, of: desks) }
        let kept = String(decoding: try SavedJSON.fixture("program-desk.txt"), as: UTF8.self)
            .split(separator: "\n", omittingEmptySubsequences: false).dropLast().map(String.init)
        for (line, asItWas) in zip(lines, kept) { #expect(line == asItWas) }
        #expect(lines.count == kept.count)
    }

    /// A block on offer can start today, once the one before it is over: what's lit or done goes by which block is running, not the day.
    @Test func aBlockThatIsntRunningHasNothingLitOrDone() throws {
        let desks = try desks()
        let known = try known(try #require(desks.states.first { $0.name == "last loading week" }), of: desks)
        let block = try #require(known.snapshot.analysis?.mesocycle)
        let running = ProgramDeskFacts(block, current: true, in: known.snapshot, sessions: known.sessions)
        #expect(running.nowIndex == 3 && running.weeks.contains(where: \.isDone), "the day would light a week of it")
        let looked = ProgramDeskFacts(block, current: false, in: known.snapshot, sessions: known.sessions)
        #expect(looked.nowIndex == nil && !looked.weeks.contains { $0.isNow || $0.isDone })
        #expect(looked.weeks.map(\.state) == [nil, nil, .heaviest, nil, .deload])
        #expect(looked.days.flatMap(\.weeks).allSatisfy { $0.done == nil && !$0.isNext } && looked.days.allSatisfy { $0.nextMinutes == nil })
        #expect(looked.days.flatMap(\.lifts).flatMap(\.cells).allSatisfy { $0.state != .done && $0.state != .next })
    }

    /// Each lift of the next session set aside in turn, in kilograms and in pounds: its week says what's planned for it, as the weeks
    /// after it do, not what its stand-in is asked. The mark stays, and the other lifts say what they're asked.
    @Test(arguments: ["usual", "sauna"]) func aLiftSetAsideHasNoneOfItsStandInsNumbers(gym: String) throws {
        var desks = try desks()
        var state = try #require(desks.states.first { $0.name == "last loading week" })
        state.gym = gym
        let unit = try #require(desks.gyms[gym]?.unit)
        #expect(unit == (gym == "sauna" ? .lb : .kg))
        let usual = try known(state, of: desks)
        let next = try #require(usual.snapshot.analysis?.next)
        func lifts(_ known: (snapshot: LiftSnapshot, sessions: [SessionRecord])) throws -> [ProgramDeskFacts.Lift] {
            let desk = ProgramDeskFacts(
                try #require(known.snapshot.analysis?.mesocycle), current: true, in: known.snapshot, sessions: known.sessions)
            return try #require(desk.days.first { $0.id == next.day.id }).lifts
        }
        let before = try lifts(usual)
        var loaded = 0
        for (index, lift) in before.enumerated() {
            #expect(lift.cells[3].state == .next && !lift.row.setAside)
            desks.settings["aside"] = usual.snapshot.settings
            desks.settings["aside"]?.avoid = [lift.exercise.id]
            state.settings = "aside"
            let standIn = try #require(try known(state, of: desks).snapshot.plan()?.items.first { $0.slotID == lift.id }).exerciseID
            #expect(standIn != lift.exercise.id)
            // Done before, on a day of its own, so the session knows what to ask of it.
            let start = state.today.adding(days: -4).date()
            let sets = (0..<3).map { _ in
                LoggedSet(exerciseID: standIn, date: start, loadKg: unit.toKilograms(unit == .lb ? 50 : 25), reps: 8, rating: .green)
            }
            let log = ExerciseLog(exerciseID: standIn, sets: sets)
            var done = desks
            done.sessions.append(SessionRecord(start: start, end: start.addingTimeInterval(1200), title: "", planned: false, exercises: [log]))
            let aside = try known(state, of: done)
            let items = try #require(aside.snapshot.plan()).items
            let item = try #require(items.first { $0.slotID == lift.id })
            #expect(item.exerciseID == standIn)
            if (item.workSets.first?.loadKg ?? 0) > 0 { loaded += 1 }

            let after = try lifts(aside)
            let cell = after[index].cells[3]
            #expect(after[index].row.setAside && cell.state == .planned && cell.loadKg == nil && cell.changeKg == nil, "\(lift.exercise.id)")
            let slot = try #require(next.day.slots.first { $0.id == lift.id })
            #expect(cell.reps == slot.repRange.label && cell.sets == ProgramLayout.setsByWeek(slot, block: next.mesocycle.block)[3].sets)
            #expect(after[index].cells.prefix(3) == lift.cells.prefix(3) && after[index].cells[4] == lift.cells[4])
            for other in after where other.id != lift.id {
                let asked = try #require(items.first { $0.slotID == other.id }?.workSets.first)
                #expect(other.cells[3].state == .next && other.cells[3].loadKg == asked.loadKg && other.cells[3].reps == "\(asked.targetReps)")
            }
        }
        #expect(loaded > 0, "a stand-in with a load to mistake for the lift's")
    }

    /// A damaged backup can hold a slot twice. It has two rows then, as on Plan, both by the first of them, and the app goes on.
    @Test func aSlotThereTwiceHasTwoRows() throws {
        let desks = try desks()
        let known = try known(try #require(desks.states.first { $0.name == "last loading week" }), of: desks)
        var block = try #require(known.snapshot.analysis?.mesocycle)
        let accessories = try #require(block.days[0].blocks.firstIndex { $0.kind == .accessory })
        let first = try #require(block.days[0].blocks[accessories].slots.first)
        var second = first
        second.sets = [7]
        block.days[0].blocks[accessories].slots.append(second)
        let desk = ProgramDeskFacts(block, current: true, in: known.snapshot, sessions: known.sessions)
        let both = desk.days[0].lifts.filter { $0.id == first.id }
        #expect(both.count == 2 && Set(both.map(\.cells)).count == 1)
        #expect(both.allSatisfy { $0.cells.last?.sets == ProgramLayout.deloadSets(lastLoadingWeek: first.sets(week: 3)) })
    }

    /// Blocks begun on a Monday, a Wednesday and a Friday, each as planned, with its deload brought forward, and around a trip: in its
    /// first days, early, late and in its deload.
    private static let blocks: [TrainingBlock] = [0, 2, 4].flatMap { offset in
        let start = Fixture.start.adding(days: offset)
        let planned = BlockScheduler.aligned(TrainingBlock(kind: .standard, start: start, loadingWeeks: 5))
        var early = planned
        early.deloadStart = start.adding(days: 16)
        early.endOverride = start.adding(days: 22).nearestSunday
        let trips = [1, 7, 23, 37].map { DayRange(start.adding(days: $0), start.adding(days: $0 + 6)) }
        let assessment = BlockScheduler.aligned(TrainingBlock(kind: .assessment, start: start, loadingWeeks: 4, deloadWeeks: 0))
        return [planned, early, assessment, BlockScheduler.reflow(assessment, vacations: [trips[2]])]
            + trips.map { BlockScheduler.reflow(planned, vacations: [$0]) }
    }

    /// The desk of a block with two days of one lift, the first done on the days given and the second never, and nothing else known.
    private func desk(_ block: TrainingBlock, done: [Day] = [], today: Day) -> ProgramDeskFacts {
        let squat = SlotPlan(
            exerciseID: "barbell-back-squat", role: .main, sets: [3, 3, 4, 4, 5], repRange: RepRange(5, 8), restSeconds: 180)
        let lower = PlannedDay(name: "Lower A", focus: .lower, blocks: [SessionBlockPlan(kind: .main, minutes: 30, slots: [squat])])
        let bench = SlotPlan(exerciseID: "barbell-bench-press", role: .main, sets: [3], repRange: RepRange(5, 8), restSeconds: 180)
        let upper = PlannedDay(name: "Upper A", focus: .upper, blocks: [SessionBlockPlan(kind: .main, minutes: 30, slots: [bench])])
        let mesocycle = Mesocycle(
            block: block, split: .upperLower, days: [lower, upper], priorities: [], rationale: Rationale(headline: ""), minutesPerSession: 60,
            phase: .assumedMaintenance)
        var snapshot = LiftSnapshotTests().snapshot(analysed: false)
        snapshot.today = today
        let sessions = done.map { day in
            let start = day.date().addingTimeInterval(12 * 3600)
            let sets = [LoggedSet(exerciseID: squat.exerciseID, date: start, loadKg: 100, reps: 6, rating: .green)]
            return SessionRecord(
                start: start, end: start.addingTimeInterval(3600), title: "", mesocycleID: mesocycle.id, dayID: lower.id,
                exercises: [ExerciseLog(slotID: squat.id, exerciseID: squat.exerciseID, sets: sets)])
        }
        return ProgramDeskFacts(mesocycle, current: true, in: snapshot, sessions: sessions)
    }

    /// The desk has a column for each of Plan's bars, with the same days, and lights the same one, whatever day it is. A loading week the
    /// block never gets to had one on the desk alone, with dates past the block's end.
    @Test func theColumnsArePlansBars() throws {
        for block in Self.blocks {
            for today in stride(from: block.start.adding(days: -3), through: block.end.adding(days: 3), by: 1) {
                let said = Comment(rawValue: "\(block.start) – \(block.end), on \(today)")
                let desk = desk(block, today: today)
                let bars = PlanFacts.weekBars(block, today: today, vacations: [])
                #expect(desk.weeks.map(\.range) == block.weeks.map(\.range), said)
                #expect(desk.weeks.map(\.number) == bars.map { $0.deload ? nil : $0.number }, said)
                #expect(desk.weeks.map(\.isNow) == bars.map(\.current) && desk.nowIndex == bars.firstIndex(where: \.current), said)
                #expect(desk.weeks.map(\.isDone) == bars.map(\.done), said)
                // The heaviest is one that comes, and everything under the columns has as many.
                #expect(desk.weeks.contains { $0.load == 1 && !$0.isDeload }, said)
                let lift = try #require(desk.days.first?.lifts.first)
                #expect(lift.cells.map(\.week) == desk.weeks.map(\.week) && lift.volume.count == bars.count, said)
                #expect(desk.days[0].weeks.map(\.week) == desk.weeks.map(\.week), said)
            }
        }
    }

    /// A session on any day from two weeks before a block to three after it is on the desk, once, under dates that have it: a trip put in
    /// afterwards moves a block's start and its end past what was done.
    @Test func nothingDoneIsLeftOut() throws {
        for block in Self.blocks {
            for done in stride(from: block.start.adding(days: -14), through: block.end.adding(days: 21), by: 1) {
                let said = Comment(rawValue: "\(block.start) – \(block.end), done \(done)")
                let desk = desk(block, done: [done], today: block.end.adding(days: 30))
                let index = try #require(desk.days[0].weeks.firstIndex { $0.done == done }, said)
                #expect(desk.days[0].weeks.compactMap(\.done) == [done], said)
                #expect(desk.weeks[index].range.contains(done) && desk.weeks[index].state == .done, said)
                let cells = try #require(desk.days[0].lifts.first).cells
                #expect(cells.indices.filter { cells[$0].state == .done } == [index] && cells[index].loadKg == 100, said)
                #expect(desk.weeks.count == block.weeks.count + (block.range.contains(done) ? 0 : 1), said)
            }
        }
    }

    /// Two days trained, then a trip, and the block starts after it: the first two have a column before its first week, which keeps its
    /// number, and the same day done again has its own. Trained on past the end, each week has one, and none is lit.
    @Test func weeksOutsideTheBlockAreColumns() throws {
        let start = Fixture.start
        let planned = TrainingBlock(kind: .standard, start: start, loadingWeeks: 4)
        let moved = BlockScheduler.reflow(planned, vacations: [DayRange(start.adding(days: 3), start.adding(days: 9))])
        #expect(moved.start == start.adding(days: 10))
        let first = [start, start.adding(days: 1), start.adding(days: 11)]
        let before = desk(moved, done: first, today: start.adding(days: 12))
        #expect(before.weeks.map(\.week).prefix(2) == [.before, .loading(0)] && before.weeks.map(\.number).prefix(3) == [nil, 1, 2])
        #expect(before.weeks[0].range == DayRange(first[0], first[1]) && before.weeks[0].state == .done && before.weeks[0].load == 0)
        #expect(before.nowIndex == 1 && before.days[0].weeks.map(\.done).prefix(3) == [first[1], first[2], nil])
        #expect(before.days[0].lifts[0].volume.first == 0 && before.days[0].lifts[0].volume.contains(1))
        #expect(!before.days[1].weeks[0].missed && before.days[1].lifts[0].cells[0].state == .missed, "a day not done then wasn't asked for")

        let on = [planned.end.adding(days: 1), planned.end.adding(days: 7), planned.end.adding(days: 8)]
        let after = desk(planned, done: on, today: on[2])
        #expect(after.weeks.suffix(3).map(\.week) == [.deload, .after, .after])
        #expect(after.weeks.suffix(2).map(\.range) == [DayRange(on[0], on[1]), DayRange(on[2], on[2])])
        #expect(after.weeks.suffix(2).allSatisfy { $0.isDone && $0.state == .done } && after.nowIndex == nil, "it's over, trained in today or not")
    }

    /// Once the block's over nothing is next, though the day it is has a column.
    @Test func aWeekOutsideTheBlockAsksNothing() throws {
        let desks = try desks()
        var known = try known(try #require(desks.states.first { $0.name == "trained on after a trip" }), of: desks)
        known.snapshot.today = try #require(known.sessions.map(\.day).max())
        let block = try #require(known.snapshot.analysis?.next?.mesocycle)
        let desk = ProgramDeskFacts(block, current: true, in: known.snapshot, sessions: known.sessions)
        #expect(desk.weeks.last?.week == .after && desk.weeks.count == block.block.weeks.count + 1)
        #expect(desk.weeks.last?.range.contains(known.snapshot.today) == true && desk.nowIndex == nil)
        let next = try #require(desk.days.first { $0.nextMinutes != nil })
        #expect(next.weeks.last?.done == nil && next.weeks.last?.missed == false && !next.weeks.contains(where: \.isNext))
        #expect(next.lifts.allSatisfy { $0.cells.last?.state == .missed && $0.cells.last?.sets == 0 })
    }

    /// A column has something under it: a session of another block's, of no day, or of a day that's gone from the block makes none.
    @Test func onlyTheBlocksOwnSessionsMakeAColumn() throws {
        let block = try #require(try desks().blocks["block"])
        func columns(_ mesocycle: UUID?, _ day: UUID?) -> Int {
            let start = block.block.end.adding(days: 2).date().addingTimeInterval(12 * 3600)
            let session = SessionRecord(start: start, end: start.addingTimeInterval(3600), title: "", mesocycleID: mesocycle, dayID: day)
            return ProgramLayout.weeks(of: block, records: [session]).count
        }
        #expect(columns(block.id, block.days[1].id) == 6)
        #expect(columns(block.id, UUID()) == 5 && columns(block.id, nil) == 5 && columns(UUID(), block.days[1].id) == 5)
    }

    private func desks() throws -> Desks { try SavedJSON.decoder().decode(Desks.self, from: SavedJSON.fixture("program-desk.json")) }

    private func known(_ state: Desks.State, of desks: Desks) throws -> (snapshot: LiftSnapshot, sessions: [SessionRecord]) {
        let settings = try #require(desks.settings[state.settings])
        let gym = try #require(desks.gyms[state.gym])
        let sessions = desks.sessions.filter { $0.day < state.today }
        let trips = state.trip.map {
            LifeModePeriod(kind: .vacation, start: $0.start, end: $0.end, createdBy: .liftTrack, updatedAt: state.today.date())
        }
        let known = LiftState(
            profile: desks.profile, settings: settings, gym: gym, catalog: Fixture.catalog, sessions: sessions,
            mesocycles: try state.blocks.map { try #require(desks.blocks[$0]) }, lifeModes: [trips].compactMap(\.self), today: state.today,
            now: state.today.date())
        let analysis = Analyst.analyse(known)
        let snapshot = LiftSnapshot(
            profile: known.profile, settings: settings, gym: gym, catalog: known.catalog, mesocycles: known.mesocycles, nutrition: nil,
            analysis: analysis, bodyweightKg: known.effectiveBodyweight, today: state.today)
        return (snapshot, sessions)
    }

    private func text(_ state: Desks.State, of desks: Desks) throws -> [String] {
        let (snapshot, sessions) = try known(state, of: desks)
        let analysis = try #require(snapshot.analysis)
        let gym = snapshot.gym
        let current = state.shows != "upcoming"
        let mesocycle = try #require(state.shows == "reshaped" ? analysis.next?.mesocycle : current ? analysis.mesocycle : analysis.upcoming)
        let desk = ProgramDeskFacts(mesocycle, current: current, in: snapshot, sessions: sessions)
        let heat = HeatDose.offered(
            HeatDose.offer(catalog: snapshot.catalog.all, availability: snapshot.gymForToday.availability, history: analysis.heat, fahrenheit: false),
            afterMinutes: mesocycle.minutesPerSession)

        var lines = ["# \(state.name), \(state.today)"]
        let after = heat.map { "\($0.room.id) \($0.minutes) min" } ?? "none"
        lines.append("lit \(desk.nowIndex.map(String.init) ?? "none") · \(gym.unit.symbol) · heat \(after)")
        for week in desk.weeks {
            lines.append(
                "\(words(week.week)) | \(week.range.start) – \(week.range.end) | \(words(week.state)) | "
                    + "load \(two(week.load))" + (week.isNow ? " | now" : "") + (week.isDone ? " | done" : ""))
        }
        for day in desk.days {
            let caption = "\(day.lifts.count) \(day.lifts.count == 1 ? "lift" : "lifts") · \(day.workSets) sets · ~\(day.minutes) min"
            let mobility = day.mobilityMinutes > 0 ? "+\(day.mobilityMinutes) min mobility" : nil
            let line = [caption, mobility].compactMap(\.self).joined(separator: " · ")
            lines.append("\(day.name) | \(caption) | \(mobility ?? "-") | \(line) | next \(day.nextMinutes.map { "\($0) min" } ?? "-")")
            lines.append(
                "  days: "
                    + day.weeks.map { ($0.done.map { "\($0)" } ?? "-") + ($0.isNext ? " next" : "") + ($0.missed ? " missed" : "") }
                    .joined(separator: " | "))
            for lift in day.lifts {
                lines.append("  " + words(lift.row))
                let numbers = "score \(lift.score.map(two) ?? "-") · estimate \(lift.estimateKg.map(two) ?? "-")"
                lines.append("    \(numbers) · bars \(lift.volume.map(two).joined(separator: " "))")
                lines += lift.cells.map { "    " + words($0) }
            }
            lines += day.conditioning.map { "  " + words($0) }
            for extra in day.extras { lines += ["  \(extra.kind.label):"] + extra.rows.map { "    " + words($0) } }
        }
        let rows = desk.days.flatMap { $0.lifts.map(\.row) + $0.conditioning + $0.extras.flatMap(\.rows) }
        lines.append("order: " + desk.order.map { id in rows.first { $0.id == id }?.exerciseID ?? "?" }.joined(separator: ", "))
        return lines + [""]
    }

    private func words(_ week: BlockWeek) -> String {
        switch week {
        case .loading(let index): "Week \(index + 1)"
        case .deload: "Deload"
        case .before: "Before"
        case .after: "After"
        }
    }

    private func words(_ state: ProgramDeskFacts.Week.State?) -> String {
        switch state {
        case .now: "Now"
        case .done: "Done"
        case .deload: "Deload"
        case .heaviest: "Heaviest"
        case nil: "-"
        }
    }

    private func words(_ row: ProgramRow) -> String {
        let marks = (row.superset.isEmpty ? "" : " [\(row.superset)]") + (row.setAside ? " [set aside]" : "") + (row.isStrength ? "" : " [no lift]")
        return "\(row.exercise) (\(row.exerciseID))\(marks) | \(row.role) | \(row.sets) | \(row.reps) | rest \(row.rest) | \(row.why)"
    }

    private func words(_ cell: ProgramLayout.LedgerCell) -> String {
        [
            "\(cell.week): \(cell.state) \(cell.sets) × \(cell.reps)", cell.loadKg.map { "\(two($0)) kg" }, cell.seconds.map { "\($0) s" },
            cell.changeKg.map { "change \(two($0))" }, cell.style?.rawValue,
            cell.ratings.isEmpty ? nil : cell.ratings.map(\.rawValue).joined(separator: " "),
        ]
        .compactMap(\.self).joined(separator: ", ")
    }

    private func two(_ value: Double) -> String { String(format: "%.2f", value) }
}
