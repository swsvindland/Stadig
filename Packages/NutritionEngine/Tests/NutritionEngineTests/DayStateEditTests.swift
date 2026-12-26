import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// A day marked finished, partly logged or fasted, and taken back.
@Suite("Marking a day")
struct DayStateEditTests {
    let today = Day(year: 2026, month: 12, day: 16)
    var yesterday: Day { today.adding(days: -1) }
    let now = Date(timeIntervalSince1970: 1_797_400_000)

    @Test func aDayOffersWhatItCouldBe() {
        #expect(DayStateEdit.choices(hasEntries: true) == [.complete, .partial])
        #expect(DayStateEdit.choices(hasEntries: false) == [.fasting, .partial])
    }

    /// A day gone by always is, an empty one too: whether it was a fast or nobody logged it is what's asked.
    @Test func aDayIsAskedAboutOnceTheresSomethingToSay() {
        func asks(_ day: Day, hasEntries: Bool = false, state: DayState? = nil) -> Bool {
            DayStateEdit.asks(about: day, today: today, hasEntries: hasEntries, state: state)
        }
        #expect(asks(yesterday) && asks(yesterday, hasEntries: true) && asks(yesterday, state: .fasting))
        #expect(!asks(today))
        #expect(asks(today, hasEntries: true))
        #expect(asks(today, state: .fasting), "so the mark can be taken back")
        #expect(!asks(today.adding(days: 1)))
        #expect(!asks(today.adding(days: 1), hasEntries: true), "a dinner logged for tomorrow: nothing can be marked there yet")
        #expect(!asks(today.adding(days: 1), state: .partial))
    }

    @Test func aDayToComeCantBeMarked() {
        #expect(DayStateEdit.change(to: .complete, on: today.adding(days: 1), today: today, now: now, stored: []) == nil)
        #expect(DayStateEdit.change(to: .complete, on: today, today: today, now: now, stored: []) != nil)
    }

    @Test func aFirstMarkIsANewRecord() throws {
        let other = DayStatus(day: today, state: .partial)
        let change = try #require(DayStateEdit.change(to: .fasting, on: yesterday, today: today, now: now, stored: [other]))
        #expect(change.delete.isEmpty)
        let saved = try #require(change.save)
        #expect(saved.day == yesterday && saved.state == .fasting && saved.id != other.id)
    }

    @Test func markingADayWithTwoRecordsKeepsTheFirstsId() throws {
        let stored = [
            DayStatus(day: yesterday, state: .partial), DayStatus(day: today, state: .partial), DayStatus(day: yesterday, state: .fasting),
        ]
        let change = try #require(DayStateEdit.change(to: .complete, on: yesterday, today: today, now: now, stored: stored))
        #expect(change.delete == [stored[0].id, stored[2].id])
        #expect(change.save?.id == stored[0].id && change.save?.state == .complete && change.save?.day == yesterday)
    }

    /// The other half of these is in MacroCore's `MacroDayStateTests`, over the store itself.
    @Test func aMarkIsStampedPastTheDaysRecords() throws {
        func stamp(_ stamps: [Date], other: Date? = nil) throws -> Date {
            let stored = stamps.map { DayStatus(day: yesterday, state: .partial, updatedAt: $0) }
            let elsewhere = other.map { [DayStatus(day: today, state: .partial, updatedAt: $0)] } ?? []
            let change = try #require(DayStateEdit.change(to: .complete, on: yesterday, today: today, now: now, stored: stored + elsewhere))
            return try #require(change.save).updatedAt
        }
        let ahead = now.addingTimeInterval(3_600)
        #expect(try stamp([]) == now)
        #expect(try stamp([now.addingTimeInterval(-60)]) == now)
        #expect(try stamp([now]) == now.addingTimeInterval(0.001))
        #expect(try stamp([now.addingTimeInterval(-60), ahead]) == ahead.addingTimeInterval(0.001), "past the latest, not the first's")
        #expect(try stamp([ahead, now]) == ahead.addingTimeInterval(0.001))
        #expect(try stamp([], other: ahead) == now, "another day's records don't count")
    }

    @Test func unmarkingDeletesBoth() throws {
        let stored = [DayStatus(day: yesterday, state: .partial), DayStatus(day: yesterday, state: .complete)]
        let change = try #require(DayStateEdit.change(to: nil, on: yesterday, today: today, now: now, stored: stored))
        #expect(change.delete == stored.map(\.id))
        #expect(change.save == nil)
    }
}
