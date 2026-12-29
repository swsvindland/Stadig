import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

@Suite("Vitamins and minerals")
struct MicronutrientTests {
    let today = Day(year: 2026, month: 3, day: 10)

    func entry(_ day: Day, _ name: String, kcal: Double, fiber: Double? = nil, sodium: Double? = nil, micros: [String: Double]? = nil) -> FoodEntry {
        FoodEntry(
            date: day.date().addingTimeInterval(12 * 3600), name: name, amountLabel: "1",
            nutrients: Nutrients(kcal: kcal, protein: 20, carbs: 30, fat: 10, fiber: fiber, sodium: sodium), micros: micros,
            source: .search)
    }

    @Test("targets follow sex, age and calories")
    func targets() {
        #expect(Micronutrients.target("iron", sex: .female, age: 30, kcal: 2000) == 18)
        #expect(Micronutrients.target("iron", sex: .female, age: 55, kcal: 2000) == 8)
        #expect(Micronutrients.target("iron", sex: .male, age: 30, kcal: 2000) == 8)
        #expect(Micronutrients.target("potassium", sex: .male, age: 30, kcal: 2000) == 3400)
        #expect(Micronutrients.target("calcium", sex: .female, age: 52, kcal: 2000) == 1200)
        #expect(Micronutrients.target("fiber", sex: .male, age: 30, kcal: 2500) == 35)
        #expect(Micronutrients.target("saturatedFat", sex: .male, age: 30, kcal: 2700) == 30)
        #expect(Micronutrients.target("caffeine", sex: .female, age: 30, kcal: 2000) == 400 && Caffeine.defaultLimit == 400)
        // Unspecified takes the higher target, so nothing is flagged that might be fine.
        #expect(Micronutrients.target("magnesium", sex: .unspecified, age: 40, kcal: 2000) == 420)
    }

    @Test("a nutrient short all week is flagged, with where it came from")
    func lowIsFlagged() throws {
        let days = (1...5).map { today.adding(days: -$0) }
        let entries = days.flatMap { day in
            [
                entry(day, "Pop-Tarts", kcal: 800, fiber: 2, sodium: 600, micros: ["potassium": 150, "calcium": 50]),
                entry(day, "Protein shake", kcal: 600, fiber: 1, sodium: 300, micros: ["potassium": 400, "calcium": 500]),
                entry(day, "Chicken and rice", kcal: 900, fiber: 3, sodium: 700, micros: ["potassium": 600, "calcium": 40]),
            ]
        }
        let report = MicroAnalyst.report(entries: entries, complete: Set(days), profile: profile(), kcal: 2300, today: today)
        #expect(report.days.count == 5)
        let potassium = try #require(report.reading("potassium"))
        #expect(potassium.status == .low && abs((potassium.daily ?? 0) - 1150) < 1 && potassium.coverage == 1)
        #expect(potassium.sources.first == "Chicken and rice")
        let fiber = try #require(report.reading("fiber"))
        #expect(fiber.status == .low, "6 g of 32")
        #expect(report.reading("sodium")?.status == .ok, "1,600 mg is under 2,300")
        // Fibre is the furthest short, so it leads.
        #expect(report.flagged.first?.nutrient.key == "fiber")
        #expect(report.flagged.contains { $0.nutrient.key == "calcium" }, "590 mg of 1,000 is 59%: low")
    }

    @Test("too little data says unknown, never low")
    func unknownNotLow() throws {
        let days = (1...4).map { today.adding(days: -$0) }
        // Packaged foods without a potassium value make up most of the calories.
        let entries = days.flatMap { day in
            [entry(day, "Granola bar", kcal: 1500), entry(day, "Banana", kcal: 100, micros: ["potassium": 420])]
        }
        let report = MicroAnalyst.report(entries: entries, complete: Set(days), profile: profile(), kcal: 2300, today: today)
        let potassium = try #require(report.reading("potassium"))
        #expect(potassium.status == .unknown && potassium.daily == nil && potassium.coverage < 0.1)
        #expect(!report.flagged.contains { $0.nutrient.key == "potassium" })
    }

