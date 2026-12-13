import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// The sauna's thermometer, its minutes and the line that says where they come from.
@Suite("The sauna's entry")
struct HeatEntryTests {
    @Test func stepsOntoRoundReadings() {
        #expect(HeatEntry.step(80, fahrenheit: false, by: 1) == 82)
        #expect(HeatEntry.step(80, fahrenheit: false, by: -1) == 78)
        // 80 °C is 176 °F, onto the 5 °F grid: 180 up, 170 down.
        func fahrenheit(_ celsius: Double) -> Int { Int((celsius * 9 / 5 + 32).rounded()) }
        #expect(fahrenheit(HeatEntry.step(80, fahrenheit: true, by: 1)) == 180)
        #expect(fahrenheit(HeatEntry.step(80, fahrenheit: true, by: -1)) == 170)
        // From an odd reading, onto the grid.
        #expect(fahrenheit(HeatEntry.step((183 - 32) * 5 / 9, fahrenheit: true, by: 1)) == 190)
    }

    @Test func aReadingIsShownInWholeDegrees() {
        #expect(HeatEntry.shown(80, fahrenheit: false) == 80)
        #expect(HeatEntry.shown(88.4, fahrenheit: false) == 88)
        #expect(HeatEntry.shown(88.5, fahrenheit: false) == 89)
        #expect(HeatEntry.shown(80, fahrenheit: true) == 176)
        // 79.7 °C is 175.46 °F, which rounds down; 79.8 is 175.64, which rounds up.
        #expect(HeatEntry.shown(79.7, fahrenheit: true) == 175)
        #expect(HeatEntry.shown(79.8, fahrenheit: true) == 176)
    }

    @Test func theTimerOrTheAim() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(HeatEntry.minutesSpent(started: start, ended: start.addingTimeInterval(9 * 60 + 40), aimed: 10) == 9.5)
        #expect(HeatEntry.minutesSpent(started: nil, ended: start, aimed: 10) == 10)
        // At least a minute.
        #expect(HeatEntry.minutesSpent(started: start, ended: start.addingTimeInterval(5), aimed: 10) == 1)
    }

    func log(minutes: Double, celsius: Double?, rating: SetRating) -> HeatLog {
        HeatLog(
            exerciseID: "sauna", date: Date(timeIntervalSince1970: 1_790_000_000), minutes: minutes, temperatureC: celsius, rating: rating)
    }

    @Test func theFirstTimeSaysTheFirstDose() {
        let plan = HeatDose.plan([], room: "sauna")
        #expect(HeatEntry.explanation(plan, today: plan.temperatureC, room: "sauna") == .first(minutes: 10, celsius: plan.temperatureC))
        let steam = HeatDose.plan([], room: "steam-room")
        #expect(HeatEntry.explanation(steam, today: steam.temperatureC, room: "steam-room") == .first(minutes: 8, celsius: steam.temperatureC))
    }

    @Test func hotterTodaySaysShorter() {
        let plan = HeatDose.plan([log(minutes: 12, celsius: 80, rating: .green)], room: "sauna")
        #expect(
            HeatEntry.explanation(plan, today: 83, room: "sauna") == .last(minutes: 12, celsius: 80, change: .more, today: .hotter))
        #expect(
            HeatEntry.explanation(plan, today: 77, room: "sauna") == .last(minutes: 12, celsius: 80, change: .more, today: .cooler))
        #expect(HeatEntry.explanation(plan, today: 81, room: "sauna") == .last(minutes: 12, celsius: 80, change: .more, today: nil))
        // No temperature then: nothing to compare.
        let unknown = HeatDose.plan([log(minutes: 9.6, celsius: nil, rating: .red)], room: "sauna")
        #expect(HeatEntry.explanation(unknown, today: 90, room: "sauna") == .last(minutes: 10, celsius: nil, change: .less, today: nil))
    }
}
