import Foundation
import Testing

@testable import SystemStore

/// Finding a record's rows by where they are, not by searching the table. `tableSearches` counts the
/// searches; the rows themselves say whether the right ones were written.
@MainActor
struct RowLookupTests {
    private func rows(of id: UUID, in store: RecordStore) -> [RecordRow] {
        store.rows(kind: Lift.kind).filter { $0.uuid == id }
    }

    /// Two stores over one file, the first with `count` lifts it has read.
    private func stores(lifts count: Int) -> (here: RecordStore, elsewhere: RecordStore, lifts: [Lift]) {
        let directory = temporaryDirectory()
        let name = "lookup-\(UUID().uuidString)"
        let here = RecordStore(name: name, cloudKitContainer: nil, inMemory: false, directory: directory)
        let lifts = (0..<count).map { Lift(name: "Lift \($0)", updatedAt: t0 + Double($0)) }
        here.save(lifts)
        _ = here.all(Lift.self)
        return (here, RecordStore(name: name, cloudKitContainer: nil, inMemory: false, directory: directory), lifts)
    }

    private func edited(_ lift: Lift, at offset: Double = 1000) -> Lift {
        var lift = lift
        lift.name += " edited"
        lift.updatedAt = t0 + offset
        return lift
    }

    private func insertCopy(of lift: Lift, at updatedAt: Date, in store: RecordStore) throws {
        var copy = lift
        copy.name = "Another device's copy"
        copy.updatedAt = updatedAt
        store.insertRawRow(kind: Lift.kind, uuid: lift.id, updatedAt: updatedAt, schemaVersion: 2, payload: try payload(copy))
    }

    @Test func recordsAlreadyReadAreChangedWithoutSearchingTheTable() {
        let store = memoryStore()
        let lifts = (0..<50).map { Lift(name: "Lift \($0)", updatedAt: t0 + Double($0)) }
        store.save(lifts)
        _ = store.all(Lift.self)
        let before = store.tableSearches

        store.save(edited(lifts[3]))
        store.save(edited(lifts[3], at: 1001))
        store.delete(Lift.self, id: lifts[4].id)
        store.delete(Lift.self, ids: lifts[10..<20].map(\.id))
        #expect(store.get(Lift.self, id: lifts[5].id) == lifts[5])
        #expect(store.get(Lift.self, id: lifts[4].id) == nil)

        #expect(store.tableSearches == before)
        #expect(store.rows(kind: Lift.kind).count == 50, "every change went into the record's own row")
        #expect(store.all(Lift.self).count == 39)
        #expect(store.all(Lift.self) == store.uncachedAll(Lift.self))
    }

    @Test func aDeletedRecordSavedAgainGoesBackIntoItsRow() throws {
        let store = memoryStore()
        let lift = Lift(name: "Bench", updatedAt: t0)
        store.save(lift)
        store.delete(Lift.self, id: lift.id)
        // Read with the deletion already made, so only its row says it was ever there.
        #expect(store.all(Lift.self).isEmpty)
        let before = store.tableSearches

        var again = lift
        again.updatedAt = try #require(rows(of: lift.id, in: store).first).updatedAt + 1
        store.save(again)

        #expect(store.tableSearches == before)
        #expect(store.all(Lift.self) == [again])
        #expect(rows(of: lift.id, in: store).count == 1)
    }

    @Test func aRecordJustAddedIsFoundByItsRow() {
        let store = memoryStore()
        #expect(store.all(Lift.self).isEmpty)
        let inserted = Lift(name: "Inserted", updatedAt: t0)
        let saved = Lift(name: "Saved", updatedAt: t0 + 1)
        store.insert([inserted])
        store.save(saved)
        let before = store.tableSearches

        store.save(edited(inserted))
        store.save(edited(saved, at: 1001))

        #expect(store.tableSearches == before)
        #expect(store.rows(kind: Lift.kind).count == 2)
        #expect(store.all(Lift.self).map(\.name) == ["Saved edited", "Inserted edited"])
    }

