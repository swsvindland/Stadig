import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// How records are read: which settings and gym count, and the order each kind comes back in.
@Suite("Reading the records")
struct LiftReadingTests {
    @Test func settingsUnderTheFixedIDWin() {
        let other = LiftSettings(id: UUID())
        let fixed = LiftSettings(id: LiftSettings.singletonID)
        #expect(LiftReading.settings([other, fixed]).id == fixed.id)
    }

    @Test func withoutTheFixedIDTheFirstCounts() {
        let a = LiftSettings(id: UUID())
        let b = LiftSettings(id: UUID())
        #expect(LiftReading.settings([a, b]).id == a.id)
    }

    @Test func noSettingsAreDefaultsUnderTheFixedID() {
        #expect(LiftReading.settings([]).id == LiftSettings.singletonID)
    }

    @Test func theSettingsGymWins() {
        var first = Gym.preset(.fullGym, unit: .kg)
        first.id = UUID()
        var second = Gym.preset(.homeGym, unit: .kg)
        second.id = UUID()
        var settings = LiftSettings(id: LiftSettings.singletonID)
        settings.gymID = second.id
        let read = LiftReading.gym([first, second], settings: settings, profile: Fixture.profile(), units: UnitPreference(weight: .kg, length: .cm))
        #expect(read.gym.id == second.id)
        #expect(read.isSaved)
    }

    @Test func noGymIsThePresetForTheEquipment() {
        let profile = Fixture.profile(access: .homeGym)
        let read = LiftReading.gym(
            [], settings: LiftSettings(id: LiftSettings.singletonID), profile: profile, units: UnitPreference(weight: .lb, length: .inch))
        var expected = Gym.preset(.homeGym, unit: .lb)
        expected.id = read.gym.id
        expected.updatedAt = read.gym.updatedAt
        #expect(read.gym == expected)
        #expect(!read.isSaved)
    }

    @Test func eachKindReadsInItsOrder() {
        let at = { (hours: Int) in Date(timeIntervalSince1970: 1_800_000_000 + Double(hours) * 3600) }
        let sessions = [3, 1, 2].map { SessionRecord(start: at($0), end: at($0 + 1), title: "S\($0)", timeZoneID: "UTC") }
        #expect(LiftReading.sessions(sessions).map(\.title) == ["S1", "S2", "S3"])

        let measurements = [3, 1, 2].map { MeasurementRecord(BodyMeasurements(day: Fixture.start.adding(days: $0))) }
        #expect(LiftReading.measurements(measurements).map(\.day) == [1, 2, 3].map { Fixture.start.adding(days: $0) })

        let blocks = [14, 0, 7].map { offset -> Mesocycle in
            var input = Fixture.input(Fixture.profile())
            input.start = Fixture.start.adding(days: offset)
            return ProgramGenerator.generate(input)
        }
        #expect(LiftReading.mesocycles(blocks).map(\.block.start) == [0, 7, 14].map { Fixture.start.adding(days: $0) })
    }

    /// Whoever reads the last takes it for the latest. Of two on a day that's the one saved last, whichever order they come in: the stores
    /// list the newest first. The day before's was put right after both, and is the day before's still.
    @Test(arguments: [false, true]) func ofTwoOnADayTheOneSavedLastIsTheLatest(turned: Bool) {
        let at = { (hours: Int) in Date(timeIntervalSince1970: 1_800_000_000 + Double(hours) * 3600) }
        let yesterday = Fixture.start.adding(days: -1)
        var saved = [(yesterday, at(9)), (Fixture.start, at(8)), (Fixture.start, at(1))]
        if turned { saved.reverse() }
        let oldestFirst = turned ? [2, 0, 1] : [0, 2, 1]

        let measurements = saved.map { MeasurementRecord(BodyMeasurements(day: $0.0), updatedAt: $0.1) }
        #expect(LiftReading.measurements(measurements).map(\.id) == oldestFirst.map { measurements[$0].id })
        let photos = saved.map { ProgressPhoto(day: $0.0, pose: .front, jpeg: Data(), updatedAt: $0.1) }
        #expect(LiftReading.photos(photos).map(\.id) == oldestFirst.map { photos[$0].id })
        let mobility = saved.map { MobilityRecord(MobilityResult(test: .hip9090, day: $0.0, value: 1), updatedAt: $0.1) }
        #expect(LiftReading.mobility(mobility).map(\.id) == oldestFirst.map { mobility[$0].id })
        let benchmarks = saved.map { BenchmarkRecord(BenchmarkResult(benchmark: .bike12min, day: $0.0, value: 1), updatedAt: $0.1) }
        #expect(LiftReading.benchmarks(benchmarks).map(\.id) == oldestFirst.map { benchmarks[$0].id })
    }

