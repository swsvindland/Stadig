import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// A day that comes round twice in one of the program desk's columns: a block begun on a Friday, a Saturday or a Sunday has eight to ten
/// days in its last loading week.
@Suite("A day done twice in one column")
struct LedgerTwiceTests {
    private static let squat = "barbell-back-squat"
    private static let press = "leg-press"

    /// A block of `days` days, each with one lift, and what was logged in it.
    private struct Desk {
        var mesocycle: Mesocycle
        var sessions: [SessionRecord] = []

        init(_ block: TrainingBlock, days: Int = 1) {
            let planned = (0..<days).map { index in
                let slot = SlotPlan(exerciseID: squat, role: .main, sets: [3, 3, 4, 4, 5], repRange: RepRange(5, 8), restSeconds: 180)
                return PlannedDay(
                    name: "Day \(index + 1)", focus: .lower, blocks: [SessionBlockPlan(kind: .main, minutes: 30, slots: [slot])])
            }
            mesocycle = Mesocycle(
                block: block, split: .upperLower, days: planned, priorities: [], rationale: Rationale(headline: ""), minutesPerSession: 60,
                phase: .assumedMaintenance)
        }

        /// One set for each rating, the reps going down from 6, and a warm-up heavier than any of them, which isn't work.
        mutating func log(_ index: Int = 0, on day: Day, _ loadKg: Double, _ ratings: [SetRating], exerciseID: String = squat) {
            let start = day.date().addingTimeInterval(12 * 3600)
            let warmup = LoggedSet(exerciseID: exerciseID, date: start, kind: .warmup, loadKg: 300, reps: 9)
            let work = ratings.enumerated().map {
                LoggedSet(exerciseID: exerciseID, date: start, loadKg: loadKg, reps: 6 - $0.offset, rating: $0.element)
            }
            let planned = mesocycle.days[index]
            sessions.append(
                SessionRecord(
                    start: start, end: start.addingTimeInterval(3600), title: "", mesocycleID: mesocycle.id, dayID: planned.id,
                    exercises: [ExerciseLog(slotID: planned.slots[0].id, exerciseID: exerciseID, sets: [warmup] + work)]))
        }

        func cells(_ index: Int = 0, today: Day, records: [SessionRecord]? = nil) -> [ProgramLayout.LedgerCell] {
            let day = mesocycle.days[index]
            return ProgramLayout.ledger(slot: day.slots[0], day: day, of: mesocycle, records: records ?? sessions, next: nil, today: today)
        }

        func weeks(_ index: Int = 0, today: Day, records: [SessionRecord]? = nil, next: SessionPlan? = nil, on date: Day? = nil)
            -> [ProgramLayout.LedgerDayWeek]
        {
            ProgramLayout.ledger(
                day: mesocycle.days[index], of: mesocycle, records: records ?? sessions, next: next, nextOn: date, today: today)
        }

        func next(_ index: Int = 0, today: Day) -> SessionPlan {
            SessionPlan(
                day: today, title: "", mesocycleID: mesocycle.id, dayID: mesocycle.days[index].id, week: 4, deload: false, checkIn: false,
                assessment: false, minimumEffectiveDose: false, items: [], notes: [], quests: [])
        }
    }

    /// Begun on a Friday: the ten days of its last loading week, and that column's place.
    private static let fridays = BlockScheduler.aligned(
        TrainingBlock(kind: .standard, start: Fixture.start.adding(days: 4), loadingWeeks: 5))
    private static let long = 4
    private static let first = fridays.weeks[long].range.start
    private static let second = first.adding(days: 7)

    private func cell(_ log: (inout Desk) -> Void) -> ProgramLayout.LedgerCell {
        var desk = Desk(Self.fridays)
        desk.log(on: Self.first.adding(days: -7), 90, [.green, .green])
        log(&desk)
        let cells = desk.cells(today: Self.second.adding(days: 1))
        #expect(cells[Self.long - 1].sets == 2 && cells[Self.long - 1].loadKg == 90, "the week before is its own")
        desk.sessions.reverse()
        #expect(desk.cells(today: Self.second.adding(days: 1)) == cells, "in whichever order they're stored")
        return cells[Self.long]
    }

