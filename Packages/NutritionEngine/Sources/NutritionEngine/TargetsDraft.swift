import Foundation

/// The numbers on the targets sheet as they're changed, kept in step: the grams add up to the calories,
/// and the calories move carbs and fat, never protein (`MacroTargets`).
public struct TargetsDraft: Hashable, Sendable {
    public enum Field: String, CaseIterable, Sendable { case kcal, protein, carbs, fat }

    public var numbers: MacroTargets
    /// The numbers as they were when the calories began to change, which each keystroke and step of
    /// the calories works from, so typing "2" on the way to "2400" doesn't lose how carbs and fat split.
    public var base: MacroTargets?

    public init(_ numbers: MacroTargets, base: MacroTargets? = nil) {
        self.numbers = numbers
        self.base = base
    }

    public func value(_ field: Field) -> Double {
        switch field {
        case .kcal: numbers.kcal
        case .protein: numbers.protein
        case .carbs: numbers.carbs
        case .fat: numbers.fat
        }
    }

    /// A field's text as it's typed. `read` is the app's number reader (`FoodUnits.parseCount`), and a text
    /// it can't read changes nothing.
    public mutating func type(_ text: String, in field: Field, read: (String) -> Double?) {
        if field == .kcal {
            // Whole calories: a grouping mark typed or left in is ignored rather than read as a point.
            guard let kcal = read(text.filter { !",.'\u{00A0}\u{202F} ".contains($0) }) else { return }
            let from = base ?? numbers
            base = from
            numbers = from.calories(kcal)
        } else if let grams = read(text) {
            set(field, grams)
        }
    }

    /// − or +: 50 kcal, or 5 g, onto round numbers. Calories move carbs and fat from where they
    /// were when the calories began to change.
    public mutating func nudge(_ field: Field, by direction: Double) {
        if field == .kcal {
            let from = base ?? numbers
            base = from
            numbers = from.calories(OwnTargets.stepped(numbers.kcal, by: direction, step: OwnTargets.kcalStep))
        } else {
            set(field, OwnTargets.stepped(value(field), by: direction, step: OwnTargets.gramStep))
        }
    }

    /// Back to the numbers beside it: the plan's, the assessment's maintenance or the starting point.
    public mutating func start(from reference: MacroTargets) {
        base = nil
        numbers = reference
    }

    /// A macro's grams, the calories following.
    private mutating func set(_ field: Field, _ grams: Double) {
        base = nil
        numbers = MacroTargets.grams(
            protein: field == .protein ? grams : numbers.protein, carbs: field == .carbs ? grams : numbers.carbs,
            fat: field == .fat ? grams : numbers.fat)
    }

    /// Why these can't be saved, in a line; nil when they can (`OwnTargets.problem`).
    public var problem: String? { OwnTargets.problem(numbers) }

    /// How many whole calories over `reference` these are, under it below 0. At 0 they're the same as
    /// it, by the calories.
    public func gap(from reference: MacroTargets) -> Double { (numbers.kcal - reference.kcal).rounded() }
}
