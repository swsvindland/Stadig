import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What a typed load, reps or temperature is taken as (the range and the rounding; reading the text is the screen's).
@Suite("Typed entry")
struct SessionEntryTests {
    @Test func aLoadIsKeptAsTypedToAHundredthOfTheUnit() throws {
        #expect(SessionEntry.load(82.5, unit: .kg) == 82.5)
        #expect(SessionEntry.load(0, unit: .kg) == 0)
        #expect(SessionEntry.load(82.504, unit: .kg) == 82.5)
        let pounds = try #require(SessionEntry.load(185.5, unit: .lb))
        #expect(pounds == WeightUnit.lb.toKilograms(185.5))
        // 185.504 lb reads as 185.5 lb.
        #expect(SessionEntry.load(185.504, unit: .lb) == pounds)
        #expect(abs(pounds - 84.14) < 0.01)
    }

    @Test func aNegativeOrAbsurdLoadIsRefused() {
        #expect(SessionEntry.load(-1, unit: .kg) == nil)
        let limit = GymIncrements.maximumLoadKg
        #expect(SessionEntry.load(limit, unit: .kg) == limit)
        #expect(SessionEntry.load(limit + 1, unit: .kg) == nil)
        #expect(SessionEntry.load(100_000, unit: .kg) == nil)
        #expect(SessionEntry.load(3400, unit: .lb) == nil)
        #expect(SessionEntry.load(.nan, unit: .kg) == nil)
    }

    @Test func repsAreFromZeroToAHundred() {
        #expect(SessionEntry.reps(12) == 12)
        #expect(SessionEntry.reps(0) == 0)
        #expect(SessionEntry.reps(100) == 100)
        #expect(SessionEntry.reps(101) == 100)
        #expect(SessionEntry.reps(150) == 100)
        #expect(SessionEntry.reps(-1) == nil)
    }

    @Test func aTemperatureIsHeldInRange() {
        #expect(abs(SessionEntry.temperature(200, fahrenheit: true) - 93.33) < 0.01)
        #expect(SessionEntry.temperature(10, fahrenheit: false) == 30)
        #expect(SessionEntry.temperature(80, fahrenheit: false) == 80)
        #expect(SessionEntry.temperature(500, fahrenheit: false) == 120)
        #expect(SessionEntry.temperature(0, fahrenheit: true) == 30)
    }
}
