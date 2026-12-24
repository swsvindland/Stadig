import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What Up next says of the week's check-in, and which one its questions go on.
@Suite("A check-in's note")
struct CheckInNoteTests {
    let person = WeeklyCheckInTests()
    var monday: Day { person.cutStart.adding(days: 7) }

    func checkIn(_ day: Day, kcal: Double = 2_400) -> CheckIn {
        var checkIn = person.checkIn(on: day)
        checkIn.kcal = kcal
        return checkIn
    }

    @Test func sundaysIsNextWeeks() {
        let made = checkIn(monday)
        func note(_ today: Day) -> CheckInNote { CheckInNote(made, previous: nil, today: today) }
        #expect(note(monday.adding(days: -1)).when == .nextWeek)
        #expect(note(monday).when == .today)
        #expect(note(monday.adding(days: 1)).when == .past && note(monday.adding(days: 1)).day == monday, "said by its own weekday")
    }

    @Test func underFiveCaloriesItHolds() {
        func change(_ kcal: Double) -> Double? {
            CheckInNote(checkIn(monday, kcal: kcal), previous: checkIn(person.cutStart), today: monday).change
        }
        #expect(change(2_404.9) == nil && change(2_395.1) == nil && change(2_400) == nil)
        #expect(change(2_405) == 5 && change(2_395) == -5)
        #expect(change(2_250) == -150 && change(2_500) == 100)
    }

    @Test func withoutAnEarlierOneItHolds() {
        #expect(CheckInNote(checkIn(monday), previous: nil, today: monday).change == nil)
    }

    @Test func aPlansFirstTargetsAreNotAnswerable() {
        let first = checkIn(person.cutStart)
        #expect(CheckIns.answerable([first], asksHowItFelt: true, today: person.cutStart) == nil, "no week behind it")
        // A plan started midweek, after a week's own.
        let midweek = checkIn(person.cutStart.adding(days: 2))
        #expect(CheckIns.answerable([first, midweek], asksHowItFelt: true, today: midweek.day) == nil)
        let week = checkIn(monday)
        #expect(CheckIns.answerable([first, week], asksHowItFelt: true, today: monday) == week)
        #expect(CheckIns.answerable([first, week], asksHowItFelt: true, today: monday.adding(days: -1)) == week, "from the Sunday it's made")
        #expect(CheckIns.answerable([first, week], asksHowItFelt: true, today: monday.adding(days: -2)) == nil, "until then, the first's still")
        #expect(CheckIns.answerable([first, week], asksHowItFelt: false, today: monday) == nil, "only a cut asks")
        #expect(CheckIns.answerable([], asksHowItFelt: true, today: monday) == nil)
    }

    @Test func aStartedPlanKeepsTheWeeksAnswersAnswerable() {
        let week = checkIn(monday)
        var midweek = checkIn(monday.adding(days: 2))
        midweek.answers = WeekAnswers(hunger: .some)
        let all = [checkIn(person.cutStart), week, midweek]
        #expect(CheckIns.answerable(all, asksHowItFelt: true, today: midweek.day) == midweek)
        // Every answer taken back, they're still the week's.
        midweek.answers = WeekAnswers()
        #expect(CheckIns.answerable([week, midweek], asksHowItFelt: true, today: midweek.day) == midweek)
    }
}
