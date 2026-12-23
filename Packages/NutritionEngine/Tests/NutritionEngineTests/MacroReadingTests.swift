import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// How records are read: which settings, profile and plan count, and the order each kind comes back in.
@Suite("Reading the records")
struct MacroReadingTests {
    /// Hours after a fixed moment in January 2027.
    func at(_ hours: Int) -> Date { Date(timeIntervalSince1970: 1_800_000_000 + Double(hours) * 3600) }

    // MARK: Which one counts

    @Test func theSettingsSetUpFirstCount() {
        let first = MacroSettings(id: UUID(), onboardedAt: at(0), updatedAt: at(0))
        let second = MacroSettings(id: MacroSettings.singletonID, onboardedAt: at(24), updatedAt: at(48))
        #expect(MacroReading.settings([second, first]) == first)
        #expect(MacroReading.settings([second, first]) == MacroSettings.inForce([second, first]))
    }

    @Test func noSettingsAreNewOnesUnderTheFixedID() {
        let settings = MacroReading.settings([])
        #expect(settings.id == MacroSettings.singletonID)
        #expect(settings.onboardedAt == nil && settings.assessmentStart == nil)
    }

    @Test func theFirstProfileAndPlanCount() {
        let person = profile()
        #expect(MacroReading.profile([ProfileRecord(person)]) == person)
        #expect(MacroReading.profile([]) == nil)
        // The store hands records over newest first, so the first is the newest.
        let newer = PhasePlan(phases: [], headline: "Newer", reasons: [], confidence: nil, arc: "", created: at(1), updatedAt: at(1))
        let older = PhasePlan(phases: [], headline: "Older", reasons: [], confidence: nil, arc: "", created: at(0), updatedAt: at(0))
        #expect(MacroReading.plan([newer, older]) == newer)
        #expect(MacroReading.plan([]) == nil)
    }

    // MARK: Order

    @Test func checkInsComeByDayThenOldestFirst() {
        let monday = Day(year: 2026, month: 12, day: 14)
        func checkIn(_ day: Day, updatedAt: Date) -> CheckIn {
            CheckIn(
                day: day, expenditure: 2_600, kcal: 2_200, protein: 170, carbs: 230, fat: 70, status: .updated, reason: "", updatedAt: updatedAt)
        }
        let nine = checkIn(monday, updatedAt: at(9))
        let ten = checkIn(monday, updatedAt: at(10))
        // The day before's was edited last, and still comes first.
        let before = checkIn(monday.adding(days: -1), updatedAt: at(20))
        #expect(MacroReading.checkIns([ten, nine, before]) == [before, nine, ten])
    }

    @Test func eachKindReadsInItsOrder() {
        let entries = [3, 1, 2].map {
            FoodEntry(date: at($0), name: "Food \($0)", amountLabel: "1", nutrients: .zero, source: .search, updatedAt: at(0))
        }
        #expect(MacroReading.entries(entries).map(\.name) == ["Food 1", "Food 2", "Food 3"])

        let weighIns = [3, 1, 2].map { WeighIn(date: at($0), kg: Double($0), updatedAt: at(0)) }
        #expect(MacroReading.weighIns(weighIns).map(\.kg) == [1, 2, 3])

        let water = [3, 1, 2].map { WaterLog(date: at($0), ml: Double($0), updatedAt: at(0)) }
        #expect(MacroReading.water(water).map(\.ml) == [1, 2, 3])

        let fasts = [3, 1, 2].map { Fast(start: at($0), goalHours: Double($0), updatedAt: at(0)) }
        #expect(MacroReading.fasts(fasts).map(\.goalHours) == [1, 2, 3])

        let vitamin = supplement("Vitamin D")
        let doses = [3, 1, 2].map { SupplementLog(supplement: vitamin, doseID: nil, date: at($0), count: Double($0), updatedAt: at(0)) }
        #expect(MacroReading.supplementLogs(doses).map(\.count) == [1, 2, 3])
    }

    @Test func supplementsSortTheWayAPersonDoes() {
        let stack = [supplement("Vitamin 10"), supplement("Vitamin 9")]
        #expect(MacroReading.supplements(stack).map(\.name) == ["Vitamin 9", "Vitamin 10"])
    }

    func supplement(_ name: String) -> Supplement {
        Supplement(facts: SupplementFacts(id: "dsld:\(name)", name: name, servingCount: 1, unit: "capsule", ingredients: [], source: .dsld))
    }

    // MARK: Set up

    @Test func setUpTakesAProfileAndAFinishedSetup() {
        let started = MacroSettings(id: MacroSettings.singletonID, updatedAt: at(0))
        let finished = MacroSettings(id: MacroSettings.singletonID, onboardedAt: at(0), updatedAt: at(0))
        #expect(!MacroReading.onboarded(profile: profile(), settings: started))
        #expect(!MacroReading.onboarded(profile: nil, settings: finished))
        #expect(MacroReading.onboarded(profile: profile(), settings: finished))
    }
}
