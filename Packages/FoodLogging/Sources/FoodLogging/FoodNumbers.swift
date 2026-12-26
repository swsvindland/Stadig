import FoodDatabase
import Foundation

/// A food's name and numbers for an amount, as "Your numbers" has them: what its fields open with, and the food with what's typed.
public struct FoodNumbers: Sendable, Equatable {
    /// The fields as they're typed.
    public struct Fields: Hashable, Sendable {
        public var name, brand, kcal, protein, carbs, fat: String

        public init(name: String = "", brand: String = "", kcal: String = "", protein: String = "", carbs: String = "", fat: String = "") {
            self.name = name
            self.brand = brand
            self.kcal = kcal
            self.protein = protein
            self.carbs = carbs
            self.fat = fat
        }
    }

    public let food: Food
    /// The amount the numbers are for.
    public let count: Double
    public let unit: PortionUnit

    /// For the amount on screen, unless it's counted in calories, which are what's changing, or is nothing: then 100 g (or ml), or one
    /// serving.
    public init(food: Food, count: Double, unit: PortionUnit) {
        self.food = food
        guard unit.kind == .energy || count <= 0, let basis = FoodUnits.units(for: food).first(where: { $0.id == food.basis.rawValue }) else {
            (self.count, self.unit) = (count, unit)
            return
        }
        (self.count, self.unit) = (food.basis == .serving ? 1 : 100, basis)
    }

    /// The amount as an entry says it: "1 serving · 28 g".
    public var per: String { FoodUnits.entryLabel(for: food, count: count, unit: unit) }

    /// The fields as they open, by `text`, which writes a number with at most so many decimals: calories in whole ones, the rest to a tenth.
    public func opened(_ text: (_ value: Double, _ digits: Int) -> String) -> Fields {
        let n = FoodUnits.nutrients(food, count: count, unit: unit)
        return Fields(
            name: food.name, brand: food.brand ?? "", kcal: text(n.kcal, 0), protein: text(n.protein, 1), carbs: text(n.carbs, 1),
            fat: text(n.fat, 1))
    }

    /// The number fields that hold something `number` can't read, or less than nothing. One left blank isn't among them. `number` has to
    /// give nil for a blank, for what isn't a number and for more than a million, as `FoodUnits.parseCount` does: from one that gives 0
    /// for those, nothing is ever wrong here.
    public func refused(_ typed: Fields, number: (String) -> Double?) -> [WritableKeyPath<Fields, String> & Sendable] {
        let fields: [WritableKeyPath<Fields, String> & Sendable] = [\.kcal, \.protein, \.carbs, \.fat]
        return fields.filter { field in
            !Self.isBlank(typed[keyPath: field]) && !(number(typed[keyPath: field]).map { $0 >= 0 && $0.isFinite } ?? false)
        }
    }

    /// The food with what's typed; nil without a name or calories, or with a number that isn't one. Nil too, with nothing in `refused`,
    /// when the amount is so small that a number comes to more than a million for 100 g: `tooMuch` says so. `number` gives nil for the
    /// same as in `refused`: from one that gives 0, "abc" under Calories would be saved as none.
    public func corrected(_ typed: Fields, number: (String) -> Double?) -> Food? {
        let name = typed.name.trimmingCharacters(in: .whitespaces)
        let brand = typed.brand.trimmingCharacters(in: .whitespaces)
        // A macro left blank is none, as on a label that doesn't list it.
        func macro(_ text: String) -> Double? { Self.isBlank(text) ? 0 : number(text) }
        guard !name.isEmpty, let kcal = number(typed.kcal), let protein = macro(typed.protein), let carbs = macro(typed.carbs),
            let fat = macro(typed.fat), var edited = food.correcting(kcal: kcal, protein: protein, carbs: carbs, fat: fat, count: count, unit: unit)
        else { return nil }
        edited.name = name
        edited.brand = brand.isEmpty ? nil : brand
        return edited
    }

    /// What to say when every field reads and the food still can't be saved: no food has that much in this amount. Nil for anything else
    /// there is to put right, which the fields show themselves.
    public func tooMuch(_ typed: Fields, number: (String) -> Double?) -> String? {
        guard refused(typed, number: number).isEmpty, !Self.isBlank(typed.name), !Self.isBlank(typed.kcal),
            corrected(typed, number: number) == nil
        else { return nil }
        return "No food has that much in so little. Choose a larger amount, then type its numbers."
    }

    private static func isBlank(_ text: String) -> Bool { text.trimmingCharacters(in: .whitespaces).isEmpty }
}

/// What saving a food's numbers writes: one of the person's own is changed in place, and a catalog's gets a correction under its own id,
/// which its barcode, searches and Log Again use from then on. Entries already logged keep their numbers.
public enum FoodSave: Sendable, Equatable {
    case own(CustomFoodRecord)
    case correction(FoodCorrection)

    public init(_ food: Food, at stamp: Date) {
        if let id = CustomFoodRecord.recordID(fromFoodID: food.id) {
            self = .own(CustomFoodRecord(id: id, food: food, updatedAt: stamp))
        } else {
            self = .correction(FoodCorrection(food: food, updatedAt: stamp))
        }
    }

    /// The food as it's saved.
    public var food: Food {
        switch self {
        case .own(let record): record.food
        case .correction(let correction): correction.food
        }
    }
}
