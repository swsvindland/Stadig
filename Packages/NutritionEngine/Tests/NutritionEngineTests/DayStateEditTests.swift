import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// A day marked finished, partly logged or fasted, and taken back.
@Suite("Marking a day")
struct DayStateEditTests {
    let today = Day(year: 2026, month: 12, day: 16)
    var yesterday: Day { today.adding(days: -1) }

    @Test func aDayOffersWhatItCouldBe() {
        #expect(DayStateEdit.choices(hasEntries: true) == [.complete, .partial])
        #expect(DayStateEdit.choices(hasEntries: false) == [.fasting, .partial])
    }

    @Test func aDayToComeCantBeMarked() {
        #expect(DayStateEdit.change(to: .complete, on: today.adding(days: 1), today: today, stored: []) == nil)
        #expect(DayStateEdit.change(to: .complete, on: today, today: today, stored: []) != nil)
    }

    @Test func aFirstMarkIsANewRecord() throws {
        let other = DayStatus(day: today, state: .partial)
        let change = try #require(DayStateEdit.change(to: .fasting, on: yesterday, today: today, stored: [other]))
        #expect(change.delete.isEmpty)
        let saved = try #require(change.save)
        #expect(saved.day == yesterday && saved.state == .fasting && saved.id != other.id)
    }

    @Test func markingADayWithTwoRecordsKeepsTheFirstsId() throws {
        let stored = [
            DayStatus(day: yesterday, state: .partial), DayStatus(day: today, state: .partial), DayStatus(day: yesterday, state: .fasting),
        ]
        let change = try #require(DayStateEdit.change(to: .complete, on: yesterday, today: today, stored: stored))
        #expect(change.delete == [stored[0].id, stored[2].id])
        #expect(change.save?.id == stored[0].id && change.save?.state == .complete && change.save?.day == yesterday)
    }

    @Test func unmarkingDeletesBoth() throws {
        let stored = [DayStatus(day: yesterday, state: .partial), DayStatus(day: yesterday, state: .complete)]
        let change = try #require(DayStateEdit.change(to: nil, on: yesterday, today: today, stored: stored))
        #expect(change.delete == stored.map(\.id))
        #expect(change.save == nil)
    }
}
