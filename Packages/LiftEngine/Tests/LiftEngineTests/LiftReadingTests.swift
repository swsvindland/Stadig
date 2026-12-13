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

    @Test("blocks running when weeks moved to Mondays end on a Sunday, once, unless their deload has begun")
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
        // In its deload, or when its new deload has begun though the old hasn't, it's left alone.
        #expect(LiftReading.weekAligned([old], today: Day(year: 2026, month: 12, day: 10)).isEmpty)
        #expect(LiftReading.weekAligned([old], today: Day(year: 2026, month: 12, day: 8)).isEmpty)
        // A block that already ends where it says, or starts on a Monday, isn't touched.
        let pinned = running(from: wednesday) { $0.endOverride = Day(year: 2026, month: 12, day: 16) }
        #expect(LiftReading.weekAligned([pinned], today: today).isEmpty)
        let monday = running(from: Day(year: 2026, month: 11, day: 9))
        #expect(LiftReading.weekAligned([monday], today: today).isEmpty)
    }

    @Test("the current block is the latest started, and later ones move with it; earlier and past ones stay")
    func onlyCurrentAndLater() {
        let past = running(from: Day(year: 2026, month: 9, day: 2))
        let current = running(from: Day(year: 2026, month: 11, day: 11))
        let next = running(from: Day(year: 2026, month: 12, day: 16))
        let changed = LiftReading.weekAligned([past, current, next], today: Day(year: 2026, month: 12, day: 2))
        #expect(Set(changed.map(\.id)) == [current.id, next.id])
    }
}
