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

/// A weight whose kind keeps what's in it out of the log.
struct SecretWeight: StoredRecord {
    static let kind = "secretWeight"
    static let schemaVersion = 1
    static let isPrivate = true

    var id = UUID()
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

/// Gives `body` an empty folder of its own, and takes it away after.
func withTemporaryFolder<Answer>(_ body: (URL) throws -> Answer) throws -> Answer {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    return try body(folder)
}

/// Copies a database's files as a killed app leaves them: with its connection still open, since closing one would empty
/// the `-wal` into the file. Returns the copy's `-wal`.
func copyAsKilled(_ url: URL, to copy: URL) throws -> URL {
    try FileManager.default.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
    let (from, to) = (url.path(percentEncoded: false), copy.path(percentEncoded: false))
    for suffix in ["", "-wal"] { try FileManager.default.copyItem(atPath: from + suffix, toPath: to + suffix) }
    return URL(filePath: to + "-wal")
}

/// A database file that can go from its place and come back while a database has it open. `url` reaches it by way of a
/// link to its folder, and only the link goes: the Mac's SQLite won't go on with an open file that is itself deleted.
struct MovableFile {
    let url: URL
    private let link: URL

    /// `real` is where the file is all along.
    init(_ real: URL) throws {
        link = real.deletingLastPathComponent().appending(path: "link")
        url = link.appending(path: real.lastPathComponent)
        try FileManager.default.createDirectory(at: real.deletingLastPathComponent(), withIntermediateDirectories: true)
        try putLink()
    }

    private func putLink() throws {
        try FileManager.default.createSymbolicLink(atPath: link.path(percentEncoded: false), withDestinationPath: ".")
    }

    /// Leaves an empty folder where the file's was.
    func takeAway() throws {
        try FileManager.default.removeItem(atPath: link.path(percentEncoded: false))
        try FileManager.default.createDirectory(at: link, withIntermediateDirectories: false)
    }

    func putBack() throws {
        try FileManager.default.removeItem(at: link)
        try putLink()
    }

    /// What's in the file's place while it's away: every file there by name, with its bytes. A `-shm` is left out, being
    /// only SQLite's index of a `-wal`.
    func inItsPlace() throws -> [String: Data] {
        var files: [String: Data] = [:]
        for name in try FileManager.default.contentsOfDirectory(atPath: link.path(percentEncoded: false)) where !name.hasSuffix("-shm") {
            files[name] = try Data(contentsOf: link.appending(path: name))
        }
        return files
    }
}

/// The v1 shape of a lift, as an older app version stored it.
func v1Payload(id: UUID, title: String, reps: Int, updatedAt: Date) throws -> Data {
    try JSONSerialization.data(
        withJSONObject: [
            "id": id.uuidString, "title": title, "reps": reps, "updatedAt": updatedAt.wholeMilliseconds,
        ] as [String: Any])
}
