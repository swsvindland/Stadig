import Foundation
import SystemCore

/// What to buy of something, by weight or volume, in the unit it's said in: 1.4 kg, 450 g, 1.5 L; pounds, ounces and cups for imperial.
public struct ShopAmount: Hashable, Sendable {
    public enum Unit: String, Sendable, CaseIterable {
        case g, kg, ml, l, oz, lb, cups
    }

    /// Whole in grams, millilitres and ounces, and to the half in cups. Kilograms, litres and pounds are as they come out, to be said with a
    /// decimal at most.
    public var value: Double
    public var unit: Unit

    public init(grams: Double, liquid: Bool, unit: WeightUnit) {
        if liquid {
            if unit == .lb {
                (value, self.unit) = ((grams / 240 * 2).rounded() / 2, .cups)
            } else {
                (value, self.unit) = grams >= 1000 ? (grams / 1000, .l) : (grams.rounded(.towardZero), .ml)
            }
        } else if unit == .lb {
            let ounces = grams / 28.35
            (value, self.unit) = ounces >= 16 ? (ounces / 16, .lb) : (ounces.rounded(), .oz)
        } else {
            (value, self.unit) = grams >= 1000 ? (grams / 1000, .kg) : (grams.rounded(.towardZero), .g)
        }
    }
}

/// How much of a grocery to buy, in the units it's sold in.
public enum GroceryAmount: Hashable, Sendable {
    /// 1.4 kg.
    case loose(ShopAmount)
    /// 4 heads, 1.2 kg of them.
    case whole(count: Int, name: String, ShopAmount)
    /// 2 tubs of 500 g, which says how much it is.
    case packs(count: Int, name: String, size: String)
}

extension GroceryItem {
    /// How much to buy; nil for a spice, which is only checked for.
    public func amount(in weight: WeightUnit) -> GroceryAmount? {
        guard grams > 0 else { return nil }
        let amount = ShopAmount(grams: grams, liquid: liquid, unit: weight)
        guard let count, let unit else { return .loose(amount) }
        if let size { return .packs(count: count, name: unit, size: size) }
        return .whole(count: count, name: unit, amount)
    }

    /// Whether its row says which dishes it's for: one or two. What's in more is in most of the week.
    public var saysWhatFor: Bool { !uses.isEmpty && uses.count < 3 }
}

/// How far the shopping is. What most kitchens have isn't counted: it's checked at home.
public struct GroceryCounts: Hashable, Sendable {
    public var toBuy: Int
    /// Not in the basket yet.
    public var left: Int

    public init(items: [GroceryItem], checked: Set<String>) {
        let buying = items.filter { !$0.pantry }
        toBuy = buying.count
        left = buying.count { !checked.contains($0.id) }
    }
}
