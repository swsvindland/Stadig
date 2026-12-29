import Foundation
import SystemCore

/// The JSON coding every System payload, shared file and backup uses.
///
/// Dates are milliseconds since 1970 (the `.millisecondsSince1970` wire format), written as whole
/// numbers so a date always survives a round trip exactly and newest-wins comparisons never flip on
/// a rounding error. Any number of milliseconds, fractional or not, decodes. Keys are sorted, so the
/// same value always encodes to the same bytes.
public enum SystemJSON {
    public static func encoder(pretty: Bool = false) -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting =
            pretty
            ? [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
            : [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.wholeMilliseconds)
        }
        return encoder
    }

    public static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        // The built-in strategy, not a custom one doing the same: every record holds a few dates, and
        // a custom one makes a decoder of its own for each.
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return decoder
    }
}

extension Date {
    /// Whole milliseconds since 1970: the precision every newest-wins comparison uses. A date there's no room for in them
    /// (`storedMilliseconds`) is held to the furthest that reads back as what was written: turning one into them stopped the app.
    /// For a stamp, which that would let win for ever, take `asStamp` first.
    public var wholeMilliseconds: Int64 { storedMilliseconds ?? (timeIntervalSince1970 > 0 ? Self.furthestMilliseconds : .min) }

    /// The date `wholeMilliseconds` after 1970.
    public init(wholeMilliseconds: Int64) {
        self.init(timeIntervalSince1970: Double(wholeMilliseconds) / 1000)
    }

    /// This date, rounded to the millisecond, as it reads back after a round trip through SystemJSON.
    public var roundedToMilliseconds: Date { Date(wholeMilliseconds: wholeMilliseconds) }
}

extension RecordVersion {
    /// This copy of the record, live, as made at `time`: by its row and in its payload, where the rest stays as it was written, fields this
    /// version of the app doesn't read included.
    public func restamped(_ time: Date) throws -> RecordVersion {
        let quick = BackupLayout.isTheEncoders ? EncodedJSON.restamped(payload, time.wholeMilliseconds) : nil
        return RecordVersion(
            kind: kind, uuid: uuid, updatedAt: time.roundedToMilliseconds, schemaVersion: schemaVersion,
            payload: try quick ?? restampedByTheEncoder(time.wholeMilliseconds), deleted: false)
    }

    /// The payload read into values and encoded again with `milliseconds` for its `updatedAt`: what `EncodedJSON.restamped` has to come to
    /// for each it takes, and what decides about the others. It takes twenty times as long, and thousands are deleted, and put back, at once.
    func restampedByTheEncoder(_ milliseconds: Int64) throws -> Data {
        guard case .object(var fields) = try JSONDecoder().decode(JSONValue.self, from: payload) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "The payload isn't a record"))
        }
        fields["updatedAt"] = .int(milliseconds)
        return try SystemJSON.encoder().encode(JSONValue.object(fields))
    }
}

/// Any JSON value, so a backup can embed payloads and shared files as readable JSON instead of base64.
enum JSONValue: Codable, Sendable, Equatable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    /// How many levels down a value is followed: past it, it's damaged. A file from outside can have hundreds, each takes its part of the
    /// stack, and 150 used up the half a megabyte some threads have, which stopped the app. The deepest of ours, a training block, has twelve.
    static let deepest = 100

    /// The lists and objects around what's furthest in.
    var levels: Int {
        switch self {
        case .array(let values): 1 + (values.lazy.map(\.levels).max() ?? 0)
        case .object(let fields): 1 + (fields.values.lazy.map(\.levels).max() ?? 0)
        default: 0
        }
    }

    /// Decodable can't ask a value's type, so each miss is a thrown error: the common leaf types go
    /// first (a payload is mostly strings and numbers), integers before doubles so they stay whole.
    /// JSONDecoder never reads a number as a Bool or the other way round, so the order is safe.
    init(from decoder: any Decoder) throws {
        guard decoder.codingPath.count <= Self.deepest else { throw Self.tooDeep }
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode(Int64.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode([String: JSONValue].self) {
            self = .object(value)
        } else {
            self = .array(try container.decode([JSONValue].self))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}

extension JSONValue {
    /// Throws for JSON nested past `deepest`, before `JSONSerialization` gets it. That gives up past 512 levels, and some 400 use up the
    /// same half a megabyte. What an older app wrote is read with it, to be brought up to date.
    static func refuseNestedTooDeep(_ data: Data) throws {
        let isShallow: Bool? = data.withUnsafeBytes { raw in
            var levels = 0
            var isText = false
            var bytes = raw.makeIterator()
            while let byte = bytes.next() {
                switch byte {
                // Only UTF-16 and UTF-32 have one, where the byte of a quote or a bracket can be half of another letter.
                case 0: return nil
                case UInt8(ascii: "\""): isText.toggle()
                case UInt8(ascii: "\\"): _ = bytes.next()
                case UInt8(ascii: "["), UInt8(ascii: "{"):
                    if !isText { levels += 1 }
                    if levels > deepest { return false }
                case UInt8(ascii: "]"), UInt8(ascii: "}"):
                    if !isText { levels -= 1 }
                default: break
                }
            }
            return true
        }
        guard isShallow ?? ((try? JSONDecoder().decode(JSONValue.self, from: data)) != nil) else { throw tooDeep }
    }

    fileprivate static var tooDeep: DecodingError { .dataCorrupted(.init(codingPath: [], debugDescription: "Nested too deep")) }
}

/// Bytes that are JSON (an object or array) embed as that JSON; anything else as a base64 string, and so does what would be nested too
/// deep for a restore where it stands in the file.
/// Decoding takes a string as base64 and re-encodes anything else, so either form reads back.
struct EmbeddedJSONData: Codable, Sendable {
    var data: Data

    init(_ data: Data) { self.data = data }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let base64 = try? container.decode(String.self) {
            guard let data = Data(base64Encoded: base64) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not valid base64.")
            }
            self.data = data
        } else {
            self.data = try SystemJSON.encoder().encode(try container.decode(JSONValue.self))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        if !data.isEmpty, let value = try? JSONDecoder().decode(JSONValue.self, from: data),
            value.levels <= JSONValue.deepest - BackupLayout.payloadDepth
        {
            switch value {
            case .object, .array:
                try container.encode(value)
                return
            default: break
            }
        }
        try container.encode(data.base64EncodedString())
    }
}