    /// Saved together, they still have one order on every device.
    @Test func twoOfOneMomentHaveOneOrder() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let records = (0..<6).map { _ in MeasurementRecord(BodyMeasurements(day: Fixture.start), updatedAt: now) }
        #expect(LiftReading.measurements(records) == LiftReading.measurements(records.reversed()))
    }

    @Test func onboardedNeedsAProfileAndADate() {
        var settings = LiftSettings(id: LiftSettings.singletonID)
        #expect(!LiftReading.onboarded(profile: Fixture.profile(), settings: settings))
        settings.onboardedAt = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(LiftReading.onboarded(profile: Fixture.profile(), settings: settings))
        #expect(!LiftReading.onboarded(profile: nil, settings: settings))
    }

    /// A block as it was planned before weeks began on Mondays: raw, ending where its length says.
    private func running(from start: Day, loadingWeeks: Int = 4, edit: (inout TrainingBlock) -> Void = { _ in }) -> Mesocycle {
        var m = ProgramGenerator.generate(Fixture.input(Fixture.profile()))
        var block = TrainingBlock(kind: .standard, start: start, loadingWeeks: loadingWeeks, deloadWeeks: 1)
        edit(&block)
        m.block = block
        return m
    }

    @Test("blocks running when weeks moved to Mondays end on a Sunday, once, the deload the last Monday-to-Sunday week before it begins")
    func runningBlocksMoveOnce() throws {
        let wednesday = Day(year: 2026, month: 11, day: 11)
        let old = running(from: wednesday)
        #expect(old.block.end == Day(year: 2026, month: 12, day: 15))
        let today = Day(year: 2026, month: 12, day: 2)
        let changed = LiftReading.weekAligned([old], today: today)
        let moved = try #require(changed.first)
        #expect(changed.count == 1)
        #expect(moved.id == old.id)
        #expect(moved.block.end == Day(year: 2026, month: 12, day: 13))
        #expect(moved.block.deloadRange?.start == Day(year: 2026, month: 12, day: 7))
        #expect(moved.updatedAt == old.updatedAt.addingTimeInterval(0.001))
        #expect(LiftReading.weekAligned([moved], today: today).isEmpty)
        // A block that already ends where it says, or starts on a Monday, isn't touched.
        let pinned = running(from: wednesday) { $0.endOverride = Day(year: 2026, month: 12, day: 16) }
        #expect(LiftReading.weekAligned([pinned], today: today).isEmpty)
        let monday = running(from: Day(year: 2026, month: 11, day: 9))
        #expect(LiftReading.weekAligned([monday], today: today).isEmpty)
    }

    @Test("a deload already under way ends on the Sunday too, keeping its start, so the next block starts on the Monday")
    func deloadUnderWayEndsOnSunday() throws {
        // Deloading Wednesday, December 9 to Tuesday the 15th; opened on Sunday the 13th, the last day
        // of Stadig Macro's week.
        let old = running(from: Day(year: 2026, month: 11, day: 11))
        let sunday = Day(year: 2026, month: 12, day: 13)
        let moved = try #require(LiftReading.weekAligned([old], today: sunday).first)
        #expect(moved.block.end == sunday)
        #expect(moved.block.deloadRange == DayRange(Day(year: 2026, month: 12, day: 9), sunday))
        #expect(moved.block.deloadReason == "This block ends on Sunday, December 13, two days early, so the next starts on a Monday.")
        #expect(LiftReading.weekAligned([moved], today: sunday).isEmpty)
        // Midweek in the deload; before it, when the deload the last week would take has begun; and
        // on the Monday, when the block ended yesterday and the next starts today.
        for day in [10, 8, 14] {
            let today = Day(year: 2026, month: 12, day: day)
            let block = try #require(LiftReading.weekAligned([old], today: today).first).block
            #expect(block.end == sunday && block.deloadRange?.start == Day(year: 2026, month: 12, day: 9))
        }
        // By Tuesday that Sunday is behind the Monday: it's left to Replan.
        #expect(LiftReading.weekAligned([old], today: Day(year: 2026, month: 12, day: 15)).isEmpty)
    }

    @Test("a deload taken early before weeks began on Mondays ends on the Sunday; a block over, or cut short in its loading, stays")
    func deloadTakenEarlyEndsOnSunday() throws {
        let sunday = Day(year: 2026, month: 12, day: 13)
        let early = running(from: Day(year: 2026, month: 11, day: 4), loadingWeeks: 6) {
            $0.deloadStart = Day(year: 2026, month: 12, day: 9)
            $0.endOverride = Day(year: 2026, month: 12, day: 15)
            $0.deloadReason = "Signs of accumulated fatigue, so the deload comes early."
        }
        let moved = try #require(LiftReading.weekAligned([early], today: sunday).first)
        #expect(moved.block.end == sunday && moved.block.deloadRange?.start == Day(year: 2026, month: 12, day: 9))
        #expect(moved.block.deloadReason == early.block.deloadReason)
        // Over on Thursday: the Friday after isn't put back in it.
        let over = running(from: Day(year: 2026, month: 11, day: 6))
        #expect(over.block.end == Day(year: 2026, month: 12, day: 10))
        #expect(LiftReading.weekAligned([over], today: Day(year: 2026, month: 12, day: 11)).isEmpty)
        // Cut short by a replan from tomorrow: it ends tonight, still loading, as asked.
        let cut = running(from: Day(year: 2026, month: 11, day: 30)) { $0.endOverride = Day(year: 2026, month: 12, day: 9) }
        #expect(LiftReading.weekAligned([cut], today: Day(year: 2026, month: 12, day: 9)).isEmpty)
    }

    @Test("the current block is the latest started, and later ones move with it; earlier and past ones stay")
    func onlyCurrentAndLater() throws {
        let past = running(from: Day(year: 2026, month: 9, day: 2))
        let current = running(from: Day(year: 2026, month: 11, day: 11))
        let next = running(from: Day(year: 2026, month: 12, day: 16))
        let changed = LiftReading.weekAligned([past, current, next], today: Day(year: 2026, month: 12, day: 2))
        #expect(Set(changed.map(\.id)) == [current.id, next.id])
        // The next followed the current one's last day, so it starts the Monday after the new one.
        let moved = try #require(changed.first { $0.id == next.id })
        #expect(moved.block.start == Day(year: 2026, month: 12, day: 14) && moved.block.end.weekday == .sunday)
    }

    @Test("a next block planned to start the day after a deload under way starts on the Monday; one planned later stays")
    func waitingBlockFollowsTheDeload() throws {
        let sunday = Day(year: 2026, month: 12, day: 13)
        let current = running(from: Day(year: 2026, month: 11, day: 11))
        // As the app plans one now: ending on a Sunday, its deload the last week, both its own.
        let waiting = running(from: Day(year: 2026, month: 12, day: 16)) {
            $0.deloadStart = Day(year: 2027, month: 1, day: 11)
            $0.endOverride = Day(year: 2027, month: 1, day: 17)
        }
        let changed = LiftReading.weekAligned([current, waiting], today: sunday)
        let moved = try #require(changed.first { $0.id == waiting.id })
        #expect(changed.count == 2)
        #expect(moved.block.start == sunday.adding(days: 1))
        #expect(moved.block.end == waiting.block.end && moved.block.deloadRange == waiting.block.deloadRange)
        #expect(moved.updatedAt == waiting.updatedAt.addingTimeInterval(0.001))
        // A break planned between them is kept.
        let later = running(from: Day(year: 2026, month: 12, day: 21)) { $0.endOverride = Day(year: 2027, month: 1, day: 24) }
        #expect(LiftReading.weekAligned([current, later], today: sunday).map(\.id) == [current.id])
    }
}
