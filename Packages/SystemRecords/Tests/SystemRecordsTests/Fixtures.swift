import Foundation
import SystemRecords

/// A record at schema version 2. Version 1 called the lift's name `title` and had no `notes`.
struct Lift: StoredRecord, Equatable {
    static let kind = "lift"
    static let schemaVersion = 2

    var id: UUID
    var name: String
    var reps: Int
    var notes: String
    var updatedAt: Date

    init(id: UUID = UUID(), name: String, reps: Int = 5, notes: String = "", updatedAt: Date) {
        self.id = id
        self.name = name
        self.reps = reps
        self.notes = notes
        self.updatedAt = updatedAt
    }

    static func migrate(_ json: inout [String: Any], from version: Int) throws {
        if version == 1 {
            json["name"] = json.removeValue(forKey: "title")
            json["notes"] = ""
        }
    }
}

/// A record with a number JSON can't always write: a weight of NaN doesn't encode.
struct Weight: StoredRecord, Equatable {
    static let kind = "weight"
    static let schemaVersion = 1

    var id = UUID()
    var kilos: Double
    var updatedAt: Date
}

/// A record that encodes and never decodes.
struct WriteOnly: StoredRecord {
    static let kind = "writeOnly"
    static let schemaVersion = 1

    var id = UUID()
    var updatedAt: Date

    init(updatedAt: Date) { self.updatedAt = updatedAt }

    init(from decoder: any Decoder) throws {
        throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "never decodes"))
    }
}

/// A fixed moment, in whole milliseconds.
let t = Date(wholeMilliseconds: 1_781_000_000_000)

func ms(_ date: Date, _ offset: Int64) -> Date {
    Date(wholeMilliseconds: date.wholeMilliseconds + offset)
}

func version(
    at updatedAt: Date, deleted: Bool = false, schema: Int = 1, payload: String? = nil,
    kind: String = "lift", uuid: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
) -> RecordVersion {
    RecordVersion(
        kind: kind, uuid: uuid, updatedAt: updatedAt, schemaVersion: schema,
        payload: deleted ? Data() : Data((payload ?? "{}").utf8), deleted: deleted)
}

/// Gives `body` a database file's place in a folder of its own, and takes the folder away after, once everything `body`
/// opened there is closed. The folder isn't made: opening a `RecordDatabase` makes it.
func withTemporaryFile(_ body: (URL) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    try body(folder.appending(path: "records.sqlite"))
}

/// The v1 shape of a lift, as an older app version stored it.
func v1Payload(id: UUID, title: String, reps: Int, updatedAt: Date) throws -> Data {
    try JSONSerialization.data(
        withJSONObject: [
            "id": id.uuidString, "title": title, "reps": reps, "updatedAt": updatedAt.wholeMilliseconds,
        ] as [String: Any])
}
