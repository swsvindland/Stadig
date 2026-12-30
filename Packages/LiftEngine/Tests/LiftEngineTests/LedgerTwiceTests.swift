import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// A day that comes round twice in one of the program desk's columns: a block begun on a Friday, a Saturday or a Sunday has eight to ten
/// days in its last loading week, a trip makes a deload longer, and a week from Friday to Thursday has two of the calendar's in it.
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

    /// The block's other weeks run Friday to Thursday. With the week's sessions done early, the day done on the Friday is next again on the
    /// Wednesday: it's marked there too, but not for a day of the Friday's own week, up to its Sunday.
    @Test func aWeekOfSevenDaysIsMarkedToo() {
        var desk = Desk(Self.fridays)
        let friday = Self.first.adding(days: -7)
        desk.log(on: friday, 100, [.green])
        #expect(Self.fridays.weeks[Self.long - 1].range == DayRange(friday, friday.adding(days: 6)))
        for (today, date, marked) in [(5, 5, true), (3, 3, true), (2, 3, true), (0, 6, true), (1, 2, false), (2, 2, false), (5, 7, false)] {
            let today = friday.adding(days: today)
            let weeks = desk.weeks(today: today, next: desk.next(today: today), on: friday.adding(days: date))
            #expect(weeks.map(\.isNext) == (0..<6).map { marked && $0 == Self.long - 1 }, "\(today), next in \(date) days")
            #expect(weeks[Self.long - 1].done == friday)
        }
    }

    /// The desk as it's opened each morning from a day of the block to the one after it, by someone who trains on all of `weekdays` but
    /// for the days away.
    private static func walk(_ block: TrainingBlock, on weekdays: [Weekday], away: DayRange?, from: Int)
        -> [(facts: ProgramDeskFacts, today: Day)]
    {
        var desk = Desk(block, days: weekdays.count)
        var profile = Fixture.profile()
        profile.schedule = TrainingSchedule(daysPerWeek: weekdays.count, minutesPerSession: 60, preferredDays: weekdays)
        var snapshot = LiftSnapshotTests().snapshot(analysed: true, profile: profile)
        let trips = [away].compactMap(\.self)
        desk.mesocycle.block = BlockScheduler.reflow(block, vacations: trips)
        snapshot.mesocycles = [desk.mesocycle]
        snapshot.analysis?.mesocycle = desk.mesocycle
        snapshot.analysis?.vacations = trips
        var opened: [(facts: ProgramDeskFacts, today: Day)] = []
        for today in stride(from: block.start, through: desk.mesocycle.block.end.adding(days: 1), by: 1) {
            let next = Analyst.nextSession(desk.mesocycle, sessions: desk.sessions, profile: profile, vacations: trips, today: today)
            snapshot.today = today
            snapshot.analysis?.next = next
            if block.start.days(until: today) >= from {
                opened.append((ProgramDeskFacts(desk.mesocycle, current: true, in: snapshot, sessions: desk.sessions), today))
            }
            if next.scheduledToday, away?.contains(today) != true { desk.log(next.dayIndex, on: today, 100, [.green]) }
        }
        return opened
    }

    private static func marks(_ facts: ProgramDeskFacts) -> [(day: Int, week: Int, done: Day?, today: Bool)] {
        facts.days.enumerated().flatMap { index, day in
            day.weeks.enumerated().filter(\.element.isNext).map { (index, $0.offset, $0.element.done, day.nextIsToday) }
        }
    }

    /// Three days a week, all three of the deload done, and then a week away, which makes the deload two weeks: the first day isn't next in
    /// it any more. It comes after the block.
    @Test func aTripHasNoneOfItsDaysNext() throws {
        let block = BlockScheduler.aligned(TrainingBlock(kind: .standard, start: Day(year: 2026, month: 10, day: 12), loadingWeeks: 5))
        let away = DayRange(Day(year: 2026, month: 11, day: 21), Day(year: 2026, month: 11, day: 27))
        let opened = Self.walk(block, on: [.monday, .wednesday, .friday], away: away, from: 35)
        let monday = Day(year: 2026, month: 11, day: 16)
        #expect(opened.first?.today == monday && opened.last?.today == Day(year: 2026, month: 11, day: 30))
        for (facts, today) in opened where today > Day(year: 2026, month: 11, day: 20) {
            #expect(Self.marks(facts).isEmpty && facts.days.map { $0.weeks[5].done } == [0, 2, 4].map { monday.adding(days: $0) }, "\(today)")
        }
    }

    /// With training days after the trip the day does come again in the deload, on the first of them: Next until then, a training day in
    /// the trip too, and Today on it.
    @Test func afterATripItsNextAgain() throws {
        let block = BlockScheduler.aligned(TrainingBlock(kind: .standard, start: Day(year: 2026, month: 10, day: 12), loadingWeeks: 5))
        let sunday = Day(year: 2026, month: 11, day: 22)
        let opened = Self.walk(block, on: [.wednesday, .saturday], away: DayRange(sunday, sunday.adding(days: 5)), from: 41)
        #expect(opened.map(\.today) == (0...8).map { sunday.adding(days: $0) })
        for (facts, today) in opened.prefix(7) {
            let marks = Self.marks(facts)
            #expect(marks.map(\.day) == [0] && marks.map(\.week) == [5] && marks.first?.done == sunday.adding(days: -4), "\(today)")
            #expect(marks.first?.today == (today == sunday.adding(days: 6)), "\(today)")
        }
        #expect(opened.last.map { Self.marks($0.facts).isEmpty && $0.facts.days[0].weeks[5].done == sunday.adding(days: 6) } == true)
    }

    /// Blocks begun on each weekday, with a trip begun in the deload or none: a day that's done and marked next again does come again in
    /// that column, on the day it says Today and never before.
    @Test(arguments: 0..<7) func whatsMarkedAgainComes(weekday: Int) {
        let block = BlockScheduler.aligned(TrainingBlock(kind: .standard, start: Fixture.start.adding(days: weekday), loadingWeeks: 5))
        let deload = Fixture.start.days(until: block.weeks[5].range.start)
        var marked = 0
        for (days, away) in [(1, 0), (2, 0), (3, 0), (4, 0), (1, 9), (2, 5), (3, 4), (3, 7), (3, 10), (4, 7), (7, 6)] {
            let trip = Fixture.start.adding(days: deload + 7 - min(days, 5))
            let weekdays = TrainingSchedule(daysPerWeek: days, minutesPerSession: 60).trainingDays
            let opened = Self.walk(block, on: weekdays, away: away == 0 ? nil : DayRange(trip, trip.adding(days: away - 1)), from: 21)
            for (facts, today) in opened {
                for mark in Self.marks(facts) {
                    guard let done = mark.done else { continue }
                    marked += 1
                    let again = opened.lazy.compactMap { $0.facts.days[mark.day].weeks[mark.week].done }.first { $0 > done }
                    let said = "\(block.start), \(days) days, \(away) away: \(today), day \(mark.day + 1) in week \(mark.week + 1)"
                    #expect(again.map { $0 >= today && mark.today == ($0 == today) } == true, Comment(rawValue: said))
                }
            }
        }
        #expect(marked > 0 || weekday < 4)
    }

    /// Of two holds with one load the longer is said, in whichever order they were done. A heavier one goes before a longer one, and one
    /// of more reps.
    @Test func theLongerHoldIsSaid() {
        func said(_ holds: [(Double, Int, Int?)]) -> ProgramLayout.LedgerCell {
            cell { desk in
                for ((kg, reps, seconds), day) in zip(holds, [Self.first, Self.second]) {
                    desk.log(on: day, 0, [])
                    let set = LoggedSet(exerciseID: Self.squat, date: day.date(), loadKg: kg, reps: reps, rating: .green, seconds: seconds)
                    desk.sessions[desk.sessions.count - 1].exercises[0].sets.append(set)
                }
            }
        }
        for holds in [[(0, 1, 30), (0, 1, 45)], [(0, 1, 45), (0, 1, 30)], [(0, 1, nil), (0, 1, 45)]] as [[(Double, Int, Int?)]] {
            #expect(said(holds).seconds == 45 && said(holds).reps == "1" && said(holds).sets == 2)
        }
        #expect(said([(20, 1, 30), (10, 1, 45)]).seconds == 30 && said([(0, 1, 45), (0, 2, 30)]).seconds == 30)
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
    /// is in it, as it is on a training day whose session is done. It says Today for the first alone, and for a day not done in the column yet.
    @Test(arguments: [(0, nil, true), (-2, 0, true), (1, 3, false), (0, 3, false)] as [(Int, Int?, Bool)])
    func theDeskMarksIt(today days: Int, next: Int?, marked: Bool) throws {
        var desk = Desk(Self.fridays)
        desk.log(on: Self.first, 100, [.green])
        var profile = Fixture.profile()
        profile.schedule = TrainingSchedule(daysPerWeek: 2, minutesPerSession: 60, preferredDays: [.monday, .friday])
        var snapshot = LiftSnapshotTests().snapshot(analysed: true, profile: profile)
        snapshot.today = Self.second.adding(days: days)
        snapshot.mesocycles = [desk.mesocycle]
        snapshot.analysis?.mesocycle = desk.mesocycle
        snapshot.analysis?.next = NextSession(
            mesocycle: desk.mesocycle, day: desk.mesocycle.days[0], dayIndex: 0, scheduledToday: next == nil, doneThisWeek: 0,
            plannedThisWeek: 2, nextDay: next.map { Self.second.adding(days: $0) })
        #expect(snapshot.nextSessionOn == Self.second.adding(days: next ?? 0))
        let day = try #require(ProgramDeskFacts(desk.mesocycle, current: true, in: snapshot, sessions: desk.sessions).days.first)
        #expect(day.weeks.map { $0.isNext } == (0..<6).map { marked && $0 == Self.long } && day.weeks[Self.long].done == Self.first)
        #expect(day.nextMinutes != nil && day.lifts[0].cells[Self.long].state == .done && day.nextIsToday == (marked && next == nil))
        let undone = try #require(ProgramDeskFacts(desk.mesocycle, current: true, in: snapshot, sessions: []).days.first)
        #expect(undone.weeks[Self.long].isNext && undone.nextIsToday == (next == nil))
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
