import Foundation
import SystemCore
import Testing

@testable import SystemRecords

extension BackupFile {
    /// Everything in the file as text, to compare two of them by.
    var said: String {
        let records = records.map {
            "\($0.kind) \($0.uuid) \($0.updatedAt.timeIntervalSince1970.bitPattern) v\($0.schemaVersion) \($0.deleted) \($0.payload.base64EncodedString())"
        }
        let shared = shared.map { "\($0.key.debugDescription) \($0.value.base64EncodedString())" }.sorted()
        return ([format, "\(formatVersion)", app.rawValue, "\(created.timeIntervalSince1970.bitPattern)"] + records + shared).joined(separator: "\n")
    }
}

/// How the two ways of reading a backup compare on one file.
enum ReadBothWays: Equatable {
    /// `BackupReader` read it, and the decoder reads the same.
    case fromItsBytes
    /// `BackupReader` left it to the decoder, which read it or refused it.
    case byTheDecoder
    /// `BackupReader` read what the decoder refuses, or read something else.
    case differently

    init(_ data: Data) {
        guard let read = BackupReader.read(data) else {
            self = .byTheDecoder
            return
        }
        self = (try? BackupFile(decoding: data))?.said == read.said ? .fromItsBytes : .differently
    }
}

/// Some text with bits, bytes and whole lines changed, taken out, put in, said twice and swapped, the same in every run.
struct Damage {
    /// How many are looked at. Fewer on a phone's emulator, whose few threads the tests with a time limit wait for: with all of them there
    /// the suite took five minutes, and those ran out of time.
    #if os(Android)
    static let runs = 10_000
    #else
    static let runs = 100_000
    #endif

    private let whole: [UInt8]
    private var numbers: SeededNumbers
    private let pieces = [
        "\"", "\\", "{", "}", "[", "]", ",", ":", "\n", " ", "0", "-", ".", "e", "1", "/", "\u{0}", "é", "null", "\\u0000", "\\n", "\"\"", "[]",
    ].map { Array($0.utf8) }

    init(_ text: String, seed: UInt64) { (whole, numbers) = (Array(text.utf8), SeededNumbers(seed)) }

    /// `run` says what kind of damage, and each fourth is damaged twice.
    mutating func done(_ run: Int) -> [UInt8] {
        var bytes = whole
        for _ in 0..<(run % 4 == 0 ? 2 : 1) {
            let place = Int.random(in: 0..<bytes.count, using: &numbers)
            let until = min(bytes.count, place + Int.random(in: 1...12, using: &numbers))
            switch run % 10 {
            case 0, 1: bytes[place] ^= 1 << UInt8.random(in: 0...7, using: &numbers)
            case 2: bytes[place] = UInt8.random(in: 0...255, using: &numbers)
            case 3: bytes.removeSubrange(place..<until)
            case 4: bytes.insert(contentsOf: bytes[place..<until], at: place)
            case 5: bytes.replaceSubrange(place..<place + 1, with: pieces.randomElement(using: &numbers)!)
            case 6: bytes.swapAt(place, Int.random(in: 0..<bytes.count, using: &numbers))
            default: bytes = linesMoved(bytes, run % 10)
            }
        }
        return bytes
    }

    private mutating func linesMoved(_ bytes: [UInt8], _ how: Int) -> [UInt8] {
        var lines = bytes.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
        let line = Int.random(in: 0..<lines.count, using: &numbers)
        let other = Int.random(in: 0..<lines.count, using: &numbers)
        switch how {
        case 7: lines.insert(lines[line], at: other)
        case 8: lines.insert(lines.remove(at: line), at: other)
        default: lines.swapAt(line, other)
        }
        return Array(lines.joined(separator: [UInt8(ascii: "\n")]))
    }
}

/// `BackupReader` beside the decoder, on the Mac and on a phone: whatever it reads, the decoder reads as the same, and whatever the
/// decoder refuses it leaves to it. That it leaves a file alone is never wrong, only slow, so some tests say that it doesn't.
@Suite("Reading a backup from its bytes")
struct BackupReaderTests {
    private static func record(_ payload: String, kind: String = "lift", schemaVersion: Int = 2, deleted: Bool = false) -> BackupRecord {
        BackupRecord(
            kind: kind, uuid: UUID(uuidString: "0A0B0C0D-0000-4000-8000-0123456789AB")!, updatedAt: t, schemaVersion: schemaVersion,
            payload: Data(payload.utf8), deleted: deleted)
    }

