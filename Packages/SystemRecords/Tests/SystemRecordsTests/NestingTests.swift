import Foundation
import SQLiteStore
import SystemCore
import Testing

@testable import SystemRecords

/// Files and payloads nested far deeper than any record is, on a thread with the half a megabyte of stack that a background thread has on
/// the iPhone. Where one used it up, the app stopped, and these tests would with it.
@Suite("Nesting")
struct NestingTests {
    /// What `work` comes to on a thread like that.
    private func onASmallStack<Value: Sendable>(_ work: @escaping @Sendable () throws -> Value) async throws -> Value {
        try await withCheckedThrowingContinuation { continuation in
            let thread = Thread { continuation.resume(with: Result(catching: work)) }
            thread.stackSize = 512 * 1_024
            thread.start()
        }
    }

    private static func nested(_ levels: Int, _ open: String) -> String {
        String(repeating: open, count: levels) + "1" + String(repeating: open == "[" ? "]" : "}", count: levels)
    }

    /// A backup of one record, in the form the apps write no payload in, so that all of it goes to the decoder.
    private static func file(_ payload: String) -> String {
        #"{"format":"system-backup","formatVersion":1,"app":"liftTrack","created":0,"shared":{},"records":[{"kind":"lift","updatedAt":5,"#
            + #""uuid":"0A0B0C0D-0000-4000-8000-0123456789AB","schemaVersion":1,"deleted":false,"payload": "# + payload + "}]}"
    }

    /// Three levels are the file's own.
    @Test(arguments: ["[", #"{"a":"#], [String.Encoding.utf8, .utf16LittleEndian, .utf32BigEndian])
    func aFileNestedTooDeepIsRefused(open: String, encoding: String.Encoding) async throws {
        for (levels, isTaken) in [
            (1, true), (96, true), (97, true), (98, false), (150, false), (250, false), (400, false), (510, false), (90_000, false),
        ] {
            // The quote is one that ends the text for whoever goes by the bytes of a file that isn't UTF-8.
            let data = try #require(Self.file(#"["\"",\#(Self.nested(levels - 1, open))]"#).data(using: encoding))
            let refusal = try await onASmallStack {
                let database = try RecordDatabase.inMemory()
                do throws(SystemStoreError) {
                    try database.importBackup(data, app: .liftTrack)
                    return SystemStoreError?.none
                } catch {
                    #expect(try database.row(kind: "lift", id: UUID(uuidString: "0A0B0C0D-0000-4000-8000-0123456789AB")!) == nil)
                    return error
                }
            }
            #expect(refusal == (isTaken ? nil : .notABackup), "\(levels)")
        }
    }

    /// As base64 it's bytes like any others, and comes in. The backups that are made of it have to restore, which one that's refused for its
    /// nesting wouldn't.
    @Test(arguments: ["[", #"{"a":"#]) func aDeepPayloadGoesInTheBackupAsItsBytes(open: String) async throws {
        for (levels, isJSON) in [(30, true), (33, true), (97, true), (98, false), (100, false), (101, false), (300, false), (510, false)] {
            let payload = Data(Self.nested(levels, open).utf8)
            let file = Data(Self.file("\"\(payload.base64EncodedString())\"").utf8)
            let (again, whole) = try await onASmallStack {
                let database = try RecordDatabase.inMemory()
                try database.importBackup(file, app: .liftTrack)
                let again = try database.exportBackup(app: .liftTrack, created: t)
                let records = try BackupFile(data: again).records
                try #require(records.map(\.payload) == [payload])
                return (again, try BackupFile(app: .liftTrack, created: t, records: records).encoded())
            }
            #expect(again == whole, "\(levels)")
            #expect(String(decoding: again, as: UTF8.self).contains(payload.base64EncodedString()) == !isJSON, "\(levels)")
        }
    }
}
