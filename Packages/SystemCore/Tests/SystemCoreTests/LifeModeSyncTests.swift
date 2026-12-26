import Foundation
import SystemCore
import Testing

/// What both apps do with the shared file of life modes and their own copies of them.
struct LifeModeSyncTests {
    private let start = Day(year: 2026, month: 6, day: 1)
    private let t = Date(timeIntervalSince1970: 1_780_000_000)

    private func trip(_ id: Int, days: Int = 6, at updated: Date? = nil) -> LifeModePeriod {
        LifeModePeriod(
            id: UUID(uuidString: "00000000-0000-0000-0000-00000000000\(id)") ?? UUID(), kind: .vacation, start: start, end: start.adding(days: days),
            createdBy: .liftTrack, updatedAt: updated ?? t)
    }

    /// Or both apps would write the file by turns, each with its own copy first.
    @Test func theFileWinsATie() {
        let sync = LifeModePeriod.synced(file: [trip(1, days: 6)], own: [trip(1, days: 9)])
        #expect(sync.merged == [trip(1, days: 6)])
        #expect(sync.arrived == [trip(1, days: 6)], "the store follows it")
        #expect(!sync.fileIsBehind)
    }

    @Test func whatTheStoreLacksArrived() {
        let newer = trip(2, days: 9, at: t + 60)
        let gone = trip(3).deleted(at: t + 60)
        let sync = LifeModePeriod.synced(file: [trip(1), newer, gone], own: [trip(2), trip(3)])
        #expect(sync.arrived == [trip(1), newer, gone], "a new one, a newer edit and a delete")
        #expect(sync.merged == sync.arrived && !sync.fileIsBehind)
    }

    @Test func whatTheFileLacksGoesBackToIt() {
        let sync = LifeModePeriod.synced(file: [trip(1)], own: [trip(1), trip(2)])
        #expect(sync.arrived.isEmpty)
        #expect(sync.merged == [trip(1), trip(2)] && sync.fileIsBehind)
        // An edit made here, and a file that's missing or can't be read.
        #expect(LifeModePeriod.synced(file: [trip(1)], own: [trip(1, days: 9, at: t + 60)]).fileIsBehind)
        #expect(LifeModePeriod.synced(file: [], own: [trip(1)]).fileIsBehind)
    }

    @Test func nothingToWriteWhenTheFileHasItAll() {
        let all = [trip(1), trip(2).deleted(at: t + 60)]
        let sync = LifeModePeriod.synced(file: all, own: all.reversed())
        #expect(sync.merged == all && sync.arrived.isEmpty && !sync.fileIsBehind)
        let none = LifeModePeriod.synced(file: [], own: [])
        #expect(none.merged.isEmpty && none.arrived.isEmpty && !none.fileIsBehind)
    }

    /// Written back as it came it would beat every edit and delete from then on.
    @Test func aDamagedStampIsTheOldest() {
        let damaged = trip(1, days: 30, at: Date(timeIntervalSince1970: 1e300))
        let real = trip(1)
        for (file, own) in [(damaged, real), (real, damaged)] {
            let sync = LifeModePeriod.synced(file: [file], own: [own])
            #expect(sync.merged == [real])
            #expect(sync.fileIsBehind == (file == damaged) && sync.arrived.isEmpty == (own == real))
        }
        let alone = LifeModePeriod.synced(file: [damaged], own: [])
        #expect(alone.merged == [trip(1, days: 30, at: Date(timeIntervalSince1970: 0))] && alone.arrived == alone.merged && alone.fileIsBehind)
    }

    /// One of two copies in the store, as CloudKit may bring, isn't missing for being the second.
    @Test func ofTwoCopiesInTheStoreTheFirstIsCompared() {
        #expect(LifeModePeriod.synced(file: [trip(1)], own: [trip(1), trip(1, days: 9)]).arrived.isEmpty)
        #expect(LifeModePeriod.synced(file: [trip(1)], own: [trip(1, days: 9), trip(1)]).arrived == [trip(1)])
    }
}