    @Test("foods without a value are assumed like the ones with, so short isn't overstated")
    func scaledForCoverage() throws {
        let days = (1...3).map { today.adding(days: -$0) }
        let entries = days.flatMap { day in
            [entry(day, "Potato", kcal: 1000, micros: ["potassium": 1600]), entry(day, "Mystery bar", kcal: 1000)]
        }
        let reading = try #require(
            MicroAnalyst.report(
                entries: entries, complete: Set(days), profile: profile(), kcal: 2000,
                today: today
            ).reading("potassium"))
        #expect(reading.measured == 1600 && reading.coverage == 0.5 && reading.daily == 3200 && reading.status == .ok)
    }

    @Test("over a limit is flagged only on what was measured")
    func limits() throws {
        let days = (1...3).map { today.adding(days: -$0) }
        let entries = days.map { entry($0, "Ramen", kcal: 2000, sodium: 3800) }
        let report = MicroAnalyst.report(entries: entries, complete: Set(days), profile: profile(), kcal: 2000, today: today)
        #expect(report.reading("sodium")?.status == .high)
        #expect(report.flagged.contains { $0.nutrient.key == "sodium" })
    }

    @Test("nothing is flagged before three complete days, and partial days aren't read")
    func needsDays() {
        let days = [today.adding(days: -1), today.adding(days: -2)]
        let entries = days.map { entry($0, "Pop-Tarts", kcal: 2000, fiber: 2, micros: ["potassium": 100]) }
        let report = MicroAnalyst.report(
            entries: entries + [entry(today.adding(days: -3), "Half a day", kcal: 500, fiber: 0)],
            complete: Set(days), profile: profile(), kcal: 2000, today: today)
        #expect(report.days.count == 2 && report.flagged.isEmpty)
    }

    @Test("the analysis carries the report")
    func inAnalysis() {
        let eater = SimulatedEater(maintenance: 2500, startKg: 80)
        let run = eater.run(days: 10) { _, _ in 2400 }
        let state = MacroState(
            profile: profile(), settings: MacroSettings(assessmentStart: eater.start), entries: run.entries,
            weighIns: run.weighIns, dayStatus: run.statuses, today: eater.start.adding(days: 10))
        let a = MacroAnalyst.analyse(state)
        #expect(!a.micros.days.isEmpty)
        // The simulated foods list no vitamins: unknown, not low.
        #expect(a.micros.reading("potassium")?.status == .unknown)
    }

    @Test("foods with the same amount are named in the same order every time")
    func tiedFoodsKeepTheirOrder() {
        let days = (1...3).map { today.adding(days: -$0) }
        let names = ["Oats", "Beans", "Kale", "Almonds", "Tofu"]
        let entries = days.flatMap { day in names.map { entry(day, $0, kcal: 100, fiber: 2) } }
        for _ in 0..<20 {
            let report = MicroAnalyst.report(entries: entries, complete: Set(days), profile: profile(), kcal: 2300, today: today)
            #expect(report.reading("fiber")?.sources == ["Almonds", "Beans", "Kale"])
        }
    }

    /// Half the calories have to say how much is in them.
    @Test func aNutrientFewFoodsListIsUnknown() throws {
        let days = (1...3).map { today.adding(days: -$0) }
        func reading(listed: Double) throws -> NutrientReading {
            let entries = days.flatMap {
                [entry($0, "Rice", kcal: listed, micros: ["potassium": 100]), entry($0, "Mystery bar", kcal: 100 - listed)]
            }
            let report = MicroAnalyst.report(entries: entries, complete: Set(days), profile: profile(), kcal: 2000, today: today)
            return try #require(report.reading("potassium"))
        }
        let few = try reading(listed: 49)
        #expect(few.status == .unknown && few.daily == nil)
        let half = try reading(listed: 50)
        #expect(half.status == .low && half.daily == 200)
    }

    @Test func sodiumIsOverOnlyByWhatWasMeasured() throws {
        let days = (1...3).map { today.adding(days: -$0) }
        func sodium(_ listed: Double, of kcal: Double) throws -> NutrientReading {
            let entries = days.flatMap { [entry($0, "Ramen", kcal: kcal, sodium: listed), entry($0, "Mystery bar", kcal: 1_000 - kcal)] }
            let report = MicroAnalyst.report(entries: entries, complete: Set(days), profile: profile(), kcal: 2000, today: today)
            return try #require(report.reading("sodium"))
        }
        let estimated = try sodium(1_500, of: 500)
        #expect(estimated.daily == 3_000 && estimated.target == 2_300 && estimated.status == .ok, "3,000 mg only if the rest is as salty")
        #expect(try sodium(2_400, of: 200).status == .high, "over by what's listed, however little of the food lists it")
        #expect(try sodium(2_300, of: 1_000).status == .ok, "at the limit isn't over it")
    }

    /// So nothing is flagged that might be fine.
    @Test func unspecifiedTakesTheHigherTarget() {
        #expect(Micronutrients.target("iron", sex: .unspecified, age: 35, kcal: 2000) == 18)
        #expect(Micronutrients.target("magnesium", sex: .unspecified, age: 35, kcal: 2000) == 420)
        for nutrient in Micronutrients.all {
            for age in [nil, 25, 35, 51, 71] {
                let both = [BiologicalSex.male, .female].compactMap { Micronutrients.target(nutrient.key, sex: $0, age: age, kcal: 2000) }
                #expect(Micronutrients.target(nutrient.key, sex: .unspecified, age: age, kcal: 2000) == both.max(), "\(nutrient.key)")
            }
        }
    }

    /// The most a day that's still safe, for an adult of 35, 51 and 71, and whether only what supplements add counts.
    @Test func everyUpperLimitIsPinned() {
        let pinned: [String: (amounts: [Double], supplementsOnly: Bool)] = [
            "vitaminD": ([100, 100, 100], false), "calcium": ([2_500, 2_000, 2_000], false), "iron": ([45, 45, 45], false),
            "zinc": ([40, 40, 40], false), "magnesium": ([350, 350, 350], true), "vitaminB6": ([100, 100, 100], false),
            "folate": ([1_700, 1_700, 1_700], true), "selenium": ([400, 400, 400], false), "vitaminC": ([2_000, 2_000, 2_000], false),
            "copper": ([10, 10, 10], false), "manganese": ([11, 11, 11], false), "vitaminE": ([1_000, 1_000, 1_000], true),
            "niacin": ([35, 35, 35], true), "choline": ([3_500, 3_500, 3_500], false), "phosphorus": ([4_000, 4_000, 3_000], false),
        ]
        for nutrient in Micronutrients.all {
            let limits = [35, 51, 71].map { Micronutrients.upperLimit(nutrient.key, age: $0) }
            #expect(limits.compactMap { $0?.amount } == pinned[nutrient.key]?.amounts ?? [], "\(nutrient.key)")
            #expect(limits.allSatisfy { $0?.supplementsOnly == pinned[nutrient.key]?.supplementsOnly }, "\(nutrient.key)")
            #expect(Micronutrients.upperLimit(nutrient.key, age: nil)?.amount == pinned[nutrient.key]?.amounts[0], "35 when it isn't given")
        }
        #expect(Set(pinned.keys).isSubset(of: Micronutrients.all.map(\.key)))
    }

    @Test func foodAloneIsNeverOverTheSafeLimit() throws {
        let days = (1...3).map { today.adding(days: -$0) }
        let entries = days.map { entry($0, "Cod liver", kcal: 2000, micros: ["vitaminD": 150]) }
        func reading(_ supplements: [SupplementLog]) throws -> NutrientReading {
            let report = MicroAnalyst.report(
                entries: entries, supplements: supplements, complete: Set(days), profile: profile(), kcal: 2000, today: today)
            return try #require(report.reading("vitaminD"))
        }
        let food = try reading([])
        #expect(food.measured == 150 && food.upper == 100 && food.status == .ok && !food.overUpper)
        // With a supplement part of it, all of it counts.
        let drops = Supplement(
            facts: SupplementFacts(
                id: "custom:d", name: "Vitamin D", servingCount: 1, unit: "drop",
                ingredients: [SupplementIngredient(name: "Vitamin D3", amount: 5, unit: "mcg")], source: .label))
        let taken = days.map { SupplementLog(supplement: drops, doseID: nil, date: $0.date(), count: 1) }
        #expect(try reading(taken).overUpper)
        // One that was skipped counts for nothing, whatever it says it holds.
        var skipped = taken
        for n in skipped.indices { skipped[n].taken = false }
        #expect(try !reading(skipped).overUpper)
        // Past the limit comes before more than twice the day's sodium.
        let salty = days.map { entry($0, "Ramen", kcal: 2000, sodium: 6000, micros: ["vitaminD": 140]) }
        let report = MicroAnalyst.report(
            entries: salty, supplements: taken, complete: Set(days), profile: profile(), kcal: 2000, today: today)
        #expect(report.flagged.prefix(2).map(\.nutrient.key) == ["vitaminD", "sodium"])
    }
}
