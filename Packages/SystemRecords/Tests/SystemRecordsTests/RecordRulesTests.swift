import Foundation
import SystemRecords
import Testing

@Suite("RecordRules")
struct RecordRulesTests {
    @Test func newestPicksByMillisecondThenDeletionThenSchemaThenBytes() {
        // Older to the millisecond loses.
        let older = version(at: ms(t, -1), payload: "{\"z\":1}")
        let newer = version(at: t, payload: "{\"a\":1}")
        #expect(RecordRules.newest([newer, older]) == newer)
        #expect(RecordRules.newest([older, newer]) == newer)
        // In the same millisecond a deletion beats a live copy.
        let live = version(at: t)
        let gone = version(at: t, deleted: true)
        #expect(RecordRules.newest([gone, live]) == gone)
        #expect(RecordRules.newest([live, gone]) == gone)
        // Then the higher schema version.
        let v1 = version(at: t, schema: 1, payload: "{\"z\":1}")
        let v2 = version(at: t, schema: 2, payload: "{\"a\":1}")
        #expect(RecordRules.newest([v2, v1]) == v2)
        #expect(RecordRules.newest([v1, v2]) == v2)
        // Then the greater payload bytes.
        let low = version(at: t, payload: "{\"a\":1}")
        let high = version(at: t, payload: "{\"b\":1}")
        #expect(RecordRules.newest([high, low]) == high)
        #expect(RecordRules.newest([low, high]) == high)
        #expect(RecordRules.newest([RecordVersion]()) == nil)
    }

    /// Records saved in the same millisecond are listed by their ids' text, as every version of the app
    /// has listed them, though it's the bytes that are compared.
    @Test func recordsOfOneMomentAreListedByTheTextOfTheirIDs() {
        var state: UInt64 = 11
        let ids = (0..<200).map { _ -> UUID in
            var bytes: [UInt8] = []
            for _ in 0..<16 {
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                bytes.append(UInt8(truncatingIfNeeded: state >> 56))
            }
            return bytes.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
        }
        let orders = ids.map { RecordOrder(RecordVersion(kind: "x", uuid: $0, updatedAt: t, schemaVersion: 1, payload: Data(), deleted: false)) }
        #expect(orders.sorted { $0.comesBefore($1) }.map(\.uuid.uuidString) == ids.map(\.uuidString).sorted(by: >))
        #expect(!orders[0].comesBefore(orders[0]))
    }

    /// Each tiebreak outranks the ones after it: a swap of any two in `precedes` fails one of these.
    @Test func eachTiebreakOutranksTheNext() {
        // The millisecond outranks deletion: an old tombstone loses to a newer live copy.
        let oldGone = version(at: ms(t, -1), deleted: true)
        let newLive = version(at: t)
        #expect(RecordRules.newest([oldGone, newLive]) == newLive)
        #expect(RecordRules.newest([newLive, oldGone]) == newLive)
        // ...and a newer tombstone beats an older live copy.
        let newGone = version(at: t, deleted: true)
        let oldLive = version(at: ms(t, -1))
        #expect(RecordRules.newest([oldLive, newGone]) == newGone)
        // The millisecond outranks the schema: an older v3 loses to a newer v1.
        let oldV3 = version(at: ms(t, -1), schema: 3)
        let newV1 = version(at: t, schema: 1)
        #expect(RecordRules.newest([oldV3, newV1]) == newV1)
        #expect(RecordRules.newest([newV1, oldV3]) == newV1)
        // Deletion outranks the schema: a deleted v1 beats a live v2 in the same millisecond.
        let deletedV1 = version(at: t, deleted: true, schema: 1)
        let liveV2 = version(at: t, schema: 2)
        #expect(RecordRules.newest([liveV2, deletedV1]) == deletedV1)
        #expect(RecordRules.newest([deletedV1, liveV2]) == deletedV1)
        // The schema outranks the bytes: a higher schema with lesser bytes wins.
        let lowBytesV2 = version(at: t, schema: 2, payload: "{\"a\":1}")
        let highBytesV1 = version(at: t, schema: 1, payload: "{\"z\":1}")
        #expect(RecordRules.newest([highBytesV1, lowBytesV2]) == lowBytesV2)
    }

    @Test func anOlderSaveIsIgnored() {
        let stored = version(at: t)
        let incoming = version(at: ms(t, -1))
        #expect(RecordRules.save(incoming, over: stored, knownSchema: 1) == .olderThanStored)
        #expect(RecordRules.save(version(at: t), over: stored, knownSchema: 1) == .write)
        #expect(RecordRules.save(incoming, over: nil, knownSchema: 1) == .write)
    }

