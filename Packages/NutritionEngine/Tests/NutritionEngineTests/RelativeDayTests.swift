import SystemCore
import Testing

@testable import NutritionEngine

struct RelativeDayTests {
    @Test("Today and yesterday have names, over a new year too; the rest go by their date, a day still to come among them")
    func names() {
        let today = Day(year: 2027, month: 1, day: 1)
        func said(_ days: Int) -> RelativeDay { RelativeDay(today.adding(days: days), today: today) }
        #expect(said(0) == .today && said(-1) == .yesterday)
        #expect([-365, -7, -2, 1, 2].allSatisfy { said($0) == .date })
    }

    @Test("Food is added to a weekday within six days either side, and to a date from there on, where the weekday is this one's too")
    func whereFoodIsAdded() {
        let today = Day(year: 2027, month: 1, day: 1)
        func said(_ days: Int) -> NearDay { NearDay(today.adding(days: days), today: today) }
        #expect(said(0) == .today)
        #expect([-6, -2, -1, 1, 2, 6].allSatisfy { said($0) == .weekday })
        #expect([-365, -8, -7, 7, 8].allSatisfy { said($0) == .date })
    }

    @Test("Food is taken to tomorrow by name too, and past the days either side of today to a date")
    func whereFoodIsTaken() {
        let today = Day(year: 2027, month: 1, day: 1)
        func said(_ days: Int) -> PlacedDay { PlacedDay(today.adding(days: days), today: today) }
        #expect([said(-1), said(0), said(1)] == [.yesterday, .today, .tomorrow])
        #expect([-365, -7, -2, 2, 7].allSatisfy { said($0) == .date })
    }
}
