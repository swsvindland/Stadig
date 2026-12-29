import Foundation
import SystemCore

/// Reads a backup that's to the byte what `SystemJSON`'s pretty encoder writes, by going over its bytes once: reading it into values
/// first takes seconds for a few years of records.
///
/// What it reads comes from outside, so it never says no: at the first byte that isn't the encoder's it gives up (nil), and the
/// decoder reads the file, or refuses it, as it always has. It mustn't read a file the decoder would refuse, or read one as anything
/// else, so every byte is either one it compares, or part of a value it hands on: to `EncodedJSON`, which is as strict, or to the
/// decoder, for a payload the encoder didn't write and for the shared files (`decoded`).
struct BackupReader {
    private let bytes: UnsafeBufferPointer<UInt8>
    private var index = 0

    static func read(_ data: Data) -> BackupFile? {
        guard BackupLayout.isTheEncoders else { return nil }
        return data.withUnsafeBytes { raw in
            // A file with something after its end is seen to be the decoder's before all of it has been read into memory for nothing.
            guard raw.suffix(2).elementsEqual("\n}".utf8) else { return nil }
            var reader = BackupReader(bytes: raw.bindMemory(to: UInt8.self))
            return reader.file()
        }
    }

    private mutating func file() -> BackupFile? {
        guard take("{\n  \"app\" : "), let app = plainText().flatMap(AppID.init(rawValue:)),
            take(",\n  \"created\" : "), let created = milliseconds(),
            take(",\n  \"format\" : \"system-backup\",\n  \"formatVersion\" : 1,\n  \"records\" : [\n")
        else { return nil }
        var records: [BackupRecord] = []
        repeat {
            guard let record = record() else { return nil }
            records.append(record)
        } while take(",\n")
        guard take("\n  ],\n  \"shared\" : "), let shared = decoded([String: EmbeddedJSONData].self), take("\n}"), index == bytes.count
        else { return nil }
        return BackupFile(app: app, created: created, records: records, shared: shared.mapValues(\.data))
    }

    private mutating func record() -> BackupRecord? {
        guard take("    {\n      \"deleted\" : ") else { return nil }
        let deleted = take("true")
        guard deleted || take("false"), take(",\n      \"kind\" : "), let kind = plainText(), take(",\n") else { return nil }
        var payload = Data()
        if take("      \"payload\" : ") {
            guard let read = self.payload(), take(",\n") else { return nil }
            payload = read
        }
        guard take("      \"schemaVersion\" : "), let schemaVersion = wholeNumber().flatMap(Int.init(exactly:)),
            take(",\n      \"updatedAt\" : "), let updatedAt = milliseconds(),
            take(",\n      \"uuid\" : "), let text = plainText(), let uuid = UUID(uuidString: text), uuid.uuidString == text,
            take("\n    }")
        else { return nil }
        return BackupRecord(kind: kind, uuid: uuid, updatedAt: updatedAt, schemaVersion: schemaVersion, payload: payload, deleted: deleted)
    }

    private mutating func payload() -> Data? {
        if let (payload, end) = EncodedJSON.compact(bytes, at: index, depth: BackupLayout.payloadDepth) {
            index = end
            return payload
        }
        return decoded(EmbeddedJSONData.self)?.data
    }

    // MARK: The decoder's part

    /// Reads the text, object or list here with the decoder, by itself. JSON has one way only to say where such a value ends, so when the
    /// decoder reads these bytes as a whole one, it's the one it would have found here in the file.
    private mutating func decoded<Value: Decodable>(_ type: Value.Type) -> Value? {
        guard let end = endOfValue(), let value = try? SystemJSON.decoder().decode(Value.self, from: Data(bytes[index..<end])) else { return nil }
        index = end
        return value
    }

    /// Where the text, object or list here ends if it's JSON, which isn't said. Nil when it nests so deep that the decoder might
    /// take it by itself and not in the file, or has a byte that could make the decoder take it for another encoding than UTF-8.
    private func endOfValue() -> Int? {
        var place = index
        var open = 0
        var isInText = false
        var isEscaped = false
        while place < bytes.count {
            let byte = bytes[place]
            place += 1
            guard byte >= 0x20 || byte == UInt8(ascii: "\n") else { return nil }
            if isEscaped {
                isEscaped = false
            } else if isInText {
                isEscaped = byte == UInt8(ascii: "\\")
                isInText = byte != UInt8(ascii: "\"")
            } else {
                switch byte {
                case UInt8(ascii: "\""): isInText = true
                case UInt8(ascii: "{"), UInt8(ascii: "["): open += 1
                case UInt8(ascii: "}"), UInt8(ascii: "]"): open -= 1
                default: if open == 0 { return nil }
                }
            }
            guard open <= EncodedJSON.deepest else { return nil }
            if open <= 0, !isInText { return open == 0 ? place : nil }
        }
        return nil
    }

    // MARK: Bytes

    /// Moves past `text` when it's here, and stays when it isn't.
    private mutating func take(_ text: StaticString) -> Bool {
        let count = text.utf8CodeUnitCount
        guard index + count <= bytes.count else { return false }
        for place in 0..<count where bytes[index + place] != text.utf8Start[place] { return false }
        index += count
        return true
    }

    /// A text of plain ASCII, which stands in JSON as it is (`BackupLayout.isPlain`).
    private mutating func plainText() -> String? {
        guard take("\"") else { return nil }
        let start = index
        while index < bytes.count, bytes[index] != UInt8(ascii: "\"") { index += 1 }
        let text = String(decoding: bytes[start..<index], as: UTF8.self)
        guard BackupLayout.isPlain(text), take("\"") else { return nil }
        return text
    }

    /// A whole number of up to fifteen digits, which a `Double` holds exactly too.
    private mutating func wholeNumber() -> Int64? {
        let start = index
        let isNegative = take("-")
        let first = index
        var value: Int64 = 0
        while index < bytes.count, bytes[index] >= UInt8(ascii: "0"), bytes[index] <= UInt8(ascii: "9"), index - first < 16 {
            value = value * 10 + Int64(bytes[index] - UInt8(ascii: "0"))
            index += 1
        }
        guard index > first, index - first < 16, bytes[first] != UInt8(ascii: "0") || index - start == 1 else { return nil }
        return isNegative ? -value : value
    }

    /// A date, as the decoder makes one of it.
    private mutating func milliseconds() -> Date? { wholeNumber().map { Date(timeIntervalSince1970: Double($0) / 1000) } }
}
