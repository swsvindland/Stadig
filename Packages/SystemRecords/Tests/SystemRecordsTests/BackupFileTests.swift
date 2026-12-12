import Foundation
import SystemCore
import SystemRecords
import Testing

@Suite("BackupFile")
struct BackupFileTests {
    @Test func refusesWhatIsNotABackup() {
        #expect(throws: SystemStoreError.notABackup) { try BackupFile(data: Data("{}".utf8)) }
    }

    @Test func refusesANewerFormat() throws {
        let file = BackupFile(formatVersion: 2, app: .liftTrack, created: t, records: [])
        let data = try SystemJSON.encoder().encode(file)
        #expect(throws: SystemStoreError.backupFromNewerVersion(formatVersion: 2)) { try BackupFile(data: data) }
    }

    @Test func payloadsEmbedAsJSON() throws {
        let payload = try SystemJSON.encoder().encode(Lift(name: "Squat", updatedAt: t))
        let record = BackupRecord(RecordVersion(kind: Lift.kind, uuid: UUID(), updatedAt: t, schemaVersion: 2, payload: payload, deleted: false))
        let data = try SystemJSON.encoder().encode(BackupFile(app: .liftTrack, created: t, records: [record]))
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("\"name\":\"Squat\""))
        #expect(!text.contains(payload.base64EncodedString()))
        #expect(try BackupFile(data: data).records.first?.payload == payload)
    }
}