    /// The cell says of both sessions' sets what it says of one's: how many, the heaviest one's load and reps, and how each went.
    @Test func theCellIsBothSessions() {
        #expect(Self.fridays.weeks[Self.long].week == .loading(4) && Self.fridays.weeks[Self.long].range.end == Self.first.adding(days: 9))
        let heavierFirst = cell { desk in
            desk.log(on: Self.first, 105, [.orange, .orange, .red])
            desk.log(on: Self.second, 100, [.green, .green, .orange, .red])
        }
        #expect(heavierFirst.state == .done && heavierFirst.sets == 7 && heavierFirst.loadKg == 105 && heavierFirst.reps == "6")
        #expect(heavierFirst.ratings == [.orange, .orange, .red, .green, .green, .orange, .red] && heavierFirst.changeKg == 15)
        let heavierLast = cell { desk in
            desk.log(on: Self.first, 100, [.orange])
            desk.log(on: Self.second, 107.5, [.red, .red])
        }
        #expect(heavierLast.sets == 3 && heavierLast.loadKg == 107.5 && heavierLast.changeKg == 17.5)
        #expect(heavierLast.ratings == [.orange, .red, .red])
        // The second never got to the lift: what the first did stays.
        let leftOut = cell { desk in
            desk.log(on: Self.first, 100, [.orange, .red])
            desk.log(on: Self.second, 0, [])
        }
        #expect(leftOut.state == .done && leftOut.sets == 2 && leftOut.loadKg == 100 && leftOut.ratings == [.orange, .red])
    }

    /// Another lift in its place one of the two times isn't added to the lift's own, or heavier than it. With nothing but others, the cell
    /// has what was done, as for one session: the last one's.
    @Test func aStandInIsntAddedToTheLift() {
        for swapped in [Self.first, Self.second] {
            let own = cell { desk in
                desk.log(on: swapped, 180, [.red, .red, .red], exerciseID: Self.press)
                desk.log(on: swapped == Self.first ? Self.second : Self.first, 100, [.green, .green])
            }
            #expect(own.sets == 2 && own.loadKg == 100 && own.ratings == [.green, .green] && own.changeKg == 10)
        }
        let both = cell { desk in
            desk.log(on: Self.first, 180, [.red], exerciseID: Self.press)
            desk.log(on: Self.second, 175, [.orange], exerciseID: Self.press)
        }
        #expect(both.sets == 2 && both.loadKg == 180 && both.ratings == [.red, .orange])
        let different = cell { desk in
            desk.log(on: Self.first, 180, [.red], exerciseID: Self.press)
            desk.log(on: Self.second, 60, [.orange, .orange], exerciseID: "goblet-squat")
        }
        #expect(different.sets == 2 && different.loadKg == 60 && different.ratings == [.orange, .orange])
    }

    /// Over the column, the day it was done last. While the second is still to come it's the next session's too, though the first is done.
    @Test func theSecondIsNextUntilItsDone() {
        var desk = Desk(Self.fridays)
        desk.log(on: Self.first, 100, [.green])
        let next = desk.next(today: Self.second)
        let before = desk.weeks(today: Self.second, next: next, on: Self.second)
        #expect(before[Self.long].isNext && before[Self.long].done == Self.first && before.filter { $0.isNext }.count == 1)
        #expect(desk.cells(today: Self.second)[Self.long].state == .done, "the cell still says what the first did")
        // The day before, too. Not once it falls after the column, on a day with no date, or in the week the first was done in.
        let thursday = Self.second.adding(days: -1)
        #expect(desk.weeks(today: thursday, next: desk.next(today: thursday), on: Self.second)[Self.long].isNext)
        for date in [Self.second.adding(days: 3), nil, Self.first.adding(days: 1)] {
            let weeks = desk.weeks(today: thursday, next: desk.next(today: thursday), on: date)
            #expect(weeks.allSatisfy { !$0.isNext })
        }
        desk.log(on: Self.second, 100, [.green])
        let after = desk.weeks(today: Self.second, next: desk.next(today: Self.second), on: Self.second.adding(days: 3))
        #expect(after[Self.long].done == Self.second && after.allSatisfy { !$0.isNext })
    }

    /// The block's other weeks run Friday to Thursday. A day done on the Friday that's next again on the Wednesday, the week's sessions done
    /// early, isn't marked in them, as it never was.
    @Test func aWeekOfSevenDaysIsMarkedOnce() {
        var desk = Desk(Self.fridays)
        let friday = Self.first.adding(days: -7)
        desk.log(on: friday, 100, [.green])
        let wednesday = friday.adding(days: 5)
        #expect(Self.fridays.weeks[Self.long - 1].range.contains(wednesday) && friday.startOfWeek < wednesday.startOfWeek)
        let weeks = desk.weeks(today: wednesday, next: desk.next(today: wednesday), on: wednesday)
        #expect(weeks[Self.long - 1].done == friday && weeks.allSatisfy { !$0.isNext })
    }