    /// One of each thing a backup has, small enough to go through byte by byte.
    private static let small: String = {
        let records = [
            record(#"{"a":[1,-0.5,[],{}],"b":{"n":null,"s":"på \"x\"\\\n","t":true},"c":123456789012}"#), record("odd"),
            record("", kind: "week-answers", schemaVersion: 1, deleted: true), record(#"{"z":1,"é":0.25}"#),
        ]
        let shared = ["core/profile.json": Data(#"{"a":1,"b":[0.5]}"#.utf8), "core/odd.json": Data("odd".utf8)]
        let file = BackupFile(app: .macroTrack, created: t, records: records, shared: shared)
        return (try? file.encoded()).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }()

    /// The first record's payload in `small`, and one of its texts, numbers, names and lines, to put others in the place of.
    private static let payload = #"{"a":[1,-0.5,[],{}],"b":{"n":null,"s":"på \"x\"\\\n","t":true},"c":123456789012}"#

    /// `small` with the one place `text` stands in it holding `other`.
    private func small(_ text: String, _ other: String) throws -> Data {
        let parts = Self.small.components(separatedBy: text)
        try #require(parts.count > 1, "\(text) isn't in it")
        return Data((parts[0] + other + parts[1...].joined(separator: text)).utf8)
    }

    // MARK: Files as they are

    @Test func whatTheEncoderWroteIsReadFromItsBytes() throws {
        #expect(ReadBothWays(Data(Self.small.utf8)) == .fromItsBytes)
        #expect(try BackupFile(data: Data(Self.small.utf8)).records.map(\.payload).first == Data(Self.payload.utf8))
        var numbers = SeededNumbers(4)
        for run in 0..<400 {
            let records = try (0..<Int.random(in: 1...6, using: &numbers)).map { _ in
                var record = Self.record("", kind: ["lift", "a kind/of Ours"].randomElement(using: &numbers)!)
                record.payload = try SystemJSON.encoder().encode(JSONValue.object(4, using: &numbers))
                record.updatedAt = Date(wholeMilliseconds: Int64.random(in: -99_999_999_999_999...99_999_999_999_999, using: &numbers))
                record.schemaVersion = Int.random(in: -9...99, using: &numbers)
                record.deleted = .random(using: &numbers)
                return record
            }
            let shared = ["core/any.json": try SystemJSON.encoder().encode(JSONValue.object(3, using: &numbers))]
            let file = BackupFile(app: .liftTrack, created: t, records: records, shared: shared)
            let data = try SystemJSON.encoder(pretty: true).encode(file)
            #expect(ReadBothWays(data) == .fromItsBytes, "\(run)")
        }
    }

    /// A kind nobody knows, a schema from a newer app and an unknown shared file are carried, as they were.
    @Test func whatANewerAppPutInIsReadFromItsBytes() throws {
        let records = [Self.record(#"{"a":1}"#, kind: "cold-plunge"), Self.record(#"{"racks":[{"heavy":true}]}"#, schemaVersion: 99)]
        let file = BackupFile(app: .liftTrack, created: t, records: records, shared: ["core/newer.json": Data(#"{"v":9}"#.utf8)])
        #expect(try ReadBothWays(file.encoded()) == .fromItsBytes)
    }

    @Test func refusalsAreTheDecoders() throws {
        func refusal(_ data: Data) -> SystemStoreError? {
            do {
                _ = try BackupFile(data: data)
                return nil
            } catch { return error as? SystemStoreError }
        }
        #expect(try refusal(small("\"formatVersion\" : 1", "\"formatVersion\" : 2")) == .backupFromNewerVersion(formatVersion: 2))
        #expect(try refusal(small("\"formatVersion\" : 1", "\"formatVersion\" : 0")) == nil)
        #expect(try refusal(small("system-backup", "system-backuq")) == .notABackup)
        for data in [Data(), Data("{}".utf8), Data("nope".utf8), Data(Self.small.utf8.dropLast(3)), Data([0]), Data(repeating: 0x5B, count: 200_000)]
        {
            #expect(BackupReader.read(data) == nil && refusal(data) == .notABackup)
        }
        #expect(throws: DecodingError.self) { try BackupFile(data: small("macroTrack", "nobodys")) }
    }

    // MARK: Files that aren't quite

    /// Each in the place of a value in the first payload, as somebody's editor, another program or a damaged disk could have left it.
    @Test(arguments: [
        "-0", "-0.0", "0.0", "1.0", "01", "-01", "+1", "1.", ".5", "-", "0.50", "0.1000000000000000055", "1e2", "1E+2", "1e-7", "1e308", "1e309",
        "-1e999",
        "4.9e-324", "9223372036854775807", "9223372036854775808", "-9223372036854775808", "123456789012345678901234567890", "0.00001", "1e16",
        "1e+20",
        "12345678901234567.5", "0x10", "NaN", "Infinity", "nul", "nulll", "True", "'a'", "/* */ 1", "1 ", " 1", "\t1", "1\r",
        #""\/""#, #""\b\f""#, #""\u0041""#, #""\u00e9""#, #""\u0000""#, #""\ud83d\ude00""#, #""\ud83d""#, #""\ude00\ud83d""#, #""\u12""#, #""\x""#,
        #""\"#,
        "\"\u{0}\"", "\"\t\"", "\"\n\"", "\"\u{7F}\u{FEFF}\u{FFFF}\"", "\"", "a", "", "{", "}", "[", "]", "[}", "{]", "[]", "{}", "[1,]", "[,]",
        #"{"a":1}"#,
        #"{"a" : 1}"#, "{\n            \"a\" : 1\n          }", "{\n            \"a\" : 1,\n            \"a\" : 2\n          }",
        "{\n            \"b\" : 1,\n            \"a\" : 2\n          }", "{\n            \"é\" : 1,\n            \"e\u{301}\" : 2\n          }",
        "\u{0}", "\u{FEFF}1",
    ]) func aValueTheEncoderWouldntHaveWritten(value: String) throws {
        for place in ["null", "true", "-0.5", "123456789012", "\"på \\\"x\\\"\\\\\\n\""] {
            let data = try small(place, value)
            #expect(ReadBothWays(data) != .differently, "\(place)")
        }
        // The same in the shared files, in a payload of its own, and in the fields around it.
        for place in ["0.5\n", "\"b2Rk\"", "\(t.wholeMilliseconds)", "false", "\"lift\"", " 2,", "\"0A0B0C0D-0000-4000-8000-0123456789AB\""] {
            let end = place.hasSuffix("\n") ? "\n" : place.hasSuffix(",") ? "," : ""
            #expect(try ReadBothWays(small(place, (place.hasPrefix(" ") ? " " : "") + value + end)) != .differently, "\(place)")
        }
    }

    /// Things about the file, not a value in it.
    @Test func filesPutTogetherOtherwise() throws {
        let twice: [(String, String)] = [
            ("  \"app\" : \"macroTrack\",\n", "  \"app\" : \"macroTrack\",\n  \"app\" : \"liftTrack\",\n"),
            ("  \"format\" :", "  \"created\" : 5,\n  \"format\" :"), ("      \"kind\" :", "      \"kind\" : \"first\",\n      \"kind\" :"),
            ("      \"schemaVersion\" :", "      \"payload\" : 1,\n      \"schemaVersion\" :"),
            ("  \"shared\" :", "  \"records\" : [\n\n  ],\n  \"shared\" :"), ("  \"shared\" :", "  \"shared\" : {\n\n  },\n  \"shared\" :"),
        ]
        let order: [(String, String)] = [
            ("      \"deleted\" : false,\n      \"kind\" : \"lift\",\n", "      \"kind\" : \"lift\",\n      \"deleted\" : false,\n"),
            ("  \"app\" : \"macroTrack\",\n", ""), ("  \"formatVersion\" : 1,\n", ""), ("      \"deleted\" : false,\n", ""),
            ("  \"format\" :", "  \"extra\" : {\"a\":[1]},\n  \"format\" :"), ("      \"kind\" :", "      \"extra\" : 1,\n      \"kind\" :"),
        ]
        let space: [(String, String)] = [
            ("{\n  \"app\"", "{ \"app\""), ("{\n  \"app\"", "\u{FEFF}{\n  \"app\""), ("{\n  \"app\"", " {\n  \"app\""), ("\n", "\r\n"), (" : ", ": "),
            ("    {", "  {"),
            ("},\n    {", "}\n    {"), ("},\n    {", "},,\n    {"), ("\n  ],\n  \"shared\"", ",\n  ],\n  \"shared\""),
        ]
        // An id and a date written in another way than the app does, and a date of more digits than it takes.
        let written: [(String, String)] = [
            ("\"0A0B0C0D-0000-4000-8000-0123456789AB\"", "\"0a0b0c0d-0000-4000-8000-0123456789ab\""),
            ("\"updatedAt\" : \(t.wholeMilliseconds)", "\"updatedAt\" : 0\(t.wholeMilliseconds)"),
            ("\"updatedAt\" : \(t.wholeMilliseconds)", "\"updatedAt\" : 1234567890123456"),
        ]
        for (place, other) in twice + order + space + written {
            #expect(try ReadBothWays(small(place, other)) == .byTheDecoder, "\(place) → \(other)")
        }
        // In a payload it's the decoder that's asked about that one alone.
        for (place, other) in [
            ("          \"n\" : null,\n", "          \"n\" : null,\n          \"n\" : 2,\n"), ("        \"a\"", " \"a\""), ("[\n\n", "[\n"),
        ] {
            #expect(try ReadBothWays(small(place, other)) == .fromItsBytes, "\(place) → \(other)")
        }
        for end in ["\n", " ", "\u{0}", "}", "{}", "x", ","] { #expect(ReadBothWays(Data((Self.small + end).utf8)) == .byTheDecoder, "\(end)") }
    }

    /// The decoder is asked about a payload by itself, so it mustn't take one for text of another kind, or follow one deeper, than it
    /// would in the file.
    @Test func whatIsAskedByItselfIsReadAsInTheFile() throws {
        let place = "\"payload\" : \"b2Rk\""
        for bytes in [
            [0x7B, 0], [0x5B, 0, 0x5D, 0], [0x22, 0, 0x22, 0], [0x7B, 0, 0, 0], [0x5B, 0xFE, 0xFF, 0x5D], [0x22, 0xFF, 0xFE, 0x22],
            [0x22, 0x5C, 0, 0x22],
        ] as [[UInt8]] {
            let parts = Self.small.components(separatedBy: place)
            let data = Data(parts[0].utf8) + Data("\"payload\" : ".utf8) + bytes + Data(parts[1].utf8)
            #expect(ReadBothWays(data) == .byTheDecoder, "\(bytes)")
            #expect(throws: (any Error).self) { try BackupFile(data: data) }
        }
        for levels in [1, 31, 32, 33, 100, 508, 509, 510, 511, 512, 513, 514, 20_000] {
            for (open, close) in [("[", "]"), ("{\"a\":", "}")] {
                let nested = String(repeating: open, count: levels) + "1" + String(repeating: close, count: levels)
                let how = try ReadBothWays(small(place, "\"payload\" : " + nested))
                #expect(how == (levels <= EncodedJSON.deepest ? .fromItsBytes : .byTheDecoder), "\(levels)")
            }
        }
    }

    @Test func aVeryLongTextIsReadToItsEnd() throws {
        for text in [String(repeating: "å", count: 1_000_000), String(repeating: "\\\\", count: 1_000_000)] {
            #expect(try ReadBothWays(small("null", "\"\(text)\"")) == .fromItsBytes)
            #expect(try ReadBothWays(small("null", "\"\(text)")) == .byTheDecoder)
        }
    }

    // MARK: Damage

    @Test func aFileCutShortIsNeverReadFromItsBytes() {
        let bytes = Data(Self.small.utf8)
        for count in 0..<bytes.count { #expect(BackupReader.read(bytes.prefix(count)) == nil, "\(count) bytes") }
        // One that isn't at the start of its memory is read as any other.
        #expect(ReadBothWays((Data([1, 2, 3]) + bytes).dropFirst(3)) == .fromItsBytes)
    }

    /// Bits and bytes changed, taken out, put in, said twice and swapped, anywhere in it. Many of the files that come of it are still
    /// backups, with something else in them.
    @Test func aDamagedFileIsReadAsTheDecoderReadsIt() async {
        var damage = Damage(Self.small, seed: 5)
        var (same, different) = (0, 0)
        for run in 0..<Damage.runs {
            if run % 100 == 0 { await Task.yield() }
            let bytes = damage.done(run)
            switch ReadBothWays(Data(bytes)) {
            case .fromItsBytes: same += 1
            case .byTheDecoder: break
            case .differently:
                different += 1
                if different < 5 { Issue.record("\(run): \(String(decoding: bytes, as: UTF8.self))") }
            }
        }
        #expect(different == 0)
        #expect(same > Damage.runs / 20, "\(same) of them were read from their bytes")
    }
}
