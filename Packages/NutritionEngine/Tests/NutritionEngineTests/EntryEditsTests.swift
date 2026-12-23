import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// The stamps an edit, an Undo of one and a delete taken back are saved with: the store keeps the
/// newer copy, whatever this device's clock says, and a food never forgets when it first went in.
@Suite("Entry edits")
struct EntryEditsTests {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()
    let calendar = Self.calendar
    let monday = Day(year: 2026, month: 3, day: 2)

    func at(_ day: Day, _ hour: Int, _ minute: Int = 0) -> Date { day.at(hour: hour, minute: minute, calendar: calendar) }

    func food(_ name: String, _ date: Date, day: Day? = nil, updatedAt: Date) -> FoodEntry {
        FoodEntry(
            date: date, day: day ?? Day(date, calendar: calendar), name: name, amountLabel: "1 serving",
            nutrients: Nutrients(kcal: 300, protein: 20, carbs: 30, fat: 10), source: .search, updatedAt: updatedAt)
    }

    @Test func anEditIsStampedPastItsCopy() throws {
        let stored = food("Oats", at(monday, 8), updatedAt: at(monday, 9))
        var edit = stored
        edit.nutrients.kcal = 400
        // Whatever the edit itself says: another device saved the copy since it was opened.
        edit.updatedAt = at(monday, 7)
        let behind = try #require(EntryEdits.edited([edit], over: [stored], at: at(monday, 8), calendar: calendar).first)
        #expect(behind.nutrients.kcal == 400)
        #expect(behind.updatedAt == at(monday, 9).addingTimeInterval(0.001), "a clock an hour behind the stamp")
        let later = try #require(EntryEdits.edited([edit], over: [stored], at: at(monday, 10), calendar: calendar).first)
        #expect(later.updatedAt == at(monday, 10))
        // One the log no longer has is stamped past itself.
        let gone = try #require(EntryEdits.edited([stored], over: [], at: at(monday, 8), calendar: calendar).first)
        #expect(gone.updatedAt == at(monday, 9).addingTimeInterval(0.001))
    }

    @Test func anEditKeepsWhenItWasFirstLogged() throws {
        let stored = food("Oats", at(monday, 8), updatedAt: at(monday, 9))
        var edit = stored
        edit.updatedAt = at(monday, 11)
        edit.loggedAt = at(monday, 11)
        let first = try #require(EntryEdits.edited([edit], over: [stored], at: at(monday, 12), calendar: calendar).first)
        #expect(first.firstLogged == at(monday, 9))
        let second = try #require(EntryEdits.edited([first], over: [first], at: at(monday, 13), calendar: calendar).first)
        #expect(second.firstLogged == at(monday, 9) && second.updatedAt == at(monday, 13))
    }

    @Test func aFoodsDayMovesOnlyWithItsTime() throws {
        // Logged in Tokyo on Tuesday, which was still Monday here.
        let tuesday = monday.adding(days: 1)
        let stored = food("Ramen", at(monday, 22), day: tuesday, updatedAt: at(monday, 22))
        var bigger = stored
        bigger.nutrients.kcal = 700
        #expect(EntryEdits.edited([bigger], over: [stored], at: at(tuesday, 9), calendar: calendar).map(\.day) == [tuesday])
        var moved = stored
        moved.date = at(monday, 21)
        #expect(EntryEdits.edited([moved], over: [stored], at: at(tuesday, 9), calendar: calendar).map(\.day) == [monday])
    }

    @Test func restoringPutsEachFoodOnItsDay() {
        let tuesday = monday.adding(days: 1)
        let friday = monday.adding(days: 4)
        let before = [
            food("Oats", at(monday, 8), updatedAt: at(monday, 8)), food("Ramen", at(monday, 22), day: tuesday, updatedAt: at(monday, 22)),
        ]
        let stored = FoodMove(before, .move, to: .sameTimes(on: friday), calendar: calendar).moved
        let moved = EntryEdits.edited(stored, over: before, at: at(tuesday, 9), calendar: calendar)
        #expect(moved.map(\.day) == [friday, friday])

        // Undone with the clock set back since: still newer than the move.
        let back = EntryEdits.restored(before, over: moved, at: at(tuesday, 8), calendar: calendar)
        #expect(back.map(\.date) == before.map(\.date))
        #expect(back.map(\.day) == [monday, tuesday], "the day it was on, not the one its time is here")
        #expect(back.map(\.firstLogged) == before.map(\.firstLogged))
        #expect(back.allSatisfy { $0.updatedAt == at(tuesday, 9).addingTimeInterval(0.001) })
    }

    @Test func broughtBackBeatsItsDeletion() throws {
        let entry = food("Oats", at(monday, 8), updatedAt: at(monday, 9))
        // The tombstone is stamped a millisecond past the entry on a clock that's behind, and at the clock otherwise.
        let behind = try #require(EntryEdits.broughtBack([entry], at: at(monday, 7), calendar: calendar).first)
        #expect(behind.updatedAt == at(monday, 9).addingTimeInterval(0.001))
        let thursday = monday.adding(days: 3)
        let back = try #require(EntryEdits.broughtBack([entry], at: at(thursday, 9), calendar: calendar).first)
        #expect(back.updatedAt == at(thursday, 9))
        #expect(back.id == entry.id && back.firstLogged == at(monday, 9), "Monday's food logged on Monday")
    }
}