    /// Two days, both done in the column: only the one that's next is marked.
    @Test func anotherDaysSessionMarksItsOwn() {
        var desk = Desk(Self.fridays, days: 2)
        desk.log(0, on: Self.first, 100, [.green])
        desk.log(1, on: Self.first.adding(days: 1), 100, [.green])
        let next = desk.next(1, today: Self.second)
        #expect(desk.weeks(0, today: Self.second, next: next, on: Self.second).allSatisfy { !$0.isNext })
        #expect(desk.weeks(1, today: Self.second, next: next, on: Self.second)[Self.long].isNext)
    }

    /// The desk passes the date on: today when the session is today's, or the next training day, which can be past the column though today
    /// is in it.
    @Test(arguments: [(0, nil, true), (-2, 0, true), (1, 3, false)] as [(Int, Int?, Bool)])
    func theDeskMarksIt(today days: Int, next: Int?, marked: Bool) throws {
        var desk = Desk(Self.fridays)
        desk.log(on: Self.first, 100, [.green])
        var snapshot = LiftSnapshotTests().snapshot(analysed: true)
        snapshot.today = Self.second.adding(days: days)
        snapshot.mesocycles = [desk.mesocycle]
        snapshot.analysis?.mesocycle = desk.mesocycle
        snapshot.analysis?.next = NextSession(
            mesocycle: desk.mesocycle, day: desk.mesocycle.days[0], dayIndex: 0, scheduledToday: next == nil, doneThisWeek: 0,
            plannedThisWeek: 1, nextDay: next.map { Self.second.adding(days: $0) })
        let day = try #require(ProgramDeskFacts(desk.mesocycle, current: true, in: snapshot, sessions: desk.sessions).days.first)
        #expect(day.weeks.map { $0.isNext } == (0..<6).map { marked && $0 == Self.long } && day.weeks[Self.long].done == Self.first)
        #expect(day.nextMinutes != nil && day.lifts[0].cells[Self.long].state == .done)
    }

    /// Blocks begun on each weekday, trained on the same days of every week, some of them skipped: only a column of more than a week has a
    /// day twice, and every other is as with its one session. The later session alone is what a column showed before.
    @Test(arguments: 0..<7) func theOtherColumnsStayAsTheyWere(weekday: Int) {
        var twice = 0
        for (loading, days, skipped) in [(3, 1, 0), (4, 2, 5), (5, 3, 7), (5, 4, 0), (6, 4, 3), (6, 7, 0)] {
            let start = Fixture.start.adding(days: weekday)
            let planned = BlockScheduler.aligned(TrainingBlock(kind: .standard, start: start, loadingWeeks: loading))
            var early = planned
            early.deloadStart = start.adding(days: 16)
            early.endOverride = start.adding(days: 22).nearestSunday
            let trip = BlockScheduler.reflow(planned, vacations: [DayRange(start.adding(days: 9), start.adding(days: 15))])
            for block in [planned, early, trip] {
                var desk = Desk(block, days: days)
                var done = 0
                for (count, day) in stride(from: block.start, through: block.end, by: 1).enumerated() where count % 7 < days {
                    if skipped > 0, count % skipped == skipped - 1 { continue }
                    desk.log(done % days, on: day, 80 + Double(done) * 2.5, [.green, .orange])
                    done += 1
                }
                let today = block.end
                for index in 0..<days {
                    let mine = desk.sessions.filter { $0.dayID == desk.mesocycle.days[index].id }
                    let columns = ProgramLayout.weeks(of: desk.mesocycle, records: desk.sessions).map { week in
                        mine.filter { week.range.contains($0.day) }
                    }
                    let last = columns.compactMap(\.last)
                    let (now, was) = (desk.cells(index, today: today), desk.cells(index, today: today, records: last))
                    let said = Comment(rawValue: "\(block.start) – \(block.end), \(days) days, day \(index + 1)")
                    #expect(desk.weeks(index, today: today) == desk.weeks(index, today: today, records: last), said)
                    #expect(now.count == columns.count && was.count == columns.count, said)
                    for (place, column) in columns.enumerated() where place < min(now.count, was.count) {
                        if column.count < 2 {
                            #expect(now[place] == was[place], said)
                        } else {
                            twice += 1
                            let range = block.weeks[place].range
                            #expect(range.start.days(until: range.end) >= 7, said)
                            #expect(now[place].sets == 2 * column.count && was[place].sets == 2 && now[place].loadKg == was[place].loadKg, said)
                        }
                    }
                }
            }
        }
        #expect(twice > 0 || weekday < 4, "a block begun from Friday on has a day that comes round twice")
    }
}
