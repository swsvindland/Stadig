import Foundation
import NutritionEngine
import SQLiteStore
import SystemCore
import SystemRecords
import Testing

extension MacroCoreSuites {
    /// Marking a day over the store it's kept in, which ignores a save that's older than what it holds: `DayStateEdit.change`'s mark
    /// has to survive that whatever the clocks say.
    @Suite("Marking a day in the store")
    struct MacroDayStateTests {
        let today = Day(year: 2026, month: 12, day: 16)
        var yesterday: Day { today.adding(days: -1) }
        /// One moment for every write in a test, as a call from Kotlin has.
        let now = Date(timeIntervalSince1970: 1_797_400_000)

        /// The two ways to write a change: the mark saved and the day's other records deleted, or all of them deleted before it.
        enum Order: CaseIterable { case saveFirst, deleteFirst }

        func mark(_ state: DayState, _ order: Order, in store: RecordDatabase) throws {
            let change = try #require(DayStateEdit.change(to: state, on: yesterday, today: today, now: now, stored: store.all(DayStatus.self)))
            let save = try #require(change.save)
            if order == .deleteFirst { try store.delete(DayStatus.self, ids: change.delete, now: now) }
            #expect(try store.save([save])[save.id] == .written, "not dropped as older than what's stored")
            if order == .saveFirst { try store.delete(DayStatus.self, ids: change.delete.filter { $0 != save.id }, now: now) }
        }

        func states(_ store: RecordDatabase) throws -> [DayState] { try store.all(DayStatus.self).map(\.state) }

        @Test(arguments: Order.allCases) func aStampAheadOfTheClockIsBeaten(order: Order) throws {
            let store = try RecordDatabase.inMemory()
            let stored = DayStatus(day: yesterday, state: .partial, updatedAt: now.addingTimeInterval(3_600))
            try store.save([stored])
            try mark(.complete, order, in: store)
            #expect(try states(store) == [.complete])
            #expect(try store.all(DayStatus.self).map(\.id) == [stored.id])
        }

        @Test(arguments: Order.allCases) func twoMarksInOneMomentBothCount(order: Order) throws {
            let store = try RecordDatabase.inMemory()
            for state in [DayState.partial, .complete, .partial] {
                try mark(state, order, in: store)
                #expect(try states(store) == [state])
            }
        }

        @Test(arguments: Order.allCases) func twoRecordsForTheDayBecomeOne(order: Order) throws {
            let store = try RecordDatabase.inMemory()
            let stored = [-60.0, 3_600].map { DayStatus(day: yesterday, state: .partial, updatedAt: now.addingTimeInterval($0)) }
            let other = DayStatus(day: today, state: .partial, updatedAt: now)
            try store.save(stored + [other])
            let first = try #require(store.all(DayStatus.self).first { $0.day == yesterday })
            try mark(.complete, order, in: store)
            let left = try store.all(DayStatus.self)
            #expect(left.filter { $0.day == yesterday }.map(\.id) == [first.id] && left.count == 2)
            #expect(left.first { $0.day == yesterday }?.state == .complete)
            #expect(left.first { $0.day == today }?.state == .partial)
        }

        @Test func takingAMarkBackLeavesNothing() throws {
            let store = try RecordDatabase.inMemory()
            try store.save([-60.0, 3_600].map { DayStatus(day: yesterday, state: .partial, updatedAt: now.addingTimeInterval($0)) })
            let change = try #require(DayStateEdit.change(to: nil, on: yesterday, today: today, now: now, stored: store.all(DayStatus.self)))
            #expect(change.save == nil)
            try store.delete(DayStatus.self, ids: change.delete, now: now)
            #expect(try states(store).isEmpty)
        }
    }
}