    @Test func aSaveInADeletionsMillisecondWins() {
        let tombstone = version(at: t, deleted: true)
        #expect(RecordRules.save(version(at: t), over: tombstone, knownSchema: 1) == .write)
    }

    @Test func aNewerSchemaIsNotOverwritten() {
        let incoming = version(at: ms(t, -1), schema: 2)
        #expect(RecordRules.save(incoming, over: version(at: t, schema: 3), knownSchema: 2) == .olderThanStored)
        let later = version(at: t, schema: 2)
        #expect(RecordRules.save(later, over: version(at: ms(t, -1), schema: 3), knownSchema: 2) == .newerSchemaStored)
        #expect(RecordRules.save(later, over: version(at: ms(t, -1), deleted: true, schema: 3), knownSchema: 2) == .write)
    }

    @Test func aDeletionStampsPastTheLastEdit() {
        #expect(RecordRules.deletionStamp(now: t, after: version(at: ms(t, 5))) == ms(t, 6))
        #expect(RecordRules.deletionStamp(now: ms(t, 10), after: version(at: t)) == ms(t, 10))
    }

    @Test func aChangeStampsPastTheCopyItWasMadeFrom() {
        #expect(RecordRules.changeStamp(now: t, after: ms(t, 60_000)) == ms(t, 60_001), "a clock set back since")
        #expect(RecordRules.changeStamp(now: t, after: t) == ms(t, 1), "in the copy's own millisecond")
        #expect(RecordRules.changeStamp(now: ms(t, 10), after: t) == ms(t, 10))
        #expect(RecordRules.changeStamp(now: t, after: nil) == t, "a new record")
    }

    @Test func deletingNothingDoesNothing() {
        #expect(!RecordRules.needsTombstone([]))
        #expect(!RecordRules.needsTombstone([version(at: t, deleted: true)]))
        #expect(RecordRules.needsTombstone([version(at: t)]))
        #expect(RecordRules.needsTombstone([version(at: t, deleted: true), version(at: t)]))
    }

    /// `version(deleted:)` empties a deletion's payload, as a store does, so this one is made by hand: a tombstone from
    /// a copy that kept what it deleted. Deleting again clears it.
    @Test func aTombstoneStillHoldingItsPayloadNeedsWriting() {
        var holding = version(at: t, deleted: true)
        holding.payload = Data("{}".utf8)
        #expect(RecordRules.needsTombstone([holding]))
        #expect(RecordRules.needsTombstone([version(at: t, deleted: true), holding]))
    }

    @Test func anImportReplacesOnlyOlder() {
        let stored = version(at: t)
        #expect(!RecordRules.importReplaces(stored, over: stored))
        #expect(!RecordRules.importReplaces(version(at: ms(t, -1)), over: stored))
        #expect(RecordRules.importReplaces(version(at: ms(t, 1)), over: stored))
        #expect(RecordRules.importReplaces(stored, over: nil))
        // A newer live copy restores over an older deletion, and an older one doesn't.
        #expect(RecordRules.importReplaces(version(at: ms(t, 1)), over: version(at: t, deleted: true)))
        #expect(!RecordRules.importReplaces(version(at: ms(t, -1)), over: version(at: t, deleted: true)))
    }

    @Test func backupOrderSortsByKindThenTimeThenID() {
        let a = UUID(uuidString: "00000000-0000-0000-0000-00000000000A")!
        let b = UUID(uuidString: "00000000-0000-0000-0000-00000000000B")!
        let ordered = [
            version(at: ms(t, 9), kind: "a", uuid: b),
            version(at: t, kind: "b", uuid: a),
            version(at: ms(t, 1), kind: "b", uuid: a),
            version(at: ms(t, 1), kind: "b", uuid: b),
        ]
        #expect(ordered.reversed().sorted(by: RecordRules.backupOrder) == ordered)
    }

    @Test func aBackupsOrderIsTimeBeforeId() {
        let small = UUID(uuidString: "00000000-0000-0000-0000-00000000000A")!
        let big = UUID(uuidString: "00000000-0000-0000-0000-00000000000B")!
        let (earlier, later) = (version(at: t, uuid: big), version(at: ms(t, 1), uuid: small))
        #expect([later, earlier].sorted(by: RecordRules.backupOrder) == [earlier, later])
    }
}
