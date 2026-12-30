import Foundation
import LiftEngine
import SystemCore
import SystemStore
import Testing

@testable import LiftTrack

/// What the app does with what Health gives it, and what it gives Health. The rules are `HealthWindows` and `HealthWorkouts`.
@MainActor
@Suite("What Health's readings are used for")
struct HealthReadingTests {
    let now = Date(timeIntervalSince1970: 1_792_000_000)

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
}
