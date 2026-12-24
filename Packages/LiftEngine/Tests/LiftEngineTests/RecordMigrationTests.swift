import Foundation
import SQLiteStore
import SystemCore
import SystemRecords
import Testing

@testable import LiftEngine

/// Rows an older app wrote, read through the SQLite store the way Android reads them: same migrations as the iPhone's.
@Suite("Record migrations")
struct RecordMigrationTests {
    private let stamp = Date(timeIntervalSince1970: 1_781_000_000)

    private func restore(kind: String, id: UUID, version: Int, _ json: [String: Any], into database: RecordDatabase) throws {
        let record = BackupRecord(
            kind: kind, uuid: id, updatedAt: stamp, schemaVersion: version, payload: try JSONSerialization.data(withJSONObject: json), deleted: false)
        try database.importBackup(SystemJSON.encoder().encode(BackupFile(app: .liftTrack, created: stamp, records: [record])), app: .liftTrack)
    }

    private func object<T: Encodable>(_ value: T) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: SystemJSON.encoder().encode(value)) as? [String: Any])
    }

    @Test func settingsV1GainsNoFocus() throws {
        let database = try RecordDatabase.inMemory()
        let settings = LiftSettings(focus: [.arms], updatedAt: stamp)
        var json = try object(settings)
        json.removeValue(forKey: "focus")
        try restore(kind: LiftSettings.kind, id: settings.id, version: 1, json, into: database)
        let stored = try database.get(LiftSettings.self, id: settings.id)
        let read = try #require(stored)
        #expect(read.focus == [])
    }

    @Test func measurementV1HipsBecomeGlutes() throws {
        let database = try RecordDatabase.inMemory()
        let record = MeasurementRecord(BodyMeasurements(day: Day(year: 2026, month: 5, day: 1), waistCm: 86, glutesCm: 98), updatedAt: stamp)
        var json = try object(record)
        var inner = try #require(json["measurements"] as? [String: Any])
        inner["hipsCm"] = inner.removeValue(forKey: "glutesCm")
        json["measurements"] = inner
        try restore(kind: MeasurementRecord.kind, id: record.id, version: 1, json, into: database)
        let stored = try database.get(MeasurementRecord.self, id: record.id)
        let read = try #require(stored)
        #expect(read.measurements.glutesCm == 98)
        #expect(read.measurements.hipsCm == nil)
        #expect(read.measurements.waistCm == 86)
    }

    @Test func mesocycleV1HasNoFocus() throws {
        let database = try RecordDatabase.inMemory()
        let slot = SlotPlan(exerciseID: "barbell-bench-press", role: .main, sets: [3, 4], repRange: RepRange(5, 8), restSeconds: 180)
        let day = PlannedDay(name: "Upper", focus: .upper, blocks: [SessionBlockPlan(kind: .main, minutes: 30, slots: [slot])])
        let block = Mesocycle(
            block: TrainingBlock(kind: .standard, start: Day(year: 2026, month: 5, day: 4), loadingWeeks: 4), split: .upperLower, days: [day],
            priorities: [], rationale: Rationale(headline: "Four weeks, then a deload"), minutesPerSession: 60, phase: .assumedMaintenance,
            focus: .strength,
            createdAt: stamp, updatedAt: stamp)
        var json = try object(block)
        #expect(json.removeValue(forKey: "focus") as? String == "strength")
        try restore(kind: Mesocycle.kind, id: block.id, version: 1, json, into: database)
        let stored = try database.get(Mesocycle.self, id: block.id)
        var read = try #require(stored)
        #expect(read.focus == nil)
        read.focus = .strength
        #expect(read == block, "nothing else changed")
    }

    @Test func aSessionRoundTripsWithItsZone() throws {
        let database = try RecordDatabase.inMemory()
        let start = Date(wholeMilliseconds: 1_781_000_123_456)
        let session = SessionRecord(
            start: start, end: Date(wholeMilliseconds: start.wholeMilliseconds + 3_600_000), title: "Push", timeZoneID: "Asia/Tokyo",
            updatedAt: Date(wholeMilliseconds: start.wholeMilliseconds + 3_600_789))
        try database.save([session])
        let stored = try database.get(SessionRecord.self, id: session.id)
        let read = try #require(stored)
        #expect(read == session)
        #expect(read.timeZoneID == "Asia/Tokyo")
    }
}
