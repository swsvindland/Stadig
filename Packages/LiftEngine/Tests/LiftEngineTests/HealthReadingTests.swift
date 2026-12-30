import Foundation
import SQLiteStore
import SystemCore
import SystemRecords
import Testing

@testable import LiftEngine

/// How often the phone's health data is read, how far back, and what of it counts.
@Suite("What health readings are used for")
struct HealthReadingTests {
    let now = Date(timeIntervalSince1970: 1_792_000_000)

    func run(health id: UUID = UUID(), as own: UUID = UUID(), start: Date? = nil) -> ActivityLog {
        ActivityLog(id: own, type: .running, start: start ?? now, minutes: 40, source: .health(id, sourceName: "Sample Runner"))
    }

    @Test func aReadingIsDueAfterTenMinutes() {
        #expect(HealthWindows.isDue(last: nil, now: now))
        #expect(!HealthWindows.isDue(last: now, now: now))
        #expect(!HealthWindows.isDue(last: now.addingTimeInterval(-599), now: now))
        #expect(HealthWindows.isDue(last: now.addingTimeInterval(-600), now: now))
    }

    @Test func anOldBodyFatDoesntCount() {
        #expect(HealthWindows.bodyFat(18, on: now, now: now) == 18)
        #expect(HealthWindows.bodyFat(18, on: now.addingTimeInterval(-14 * 86_400 + 1), now: now) == 18)
        #expect(HealthWindows.bodyFat(18, on: now.addingTimeInterval(-14 * 86_400), now: now) == nil)
    }

    @Test func stepsReachBackBeforeThePhase() {
        let today = Day(year: 2026, month: 12, day: 16)
        #expect(HealthWindows.stepsSince(nil, today: today) == today.adding(days: -56), "before setup")
        for (days, since) in [(14, 56), (28, 56), (100, 128), (900, 365)] {
            var settings = LiftSettings(selfReportedPhase: .cutting)
            settings.selfReportedPhaseSince = today.adding(days: -days)
            let state = LiftState(
                profile: Fixture.profile(), settings: settings, gym: Gym.preset(.fullGym, unit: .kg), catalog: Fixture.catalog, today: today)
            #expect(HealthWindows.stepsSince(state, today: today) == today.adding(days: -since), "a cut begun \(days) days ago")
        }
    }

    @Test func anImportIsStampedWithItsStart() {
        let id = UUID()
        let new = run(health: id, start: now.addingTimeInterval(-7_200))
        let there = run()
        #expect(HealthWorkouts.newWorkouts([there, new], known: [there]) == [ActivityRecord(log: new, updatedAt: new.start)])
        // Known by Health's id for it, whatever the log calls it.
        #expect(HealthWorkouts.newWorkouts([run(health: id)], known: [new]).isEmpty)
        // One typed in isn't from Health, on either side.
        let typed = ActivityLog(id: id, type: .running, start: now, minutes: 40)
        #expect(HealthWorkouts.newWorkouts([typed], known: []).isEmpty)
        #expect(HealthWorkouts.newWorkouts([new], known: [typed]).count == 1)
    }

    /// Over Android's own store: the log doesn't know a deleted workout, so it's new each time, and the delete is newer each time.
    @Test func aDeletedImportStaysDeleted() throws {
        let store = try RecordDatabase.inMemory()
        let run = run(as: UUID())
        #expect(try store.save(HealthWorkouts.newWorkouts([run], known: [])) == [run.id: .written])
        try store.delete(ActivityRecord.self, ids: [run.id], now: now.addingTimeInterval(3_600))
        let again = HealthWorkouts.newWorkouts([run], known: try store.all(ActivityRecord.self).map(\.log))
        #expect(again.count == 1)
        _ = try store.save(again)
        #expect(try store.all(ActivityRecord.self).isEmpty)
    }

    @Test func aSessionGoesOutOnce() throws {
        for (device, on, byWatch, saves) in [
            ("iPhone", true, false, true), ("Android", true, false, true), ("iPhone", false, false, false), ("iPhone", true, true, false),
            ("Watch", true, false, false),
        ] {
            let record = try #require(SampleLifeTests.life(device: device).sessions.last)
            #expect(HealthWorkouts.saves(record, on: on, byWatch: byWatch) == saves, "\(device), saving \(on), by the watch \(byWatch)")
        }
    }

    @Test func sampleStepsGiveAnAim() throws {
        let today = SampleLifeTests.today
        let steps = SampleLifter.steps(today: today)
        #expect(steps.map(\.day) == DayRange(today.adding(days: -70), today).days)
        #expect(steps.suffix(8).map(\.steps) == [4_324, 5_043, 5_762, 5_881, 6_600, 5_519, 6_238, 3_150])
        #expect(steps.reduce(0) { $0 + $1.steps } == 402_625)
        let life = SampleLifeTests.life()
        let state = LiftState(
            profile: life.profile, settings: life.settings, gym: life.gym, catalog: Fixture.catalog, sessions: life.sessions,
            activities: life.activities, measurements: life.measurements, mesocycles: [life.block], steps: steps, today: today)
        #expect(Analyst.analyse(state).steps?.aim != nil)
    }
}
