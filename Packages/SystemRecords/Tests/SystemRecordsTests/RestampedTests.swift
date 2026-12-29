import Foundation
import SystemCore
import Testing

@testable import SystemRecords

/// `restamped` from a payload's bytes beside the way through the encoder, on the Mac and on a phone. A record is deleted once this says it
/// can be put back, so bytes for one the other way refuses would lose it.
@Suite("A record's new stamp")
struct RestampedTests {
    private static let stamp: Int64 = 1_792_429_200_123

    private func row(_ payload: Data) -> RecordVersion {
        RecordVersion(kind: "lift", uuid: UUID(), updatedAt: t, schemaVersion: 2, payload: payload, deleted: false)
    }

    /// Whether it's done from its bytes, which has to come to what the encoder makes of it.
    private func isQuick(_ payload: Data, _ stamp: Int64 = stamp) -> Bool {
        guard let quick = EncodedJSON.restamped(payload, stamp) else { return false }
        let slow = try? row(payload).restampedByTheEncoder(stamp)
        #expect(quick == slow, "\(String(decoding: payload, as: UTF8.self))")
        return true
    }

    @Test(arguments: [
        #"{"updatedAt":1}"#, #"{"a":[1,{"updatedAt":2}],"b":{"updatedAt":3},"updatedAt":4,"z":"\"updatedAt\":5"}"#, #"{"updatedAt":-5,"z":[]}"#,
        #"{"UpdatedAt":1,"updatedA":2,"updatedAt":3,"updatedAt2":4}"#, #"{"a":"På hytta ⛺️\n","updatedAt":0.5}"#, #"{"updatedAt":null}"#,
        #"{"updatedAt":"x"}"#, #"{"updatedAt":[1,2],"z":1}"#, #"{"a":{},"updatedAt":{"updatedAt":1}}"#, #"{"updatedAt":false}"#,
    ]) func aRecordOfOursIsRestampedFromItsBytes(payload: String) throws {
        #expect(isQuick(Data(payload.utf8)))
        // Wherever it lies in memory, and with every stamp there can be.
        #expect(isQuick((Data([1, 2, 3]) + Data(payload.utf8)).dropFirst(3)))
        for time in [0, -1.5, 1_792_429_200.1239, 1e15, -1e15, 1e300, -1e300, .infinity, -.infinity].map(Date.init(timeIntervalSince1970:)) {
            #expect(isQuick(Data(payload.utf8), time.wholeMilliseconds))
            let back = try row(Data(payload.utf8)).restamped(time)
            #expect(back.updatedAt == time.roundedToMilliseconds.asStamp && back.schemaVersion == 2 && !back.deleted)
            #expect(try back.payload == row(Data(payload.utf8)).restampedByTheEncoder(time.wholeMilliseconds))
        }
    }

    /// Without a stamp of its own it's given one where the encoder has it, and one in another form comes out in ours.
    @Test(arguments: [
        ("{}", #"{"updatedAt":7}"#), (#"{"a":1,"z":{"updatedAt":2}}"#, #"{"a":1,"updatedAt":7,"z":{"updatedAt":2}}"#),
        (#"{"UpdatedAt":1}"#, #"{"UpdatedAt":1,"updatedAt":7}"#),
        (#"{"updatedAt":1,"a":2}"#, #"{"a":2,"updatedAt":7}"#), (#"{ "updatedAt" : 1 }"#, #"{"updatedAt":7}"#),
        (#"{"a":1.0,"updatedAt":1}"#, #"{"a":1,"updatedAt":7}"#), (#"{"updated\u0041t":1}"#, #"{"updatedAt":7}"#),
        (#"{"a":"\/","updatedAt":1}"#, #"{"a":"/","updatedAt":7}"#), (#"{"a":1e2,"updatedAt":1}"#, #"{"a":100,"updatedAt":7}"#),
        (#"{"updatedAt":1,}"#, #"{"updatedAt":7}"#),
    ]) func theOthersGoThroughTheEncoder(payload: String, restamped: String) throws {
        #expect(!isQuick(Data(payload.utf8)))
        #expect(try row(Data(payload.utf8)).restamped(Date(wholeMilliseconds: 7)).payload == Data(restamped.utf8))
    }

    /// Nothing comes back for what's no record, so nothing deletes it.
    @Test(arguments: [
        "", "[]", #"[{"updatedAt":1}]"#, #""updatedAt""#, "1", "null", "{", #"{"updatedAt":1"#, #"{"updatedAt":}"#,
        #"{"updatedAt":1}}"#, #"{"updatedAt":1}{}"#, #"{"updatedAt":1}x"#, #"{"updatedAt":01}"#, #"{"a":nul,"updatedAt":1}"#,
        #"{"a":"\x","updatedAt":1}"#, "{\"a\":\"\n\",\"updatedAt\":1}", "not json",
    ]) func whatIsNoRecordIsRefused(payload: String) {
        #expect(throws: (any Error).self) { try row(Data(payload.utf8)).restamped(t) }
    }

    @Test(arguments: [[0xFF], [0xC3], [0xC0, 0xAF], [0xED, 0xA0, 0x80]] as [[UInt8]])
    func bytesThatArentTextAreRefused(bytes: [UInt8]) {
        #expect(throws: (any Error).self) { try row(Data(#"{"a":""#.utf8) + bytes + Data(#"","updatedAt":1}"#.utf8)).restamped(t) }
    }

    /// One nested deeper than a value is followed can't be put back, so it isn't deleted either.
    @Test func howeverDeepItIs() {
        for (levels, isTaken) in [(30, true), (33, true), (98, true), (99, true), (100, false), (150, false), (400, false)] {
            let nested = String(repeating: "[", count: levels) + "1" + String(repeating: "]", count: levels)
            let row = row(Data(#"{"a":\#(nested),"updatedAt":1}"#.utf8))
            #expect(((try? row.restamped(t)) != nil) == isTaken, "\(levels)")
        }
    }

    @Test func payloadsOfEveryKindComeOutAsTheEncoders() throws {
        var numbers = SeededNumbers(6)
        var quick = 0
        for _ in 0..<5_000 {
            guard case .object(var fields) = JSONValue.object(4, using: &numbers) else { continue }
            fields["updatedAt"] = .any(1, using: &numbers)
            if isQuick(try SystemJSON.encoder().encode(JSONValue.object(fields))) { quick += 1 }
        }
        #expect(quick > 1_500 && quick < 4_500, "\(quick): both ways are taken")
    }

    @Test func aDamagedRecordIsRestampedAsTheEncoderDoesIt() async {
        let payload = #"{"a":[1,-0.5,[],{}],"b":{"n":null,"s":"på \"x\"\\\n","t":true},"updatedAt":123456789012,"z":{"updatedAt":[0.25,"1"]}}"#
        var damage = Damage(payload, seed: 7)
        var quick = 0
        for run in 0..<Damage.runs {
            if run % 100 == 0 { await Task.yield() }
            if isQuick(Data(damage.done(run))) { quick += 1 }
        }
        #expect(quick > Damage.runs / 20, "\(quick) of them were taken")
    }
}
