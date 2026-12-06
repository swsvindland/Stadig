import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

struct WeekAnswersTests {
    @Test("A check-in from before the answers decodes with none, and one with them round-trips")
    func olderCheckInsDecode() throws {
        let json = """
            {"id":"3B9F6E2C-8A41-4D7E-B5C0-1E6A9D4F2C87","day":"2026-03-02","expenditure":2600,"kcal":2150,"protein":170,
            "carbs":220,"fat":70,"status":"updated","reason":"Maintenance holding.","updatedAt":0}
            """
        let old = try JSONDecoder().decode(CheckIn.self, from: Data(json.utf8))
        #expect(old.answers == nil && old.waist == nil && old.graceWeeks == nil)

        let full = CheckIn(
            day: Day(year: 2026, month: 3, day: 2), expenditure: 2_600, kcal: 2_150, protein: 170, carbs: 220, fat: 70,
            status: .updated, reason: "x", answers: WeekAnswers(hunger: .aLot, tiredness: .fine, keepGoing: .notSure),
            waist: TapeReading(cm: 84.5, day: Day(year: 2026, month: 3, day: 1)), graceWeeks: 1, updatedAt: Date(timeIntervalSince1970: 0))
        #expect(try JSONDecoder().decode(CheckIn.self, from: JSONEncoder().encode(full)) == full)
    }

    @Test("Answers are complete only when all three are given, and the copy is as written")
    func completeAndCopy() {
        #expect(!WeekAnswers(hunger: .some).complete)
        #expect(WeekAnswers(hunger: .some, tiredness: .tired, keepGoing: .yes).complete)
        #expect(Hunger.allCases.map(\.label) == ["Not really", "Some", "A lot", "All the time"])
        #expect(Tiredness.allCases.map(\.label) == ["Fresh", "Fine", "Tired", "Wiped out"])
        #expect(KeepGoing.allCases.map(\.label) == ["Yes", "Not sure", "No"])
        #expect(WeekAnswers.hungerQuestion == "How hungry were you?")
        #expect(WeekAnswers.tirednessQuestion == "How tired?")
        #expect(WeekAnswers.keepGoingQuestion == "Can you keep going?")
    }
}
