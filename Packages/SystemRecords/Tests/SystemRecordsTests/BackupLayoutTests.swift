import Foundation
import SystemCore
import Testing

@testable import SystemRecords

/// The same numbers on every platform and in every run.
struct SeededNumbers: RandomNumberGenerator {
    var state: UInt64

    init(_ seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}

extension JSONValue {
    /// Any value there is, down to `depth` more levels: the names, texts and numbers a record has, and those none has.
    static func any(_ depth: Int, using numbers: inout SeededNumbers) -> JSONValue {
        switch Int.random(in: 0..<(depth > 0 ? 9 : 7), using: &numbers) {
        case 0: .null
        case 1: .bool(.random(using: &numbers))
        case 2: .int(Int64.random(in: -9...9, using: &numbers))
        case 3: .int(Int64(bitPattern: numbers.next()) >> Int64.random(in: 0...63, using: &numbers))
        case 4: .double(Double(Int.random(in: -99_999...99_999, using: &numbers)) / 1_000)
        case 5: .double(Self.anyDouble(using: &numbers))
        case 6: .string(text(using: &numbers))
        case 7: .array((0..<Int.random(in: 0...4, using: &numbers)).map { _ in any(depth - 1, using: &numbers) })
        default: object(depth, using: &numbers)
        }
    }

    static func object(_ depth: Int, using numbers: inout SeededNumbers) -> JSONValue {
        var object: [String: JSONValue] = [:]
        for _ in 0..<Int.random(in: 0...5, using: &numbers) {
            let isUsual = Int.random(in: 0..<20, using: &numbers) > 0
            object[isUsual ? names.randomElement(using: &numbers)! : text(using: &numbers)] = any(depth - 1, using: &numbers)
        }
        return .object(object)
    }

    private static let names = ["id", "Id", "ID", "a", "a1", "a10", "a2", "a_", "A", "updatedAt", "kg", "", "é", "z z", "a/b"]

    private static func text(using numbers: inout SeededNumbers) -> String {
        let pieces = [
            "a", "Z", " ", "\"", "\\", "/", "\n", "\t", "\r", "\u{8}", "\u{0}", "\u{7F}", "é", "e\u{301}", "⛺️", "\u{2028}", "{", "]", ",", ":",
        ]
        return (0..<Int.random(in: 0...6, using: &numbers)).map { _ in pieces.randomElement(using: &numbers)! }.joined()
    }

    private static func anyDouble(using numbers: inout SeededNumbers) -> Double {
        let value = Double(bitPattern: numbers.next())
        return value.isFinite ? value : 0.1
    }
}

/// Records laid out from their bytes, beside the encoder's own, on the Mac and on a phone. `RecordDatabaseTests` compares whole files.
@Suite("A backup's layout")
struct BackupLayoutTests {
    private static func record(_ payload: String, kind: String = "lift") -> BackupRecord { record(Data(payload.utf8), kind: kind) }

    private static func record(_ payload: Data, kind: String = "lift") -> BackupRecord {
        BackupRecord(kind: kind, uuid: UUID(), updatedAt: t, schemaVersion: 2, payload: payload, deleted: false)
    }

    private let layout: BackupLayout

    init() throws { layout = try BackupLayout(BackupFile(app: .liftTrack, created: t, records: [])) }

