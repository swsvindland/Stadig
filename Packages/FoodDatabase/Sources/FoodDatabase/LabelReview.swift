import Foundation
import SystemCore

/// What was read of a food's label, by a scan or from a photo.
public struct ScannedLabel: Sendable {
    /// The parsed panel, per serving; nil when no panel could be read.
    public var reading: LabelReading?
    /// The text read, top to bottom, each printed row joined left to right.
    public var lines: [String]
    /// What the product seems to be called: the panel itself rarely names it.
    public var suggestedName: String?
    public var brand: String?

    public init(reading: LabelReading?, lines: [String], suggestedName: String?, brand: String?) {
        self.reading = reading
        self.lines = lines
        self.suggestedName = suggestedName
        self.brand = brand
    }
}

/// A label's numbers on their way to being a food of the person's own: what the fields open with, what to look at again, and the food a save
/// makes. The sentences are the app's.
public struct LabelReview: Sendable {
    /// The fields, as typed.
    public struct Fields: Hashable, Sendable {
        public var name: String
        public var brand: String
        public var kcal: String
        public var protein: String
        public var carbs: String
        public var fat: String

        public init(name: String = "", brand: String = "", kcal: String = "", protein: String = "", carbs: String = "", fat: String = "") {
            self.name = name
            self.brand = brand
            self.kcal = kcal
            self.protein = protein
            self.carbs = carbs
            self.fat = fat
        }

        /// The numbers by key, in the order they're shown.
        var numbers: [(key: String, text: String)] { [("kcal", kcal), ("protein", protein), ("carbs", carbs), ("fat", fat)] }
    }

    /// Something to double-check, in the order to say it.
    public enum Note: Hashable, Sendable {
        /// These of the four numbers weren't read, by key.
        case unread([String])
        /// The calories were worked out from the macros.
        case estimated
        /// The calories don't add up from the macros.
        case dontAddUp
        /// A part is more than its total, like sugars over carbs.
        case partOverTotal
        /// The one that's always there: check the numbers against the label.
        case check
    }

    /// What the numbers are per.
    public enum Serving: Hashable, Sendable {
        case serving
        /// The measure as the label has it: "2/3 cup".
        case named(String)
        case grams(Double)
        case milliliters(Double)
    }

    public let label: ScannedLabel
    public let barcode: String?

    public init(_ label: ScannedLabel, barcode: String?) {
        self.label = label
        self.barcode = barcode
    }

    /// The fields as the review opens, with numbers written by `text`, which is given how many decimals to show: as many as a label prints,
    /// since what stands there is what's saved, and a spray has 0.25 g of fat and a gel 112.5 calories. A number the label didn't give is 0;
    /// ``notes`` says which those are.
    public func opened(_ text: (_ value: Double, _ digits: Int) -> String) -> Fields {
        var fields = Fields(name: label.suggestedName ?? "", brand: label.brand ?? "")
        if let nutrients = label.reading?.nutrients {
            fields.kcal = text(nutrients.kcal, 1)
            fields.protein = text(nutrients.protein, 3)
            fields.carbs = text(nutrients.carbs, 3)
            fields.fat = text(nutrients.fat, 3)
        }
        return fields
    }

    public var notes: [Note] {
        guard let reading = label.reading else { return [.check] }
        var notes: [Note] = []
        let unread = reading.missing.filter { ["kcal", "protein", "carbs", "fat"].contains($0) }
        if !unread.isEmpty { notes.append(.unread(unread)) }
        if reading.estimatedCalories { notes.append(.estimated) }
        if reading.warnings.contains(.caloriesMismatch) { notes.append(.dontAddUp) }
        if reading.warnings.contains(.partOverTotal) { notes.append(.partOverTotal) }
        return notes + [.check]
    }

    public var serving: Serving {
        guard let reading = label.reading else { return .serving }
        if let measure = reading.servingLabel { return .named(measure) }
        if let grams = reading.servingGrams { return .grams(grams) }
        if let milliliters = reading.servingMilliliters { return .milliliters(milliliters) }
        return .serving
    }

    /// The numbers typed that aren't numbers, by key. An empty field isn't one of them.
    public func refused(_ typed: Fields, number: (String) -> Double?) -> [String] {
        typed.numbers.filter { !Self.isBlank($0.text) && number($0.text) == nil }.map(\.key)
    }

    /// Whether a save makes a food of the fields, for its button: with a panel behind them, a name and calories, and no number that isn't one.
    /// Fat, carbs and protein can be left empty.
    public func canSave(_ typed: Fields, number: (String) -> Double?) -> Bool {
        label.reading != nil && !Self.isBlank(typed.name) && !Self.isBlank(typed.kcal) && refused(typed, number: number).isEmpty
    }

    /// The food a save makes of the fields, or nil when it can't (``canSave(_:number:)``). Fat, carbs and protein left empty are none. The rest
    /// of the label goes along as it was read. Saved again, it's the same food when `id` is.
    public func food(_ typed: Fields, id: String, number: (String) -> Double?) -> Food? {
        guard canSave(typed, number: number), var reading = label.reading else { return nil }
        func value(_ text: String) -> Double { Self.isBlank(text) ? 0 : number(text) ?? 0 }
        reading.nutrients.kcal = value(typed.kcal)
        reading.nutrients.protein = value(typed.protein)
        reading.nutrients.carbs = value(typed.carbs)
        reading.nutrients.fat = value(typed.fat)
        var food = reading.food(name: typed.name, brand: typed.brand, barcode: barcode)
        food.id = id
        return food
    }

    private static func isBlank(_ text: String) -> Bool { text.allSatisfy(\.isWhitespace) }
}
