import Foundation
import SystemCore
import Testing

@testable import SystemStore

/// What the shared container writes, to the byte: the files are read by the other app, by older copies of both and by the person's other
/// devices, so moving the code that writes them mustn't show in them.
struct SharedContainerBytesTests {
    /// A write's bytes as text, with the date it was written at, which is the clock's, cut out.
    private func written<T>(_ value: T, to key: SharedKey<T>, by app: AppID) throws -> String {
        let shared = SharedContainer(
            directory: FileManager.default.temporaryDirectory.appending(path: "stadig-bytes-\(UUID().uuidString)", directoryHint: .isDirectory))
        defer { try? FileManager.default.removeItem(at: shared.directory) }
        let before = Date().wholeMilliseconds
        try shared.write(value, to: key, by: app)
        let files = shared.allFiles()
        #expect(Array(files.keys) == [key.path])
        let text = try #require(files[key.path].flatMap { String(data: $0, encoding: .utf8) })
        let stamp = try #require(text.firstMatch(of: /"writtenAt":(\d+),/))
        let at = try #require(Int64(stamp.1))
        #expect((before...Date().wholeMilliseconds).contains(at), "dated by the clock")
        return text.replacingCharacters(in: stamp.range, with: "")
    }

    private let trip = LifeModePeriod(
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000001") ?? UUID(), kind: .vacation, start: Day(year: 2026, month: 6, day: 1),
        end: Day(year: 2026, month: 6, day: 8), createdBy: .macroTrack, updatedAt: t0)

    private let strength = StatReading(stat: .strength, score: 61.5, label: "Intermediate", trend: .onPace, updated: t0)

    @Test func theBytesOfAWriteAreAsBefore() throws {
        var files: [String: String] = [:]
        func write<T>(_ value: T, to key: SharedKey<T>, by app: AppID) throws { files[key.path] = try written(value, to: key, by: app) }
        try write(
            SharedProfile(goals: [.stronger, .leaner], birthYear: 1990, heightCm: 180.5, createdBy: .liftTrack, createdAt: t0, updatedAt: t0),
            to: .profile, by: .liftTrack)
        try write([trip, trip.deleted(at: t0 + 60)], to: .lifeModes, by: .macroTrack)
        try write(
            SystemCalendar(currentBlock: nil, deloads: [], checkIns: [Day(year: 2026, month: 6, day: 1)], updated: t0, publishedBy: .liftTrack),
            to: .calendar, by: .liftTrack)
        try write(
            NutritionSummary(
                phase: nil, maintenanceKcal: 2_412.25,
                days: [NutritionDay(day: Day(year: 2026, month: 6, day: 1), logged: true, proteinHit: true, caloriesHit: nil)],
                fast: PublishedFast(start: t0, goalHours: 16), updated: t0),
            to: .nutrition, by: .macroTrack)
        for app in [AppID.liftTrack, .macroTrack] {
            try write(AppSummary(app: app, updated: t0, stats: [strength]), to: .summary(app), by: app)
            try write(ScoreHistory(app: app), to: .scores(app), by: app)
        }
        #expect(files == Self.asBefore)
    }

