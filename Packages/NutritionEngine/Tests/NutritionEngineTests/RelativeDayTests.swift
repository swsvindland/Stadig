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
}
