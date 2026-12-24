import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// Which check-ins a save writes and deletes: one a day, its week's answers and tape kept, and next
/// week's following the person's own targets on a Sunday. Then which one that puts away.
@Suite("Saving a check-in")
struct CheckInSavesTests {
    let sunday = Day(year: 2026, month: 12, day: 13)
    var monday: Day { sunday.adding(days: 1) }
    let saved = Date(timeIntervalSince1970: 1_797_100_000)
    let answers = WeekAnswers(hunger: .some, tiredness: .fine, keepGoing: .yes)
    let mine = MacroTargets.grams(protein: 180, carbs: 210, fat: 60)

    /// A plan's check-in, under its day's id unless given another.
    func checkIn(
        on day: Day, id: UUID? = nil, kcal: Double = 2_200, answers: WeekAnswers? = nil, waist: TapeReading? = nil, updatedAt: Date
    ) -> CheckIn {
        CheckIn(
            id: id ?? CheckIn.id(for: day), day: day, expenditure: 2_600, kcal: kcal, protein: 170, carbs: 230, fat: 70, status: .updated,
            reason: "", answers: answers, waist: waist, updatedAt: updatedAt)
    }

    /// The person's own targets for a day, saved at `saved`.
    func own(on day: Day) -> CheckIn {
        var checkIn = OwnTargets.record(mine, on: day, expenditure: 2_600, plan: nil)
        checkIn.updatedAt = saved
        return checkIn
    }

    /// What a store that held `stored` holds once these are saved.
    func held(after saves: CheckInSaves, over stored: [CheckIn]) -> [CheckIn] {
        let gone = Set(saves.deletes + saves.saves.map(\.id))
        return stored.filter { !gone.contains($0.id) } + saves.saves
    }

    @Test func todaysIsReplacedAndKeepsItsAnswers() throws {
        let tape = TapeReading(cm: 88, day: sunday)
        // From a version that gave each a random id, on a device whose clock runs a minute ahead.
        let ahead = saved.addingTimeInterval(60)
        let old = checkIn(on: sunday, id: UUID(), answers: answers, waist: tape, updatedAt: ahead)
        let lastWeek = checkIn(on: sunday.adding(days: -6), updatedAt: saved.addingTimeInterval(-600))
        let new = checkIn(on: sunday, kcal: 2_000, updatedAt: saved)

        let saves = CheckInSaves.forItsDay(new, stored: [old, lastWeek])
        #expect(saves.deletes == [old.id])
        let written = try #require(saves.saves.first)
        #expect(saves.saves.count == 1)
        #expect(written.id == CheckIn.id(for: sunday) && written.kcal == 2_000)
        #expect(written.answers == answers && written.waist == tape)
        #expect(written.updatedAt >= old.updatedAt.addingTimeInterval(0.001))
    }

    @Test func itsOwnAnswersAndLaterStampStay() throws {
        let old = checkIn(on: sunday, answers: answers, updatedAt: saved.addingTimeInterval(-60))
        let given = WeekAnswers(hunger: .some)
        let new = checkIn(on: sunday, answers: given, updatedAt: saved)
        let saves = CheckInSaves.forItsDay(new, stored: [old])
        #expect(saves.saves == [new], "nothing of the old one's to take")
        #expect(saves.deletes.isEmpty, "the same record, saved over")
    }

    @Test func theNewestOfADaysCheckInsIsTheOneReplaced() throws {
        let older = checkIn(on: sunday, id: UUID(), answers: WeekAnswers(hunger: .some), updatedAt: saved.addingTimeInterval(-120))
        let newer = checkIn(on: sunday, id: UUID(), answers: answers, updatedAt: saved.addingTimeInterval(-60))
        let saves = CheckInSaves.forItsDay(checkIn(on: sunday, updatedAt: saved), stored: [newer, older])
        #expect(saves.deletes == [newer.id, older.id])
        #expect(saves.saves.first?.answers == answers)
    }