    /// What the container wrote before its rules moved to SystemRecords, by the code that wrote it.
    private static let asBefore: [String: String] = [
        "apps/liftTrack/scores.json": #"""
        {"payload":{"app":"liftTrack","stats":{}},"schemaVersion":1,"writtenBy":"liftTrack"}
        """#,
        "apps/liftTrack/summary.json": #"""
        {"payload":{"app":"liftTrack","benchmarks":[],"mobility":[],"quests":[],"sessions":[],"stalls":[],"stats":[{\#
        "label":"Intermediate","score":61.5,"stat":"strength","trend":"onPace","updated":1760000000000}],\#
        "updated":1760000000000},"schemaVersion":2,"writtenBy":"liftTrack"}
        """#,
        "apps/macroTrack/nutrition.json": #"""
        {"payload":{"days":[{"day":"2026-06-01","logged":true,"proteinHit":true}],"fast":{"goalHours":16,\#
        "start":1760000000000},"maintenanceKcal":2412.25,"updated":1760000000000},"schemaVersion":1,"writtenBy":"macroTrack"}
        """#,
        "apps/macroTrack/scores.json": #"""
        {"payload":{"app":"macroTrack","stats":{}},"schemaVersion":1,"writtenBy":"macroTrack"}
        """#,
        "apps/macroTrack/summary.json": #"""
        {"payload":{"app":"macroTrack","benchmarks":[],"mobility":[],"quests":[],"sessions":[],"stalls":[],"stats":[{\#
        "label":"Intermediate","score":61.5,"stat":"strength","trend":"onPace","updated":1760000000000}],\#
        "updated":1760000000000},"schemaVersion":1,"writtenBy":"macroTrack"}
        """#,
        "core/calendar.json": #"""
        {"payload":{"checkIns":["2026-06-01"],"deloads":[],"publishedBy":"liftTrack","updated":1760000000000},\#
        "schemaVersion":1,"writtenBy":"liftTrack"}
        """#,
        "core/life-modes.json": #"""
        {"payload":[{"createdBy":"macroTrack","end":"2026-06-08","id":"00000000-0000-0000-0000-000000000001","kind":{\#
        "vacation":{}},"start":"2026-06-01","updatedAt":1760000000000},{"createdBy":"macroTrack","deletedAt":1760000060000,\#
        "end":"2026-06-08","id":"00000000-0000-0000-0000-000000000001","kind":{"vacation":{}},"start":"2026-06-01",\#
        "updatedAt":1760000060000}],"schemaVersion":2,"writtenBy":"macroTrack"}
        """#,
        "core/profile.json": #"""
        {"payload":{"birthYear":1990,"createdAt":1760000000000,"createdBy":"liftTrack","equipment":"fullGym",\#
        "experience":"novice","goals":["stronger","leaner"],"heightCm":180.5,"recurring":[],"schedule":{"daysPerWeek":3,\#
        "minutesPerSession":60,"preferredDays":[]},"sex":"unspecified","units":{"length":"inch","weight":"lb"},\#
        "updatedAt":1760000000000},"schemaVersion":1,"writtenBy":"liftTrack"}
        """#,
    ]

    /// The payload's own stamp is what the caller says; the envelope's is always the clock's.
    @Test func anEnvelopeIsDatedByTheClock() throws {
        let shared = SharedContainer(
            directory: FileManager.default.temporaryDirectory.appending(path: "stadig-bytes-\(UUID().uuidString)", directoryHint: .isDirectory))
        defer { try? FileManager.default.removeItem(at: shared.directory) }
        let before = Date().roundedToMilliseconds
        try shared.writeIfChanged(
            AppSummary(app: .liftTrack, updated: .distantPast), to: .summary(.liftTrack), by: .liftTrack, stamp: \.updated, now: t0)
        let envelope = try #require(shared.envelope(.summary(.liftTrack)))
        #expect(envelope.payload.updated == t0)
        #expect(envelope.writtenAt >= before && envelope.writtenAt <= Date())
    }

    /// A refusal leaves the very bytes that were there, by every way to write.
    @Test func aRefusedWriteLeavesTheFile() throws {
        let shared = SharedContainer(
            directory: FileManager.default.temporaryDirectory.appending(path: "stadig-bytes-\(UUID().uuidString)", directoryHint: .isDirectory))
        defer { try? FileManager.default.removeItem(at: shared.directory) }
        let newer = Data(#"{"schemaVersion": 99, "writtenBy": "macroTrack", "writtenAt": 0, "payload": {"from": "a newer app"}}"#.utf8)
        try shared.restore(["core/calendar.json": newer])
        let calendar = SystemCalendar(currentBlock: nil, deloads: [], checkIns: [], updated: t0, publishedBy: .liftTrack)
        let refused = SystemStoreError.newerSharedSchema(path: "core/calendar.json", onDisk: 99, known: 1)
        #expect(throws: refused) { try shared.write(calendar, to: .calendar, by: .liftTrack) }
        #expect(throws: refused) { try shared.writeIfChanged(calendar, to: .calendar, by: .liftTrack, stamp: \.updated) }
        #expect(shared.allFiles() == ["core/calendar.json": newer])
    }
}
