import Foundation
import SystemCore

/// A `BackupFile` as `SystemJSON`'s pretty encoder lays it out, in parts, so a backup can be written without all of it in
/// memory: `head`, each record in turn, then `tail`, which has the files the apps share: a handful of small ones.
///
/// `head` and `tail` are the encoder's own output, a backup of no records split where they go. A record is put together from its bytes
/// (`laidOut`), and one that can't be is encoded and moved in by its depth, which comes to the same bytes. Should a later Foundation
/// lay JSON out differently, every record is (`isTheEncoders`), and the parts still make a valid file.
public struct BackupLayout {
    public let head: Data
    public let tail: Data
    private let encoder = SystemJSON.encoder(pretty: true)

    private static let newline = UInt8(ascii: "\n")
    /// A record is an object in an array in the file's object: two levels in, at two spaces each.
    private static let margin = Data("    ".utf8)

    /// The layout of `file`, whatever records it has.
    public init(_ file: BackupFile) throws(SystemStoreError) {
        var file = file
        file.records = []
        let empty = try Self.encode(file, encoder)
        guard let key = empty.range(of: Data(#""records""#.utf8)),
            let bracket = empty[key.upperBound...].firstIndex(of: UInt8(ascii: "["))
        else { throw .database(code: 1, message: "Couldn't write the backup: no records in it") }
        // An empty array has a blank line in it: its first break goes before the first record, the second after the last.
        var split = empty.index(after: bracket)
        if empty[split] == Self.newline { split = empty.index(after: split) }
        head = Data(empty[..<split])
        tail = Data(empty[split...])
    }

    public func record(_ record: BackupRecord, isFirst: Bool) throws(SystemStoreError) -> Data {
        guard Self.isTheEncoders, let part = Self.laidOut(record, isFirst: isFirst) else { return try encoded(record, isFirst: isFirst) }
        return part
    }

    /// The record as the encoder has it.
    func encoded(_ record: BackupRecord, isFirst: Bool) throws(SystemStoreError) -> Data {
        let json = try Self.encode(record, encoder)
        var part = Data(capacity: json.count + json.count / 4)
        if !isFirst { part.append(contentsOf: [UInt8(ascii: ","), Self.newline]) }
        var isFirstLine = true
        // Every line break is the layout's: one in a text is escaped.
        for line in json.split(separator: Self.newline, omittingEmptySubsequences: false) {
            if !isFirstLine { part.append(Self.newline) }
            isFirstLine = false
            // The encoder leaves the blank line in an empty array or object without spaces.
            if !line.isEmpty { part.append(Self.margin) }
            part.append(line)
        }
        return part
    }

    /// How many levels in a payload stands in the file.
    static let payloadDepth = 3

    /// The same without the encoder, which takes seconds over a few years of records. Nil when there's something in it the encoder has
    /// to be asked about: a kind that needs an escape, a payload it didn't write (`EncodedJSON`), or one that isn't JSON.
    static func laidOut(_ record: BackupRecord, isFirst: Bool) -> Data? {
        guard isPlain(record.kind) else { return nil }
        var part = Data()
        if record.payload.isEmpty {
            part.append(contentsOf: start(record, isFirst: isFirst).utf8)
        } else {
            guard let payload = EncodedJSON.laidOut(record.payload, depth: payloadDepth) else { return nil }
            part.reserveCapacity(payload.count + 256)
            part.append(contentsOf: start(record, isFirst: isFirst).utf8)
            part.append(contentsOf: #"      "payload" : "#.utf8)
            part.append(contentsOf: payload)
            part.append(contentsOf: ",\n".utf8)
        }
        part.append(
            contentsOf: """
                      "schemaVersion" : \(record.schemaVersion),
                      "updatedAt" : \(record.updatedAt.wholeMilliseconds),
                      "uuid" : "\(record.uuid.uuidString)"
                    }
                """.utf8)
        return part
    }

    private static func start(_ record: BackupRecord, isFirst: Bool) -> String {
        """
        \(isFirst ? "" : ",\n")    {
              "deleted" : \(record.deleted),
              "kind" : "\(record.kind)",

        """
    }

    /// Whether a text stands in JSON as it is: every kind the apps have does.
    static func isPlain(_ text: String) -> Bool {
        text.utf8.allSatisfy { $0 >= 0x20 && $0 < 0x7F && $0 != UInt8(ascii: "\"") && $0 != UInt8(ascii: "\\") }
    }

    /// Whether what's put together here is what this Foundation's encoder writes. Asked once, of a record with some of everything.
    static let isTheEncoders: Bool = {
        let payload = Data(
            #"{"B":-0.5,"a":[1,[],{},{"b":null,"c":[true,false]}],"a10":"På hytta ⛺️ \"\\\n\r\t/<&>'","a2":123456789012345678,"b_":0.0001,"ba":""}"#
                .utf8)
        let id = UUID(uuid: (0xAB, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15))
        let record = BackupRecord(
            kind: "a-kind", uuid: id, updatedAt: Date(wholeMilliseconds: 1_792_386_000_123), schemaVersion: 2, payload: payload, deleted: false)
        let gone = BackupRecord(kind: "a-kind", uuid: id, updatedAt: Date(wholeMilliseconds: -1), schemaVersion: 1, payload: Data(), deleted: true)
        // Payloads are read from a backup, and given a new stamp, in the form they're stored in.
        guard let value = try? JSONDecoder().decode(JSONValue.self, from: payload), (try? SystemJSON.encoder().encode(value)) == payload,
            let layout = try? BackupLayout(BackupFile(app: .liftTrack, created: Date(wholeMilliseconds: 0), records: []))
        else { return false }
        return [record, gone].allSatisfy { record in (try? layout.encoded(record, isFirst: false)) == laidOut(record, isFirst: false) }
    }()

    private static func encode(_ value: some Encodable, _ encoder: JSONEncoder) throws(SystemStoreError) -> Data {
        do {
            return try encoder.encode(value)
        } catch {
            throw .database(code: 1, message: "Couldn't write the backup: \(error.localizedDescription)")
        }
    }
}

extension BackupFile {
    /// The file: what `SystemJSON`'s pretty encoder makes of this, to the byte.
    public func encoded() throws(SystemStoreError) -> Data {
        let layout = try BackupLayout(self)
        var data = layout.head
        for (index, record) in records.enumerated() { try data.append(layout.record(record, isFirst: index == 0)) }
        data.append(layout.tail)
        return data
    }
}
