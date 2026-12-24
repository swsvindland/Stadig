import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// The stamps an edit, an Undo of one and a delete taken back are saved with: the store keeps the
/// newer copy, whatever this device's clock says, and a food never forgets when it first went in.
@Suite("Entry edits")
struct EntryEditsTests {
    let monday = Day(year: 2026, month: 3, day: 2)

    @Test(arguments: TestZone.both) func anEditIsStampedPastItsCopy(in zone: TestZone) throws {
        let stored = zone.food("Oats", zone.at(monday, 8), updatedAt: zone.at(monday, 9))
        var edit = stored
        edit.nutrients.kcal = 400
        // Whatever the edit itself says: another device saved the copy since it was opened.
        edit.updatedAt = zone.at(monday, 7)
        let behind = try #require(EntryEdits.edited([edit], over: [stored], at: zone.at(monday, 8), calendar: zone.calendar).first)
        #expect(behind.nutrients.kcal == 400)
        #expect(behind.updatedAt == zone.at(monday, 9).addingTimeInterval(0.001), "a clock an hour behind the stamp")
        let later = try #require(EntryEdits.edited([edit], over: [stored], at: zone.at(monday, 10), calendar: zone.calendar).first)
        #expect(later.updatedAt == zone.at(monday, 10))
        // One the log no longer has is stamped past itself.
        let gone = try #require(EntryEdits.edited([stored], over: [], at: zone.at(monday, 8), calendar: zone.calendar).first)
        #expect(gone.updatedAt == zone.at(monday, 9).addingTimeInterval(0.001))
    }

    @Test(arguments: TestZone.both) func anEditKeepsWhenItWasFirstLogged(in zone: TestZone) throws {
        let stored = zone.food("Oats", zone.at(monday, 8), updatedAt: zone.at(monday, 9))
        var edit = stored
        edit.updatedAt = zone.at(monday, 11)
        edit.loggedAt = zone.at(monday, 11)
        let first = try #require(EntryEdits.edited([edit], over: [stored], at: zone.at(monday, 12), calendar: zone.calendar).first)
        #expect(first.firstLogged == zone.at(monday, 9))
        let second = try #require(EntryEdits.edited([first], over: [first], at: zone.at(monday, 13), calendar: zone.calendar).first)
        #expect(second.firstLogged == zone.at(monday, 9) && second.updatedAt == zone.at(monday, 13))
    }

    @Test(arguments: TestZone.both) func aFoodsDayMovesOnlyWithItsTime(in zone: TestZone) throws {
        // Logged abroad on Tuesday, which was still Monday here.
        let tuesday = monday.adding(days: 1)
        let stored = zone.food("Ramen", zone.at(monday, 22), day: tuesday, updatedAt: zone.at(monday, 22))
        var bigger = stored
        bigger.nutrients.kcal = 700
        #expect(EntryEdits.edited([bigger], over: [stored], at: zone.at(tuesday, 9), calendar: zone.calendar).map(\.day) == [tuesday])
        var moved = stored
        moved.date = zone.at(monday, 21)
        #expect(EntryEdits.edited([moved], over: [stored], at: zone.at(tuesday, 9), calendar: zone.calendar).map(\.day) == [monday])
    }

    @Test(arguments: TestZone.both) func restoringPutsEachFoodOnItsDay(in zone: TestZone) {
        let tuesday = monday.adding(days: 1)
        let friday = monday.adding(days: 4)
        let before = [
            zone.food("Oats", zone.at(monday, 8), updatedAt: zone.at(monday, 8)),
            zone.food("Ramen", zone.at(monday, 22), day: tuesday, updatedAt: zone.at(monday, 22)),
        ]
        let stored = FoodMove(before, .move, to: .sameTimes(on: friday), calendar: zone.calendar).moved
        let moved = EntryEdits.edited(stored, over: before, at: zone.at(tuesday, 9), calendar: zone.calendar)
        #expect(moved.map(\.day) == [friday, friday])

        // Undone with the clock set back since: still newer than the move.
        let back = EntryEdits.restored(before, over: moved, at: zone.at(tuesday, 8), calendar: zone.calendar)
        #expect(back.map(\.date) == before.map(\.date))
        #expect(back.map(\.day) == [monday, tuesday], "the day it was on, not the one its time is here")
        #expect(back.map(\.firstLogged) == before.map(\.firstLogged))
        #expect(back.allSatisfy { $0.updatedAt == zone.at(tuesday, 9).addingTimeInterval(0.001) })
    }

    @Test(arguments: TestZone.both) func broughtBackBeatsItsDeletion(in zone: TestZone) throws {
        let entry = zone.food("Oats", zone.at(monday, 8), updatedAt: zone.at(monday, 9))
        // The tombstone is stamped a millisecond past the entry on a clock that's behind, and at the clock otherwise.
        let behind = try #require(EntryEdits.broughtBack([entry], at: zone.at(monday, 7), calendar: zone.calendar).first)
        #expect(behind.updatedAt == zone.at(monday, 9).addingTimeInterval(0.001))
        let thursday = monday.adding(days: 3)
        let back = try #require(EntryEdits.broughtBack([entry], at: zone.at(thursday, 9), calendar: zone.calendar).first)
        #expect(back.updatedAt == zone.at(thursday, 9))
        #expect(back.id == entry.id && back.firstLogged == zone.at(monday, 9), "Monday's food logged on Monday")
    }
}
