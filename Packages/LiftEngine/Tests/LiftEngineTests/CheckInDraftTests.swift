import Foundation
import SystemCore
import Testing

@testable import LiftEngine

@Suite("The check-in as it's taken")
struct CheckInDraftTests {
    static let oslo = TimeZone(identifier: "Europe/Oslo") ?? .gmt
    /// A Wednesday.
    let day = Day(year: 2026, month: 12, day: 16)
    var noon: Date { day.at(hour: 12, minute: 0, timeZone: Self.oslo) }

    private func draft(_ benchmark: EnduranceBenchmark = .stairs10min, _ change: (inout CheckInDraft) -> Void = { _ in }) -> CheckInDraft {
        var draft = CheckInDraft(benchmark: benchmark)
        change(&draft)
        return draft
    }

    @Test func itOpensWithTheTestsInOrderAndNothingEntered() {
        let new = draft(.bike12min)
        #expect(new.tests.map(\.test) == [.hip9090, .deepSquatHold, .kneeToWallFist, .toeTouch, .overheadReach, .openBook])
        #expect(Set(new.ids.keys) == Set(MobilityTest.current) && Set(new.ids.values).count == 6)
        #expect(new.benchmark == .bike12min && new.minutes == 8 && new.seconds == 0)
        #expect(!new.hasBenchmark && !new.canSave)
        #expect(new.results(day: day).isEmpty && new.benchmarkResult(day: day) == nil)
    }

    @Test func aRatingSaves() {
        let rated = draft { $0[.hip9090].rating = 2 }
        #expect(rated.canSave)
        #expect(rated.results(day: day).map(\.value) == [2])
        // The first rating is "Can't", a result as much as any.
        #expect(draft { $0[.hip9090].rating = 0 }.canSave)
    }

    @Test func aRunningHoldBlocksSave() {
        var draft = draft { $0[.hip9090].rating = 2 }
        draft[.deepSquatHold].clock.start(now: noon)
        #expect(!draft.canSave, "saving now would lose it")
        // Noticed half a minute late: the hold it would have been.
        draft[.deepSquatHold].clock.stop(now: noon.addingTimeInterval(90))
        #expect(draft.canSave)
        #expect(draft.results(day: day).map(\.value) == [2, 60])
    }

    @Test func painNeedsAResult() throws {
        var draft = draft {
            $0[.toeTouch].rating = 3
            $0[.kneeToWallFist].painful = true
        }
        #expect(!draft.canSave)
        draft[.kneeToWallFist].rating = 0
        #expect(draft.canSave)
        #expect(draft.results(day: day).map(\.painful) == [true, false])

        draft[.deepSquatHold].painful = true
        #expect(!draft.canSave)
        draft[.deepSquatHold].clock.start(now: noon)
        #expect(!draft.canSave)
        draft[.deepSquatHold].clock.stop(now: noon.addingTimeInterval(0.4))
        #expect(draft.canSave, "even no time at all is what was managed")
        let id = try #require(draft.ids[.deepSquatHold])
        #expect(draft.results(day: day).first == MobilityResult(id: id, test: .deepSquatHold, day: day, value: 0, painful: true))
    }

    @Test func savedTwiceItsTheSameRows() {
        let draft = draft(.row2k) {
            $0[.hip9090].rating = 2
            $0[.toeTouch].rating = 4
            $0.record(true)
        }
        let results = draft.results(day: day)
        #expect(results.map(\.id) == [MobilityTest.hip9090, .toeTouch].map { draft.ids[$0] })
        #expect(results == draft.results(day: day))
        #expect(draft.benchmarkResult(day: day)?.id == draft.benchmarkID)
    }

    @Test func aTimedBenchmarkCountsOnceRecorded() {
        var draft = draft(.row2k) {
            $0.minutes = 7
            $0.seconds = 32
        }
        #expect(!draft.canSave && draft.benchmarkResult(day: day) == nil, "a time always reads something, so it's said")
        draft.record(true)
        #expect(draft.canSave)
        let result = draft.benchmarkResult(day: day)
        #expect(result?.benchmark == .row2k && result?.value == 452 && result?.day == day)
    }

    @Test func aDistanceBenchmarkCountsWithAValue() {
        var draft = draft(.bike12min) { $0.record(true) }
        #expect(!draft.hasBenchmark && draft.benchmarkResult(day: day) == nil, "nothing typed to record")
        draft.benchmarkValue = 5400
        #expect(draft.canSave && draft.benchmarkResult(day: day)?.value == 5400)
    }

    @Test func switchingRecordItOffClearsTheValue() {
        let off = draft(.bike12min) {
            $0.benchmarkValue = 5400
            $0.record(false)
        }
        #expect(off.benchmarkValue == nil && !off.hasBenchmark)
    }

    @Test func changingTheBenchmarkClearsItsValue() {
        let floors = draft(.stairs10min) {
            $0.record(true)
            $0.benchmarkValue = 80
        }
        var same = floors
        same.choose(.stairs10min)
        #expect(same == floors)

        var metres = floors
        metres.choose(.bike12min)
        #expect(metres.benchmark == .bike12min && metres.benchmarkValue == nil && !metres.hasBenchmark)
        var time = floors
        time.choose(.row2k)
        #expect(!time.hasBenchmark, "the switch doesn't carry over either")
    }

    @Test func theBenchmarkIsRemembered() {
        let settings = LiftSettings(benchmark: .stairs10min)
        let row = draft(.row2k) { $0.record(true) }
        var expected = settings
        expected.benchmark = .row2k
        #expect(row.remembering(in: settings) == expected)
        #expect(row.remembering(in: expected) == nil, "nothing to change")
        #expect(draft(.row2k).remembering(in: settings) == nil, "looked at, not recorded")
    }
}

extension CheckInDraft {
    /// One test's draft, for the taps on it.
    fileprivate subscript(test: MobilityTest) -> MobilityTestDraft {
        get { tests.first { $0.test == test } ?? MobilityTestDraft(test) }
        set { if let index = tests.firstIndex(where: { $0.test == test }) { tests[index] = newValue } }
    }
}
