import Foundation
import SystemCore

/// A supplement being typed in or changed: its label's lines, each known by an id of its own, and its doses. What's saved is ``tidied``.
public struct SupplementDraft: Hashable, Sendable {
    /// A Supplement Facts line being edited. Known by its place, one with the cursor in it would go on writing into the next once the
    /// line over it is deleted, or past the end.
    public struct Line: Hashable, Sendable, Identifiable {
        public var id: Int
        public var name: String
        public var amount: Double?
        public var unit: String

        /// An empty line, unless it's told more.
        public init(id: Int, name: String = "", amount: Double? = nil, unit: String = "mg") {
            self.id = id
            self.name = name
            self.amount = amount
            self.unit = unit
        }
    }

    /// What a line counts as.
    public enum LineNote: Hashable, Sendable {
        /// A nutrient, in the unit it's printed in.
        case counts(NutrientInfo)
        /// A nutrient, and how much of it in its own unit.
        case converts(Double, NutrientInfo)
        /// A part of omega-3.
        case omega3
        /// Calories' protein, carbs, fat or sugar.
        case macros
        /// Named, with an amount, and nothing Stadig Macro follows: it isn't kept.
        case untracked
    }

    public var supplement: Supplement
    public var lines: [Line]
    /// The next line's id. A deleted line's is never used again.
    public private(set) var nextLine: Int

    /// The units a serving is counted in.
    public static let units = [
        "capsule", "softgel", "tablet", "caplet", "gummy", "chewable", "lozenge", "scoop", "packet", "tsp", "tbsp", "g",
        "ml", "drop", "spray", "serving",
    ]
    /// The units a line's amount is in.
    public static let lineUnits = ["mg", "mcg", "g", "IU", "mcg DFE", "mcg RAE", "kcal", "CFU", "billion CFU", "ml"]
    /// The most of anything one dose is set to.
    public static let mostPerDose = 50.0

    public init(_ supplement: Supplement) {
        self.supplement = supplement
        lines = supplement.facts.ingredients.enumerated().map { Line(id: $0, name: $1.name, amount: $1.amount, unit: $1.unit) }
        nextLine = lines.count
    }

    /// One that was given out to be typed in, with its lines as they are by now and the `nextLine` it had.
    public init(_ supplement: Supplement, lines: [Line], nextLine: Int) {
        self.supplement = supplement
        self.lines = lines
        self.nextLine = max(nextLine, (lines.map(\.id).max() ?? -1) + 1)
    }

    /// A blank one to type in: a capsule, taken every morning.
    public static func new(id: UUID, now: Date) -> SupplementDraft {
        let facts = SupplementFacts(
            id: "custom:\(id.uuidString)", name: "", servingCount: 1, unit: "capsule", ingredients: [], source: .custom)
        return SupplementDraft(Supplement(id: id, facts: facts, updatedAt: now))
    }

    /// A supplement has a name and a time it's taken.
    public var canSave: Bool { !supplement.facts.name.trimmingCharacters(in: .whitespaces).isEmpty && !supplement.doses.isEmpty }

    /// Each line read again in case its name or unit changed, and only the ones Stadig Macro tracks
    /// kept: nothing else would count for anything.
    public var tidied: Supplement {
        var s = supplement
        s.facts.name = s.facts.name.trimmingCharacters(in: .whitespacesAndNewlines)
        s.facts.ingredients = lines.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty && $0.amount != nil }
            .map { SupplementIngredient(name: $0.name, amount: $0.amount, unit: $0.unit) }
            .filter(\.isTracked)
        s.facts.servingCount = SupplementFacts.heldServing(s.facts.servingCount)
        return s
    }

    /// What a serving counts for, as it would be saved: its calories from 1 up, and its nutrients in the order they're followed.
    public var counted: (kcal: Double?, nutrients: [(info: NutrientInfo, amount: Double)]) {
        let facts = tidied.facts
        let amounts = facts.amounts
        return (
            facts.nutrients.flatMap { $0.kcal >= 1 ? $0.kcal : nil },
            Micronutrients.all.compactMap { info in amounts[info.key].map { (info, $0) } }
        )
    }

    /// What a line counts as; nil while it has no name or amount, and for calories, whose line says it itself.
    public func note(_ line: Line) -> LineNote? {
        guard let amount = line.amount else { return nil }
        guard let read = SupplementIngredients.read(name: line.name, amount: amount, unit: line.unit) else {
            return line.name.trimmingCharacters(in: .whitespaces).isEmpty ? nil : .untracked
        }
        if let info = Micronutrients.info(read.key) {
            let printed = line.unit == info.unit.symbol || (line.unit == "mcg" && info.unit == .µg)
            return printed ? .counts(info) : .converts(read.value, info)
        }
        if SupplementIngredients.omega3Parts.contains(read.key) { return .omega3 }
        return ["protein", "carbs", "fat", "sugar"].contains(read.key) ? .macros : nil
    }

    public mutating func addLine() {
        lines.append(Line(id: nextLine))
        nextLine += 1
    }

    /// The first time of day that isn't used, else another in the evening, for as many and on the same days as the last.
    public mutating func addTime() {
        let used = Set(supplement.doses.map(\.time))
        let next = DoseTime.allCases.first { !used.contains($0) } ?? .evening
        supplement.doses.append(
            Dose(time: next, count: supplement.doses.last?.count ?? supplement.facts.servingCount, days: supplement.doses.last?.days ?? .everyDay))
    }

    /// Half a scoop or teaspoon; whole pills.
    public static func doseStep(unit: String) -> Double {
        ["scoop", "tsp", "tbsp", "g", "ml", "packet", "serving"].contains(unit) ? 0.5 : 1
    }

    /// The next count up; nil at the most.
    public static func count(after count: Double, unit: String) -> Double? {
        StepControl.next(after: count, by: doseStep(unit: unit), from: doseStep(unit: unit), to: mostPerDose)
    }

    /// The next count down; nil at one step, the least there is.
    public static func count(before count: Double, unit: String) -> Double? {
        StepControl.next(before: count, by: doseStep(unit: unit), from: doseStep(unit: unit), to: mostPerDose)
    }

    /// How many of `count` lines show: ten of more than twelve, until all are asked for.
    public static func shownLines(_ count: Int, all: Bool) -> Int { all || count <= 12 ? count : 10 }
}
