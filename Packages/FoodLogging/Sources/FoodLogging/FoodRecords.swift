import FoodDatabase
import Foundation
import SystemRecords

// Stadig Macro's records of foods: the person's own, the catalogs' they starred and the ones they corrected. The rest are in
// NutritionEngine's StoredRecords.swift, which the Watch app has too. Kinds never change once shipped; bump a schemaVersion (and teach
// `migrate`) when a record's shape changes.

/// A food the person made: from a label photo, or typed in.
public struct CustomFoodRecord: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var food: Food
    public var updatedAt: Date

    public init(id: UUID = UUID(), food: Food, updatedAt: Date = Date()) {
        self.id = id
        var food = food
        food.id = Self.foodID(id)
        food.source = food.source == .label ? .label : .custom
        self.food = food
        self.updatedAt = updatedAt
    }

    public static func foodID(_ id: UUID) -> String { "custom:\(id.uuidString)" }

    /// The record id inside a food id `foodID(_:)` made; nil for a catalog food's.
    public static func recordID(fromFoodID foodID: String) -> UUID? {
        guard foodID.hasPrefix("custom:") else { return nil }
        return UUID(uuidString: String(foodID.dropFirst("custom:".count)))
    }
}

extension CustomFoodRecord {
    /// As it was written: the food goes by its record's id, as each one made here does. One that says another, from a damaged backup, would
    /// be read in that food's place, or be in the list twice under one id.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(UUID.self, forKey: .id), food: try c.decode(Food.self, forKey: .food),
            updatedAt: try c.decode(Date.self, forKey: .updatedAt))
    }
}

/// A starred food, from any catalog.
public struct FavoriteRecord: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var foodID: String
    public var updatedAt: Date

    public init(foodID: String, updatedAt: Date = Date()) {
        id = Self.id(for: foodID)
        self.foodID = foodID
        self.updatedAt = updatedAt
    }

    /// The same food always gets the same record, so starring on two devices can't duplicate it.
    public static func id(for foodID: String) -> UUID { StableID.uuid(foodID) }
}

/// The person's own numbers for a catalog food whose package says otherwise. The food keeps the
/// catalog's id, so its barcode, searches, favourites, Log Again and the entries already logged
/// all find the corrected food in the catalog's place, and taking the correction away gives the
/// catalog's back.
public struct FoodCorrection: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var food: Food
    public var updatedAt: Date

    public init(food: Food, updatedAt: Date = Date()) {
        id = Self.id(for: food.id)
        self.food = food
        self.updatedAt = updatedAt
    }

    /// One record for each catalog food, so correcting it on two devices can't make two.
    public static func id(for foodID: String) -> UUID { StableID.uuid("correction:\(foodID)") }
}

extension CustomFoodRecord: StoredRecord {
    public static var kind: String { "custom-food" }
    public static var schemaVersion: Int { 1 }
}

extension FavoriteRecord: StoredRecord {
    public static var kind: String { "favorite" }
    public static var schemaVersion: Int { 1 }
}

extension FoodCorrection: StoredRecord {
    public static var kind: String { "food-correction" }
    public static var schemaVersion: Int { 1 }
}
