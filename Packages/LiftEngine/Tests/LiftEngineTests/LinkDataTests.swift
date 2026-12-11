import Foundation
import Testing

@testable import LiftEngine

/// What goes over the Watch link, compressed: the same expectations hold on Apple platforms (Compression)
/// and on Android (zlib through `LinkZlib`), so a message packed on one side reads on the other.
@Suite("Link data")
struct LinkDataTests {
    struct Note: Codable, Equatable {
        var id: Int
        var lines: [String]
    }

    /// Past the 1 024 bytes at which messages are compressed.
    let note = Note(id: 7, lines: (0..<40).map { "set \($0): 8 reps at \(60 + $0) kg, rest 90 s" })

    @Test("a message Apple's NSData compressed reads on every platform")
    func readsAppleBytes() throws {
        let bytes = try SavedJSON.fixture("link-note.apple-zlib.bin")
        #expect(LinkData.decode(Note.self, from: bytes, with: JSONDecoder()) == note)
    }

    @Test("a message over the threshold shrinks, and reads back")
    func roundTrip() throws {
        let json = try JSONEncoder().encode(note)
        #expect(json.count > 1024)
        let packed = LinkData.compressed(json)
        #expect(packed.count < json.count / 2)
        #expect(LinkData.decode(Note.self, from: packed, with: JSONDecoder()) == note)
    }

    @Test("plain JSON reads as it is")
    func plain() throws {
        let json = try JSONEncoder().encode(note)
        #expect(LinkData.decode(Note.self, from: json, with: JSONDecoder()) == note)
    }

    @Test("compressed bytes cut short read as nothing")
    func truncated() throws {
        let packed = LinkData.compressed(try JSONEncoder().encode(note))
        for keep in [1, packed.count / 2, packed.count - 1] {
            #expect(LinkData.decode(Note.self, from: packed.prefix(keep), with: JSONDecoder()) == nil, "\(keep) of \(packed.count) bytes")
        }
    }

    @Test("garbage and empty data read as nothing")
    func garbage() {
        let noise = Data((0..<500).map { UInt8(truncatingIfNeeded: $0 &* 73 &+ 41) })
        #expect(LinkData.decode(Note.self, from: noise, with: JSONDecoder()) == nil)
        #expect(LinkData.decode(Note.self, from: Data(), with: JSONDecoder()) == nil)
    }
}
