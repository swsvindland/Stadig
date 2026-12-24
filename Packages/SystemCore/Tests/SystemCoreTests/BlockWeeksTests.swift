import Foundation
import Testing

@testable import SystemCore

/// A block's weeks as Plan counts and draws them: the runs of days training treats as one week, each once.
@Suite("A block's weeks")
struct BlockWeeksTests {
    /// Monday to Sunday.
    static let starts = (2...8).map { Day(year: 2026, month: 11, day: $0) }

    private func day(_ month: Int, _ day: Int) -> Day { Day(year: 2026, month: month, day: day) }

    /// What holds for every block: no week twice, the weeks touching and covering it to the day, each day in
    /// the week `week(of:)` trains it as, and the count what they come to.
    private func expectWhole(_ block: TrainingBlock, _ said: Comment, sourceLocation: SourceLocation = #_sourceLocation) {
        let weeks = block.weeks
        #expect(Set(weeks.map(\.week)).count == weeks.count, said, sourceLocation: sourceLocation)
        #expect(weeks.flatMap(\.range.days) == block.range.days, said, sourceLocation: sourceLocation)
        for (index, week) in weeks.enumerated() {
            #expect(week.range.days.allSatisfy { block.week(of: $0) == week.week }, said, sourceLocation: sourceLocation)
            #expect(week.range.days.allSatisfy { block.weekNumber(on: $0) == index + 1 }, said, sourceLocation: sourceLocation)
        }
        #expect(block.weeksTotal == weeks.count, said, sourceLocation: sourceLocation)
        #expect(block.weekNumber(on: block.start.adding(days: -1)) == 1, said, sourceLocation: sourceLocation)
        #expect(block.weekNumber(on: block.end.adding(days: 1)) == weeks.count, said, sourceLocation: sourceLocation)
    }

    private func loading(_ weeks: Int) -> [BlockWeek] { (0..<weeks).map(BlockWeek.loading) }

    @Test("A block begun on any weekday has its loading weeks and its deload, each once", arguments: starts, 3...7)
    func anyWeekday(start: Day, loadingWeeks: Int) {
        let block = BlockScheduler.aligned(TrainingBlock(kind: .standard, start: start, loadingWeeks: loadingWeeks))
        expectWhole(block, "\(block.range)")
        #expect(block.weeks.map(\.week) == loading(loadingWeeks) + [.deload])
        #expect(block.weeksTotal == loadingWeeks + 1)
        // The days the block gained or lost are the last loading week's; every other week is seven.
        let lengths = block.weeks.map(\.range.count)
        #expect(lengths.enumerated().allSatisfy { $0 == loadingWeeks - 1 ? (4...10).contains($1) : $1 == 7 }, "\(lengths)")
    }

    @Test("An assessment begun on any weekday has its loading weeks, each once", arguments: starts, 3...7)
    func anyWeekdaysAssessment(start: Day, loadingWeeks: Int) {
        let block = BlockScheduler.aligned(TrainingBlock(kind: .assessment, start: start, loadingWeeks: loadingWeeks, deloadWeeks: 0))
        expectWhole(block, "\(block.range)")
        #expect(block.weeks.map(\.week) == loading(loadingWeeks) && block.weeksTotal == loadingWeeks)
    }

