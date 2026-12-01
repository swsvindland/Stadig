import Foundation
import SystemCore
import Testing

@testable import SystemStore

/// Stadig Mind and the hub were in the family until 2026-11-11. A profile or a life mode either one
/// wrote can still be on a device and in iCloud, which is why `AppID.knowledge` and `.hub` are still
/// cases. Their own files nothing reads; they stay as they are and travel like any other file.
@Suite("Files from apps that left the family")
struct LegacyDataTests {
    let utc = TimeZone(identifier: "UTC")!
    let monday = Day(year: 2026, month: 11, day: 2)
    var now: Date { monday.at(hour: 10, minute: 0, timeZone: utc) }

    func container() throws -> (shared: SharedContainer, directory: URL) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("legacy-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return (SharedContainer(directory: directory), directory)
    }

    @Test(arguments: [AppID.knowledge, .hub])
    func aProfileTheyWroteStillReads(_ app: AppID) throws {
        let (shared, directory) = try container()
        defer { try? FileManager.default.removeItem(at: directory) }
        let schedule = TrainingSchedule(daysPerWeek: 3, minutesPerSession: 60, preferredDays: [.monday, .wednesday, .friday])
        try shared.write(SharedProfile(schedule: schedule, recurring: [], createdBy: app), to: .profile, by: app)
        #expect(shared.read(.profile)?.schedule.daysPerWeek == 3)
        #expect(shared.envelope(.profile)?.writtenBy == app)
        // Stadig Lift writing it again keeps who set it up.
        try shared.write(SharedProfile(schedule: schedule, recurring: [], createdBy: app, updatedAt: now), to: .profile, by: .liftTrack)
        #expect(shared.read(.profile)?.createdBy == app)
    }

    @Test func theirOwnFilesAreLeftAsTheyAre() throws {
        let (shared, directory) = try container()
        defer { try? FileManager.default.removeItem(at: directory) }
        let files = [
            (
                "apps/knowledge/summary.json",
                #"{"schemaVersion":1,"writtenBy":"knowledge","writtenAt":1793613600000,"payload":{"app":"knowledge","stats":[{"stat":"intelligence","score":58}]}}"#
            ),
            ("hub/rhythm.json", #"{"schemaVersion":1,"writtenBy":"hub","writtenAt":1793613600000,"payload":{"wake":360,"bed":1350}}"#),
        ]
        let urls = try files.map { path, json in
            let url = directory.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(json.utf8).write(to: url)
            return url
        }
        let lift = AppSummary(
            app: .liftTrack, updated: now, stats: [StatReading(stat: .strength, score: 62, label: "Intermediate", trend: .onPace, updated: now)])
        try shared.write(lift, to: .summary(.liftTrack), by: .liftTrack)

        #expect(StatsBoard.lines(shared: shared, today: monday, timeZone: utc).filter(\.isKnown).map(\.stat) == [.strength])
        #expect(try urls.map { try Data(contentsOf: $0) } == files.map { Data($0.1.utf8) })
        #expect(Set(shared.allFiles().keys).isSuperset(of: files.map(\.0)))
    }
}