    /// Off, every backup would take as long as it did, and nothing else would say so.
    @Test func theEncoderHereWritesAsThisDoes() { #expect(BackupLayout.isTheEncoders) }

    @Test(arguments: [
        #"{"a":1}"#, #"[1,2]"#, "{}", "[]", #"{"a":[],"b":{}}"#, #"{"a":[[],{"b":[{}]}]}"#, #"{"A":0,"B":1,"a":2,"a1":3,"a10":4,"a2":5}"#,
        #"{"a":0,"b":-1,"c":999999999999999999,"d":0.5,"e":-0.5,"f":0.0001,"g":123456.789}"#, #"{"a":true,"b":false,"c":null}"#,
        #"{"a":"","b":"\"","c":"\\","d":"\\\"","e":"\n\r\t","f":"a/b","g":"På hytta ⛺️","h":"\#u{7F}\#u{2028}\#u{FEFF}"}"#,
    ]) func whatTheEncoderWroteIsLaidOutFromItsBytes(payload: String) throws {
        let record = Self.record(payload)
        #expect(try BackupLayout.laidOut(record, isFirst: true) == layout.encoded(record, isFirst: true))
        #expect(try BackupLayout.laidOut(record, isFirst: false) == layout.encoded(record, isFirst: false))
    }

    /// Not a byte of any of these goes in the file as it is without the encoder having been asked: most come out otherwise.
    @Test(arguments: [
        #"{"b":1,"a":2}"#, #"{"a":1,"a":2}"#, #"{"é":1}"#, #"{"a\"":1}"#, #"{"a": 1}"#, #"{ "a":1}"#, "{\"a\":1}\n", " {}", #"{"a":1}{}"#,
        #"{"a":1,}"#,
        "[1,]", "[,1]", #"{"a"}"#, #"{"a":}"#, "[1 2]", "[1", #"{"a":1"#, #"["a]"#, #"["a\"#, "{", "[", "]", "{]", "[}", #"{"a":1]"#,
        "[-0]", "[01]", "[-01]", "[1.0]", "[0.0]", "[-0.0]", "[0.50]", "[1.]", "[.5]", "[+1]", "[-]", "[1e2]", "[1E2]", "[1e-7]", "[1e+20]",
        "[0.00001]",
        "[1.5e3]", "[0.1000000000000000055]", "[9223372036854775807]", "[9223372036854775808]", "[1234567890123456789]", "[12345678901234567.5]",
        "[1-2]",
        "[1.2.3]", "[NaN]", "[tru]", "[truex]", "[nul]", "[True]", #"["\/"]"#, #"["\b\f"]"#, #"["\u0041"]"#, #"["\ud83d\ude00"]"#, #"["\ud83d"]"#,
        #"["\x"]"#, "[\"\t\"]", "[\"\n\"]", "[\"\u{0}\"]", "[1]\u{0}", "\u{FEFF}[1]", "12", #""text""#, "true", "null", "not json",
    ]) func whatItDidntWriteIsLeftToIt(payload: String) throws {
        let record = Self.record(payload)
        #expect(BackupLayout.laidOut(record, isFirst: true) == nil)
        #expect(try layout.record(record, isFirst: true) == layout.encoded(record, isFirst: true))
    }

    /// The encoder leaves a payload that isn't UTF-8 as base64.
    @Test(arguments: [[0xFF], [0xC3], [0xC0, 0xAF], [0xED, 0xA0, 0x80], [0xF4, 0x90, 0x80, 0x80], [0xE2, 0x82]] as [[UInt8]])
    func bytesThatArentTextAreLeftToIt(bytes: [UInt8]) throws {
        let record = Self.record(Data(#"{"a":""#.utf8) + bytes + Data(#""}"#.utf8))
        #expect(BackupLayout.laidOut(record, isFirst: true) == nil)
        #expect(try String(decoding: layout.record(record, isFirst: true), as: UTF8.self).contains(record.payload.base64EncodedString()))
    }

    /// What's taken in either form is what the encoder writes, to the byte: written in the other and back it's the same again. So with one
    /// byte gone, one more, or another in its place, at each place there is.
    @Test func oneByteOffIsLeftToIt() throws {
        let compact = Data(#"{"a":[1,-0.5,"x \"y\"",null],"b":{"c":true,"d":[]},"e":{},"f":[{"g":"é"}]}"#.utf8)
        let laidOut = try #require(EncodedJSON.laidOut(compact, depth: 1))
        #expect(taken(laidOut, .laidOut) == .whole && taken([UInt8](compact), .compact) == .whole)
        for (bytes, form) in [(laidOut, EncodedJSON.Form.laidOut), ([UInt8](compact), .compact)] {
            var refused = 0
            for place in bytes.indices {
                var changed = [bytes]
                changed[0].remove(at: place)
                for more in Array(" \n,:{}[]\"0-.é".utf8) {
                    changed.append(bytes)
                    changed[changed.count - 1].insert(more, at: place)
                    changed.append(bytes)
                    changed[changed.count - 1][place] = more
                }
                for bytes in changed {
                    let taken = taken(bytes, form)
                    #expect(taken != .asAnother, "\(String(decoding: bytes, as: UTF8.self))")
                    if taken == .no { refused += 1 }
                }
            }
            // Another letter in a text, or another digit, is the encoder's too.
            #expect(refused > bytes.count * 20 && refused < bytes.count * 29, "\(refused) of \(bytes.count * 31)")
        }
    }

    private enum Taken { case no, whole, asAnother }

    /// Whether what's taken of `bytes` is there again once it's been written in the other form and back.
    private func taken(_ bytes: [UInt8], _ form: EncodedJSON.Form) -> Taken {
        switch form {
        case .compact:
            guard let laidOut = EncodedJSON.laidOut(Data(bytes), depth: 1) else { return .no }
            return laidOut.withUnsafeBufferPointer { EncodedJSON.compact($0, at: 0, depth: 1)?.payload == Data(bytes) } ? .whole : .asAnother
        case .laidOut:
            guard let (payload, end) = bytes.withUnsafeBufferPointer({ EncodedJSON.compact($0, at: 0, depth: 1) }) else { return .no }
            return EncodedJSON.laidOut(payload, depth: 1) == Array(bytes[..<end]) ? .whole : .asAnother
        }
    }

    /// As deep as no record is, and as deep as would use up the stack.
    @Test func nestingIsOnlyFollowedSoFar() throws {
        func nested(_ levels: Int) -> BackupRecord {
            Self.record(String(repeating: "[", count: levels) + String(repeating: "]", count: levels))
        }
        let deepest = nested(EncodedJSON.deepest)
        #expect(try BackupLayout.laidOut(deepest, isFirst: true) == layout.encoded(deepest, isFirst: true))
        let past = nested(EncodedJSON.deepest + 1)
        #expect(BackupLayout.laidOut(past, isFirst: true) == nil)
        #expect(try layout.record(past, isFirst: true) == layout.encoded(past, isFirst: true))
        #expect(BackupLayout.laidOut(nested(200_000), isFirst: true) == nil)
    }

    /// Every character there is, in a text of its own row of 64.
    @Test func everyCharacterStandsAsTheEncoderHasIt() throws {
        var laidOut = 0
        for start in stride(from: UInt32(0), to: 0x11_0000, by: 4_096) {
            var texts: [JSONValue] = []
            for row in stride(from: start, to: start + 4_096, by: 64) {
                texts.append(.string(String(String.UnicodeScalarView((row..<row + 64).compactMap(Unicode.Scalar.init)))))
            }
            let record = Self.record(try SystemJSON.encoder().encode(texts))
            let encoded = try layout.encoded(record, isFirst: true)
            if let part = BackupLayout.laidOut(record, isFirst: true) {
                laidOut += 1
                #expect(part == encoded, "from \(start)")
            }
        }
        #expect(laidOut == 271, "all but the first, where the control characters are")
    }

    @Test func payloadsOfEveryKindComeOutAsTheEncoders() throws {
        var numbers = SeededNumbers(1)
        var laidOut = 0
        for run in 0..<5_000 {
            let record = Self.record(try SystemJSON.encoder().encode(JSONValue.object(4, using: &numbers)))
            guard let part = BackupLayout.laidOut(record, isFirst: false) else { continue }
            laidOut += 1
            let isTheSame = try part == layout.encoded(record, isFirst: false)
            #expect(isTheSame, "\(run): \(String(decoding: record.payload, as: UTF8.self))")
        }
        #expect(laidOut > 1_500 && laidOut < 4_500, "\(laidOut): both ways are taken")
    }

    @Test func aRecordsOwnFieldsComeOutAsTheEncoders() throws {
        var numbers = SeededNumbers(2)
        for kind in ["lift", "", "a kind/of Ours", "æ", #"a"b"#, #"a\b"#, "a\nb", "\u{7F}"] {
            for date in [
                t, Date(timeIntervalSince1970: 0), Date(timeIntervalSince1970: -1.5), Date(timeIntervalSince1970: 1_792_429_200.1239), .distantPast,
            ] {
                for schemaVersion in [0, 1, -1, 99, Int.max, .min] {
                    for deleted in [false, true] {
                        let id = Self.id(&numbers)
                        let payload = deleted ? Data() : Data(#"{"a":\#(Int.random(in: 0...9, using: &numbers))}"#.utf8)
                        let record = BackupRecord(
                            kind: kind, uuid: id, updatedAt: date, schemaVersion: schemaVersion, payload: payload, deleted: deleted)
                        let part = BackupLayout.laidOut(record, isFirst: false)
                        #expect((part != nil) == (BackupLayout.isPlain(kind)))
                        #expect(
                            try layout.record(record, isFirst: false) == layout.encoded(record, isFirst: false), "\(kind) \(date) \(schemaVersion)")
                    }
                }
            }
        }
    }

    /// The whole file in one piece, as the iPhone makes it.
    @Test func aFileInOnePieceIsTheEncoders() throws {
        let records = [#"{"a":1}"#, #"{"b":1,"a":2}"#, "not json"].map { Self.record($0) }
        let gone = BackupRecord(kind: "lift", uuid: UUID(), updatedAt: t, schemaVersion: 1, payload: Data(), deleted: true)
        let shared = ["core/other.json": Data(#"{"records":[],"writtenAt":1}"#.utf8), "core/odd.json": Data("odd".utf8)]
        for records in [[], [gone], records, records + [gone]] {
            for shared in [[:], shared] {
                for version in [1, 2] {
                    let file = BackupFile(formatVersion: version, app: .macroTrack, created: t, records: records, shared: shared)
                    #expect(try file.encoded() == SystemJSON.encoder(pretty: true).encode(file), "\(records.count) records, \(shared.count) files")
                }
            }
        }
    }

    private static func id(_ numbers: inout SeededNumbers) -> UUID {
        UUID(uuid: withUnsafeBytes(of: (numbers.next(), numbers.next())) { $0.load(as: uuid_t.self) })
    }

    /// Ids sort by their bytes, which has to be the order of their strings: a backup made before is in that one.
    @Test func idsSortAsTheirStringsDo() {
        var numbers = SeededNumbers(3)
        let ids = (0..<2_000).map { _ in Self.id(&numbers) }
        #expect(ids.sorted { $0.comes(before: $1) } == ids.sorted { $0.uuidString < $1.uuidString })
        #expect(ids.allSatisfy { !$0.comes(before: $0) })
    }
}