    @Test("Five weeks and a deload from a Friday: week 5 runs on to the Sunday, and the deload is week 6 of 6")
    func fromAFriday() {
        let block = BlockScheduler.aligned(TrainingBlock(kind: .standard, start: day(11, 6), loadingWeeks: 5))
        #expect(
            block.weeks == [
                .init(week: .loading(0), range: DayRange(day(11, 6), day(11, 12))),
                .init(week: .loading(1), range: DayRange(day(11, 13), day(11, 19))),
                .init(week: .loading(2), range: DayRange(day(11, 20), day(11, 26))),
                .init(week: .loading(3), range: DayRange(day(11, 27), day(12, 3))),
                .init(week: .loading(4), range: DayRange(day(12, 4), day(12, 13))),
                .init(week: .deload, range: DayRange(day(12, 14), day(12, 20))),
            ])
        #expect(block.weeksTotal == 6)
        #expect((11...13).map { block.weekNumber(on: day(12, $0)) } == [5, 5, 5], "the days it gained")
        #expect((14...20).allSatisfy { block.weekNumber(on: day(12, $0)) == 6 }, "the deload")
    }

    @Test("A block from a Monday that isn't moved counts by sevens, as it always has", arguments: 3...7, [0, 1])
    func fromAMonday(loadingWeeks: Int, deloadWeeks: Int) {
        let block = TrainingBlock(
            kind: deloadWeeks == 0 ? .assessment : .standard, start: day(11, 2), loadingWeeks: loadingWeeks, deloadWeeks: deloadWeeks)
        #expect(BlockScheduler.aligned(block) == block)
        #expect(block.weeksTotal == loadingWeeks + deloadWeeks)
        for (index, week) in block.weeks.enumerated() {
            let first = block.start.adding(weeks: index)
            #expect(week == .init(week: block.week(of: first), range: DayRange(first, first.adding(days: 6))))
        }
        #expect(block.range.days.allSatisfy { block.weekNumber(on: $0) == block.start.days(until: $0) / 7 + 1 })
    }

    @Test("A deload taken early cuts its week short, and the weeks that never came aren't counted", arguments: starts)
    func anEarlyDeload(start: Day) throws {
        let fatigue = FatigueAssessment(
            status: .overreached, loadRatio: 1.6, acute: 10, chronic: 6, signals: ["Sleep is short."], action: .deloadEarly, budgetFactor: 0.7)
        let block = BlockScheduler.aligned(TrainingBlock(kind: .standard, start: start, loadingWeeks: 5))
        for offset in 14..<start.days(until: block.effectiveDeloadStart) {
            let early = try #require(BlockScheduler.deloadEarly(block, today: start.adding(days: offset), fatigue: fatigue))
            expectWhole(early, "\(early.range), the deload from day \(offset)")
            #expect(early.weeks.last == .init(week: .deload, range: DayRange(start.adding(days: offset), early.end)))
        }
        // On the third week's Thursday, from a Monday: three days of it, then the deload to the Sunday.
        if start == day(11, 2) {
            let early = try #require(BlockScheduler.deloadEarly(block, today: day(11, 19), fatigue: fatigue))
            #expect(early.weeks.map(\.week) == [.loading(0), .loading(1), .loading(2), .deload])
            #expect(early.weeks[2].range == DayRange(day(11, 16), day(11, 18)) && early.weeksTotal == 4)
        }
    }

    @Test("A trip that cuts a block short, becomes the deload or stretches it: the deload is one week, however long")
    func trips() {
        let block = TrainingBlock(kind: .standard, start: day(11, 2), loadingWeeks: 5)  // deload Dec 7–13
        func away(_ from: Day, _ to: Day) -> TrainingBlock { BlockScheduler.reflow(block, vacations: [DayRange(from, to)]) }
        // Early in the block, which ends there: the third week's two days, then twelve of deload.
        let short = away(day(11, 18), day(11, 24))
        #expect(short.weeks.map(\.week) == loading(3) + [.deload] && short.weeksTotal == 4)
        #expect(short.weeks[2].range == DayRange(day(11, 16), day(11, 17)) && short.weeks[3].range == DayRange(day(11, 18), day(11, 29)))
        // Near the deload, which it becomes.
        let near = away(day(12, 3), day(12, 9))
        #expect(near.weeks.map(\.week) == loading(5) + [.deload] && near.weeksTotal == 6)
        #expect(near.weeks[4].range == DayRange(day(11, 30), day(12, 2)) && near.weeks[5].range == DayRange(day(12, 3), day(12, 13)))
        // From the deload on, two weeks of it.
        let stretched = away(day(12, 10), day(12, 17))
        #expect(stretched.weeks.map(\.week) == loading(5) + [.deload] && stretched.weeksTotal == 6)
        #expect(stretched.weeks[5].range == DayRange(day(12, 7), day(12, 20)))
        #expect(stretched.weekNumber(on: day(12, 20)) == 6)
    }

    @Test("Wherever a trip falls in a block begun on any weekday, its weeks are whole", arguments: starts)
    func anyTrip(start: Day) {
        for (kind, deloadWeeks) in [(BlockKind.standard, 1), (.assessment, 0)] {
            let block = BlockScheduler.aligned(TrainingBlock(kind: kind, start: start, loadingWeeks: 4, deloadWeeks: deloadWeeks))
            for offset in 0..<block.range.count {
                for length in [4, 7, 12, 20] {
                    let trip = DayRange(start.adding(days: offset), start.adding(days: offset + length - 1))
                    let reflowed = BlockScheduler.reflow(block, vacations: [trip])
                    expectWhole(reflowed, "\(kind.rawValue) from \(start.weekday), away \(length) days from day \(offset)")
                }
            }
        }
    }

    @Test("A damaged block's weeks are worked out as quickly as any: one ending in the year 999,999, one with no loading weeks")
    func damaged() {
        let end = Day(year: 999_999, month: 12, day: 31)
        let start = day(11, 2)
        let block = TrainingBlock(kind: .standard, start: start, loadingWeeks: 5, endOverride: end)
        #expect(block.weeks.map(\.week) == loading(5) + [.deload] && block.weeks.last?.range == DayRange(day(12, 7), end))
        #expect(block.weeksTotal == 6 && block.weekNumber(on: start) == 1 && block.weekNumber(on: end) == 6)
        let assessment = TrainingBlock(kind: .assessment, start: start, loadingWeeks: 4, deloadWeeks: 0, endOverride: end)
        #expect(assessment.weeksTotal == 4 && assessment.weeks.last?.range == DayRange(day(11, 23), end))
        // Read from a record, a block's numbers aren't the initialiser's: its days are one week still.
        for loadingWeeks in [0, -3] {
            var none = TrainingBlock(kind: .standard, start: start, loadingWeeks: 1)
            none.loadingWeeks = loadingWeeks
            none.deloadStart = day(11, 9)
            #expect(none.weeksTotal == 2 && none.weeks.map(\.range.count) == [7, 7], "\(loadingWeeks) loading weeks")
        }
    }

    @Test("A damaged block's loading weeks stop at ten years of them, the last with the days that are left", arguments: [100_000, 1_000_000_000])
    func damagedLoadingWeeks(loadingWeeks: Int) {
        let far = Day(year: 9999, month: 12, day: 31)
        let start = day(11, 2)
        for (deloadStart, end) in [(nil, nil), (far, nil), (nil, far), (far, far)] as [(Day?, Day?)] {
            let block = TrainingBlock(kind: .standard, start: start, loadingWeeks: loadingWeeks, deloadStart: deloadStart, endOverride: end)
            let weeks = block.weeks
            let said: Comment = "\(loadingWeeks) weeks, deload \(deloadStart?.iso ?? "after them"), end \(end?.iso ?? "after that")"
            #expect(weeks.prefix(TrainingBlock.mostWeeks).map(\.week) == loading(TrainingBlock.mostWeeks), said)
            #expect(weeks.count <= TrainingBlock.mostWeeks + 1 && block.weeksTotal == weeks.count, said)
            #expect(weeks.first?.range.start == start && weeks.last?.range.end == block.end, said)
            #expect(zip(weeks, weeks.dropFirst()).allSatisfy { $0.range.end.adding(days: 1) == $1.range.start }, said)
            #expect(weeks.allSatisfy { block.week(of: $0.range.start) == $0.week && block.week(of: $0.range.end) == $0.week }, said)
            #expect(block.weekNumber(on: block.end) == weeks.count, said)
        }
    }

    @Test("A block a replan cut short ends in the week it had got to, and one with no days left has no weeks")
    func cutShort() {
        var block = TrainingBlock(kind: .standard, start: day(11, 2), loadingWeeks: 5)
        block.endOverride = day(11, 10)
        expectWhole(block, "to the second week's Tuesday")
        #expect(block.weeks.map(\.week) == loading(2) && block.weeks[1].range == DayRange(day(11, 9), day(11, 10)))
        block.endOverride = day(11, 1)
        #expect(block.weeks.isEmpty && block.weeksTotal == 0 && block.weekNumber(on: day(11, 2)) == 1)
    }
}