    /// Made again from the copy there was, and saved once another has been written over that one.
    @Test func oneMadeAgainTakesWhatWasAnsweredSince() throws {
        let since = checkIn(on: monday, answers: answers, waist: TapeReading(cm: 88, day: sunday), updatedAt: saved.addingTimeInterval(60))
        let made = checkIn(
            on: monday, kcal: 2_000, answers: WeekAnswers(hunger: .aLot), waist: TapeReading(cm: 90, day: sunday), updatedAt: saved)
        let written = try #require(CheckInSaves.madeAgain(made, stored: [since]).saves.first)
        #expect(written.kcal == 2_000 && written.answers == answers && written.waist == since.waist)
        #expect(written.updatedAt == since.updatedAt.addingTimeInterval(0.001))

        // An answer taken back stays so, and with the day's gone there's nothing to go by but its own.
        let takenBack = checkIn(on: monday, updatedAt: saved.addingTimeInterval(60))
        let without = try #require(CheckInSaves.madeAgain(made, stored: [takenBack]).saves.first)
        #expect(without.answers == nil && without.waist == nil)
        #expect(CheckInSaves.madeAgain(made, stored: [checkIn(on: sunday, updatedAt: saved)]) == CheckInSaves(saves: [made], deletes: []))
    }

    @Test func onASundayNextWeeksFollows() throws {
        let next = checkIn(on: monday, answers: answers, updatedAt: saved.addingTimeInterval(-3600))
        let today = own(on: sunday)
        let saves = CheckInSaves.own(today, stored: [next])
        #expect(saves.saves.map(\.day) == [sunday, monday], "today's first")
        #expect(saves.saves.first == today)
        let follows = try #require(saves.saves.last)
        #expect(follows.isOwn && follows.own == mine && follows.plan == next.own)
        #expect(follows.id == next.id && follows.answers == answers)
        #expect(follows.updatedAt == next.updatedAt.addingTimeInterval(0.001))
        #expect(saves.deletes.isEmpty)
        #expect(CheckInSaves.weekCheckInDay(held(after: saves, over: [next]), today: sunday) == monday)
    }

    @Test func goingBackOnASundayLeavesAPlansNextWeekAlone() {
        let next = checkIn(on: monday, updatedAt: saved.addingTimeInterval(-3600))
        let back = checkIn(on: sunday, updatedAt: saved)
        let saves = CheckInSaves.own(back, stored: [next])
        #expect(saves.saves == [back], "both the plan's: nothing to carry")
        #expect(
            CheckInSaves.weekCheckInDay(held(after: saves, over: [next]), today: sunday) == monday, "next week's is the week's all the same")
    }

    @Test func aRandomIDOnNextWeeksStays() throws {
        // Made by an earlier version: the one that follows is saved under the same id, and an older
        // copy of that Monday goes.
        let next = checkIn(on: monday, id: UUID(), updatedAt: saved.addingTimeInterval(-60))
        let older = checkIn(on: monday, id: UUID(), updatedAt: saved.addingTimeInterval(-120))
        let saves = CheckInSaves.own(own(on: sunday), stored: [next, older])
        #expect(saves.saves.map(\.id) == [CheckIn.id(for: sunday), next.id])
        #expect(saves.deletes == [older.id])
    }

    @Test func withNoOtherItsOwnDayIsPutAway() {
        let alone = CheckInSaves.own(own(on: sunday), stored: [])
        #expect(CheckInSaves.weekCheckInDay(held(after: alone, over: []), today: sunday) == sunday)
        let lastWeek = checkIn(on: sunday.adding(days: -6), updatedAt: saved.addingTimeInterval(-600))
        let saves = CheckInSaves.own(own(on: sunday), stored: [lastWeek])
        #expect(CheckInSaves.weekCheckInDay(held(after: saves, over: [lastWeek]), today: sunday) == sunday)
    }

    /// A store can refuse a save (a newer deletion of that day's), so it's what the store holds that
    /// says which was seen to, never what was meant for it.
    @Test func aCheckInTheStoreRefusedIsntPutAway() {
        let lastWeek = checkIn(on: sunday.adding(days: -6), updatedAt: saved.addingTimeInterval(-600))
        #expect(CheckInSaves.weekCheckInDay([lastWeek], today: sunday) == lastWeek.day)
        #expect(CheckInSaves.weekCheckInDay([], today: sunday) == sunday, "today without one")
        // One dated past tomorrow isn't the week's.
        let later = checkIn(on: monday.adding(days: 1), updatedAt: saved)
        #expect(CheckInSaves.weekCheckInDay([later, lastWeek], today: sunday) == lastWeek.day)
    }
}
