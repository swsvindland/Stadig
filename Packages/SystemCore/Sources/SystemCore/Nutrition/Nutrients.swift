import Foundation

/// Energy and nutrients for an amount of food. Both apps count food the same way.
/// Food logged for later, as the widgets and complications need it: they run with the app closed,
/// so they hold what's coming and count it from its time themselves.
public struct LaterFood: Hashable, Codable, Sendable {
    public var date: Date
    public var nutrients: Nutrients
    /// Enough to count as a meal, which ends a fast.
    public var isMeal: Bool

    public init(date: Date, nutrients: Nutrients, isMeal: Bool) {
        self.date = date
        self.nutrients = nutrients
        self.isMeal = isMeal
    }
}

public struct Nutrients: Hashable, Codable, Sendable {
    public var kcal: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double
    public var fiber: Double?
    public var sugar: Double?
    public var saturatedFat: Double?
    /// Milligrams.
    public var sodium: Double?

    public init(
        kcal: Double, protein: Double, carbs: Double, fat: Double, fiber: Double? = nil, sugar: Double? = nil,
        saturatedFat: Double? = nil, sodium: Double? = nil
    ) {
        self.kcal = kcal
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.fiber = fiber
        self.sugar = sugar
        self.saturatedFat = saturatedFat
        self.sodium = sodium
    }

    public static let zero = Nutrients(kcal: 0, protein: 0, carbs: 0, fat: 0)

    /// Energy from the macros (Atwater: 4/4/9), for checking a label or a guess.
    public var macroKcal: Double { protein * 4 + carbs * 4 + fat * 9 }

    public func scaled(_ factor: Double) -> Nutrients {
        Nutrients(
            kcal: kcal * factor, protein: protein * factor, carbs: carbs * factor, fat: fat * factor,
            fiber: fiber.map { $0 * factor }, sugar: sugar.map { $0 * factor },
            saturatedFat: saturatedFat.map { $0 * factor }, sodium: sodium.map { $0 * factor })
    }

    public static func + (a: Nutrients, b: Nutrients) -> Nutrients {
        func add(_ x: Double?, _ y: Double?) -> Double? { x == nil && y == nil ? nil : (x ?? 0) + (y ?? 0) }
        return Nutrients(
            kcal: a.kcal + b.kcal, protein: a.protein + b.protein, carbs: a.carbs + b.carbs, fat: a.fat + b.fat,
            fiber: add(a.fiber, b.fiber), sugar: add(a.sugar, b.sugar),
            saturatedFat: add(a.saturatedFat, b.saturatedFat), sodium: add(a.sodium, b.sodium))
    }

    public static func sum(_ list: [Nutrients]) -> Nutrients { list.reduce(.zero, +) }
}

extension Nutrients {
    /// As they were written, within a million of each. A tonne of food has fewer calories than ten million, and nothing anybody logs
    /// comes near; what a damaged backup holds past that, or added up to it, is no whole number, which every screen says it as.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kcal = Self.held(try c.decode(Double.self, forKey: .kcal))
        protein = Self.held(try c.decode(Double.self, forKey: .protein))
        carbs = Self.held(try c.decode(Double.self, forKey: .carbs))
        fat = Self.held(try c.decode(Double.self, forKey: .fat))
        fiber = try c.decodeIfPresent(Double.self, forKey: .fiber).map(Self.held)
        sugar = try c.decodeIfPresent(Double.self, forKey: .sugar).map(Self.held)
        saturatedFat = try c.decodeIfPresent(Double.self, forKey: .saturatedFat).map(Self.held)
        sodium = try c.decodeIfPresent(Double.self, forKey: .sodium).map(Self.held)
    }

    /// An amount of a nutrient, in its own unit, within a million either way.
    public static func held(_ amount: Double) -> Double { clamp(amount, -1_000_000, 1_000_000) }

    /// An amount of food, water or supplement, within a million grams, millilitres or units. Under a thousandth is none: a label's
    /// numbers are divided by it, and came to one past any.
    public static func heldAmount(_ amount: Double) -> Double { abs(amount) < 0.001 ? 0 : held(amount) }
}
