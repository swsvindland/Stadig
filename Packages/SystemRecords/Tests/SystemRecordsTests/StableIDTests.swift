import Foundation
import SystemCore
import Testing

@testable import SystemRecords

/// Ids made from text, and the digest behind them: run on Android too, where there's no CryptoKit to hold
/// them to. On Apple `SharedStatsTests` (SystemStore) does that.
@Suite("Stable ids")
struct StableIDTests {
    private func hex(_ message: [UInt8]) -> String {
        SHA256.digest(message).map { byte in (byte < 16 ? "0" : "") + String(byte, radix: 16) }.joined()
    }

    /// FIPS 180-4's own examples, and the empty message.
    @Test(arguments: [
        ("", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
        ("abc", "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),
        ("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq", "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"),
    ])
    func theDigestMatchesThePublishedVectors(_ message: String, _ digest: String) {
        #expect(hex(Array(message.utf8)) == digest)
    }

    /// The bytes 0, 1, 2 … 250, 0 …, that many of them. A block is 64 bytes and what follows a message takes
    /// at least 9: 55 bytes fit one block, 56 need two. The digests are `shasum -a 256`'s.
    @Test(arguments: [
        (55, "463eb28e72f82e0a96c0a4cc53690c571281131f672aa229e0d45ae59b598b59"),
        (56, "da2ae4d6b36748f2a318f23e7ab1dfdf45acdc9d049bd80e59de82a60895f562"),
        (63, "29af2686fd53374a36b0846694cc342177e428d1647515f078784d69cdb9e488"),
        (64, "fdeab9acf3710362bd2658cdc9a29e8f9c757fcf9811603a8c447cd1d9151108"),
        (65, "4bfd2c8b6f1eec7a2afeb48b934ee4b2694182027e6d0fc075074f2fabb31781"),
        (1000, "4e4c294b331f7a2099a379bec34b9f9fc03dc46ab465d998f4d683da53487e6d"),
    ])
    func lengthsAroundABlockDigestRight(_ length: Int, _ digest: String) {
        #expect(hex((0..<length).map { UInt8($0 % 251) }) == digest)
    }

    /// The ids iOS gives these days, made with CryptoKit before the digest was the app's own: a platform that
    /// gave a day another id would never meet its record.
    @Test(arguments: [
        ("1999-12-31", "BAA7C4B0-385A-55E8-9DB5-D4C8F75F27F7"), ("2026-01-01", "B9336D3F-7E15-5CC8-9878-6949BBD3732B"),
        ("2026-11-02", "6E424256-51D8-5A65-AB00-2E2C267777CB"), ("2026-12-16", "43E3D154-A1B4-5AE0-A6E9-B042B86AA820"),
        ("2028-02-29", "488F70FC-A31A-5060-9BE8-042D1F1458F4"),
    ])
    func aDaysIdIsPinned(_ iso: String, _ id: String) throws {
        #expect(StableID.uuid("score-day:\(iso)").uuidString == id)
        #expect(ScoreDayRecord.id(for: try #require(Day(iso: iso))).uuidString == id)
    }
}
