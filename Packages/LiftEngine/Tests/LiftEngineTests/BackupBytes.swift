import Foundation
import Testing

@testable import SystemRecords

/// Records laid out from their bytes for a backup, beside the encoder's own layout of them, and read from their bytes again, beside the
/// decoder. The same in LiftEngine's tests and MealPlanner's, which know every kind of record there is between them; SystemRecords' go
/// through what no app writes.
enum BackupBytes {
    /// How many of `records` were laid out from their bytes. The others are left to the encoder, which is right too, and slow.
    static func laidOut(_ records: [BackupRecord]) throws -> Int {
        let layout = try BackupLayout(BackupFile(app: .macroTrack, created: Date(wholeMilliseconds: 0), records: []))
        var count = 0
        for record in records {
            guard let part = BackupLayout.laidOut(record, isFirst: false) else { continue }
            count += 1
            let isTheEncoders = try part == layout.encoded(record, isFirst: false)
            #expect(isTheEncoders, "\(record.kind) \(record.uuid): \(String(decoding: record.payload, as: UTF8.self))")
        }
        return count
    }

    /// A backup's file read from its bytes, which has to be what the decoder reads. False when it was left to the decoder.
    static func isRead(_ data: Data) throws -> Bool {
        guard let read = BackupReader.read(data) else { return false }
        let decoded = try BackupFile(decoding: data)
        #expect(read.app == decoded.app && read.created == decoded.created && read.shared == decoded.shared)
        try #require(read.records.count == decoded.records.count)
        for (a, b) in zip(read.records, decoded.records) { #expect(RecordVersion(a) == RecordVersion(b), "\(b.kind) \(b.uuid)") }
        return true
    }

    /// How many of `records` are given a new stamp from their bytes, each as the encoder does it. None that it refuses may be: a record is
    /// deleted once it's known that it can be put back.
    static func restamped(_ records: [BackupRecord]) -> Int {
        let stamp: Int64 = 1_792_429_200_123
        return records.reduce(0) { count, record in
            guard let quick = EncodedJSON.restamped(record.payload, stamp) else { return count }
            #expect(quick == (try? RecordVersion(record).restampedByTheEncoder(stamp)), "\(record.kind) \(record.uuid)")
            return count + 1
        }
    }

    /// Each record `times` over with other things in it: numbers and texts changed, lists emptied and fields left out here and there.
    static func madeUp(from records: [BackupRecord], times: Int) throws -> [BackupRecord] {
        var numbers = Numbers()
        return try records.filter { !$0.payload.isEmpty }.flatMap { record in
            let value = try JSONDecoder().decode(JSONValue.self, from: record.payload)
            return try (0..<times).map { _ in
                var made = record
                made.payload = try SystemJSON.encoder().encode(changed(value, using: &numbers))
                return made
            }
        }
    }

    private static func changed(_ value: JSONValue, using numbers: inout Numbers) -> JSONValue {
        switch value {
        case .object(let fields):
            var made: [String: JSONValue] = [:]
            for (name, field) in fields.sorted(by: { $0.key < $1.key }) where numbers.next() % 12 > 0 { made[name] = changed(field, using: &numbers) }
            return .object(made)
        case .array(let values): return .array(numbers.next() % 6 == 0 ? [] : values.map { changed($0, using: &numbers) })
        case .string(let text):
            let others = ["", "a \"b\" \\ c/d", "Bjørn 💪", "line\nline\r\n\ttab", "\u{0}", "{\"a\" : [\n\n]}"]
            return .string(numbers.next() % 3 == 0 ? others[Int(numbers.next() % 6)] : text)
        case .int, .double:
            let number = Double(numbers.next() % 2_000_001) - 1_000_000
            switch numbers.next() % 100 {
            case 0: return .int(Int64(bitPattern: numbers.next()))
            case 1: return .double(number * 1e-12)
            case 2: return .double(number * 1e15)
            case 3..<20: return .int(Int64(number))
            case 20..<40: return .double(number / 1_000)
            case 40..<60: return .double(number / 7)
            default: return value
            }
        case .bool, .null: return value
        }
    }

    /// SplitMix64: the same every time.
    private struct Numbers {
        var state: UInt64 = 20_261_229

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var word = state
            word = (word ^ (word >> 30)) &* 0xBF58_476D_1CE4_E5B9
            word = (word ^ (word >> 27)) &* 0x94D0_49BB_1331_11EB
            return word ^ (word >> 31)
        }
    }
}
