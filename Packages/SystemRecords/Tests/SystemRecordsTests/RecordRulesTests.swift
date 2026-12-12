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

    @Test func deletingNothingDoesNothing() {
        #expect(!RecordRules.needsTombstone([]))
        #expect(!RecordRules.needsTombstone([version(at: t, deleted: true)]))
        #expect(RecordRules.needsTombstone([version(at: t)]))
        #expect(RecordRules.needsTombstone([version(at: t, deleted: true), version(at: t)]))
    }

    @Test func anImportReplacesOnlyOlder() {
        let stored = version(at: t)
        #expect(!RecordRules.importReplaces(stored, over: stored))
        #expect(!RecordRules.importReplaces(version(at: ms(t, -1)), over: stored))
        #expect(RecordRules.importReplaces(version(at: ms(t, 1)), over: stored))
        #expect(RecordRules.importReplaces(stored, over: nil))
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
}
