import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What the supplement editor holds and saves, on every platform.
struct SupplementDraftTests {
    private let now = Date(timeIntervalSince1970: 1_780_000_000)

    private func draft(_ lines: [(String, Double?, String)], name: String = "Fish oil", serving: Double = 2, doses: [Dose] = []) -> SupplementDraft {
        let facts = SupplementFacts(
            id: "custom:1", name: name, servingCount: serving, unit: "softgel",
            ingredients: lines.map { SupplementIngredient(name: $0.0, amount: $0.1, unit: $0.2) }, source: .custom)
        return SupplementDraft(Supplement(id: UUID(), facts: facts, doses: doses, updatedAt: now))
    }

    private func info(_ key: String) throws -> NutrientInfo { try #require(Micronutrients.info(key)) }

    @Test func aNewOneIsACapsuleEachMorning() throws {
        let id = UUID()
        let new = SupplementDraft.new(id: id, now: now)
        #expect(new.supplement.id == id && new.supplement.updatedAt == now && !new.supplement.paused)
        #expect(new.supplement.facts == SupplementFacts(id: "custom:\(id.uuidString)", name: "", ingredients: [], source: .custom))
        #expect(new.lines.isEmpty && !new.canSave)
        let dose = try #require(new.supplement.doses.first)
        #expect(new.supplement.doses.count == 1 && dose.time == .morning && dose.count == 1 && dose.days == .everyDay)
    }

    @Test func aNameAndATimeAreEnoughToSave() {
        var draft = draft([])
        #expect(draft.canSave)
        draft.supplement.facts.name = "  "
        #expect(!draft.canSave)
        draft.supplement.facts.name = "Zinc"
        draft.supplement.doses = []
        #expect(!draft.canSave)
    }

    /// Android's page has the draft while it's typed in, and gives it back with each question. A line's id goes on being its own.
    @Test func oneThatWasGivenOutGoesOnWhereItWas() {
        var here = draft([("EPA", 650, "mg"), ("DHA", 450, "mg")])
        here.addLine()
        here.lines.removeAll { $0.id == 2 }
        here.lines[1].name = "Zinc"
        var back = SupplementDraft(here.supplement, lines: here.lines, nextLine: here.nextLine)
        #expect(back == here && back.tidied == here.tidied)
        back.addLine()
        #expect(back.lines.map(\.id) == [0, 1, 3], "the one that was deleted had 2")
        // A number that's behind the lines themselves would give one of them a second time.
        var behind = SupplementDraft(here.supplement, lines: here.lines, nextLine: 0)
        behind.addLine()
        #expect(behind.lines.map(\.id) == [0, 1, 2])
    }

    // MARK: What's saved

    /// Saving tidies what was typed and leaves the rest: the id it's kept under, when it's taken, whether it's paused, every line, and
    /// two of one nutrient.
    @Test func savingKeepsTheRest() {
        let names = [
            "Vitamin C", "Thiamin", "Riboflavin", "Niacin", "Vitamin B6", "Calcium", "Iron", "Magnesium", "Magnesium", "Zinc", "Copper", "EPA", "DHA",
        ]
        let facts = SupplementFacts(
            id: "dsld:1", name: "Night mix", brand: "Own", barcode: "00000000000017", servingCount: 3, unit: "scoop",
            ingredients: names.enumerated().map { SupplementIngredient(name: $1, amount: Double($0 + 1), unit: "mg") }, source: .dsld)
        let supplement = Supplement(
            id: UUID(), facts: facts, doses: [Dose(time: .evening, count: 3, days: .trainingDays), Dose(time: .bedtime, count: 1)], paused: true,
            updatedAt: now)
        let draft = SupplementDraft(supplement)
        #expect(draft.lines.count == 13 && draft.tidied == draft.supplement && draft.supplement == supplement)
    }

    @Test func onlyTrackedLinesAreKept() {
        var draft = draft([("Vitamin D3", 1_000, "IU"), ("Ashwagandha", 600, "mg"), ("Zinc", nil, "mg"), ("EPA", 650, "mg")], name: " Night mix \n")
        draft.addLine()
        draft.lines.append(SupplementDraft.Line(id: 99, name: "  ", amount: 5, unit: "mg"))
        let kept = draft.tidied.facts
        #expect(kept.name == "Night mix")
        #expect(kept.ingredients.map(\.name) == ["Vitamin D3", "EPA"])
        #expect(kept.amounts["vitaminD"] == 25)
        #expect(draft.lines.count == 6, "and the lines being edited stay as they are")
    }

    /// What a line said it was before its name was changed counts for nothing.
    @Test func aRenamedLineIsReadAgain() throws {
        var draft = draft([("Zinc", 11, "mg")])
        draft.lines[0].name = "Magnesium"
        #expect(draft.tidied.facts.amounts == ["magnesium": 11])
        draft.lines[0].unit = "g"
        #expect(draft.tidied.facts.amounts == ["magnesium": 11_000])
        let counted = draft.counted.nutrients
        #expect(try counted.map(\.info) == [info("magnesium")] && counted.map(\.amount) == [11_000])
    }

    /// What a dose holds is its count divided by the serving's. "NaN" and "∞" can be typed, and neither can be written.
    @Test func aServingNoLabelHasIsOne() {
        var draft = draft([])
        for (typed, saved) in [(0.0, 1.0), (-2, 1), (0.5, 0.5), (3, 3), (0.0005, 1), (0.001, 0.001), (1_000_000, 1_000_000)]
            + [(1_000_001, 1), (.infinity, 1), (.nan, 1)]
        {
            draft.supplement.facts.servingCount = typed
            #expect(draft.tidied.facts.servingCount == saved)
        }
    }

    @Test func aServingsCaloriesAndNutrients() throws {
        let gummy = draft([("Zinc", 11, "mg"), ("Calories", 10, "kcal"), ("Vitamin D3", 1_000, "IU")]).counted
        #expect(gummy.kcal == 10)
        #expect(try gummy.nutrients.map(\.info) == [info("zinc"), info("vitaminD")].sorted(by: listed))
        #expect(draft([("Calories", 0.5, "kcal")]).counted.kcal == nil, "under one is none")
        // Two grams of fat are calories too, when the label doesn't say how many.
        #expect(draft([("Total Fat", 2, "g")]).counted.kcal == 18)
        let nothing = draft([("Ashwagandha", 600, "mg")]).counted
        #expect(nothing.kcal == nil && nothing.nutrients.isEmpty)
    }

    private func listed(_ a: NutrientInfo, _ b: NutrientInfo) -> Bool {
        (Micronutrients.all.firstIndex(of: a) ?? 0) < (Micronutrients.all.firstIndex(of: b) ?? 0)
    }

    // MARK: The lines

    @Test func whatALineCountsAs() throws {
        func note(_ name: String, _ amount: Double?, _ unit: String) -> SupplementDraft.LineNote? {
            draft([]).note(SupplementDraft.Line(id: 0, name: name, amount: amount, unit: unit))
        }
        let (vitaminD, zinc, caffeine) = (try info("vitaminD"), try info("zinc"), try info("caffeine"))
        #expect(try note("Vitamin A", 3_000, "IU") == .converts(3_000 * 0.3, info("vitaminA")), "with how much that is")
        #expect(note("Zinc", 11, "mg") == .counts(zinc))
        #expect(note("Vitamin D3", 25, "mcg") == .counts(vitaminD), "mcg is µg, as labels write it")
        #expect(note("Vitamin D3", 1_000, "IU") == .converts(25, vitaminD))
        #expect(note("Zinc", 0.011, "g") == .converts(11, zinc))
        for part in ["EPA", "DHA", "DPA"] { #expect(note(part, 650, "mg") == .omega3) }
        for macro in ["Protein", "Total Carbohydrate", "Total Fat", "Total Sugars"] { #expect(note(macro, 2, "g") == .macros, "\(macro)") }
        #expect(note("Calories", 10, "kcal") == nil)
        #expect(note("Caffeine", 95, "mg") == .counts(caffeine))
        #expect(note("Ashwagandha", 600, "mg") == .untracked && note("Zinc", 5, "CFU") == .untracked)
        #expect(note("Ashwagandha", nil, "mg") == nil && note("  ", 5, "mg") == nil, "still being typed")
    }

    /// A field with the cursor in it writes to its line, wherever that has got to.
    @Test func aLinesIdIsNeverUsedAgain() {
        var draft = draft([("Zinc", 11, "mg"), ("EPA", 650, "mg")])
        let second = draft.lines[1].id
        draft.lines.remove(at: 0)
        #expect(draft.lines.map(\.id) == [second])
        draft.addLine()
        draft.lines.removeLast()
        draft.addLine()
        #expect(Set(draft.lines.map(\.id)).count == 2 && draft.lines.last?.id == 3)
        #expect(draft.lines.last == SupplementDraft.Line(id: 3, name: "", amount: nil, unit: "mg"))
    }

    @Test func tenOfMoreThanTwelveLines() {
        #expect([0, 10, 12, 13, 40].map { SupplementDraft.shownLines($0, all: false) } == [0, 10, 12, 10, 10])
        #expect(SupplementDraft.shownLines(40, all: true) == 40)
    }

    // MARK: The doses

    @Test func addATimeTakesTheNextOne() {
        var draft = draft([], doses: [Dose(time: .midday, count: 3, days: .trainingDays)])
        for _ in 0..<5 { draft.addTime() }
        #expect(draft.supplement.doses.map(\.time) == [.midday, .morning, .afternoon, .evening, .bedtime, .evening])
        #expect(draft.supplement.doses.allSatisfy { $0.count == 3 && $0.days == .trainingDays }, "as the one before")
        draft.supplement.doses = [Dose(time: .morning, count: 1), Dose(time: .midday, count: 3, days: .trainingDays)]
        draft.addTime()
        #expect(draft.supplement.doses.last?.count == 3 && draft.supplement.doses.last?.days == .trainingDays, "the last and not the first")
        // With none left to go by, the label's serving, every day.
        draft.supplement.doses = []
        draft.addTime()
        #expect(draft.supplement.doses.map(\.count) == [2] && draft.supplement.doses.map(\.days) == [.everyDay])
    }

    @Test func aScoopGoesByHalves() {
        func up(_ count: Double, _ unit: String) -> Double? { SupplementDraft.count(after: count, unit: unit) }
        func down(_ count: Double, _ unit: String) -> Double? { SupplementDraft.count(before: count, unit: unit) }
        for unit in ["scoop", "tsp", "tbsp", "g", "ml", "packet", "serving"] { #expect(SupplementDraft.doseStep(unit: unit) == 0.5) }
        for unit in ["capsule", "gummy", "drop", "spray"] { #expect(SupplementDraft.doseStep(unit: unit) == 1) }
        #expect(up(1, "scoop") == 1.5 && down(1, "scoop") == 0.5 && down(0.5, "scoop") == nil)
        #expect(up(1, "capsule") == 2 && down(2, "capsule") == 1 && down(1, "capsule") == nil)
        #expect(up(49.5, "g") == 50 && up(50, "g") == nil && up(49.5, "capsule") == 50)
        // From a label, or an older copy: back into what the control sets.
        #expect(down(80, "ml") == 50 && up(80, "ml") == nil && up(0.25, "capsule") == 1.25 && down(0.25, "capsule") == nil)
    }
}
