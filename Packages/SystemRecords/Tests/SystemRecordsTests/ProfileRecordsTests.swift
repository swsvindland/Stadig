import Foundation
import SystemCore
import Testing

@testable import SystemRecords

/// Both apps store these two, and a change to either strands rows already written.
@Suite("Profile records")
struct ProfileRecordsTests {
    @Test func kindsAndVersionsNeverChange() {
        #expect(LifeModeRecord.kind == "life-mode" && LifeModeRecord.schemaVersion == 2)
        #expect(ProfileRecord.kind == "profile" && ProfileRecord.schemaVersion == 1)
    }

    /// An app takes the shared profile up when it says something else than its own (`adopted`), asks at every read, and saves what it takes.
    /// So one that has only been to the store and back, or to the file, says the same: here with all that somebody can have set, made
    /// between two milliseconds, which neither of them keeps.
    @Test func aProfileSaysTheSameFromTheStoreAndTheFile() throws {
        let made = Date(timeIntervalSince1970: 1_780_000_000.000_4)
        let profile = SharedProfile(
            goals: [.leaner, .stronger], schedule: TrainingSchedule(daysPerWeek: 4, minutesPerSession: 75, preferredDays: [.friday, .monday]),
            equipment: .homeGym, experience: .intermediate,
            recurring: [RecurringActivity(activity: .bjj, weekdays: [.thursday, .tuesday], minutes: 90, intensity: 8)], sex: .female, birthYear: 1992,
            heightCm: 180.34, units: UnitPreference(weight: .lb, length: .inch), createdBy: .macroTrack, createdAt: made, updatedAt: made)
        let record = try SystemJSON.decoder().decode(ProfileRecord.self, from: SystemJSON.encoder().encode(ProfileRecord(profile)))
        let files = temporarySharedFiles()
        defer { try? FileManager.default.removeItem(at: files.directory) }
        try files.write(profile, to: .profile, by: .macroTrack, now: made, pastTheCopy: true)
        let shared = try #require(files.read(.profile))
        #expect(shared.createdAt != profile.createdAt && record.profile.createdAt != profile.createdAt, "or this tries nothing")
        for own in [profile, record.profile] {
            #expect(shared.adopted(over: own, onboarded: true) == nil)
            #expect(own.adopted(over: shared, onboarded: true) == nil)
        }
    }
}
