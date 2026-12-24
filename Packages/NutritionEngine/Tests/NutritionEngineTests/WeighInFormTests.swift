import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// Weighing in: the step, what it opens with, what it takes, and what can be ignored or deleted.
@Suite("Weighing in")
struct WeighInFormTests {
    /// A zone far from any the tests are likely to run in, so a rule reading the device's own fails.
    let calendar = calendar("Pacific/Auckland")
    let today = Day(year: 2026, month: 12, day: 16)
    var yesterday: Day { today.adding(days: -1) }
    var now: Date { today.at(hour: 6, minute: 40, calendar: calendar) }

    static func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    func weighIn(_ kg: Double, on day: Day, source: WeighIn.Source = .manual, excluded: Bool = false) -> WeighIn {
        let date = day.at(hour: 7, minute: 10, calendar: calendar)
        return WeighIn(date: date, kg: kg, source: source, excluded: excluded, updatedAt: date)
    }

    /// Unrounded, as it's always been: how a weight is written is the screen's.
    @Test func aNudgeIsATenthOfAKiloOrTwoOfAPound() {
        func nudged(_ value: Double?, _ direction: Double, _ unit: WeightUnit, is expected: Double) -> Bool {
            abs(WeighInForm.nudged(value, by: direction, in: unit) - expected) < 1e-9
        }
        #expect(nudged(82.3, 1, .kg, is: 82.4))
        #expect(nudged(82.3, -1, .kg, is: 82.2))
        #expect(nudged(181.4, 1, .lb, is: 181.6))
        #expect(nudged(nil, 1, .kg, is: 0.1) && nudged(nil, 1, .lb, is: 0.2))
        #expect(WeighInForm.nudged(0.05, by: -1, in: .kg) == 0 && WeighInForm.nudged(nil, by: -1, in: .lb) == 0, "never below nothing")
    }

    @Test func onlyAWeightAPersonCouldBeIsTaken() {
        #expect(WeighInForm.kg(20, in: .kg) == nil && WeighInForm.kg(400, in: .kg) == nil)
        #expect(WeighInForm.kg(20.1, in: .kg) == 20.1)
        #expect(WeighInForm.kg(nil, in: .kg) == nil && WeighInForm.kg(0, in: .kg) == nil)
        #expect(WeighInForm.kg(44, in: .lb) == nil, "under 20 kg")
        #expect(WeighInForm.kg(181.4, in: .lb) == WeightUnit.lb.toKilograms(181.4))
    }

    @Test func todayStartsNowFromTheLastWeight() {
        let start = WeighInForm.start(
            [weighIn(83, on: yesterday.adding(days: -1)), weighIn(82.4, on: yesterday)], in: .kg, day: today, today: today, now: now,
            calendar: calendar)
        #expect(start.value == 82.4 && start.date == now)
        let pounds = WeighInForm.start([weighIn(82.4, on: yesterday)], in: .lb, day: today, today: today, now: now, calendar: calendar)
        #expect(pounds.value == WeightUnit.lb.fromKilograms(82.4))
    }

    @Test func anotherDayStartsAtSeven() {
        for day in [yesterday, today.adding(days: -200)] {
            let start = WeighInForm.start([], in: .kg, day: day, today: today, now: now, calendar: calendar)
            #expect(start.value == nil)
            #expect(start.date == day.at(hour: 7, minute: 0, calendar: calendar))
            #expect(calendar.component(.hour, from: start.date) == 7 && Day(start.date, calendar: calendar) == day)
        }
    }

    @Test func anIgnoredReadingIsNoPlaceToStart() {
        let ignored = weighIn(95, on: today, excluded: true)
        let kept = weighIn(82.4, on: yesterday)
        #expect(WeighInForm.latest([kept, ignored]) == kept)
        #expect(WeighInForm.start([kept, ignored], in: .kg, day: today, today: today, now: now, calendar: calendar).value == 82.4)
        #expect(WeighInForm.latest([ignored]) == nil)
        #expect(WeighInForm.start([ignored], in: .kg, day: today, today: today, now: now, calendar: calendar).value == nil)
    }

    @Test func aTimeToComeIsNoWeighIn() throws {
        #expect(WeighInForm.weighIn(kg: 82.4, at: now.addingTimeInterval(1), now: now) == nil)
        let weighed = try #require(WeighInForm.weighIn(kg: 82.4, at: now, now: now))
        #expect(weighed.kg == 82.4 && weighed.date == now && weighed.updatedAt == now)
        #expect(weighed.source == .manual && !weighed.excluded)
        let earlier = try #require(WeighInForm.weighIn(kg: 82.4, at: now.addingTimeInterval(-3_600), now: now))
        #expect(earlier.date == now.addingTimeInterval(-3_600) && earlier.updatedAt == now)
    }

    @Test func ignoringAReadingKeepsItAndStampsIt() {
        let reading = weighIn(95, on: yesterday, source: .health(UUID()))
        let ignored = WeighInForm.excluding(true, reading, at: now)
        #expect(ignored.excluded && ignored.updatedAt == now)
        #expect(ignored.id == reading.id && ignored.kg == 95 && ignored.date == reading.date && ignored.source == reading.source)
        let back = WeighInForm.excluding(false, ignored, at: now.addingTimeInterval(5))
        #expect(!back.excluded && back.updatedAt == now.addingTimeInterval(5))
    }

    @Test func onlyOneTypedByHandCanBeDeleted() {
        #expect(WeighInForm.canDelete(weighIn(82, on: today)))
        #expect(!WeighInForm.canDelete(weighIn(82, on: today, source: .health(UUID()))))
        #expect(WeighInForm.recent == 10)
    }
}