    @Test func everyCopyOfARecordIsWritten() throws {
        let store = memoryStore()
        let lift = Lift(name: "Bench", updatedAt: t0)
        store.save(lift)
        try insertCopy(of: lift, at: t0 - 60, in: store)
        #expect(store.all(Lift.self) == [lift])
        let before = store.tableSearches

        store.save(edited(lift))
        #expect(rows(of: lift.id, in: store).map(\.updatedAt) == [t0 + 1000, t0 + 1000])
        store.delete(Lift.self, id: lift.id)
        #expect(rows(of: lift.id, in: store).map(\.deleted) == [true, true])

        #expect(store.tableSearches == before)
    }

    @Test func aKindNotReadYetIsSearched() {
        let store = memoryStore()
        let lift = Lift(name: "Bench", updatedAt: t0)
        store.save(lift)
        let before = store.tableSearches

        store.save(edited(lift))

        #expect(store.tableSearches == before + 1)
        #expect(rows(of: lift.id, in: store).count == 1)
        #expect(store.all(Lift.self) == [edited(lift)])
    }

    @Test func aSaveThatFailsLeavesNoRowBehindToFind() {
        let store = memoryStore()
        #expect(store.all(Lift.self).isEmpty)
        let lift = Lift(name: "Bench", updatedAt: t0)
        store.nextSaveFailure = CocoaError(.fileWriteOutOfSpace)
        store.save(lift)
        #expect(store.all(Lift.self).isEmpty)

        store.save(lift)
        store.save(edited(lift))

        #expect(store.all(Lift.self) == [edited(lift)])
        #expect(rows(of: lift.id, in: store).count == 1)
    }

    @Test func aCopyAnotherDeviceDeliveredIsWrittenToo() async throws {
        let (here, elsewhere, lifts) = stores(lifts: 10)
        try insertCopy(of: lifts[3], at: t0 - 60, in: elsewhere)
        let calls = Counter()
        let token = here.observeChanges { calls.value += 1 }
        here.storeChangedRemotely(at: here.storeFileURL)
        for _ in 0..<100 where calls.value == 0 { try await Task.sleep(for: .milliseconds(20)) }
        try #require(calls.value == 1)
        let before = here.tableSearches

        here.save(edited(lifts[3]))

        #expect(here.tableSearches == before, "reading the remote change said where both rows are")
        #expect(rows(of: lifts[3].id, in: here).map(\.updatedAt) == [t0 + 1000, t0 + 1000])
        withExtendedLifetime(token) {}
    }

    @Test func aRemoteChangeNobodyHasMentionedIsLookedFor() throws {
        // Another device's copy, its clock a day ahead, is in the store, and the notification that says
        // so hasn't come: a deletion that missed it would bring the lift back.
        let (here, elsewhere, lifts) = stores(lifts: 10)
        let ahead = Date().addingTimeInterval(86_400).roundedToMilliseconds
        try insertCopy(of: lifts[3], at: ahead, in: elsewhere)

        here.delete(Lift.self, id: lifts[3].id)

        #expect(rows(of: lifts[3].id, in: here).map(\.deleted) == [true, true])
        #expect(!here.uncachedAll(Lift.self).contains { $0.id == lifts[3].id })
    }

    @Test func itsOwnSaveIsNotSomeoneElsesChange() {
        // On disk, where the history holds this store's saves too, and an edit often follows another.
        let (here, _, lifts) = stores(lifts: 10)
        let before = here.tableSearches
        here.save(edited(lifts[3]))
        here.delete(Lift.self, id: lifts[3].id)

        #expect(here.tableSearches == before)
        #expect(here.all(Lift.self).count == 9)
    }

    @Test func aRowReplacedElsewhereIsSearchedFor() {
        // Erased and written again by another process, before this store hears of either: the record
        // is there, in a row this one has never seen.
        let (here, elsewhere, lifts) = stores(lifts: 10)
        elsewhere.eraseAll()
        elsewhere.save(lifts[3])

        here.save(edited(lifts[3]))

        #expect(here.uncachedAll(Lift.self) == [edited(lifts[3])])
        #expect(rows(of: lifts[3].id, in: here).count == 1)
    }
}
