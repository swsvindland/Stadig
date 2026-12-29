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

    /// A lift as version 1 stored it, with something nested in it that this app doesn't know. The brackets in the texts are no levels, up or
    /// down.
    private static func older(_ id: UUID, _ levels: Int, _ open: String) -> Data {
        Data(
            #"{"about":"\#(String(repeating: "]}", count: 300))","id":"\#(id)","more":\#(nested(levels - 1, open)),"reps":5,"title":"[[\"{","updatedAt":\#(t.wholeMilliseconds)}"#
                .utf8)
    }

    /// What an older app wrote is brought up to date by way of `JSONSerialization`. Stored, one like this would stop the app at each launch.
    @Test(arguments: ["[", #"{"a":"#]) func anOlderRecordNestedTooDeepIsDamaged(open: String) async throws {
        for (levels, isRead) in [(2, true), (97, true), (100, true), (101, false), (450, false), (510, false), (90_000, false)] {
            let (deep, plain) = (UUID(), UUID())
            let words = try await onASmallStack {
                do {
                    let lift = try RecordCoding.decode(
                        Lift.self, payload: Self.older(deep, levels, open), schemaVersion: 1, decoder: SystemJSON.decoder())
                    #expect(lift == Lift(id: deep, name: #"[["{"#, updatedAt: t))
                    return String?.none
                } catch { return RecordCoding.words(Lift.self, deep, error) }
            }
            #expect(words == (isRead ? nil : "lift \(deep): dataCorrupted"), "\(levels)")

            let file = try BackupFile(
                app: .liftTrack, created: t,
                records: [(deep, levels), (plain, 2)].map { id, levels in
                    BackupRecord(kind: Lift.kind, uuid: id, updatedAt: t, schemaVersion: 1, payload: Self.older(id, levels, open), deleted: false)
                }
            ).encoded()
            let places = FileManager.default.temporaryDirectory.appending(path: "\(UUID())/records.sqlite")
            defer { try? FileManager.default.removeItem(at: places.deletingLastPathComponent()) }
            // Restored, and then opened as at the next launch.
            try await onASmallStack { _ = try RecordDatabase(url: places).importBackup(file, app: .liftTrack) }
            let read = try await onASmallStack { Set(try RecordDatabase(url: places).all(Lift.self).map(\.id)) }
            #expect(read == (isRead ? [deep, plain] : [plain]), "\(levels)")
            let row = try RecordDatabase(url: places).row(kind: Lift.kind, id: deep)
            #expect(row?.payload == Self.older(deep, levels, open), "it stays as it came")
        }
    }

    /// In another encoding too: a shared file comes as bytes, from a backup as from the other app. A byte of the sign in the text is a quote's
    /// there.
    @Test(arguments: ["[", #"{"a":"#], [String.Encoding.utf8, .utf16, .utf16LittleEndian, .utf32BigEndian])
    func anOlderSharedFileNestedTooDeepIsDamaged(open: String, encoding: String.Encoding) async throws {
        let key = SharedKey<SharedFilesTests.Note>(path: "test/note.json", schemaVersion: 2) { json, _ in
            var payload = json["payload"] as? [String: Any] ?? [:]
            payload["text"] = payload["words"]
            json["payload"] = payload
        }
        for (levels, isRead) in [(3, true), (97, true), (100, true), (101, false), (450, false), (510, false)] {
            let text =
                #"{"schemaVersion":1,"writtenBy":"macroTrack","writtenAt":0,"payload":{"words":"[\#u{2200}[","more":"#
                + Self.nested(levels - 2, open) + "}}"
            let data = try #require(text.data(using: encoding))
            let heard = SharedFilesTests.Heard()
            let files = temporarySharedFiles { heard.hear($0) }
            defer { try? FileManager.default.removeItem(at: files.directory) }
            let note = try await onASmallStack {
                try files.merge([key.path: data])
                return files.read(key)
            }
            #expect(note == (isRead ? SharedFilesTests.Note(text: "[\u{2200}[") : nil), "\(levels)")
            #expect(heard.problems == (isRead ? [] : [.unreadable(path: key.path, kind: "dataCorrupted")]), "\(levels)")
        }
    }

    /// As many lists as there are beside each other, and brackets in a text, are no levels.
    @Test func whatIsntNestedIsRead() throws {
        for more in [
            Array(repeating: "[[]]", count: 5_000).joined(separator: ","), #""\#(String(repeating: "[{", count: 5_000))""#,
            #""\\",[1],"\"\#(String(repeating: "[", count: 5_000))\\\"","{""#,
        ] {
            let id = UUID()
            let payload = Data(
                #"{"about":"\#(String(repeating: "]}", count: 300))","id":"\#(id)","more":[\#(more)],"reps":5,"title":"Squat","updatedAt":\#(t.wholeMilliseconds)}"#
                    .utf8)
            let lift = try RecordCoding.decode(Lift.self, payload: payload, schemaVersion: 1, decoder: SystemJSON.decoder())
            #expect(lift == Lift(id: id, name: "Squat", updatedAt: t))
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
