import Foundation
import LiftEngine
import SystemCore
import SystemStore
import Testing

@testable import LiftTrack

/// What the app does with what Health gives it: how often it's read, how far back, and what of it counts.
@MainActor
@Suite("What Health's readings are used for")
struct HealthReadingTests {
    let now = Date(timeIntervalSince1970: 1_792_000_000)

    @Test("Health is read again ten minutes after the last time")
    func aReadingIsDueAfterTenMinutes() {
        #expect(AppModel.healthIsDue(last: nil, now: now))
        #expect(!AppModel.healthIsDue(last: now, now: now))
        #expect(!AppModel.healthIsDue(last: now.addingTimeInterval(-599), now: now))
        #expect(AppModel.healthIsDue(last: now.addingTimeInterval(-600), now: now))
    }

    @Test("A body fat counts for two weeks")
    func anOldBodyFatDoesntCount() {
        #expect(AppModel.recentBodyFat(18, on: now, now: now) == 18)
        #expect(AppModel.recentBodyFat(18, on: now.addingTimeInterval(-14 * 86_400 + 1), now: now) == 18)
        #expect(AppModel.recentBodyFat(18, on: now.addingTimeInterval(-14 * 86_400), now: now) == nil)
    }

    @Test("Steps are read for eight weeks, or from four weeks before the phase began")
    func stepsReachBackBeforeThePhase() {
        let fresh = TestApp().model()
        #expect(fresh.stepsSince == fresh.today.adding(days: -56), "before setup")
        let model = TestApp().onboarded()
        for (days, since) in [(14, 56), (28, 56), (100, 128), (900, 365)] {
            var settings = model.settings
            settings.selfReportedPhase = .cutting
            settings.selfReportedPhaseSince = model.today.adding(days: -days)
            settings.updatedAt = Date()
            model.store.save(settings)
            model.reload()
            #expect(model.stepsSince == model.today.adding(days: -since), "a cut begun \(days) days ago")
        }
    }

    @Test("An outside workout is stamped with when it began, and known by Health's id for it")
    func anImportIsStampedWithItsStart() throws {
        let model = TestApp().onboarded()
        let id = UUID()
        let run = ActivityLog(id: id, type: .running, start: now, minutes: 40, source: .health(id, sourceName: "Sample Runner"))
        #expect(model.importOutside([run]) == 1)
        let record = try #require(model.store.get(ActivityRecord.self, id: id))
        #expect(record.updatedAt == now && record.log == run)
        model.reload()
        // The same workout under another id of the app's own is still that workout.
        var again = run
        again.id = UUID()
        #expect(model.importOutside([again]) == 0)
    }

    @Test("A session goes to Health from the device it was done on, once")
    func aWatchsSessionIsTheWatchsToSave() async throws {
        for (device, savedByWatch, saves) in [("iPhone", false, true), ("iPhone", true, false), ("Watch", false, false)] {
            let watch = WatchAndHealthTests.FakeWatch()
            let model = TestApp().onboarded(saveToHealth: true)
            model.workoutHandOff = watch.handOff
            let sample = SampleLifter.life(
                today: model.today, timeZone: .current, device: device, catalog: model.catalog, nutrition: nil, zones: nil)
            let record = try #require(sample.sessions.last)
            model.keep(record, savedByWatch: savedByWatch)
            await model.workoutTask?.value
            #expect(watch.savedToHealth == (saves ? [record.id] : []), "\(device), saved by the Watch: \(savedByWatch)")
        }
    }

    @Test("The sample's steps are ten weeks with an aim")
    func sampleStepsGiveAnAim() throws {
        let today = Day(year: 2026, month: 12, day: 16)
        let steps = SampleData.steps(today: today)
        #expect(steps.map(\.day) == DayRange(today.adding(days: -70), today).days)
        #expect(steps.suffix(8).map(\.steps) == [4_324, 5_043, 5_762, 5_881, 6_600, 5_519, 6_238, 3_150])
        #expect(steps.reduce(0) { $0 + $1.steps } == 402_625)
        let model = TestApp().model()
        SampleData.seedIfEmpty(model)
        #expect(model.analysis?.steps?.aim != nil)
    }
}
