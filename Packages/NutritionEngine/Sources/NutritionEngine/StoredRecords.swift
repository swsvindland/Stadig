import Foundation
import SystemCore
import SystemRecords

// The records every Stadig Macro device reads and writes: the iPhone, iPad, Mac and Vision Pro app,
// the Watch app and Android alike, so they agree on kinds and versions. Records that need the food
// catalog are in FoodLogging (FoodRecords.swift), and the meal plan's is the app's own (its
// StoredRecords.swift). Kinds never change once shipped; bump a schemaVersion (and teach `migrate`)
// when a record's shape changes.

extension MacroSettings: StoredRecord {
    public static var kind: String { "settings" }
    public static var schemaVersion: Int { 1 }

    /// The id new settings get, so two devices that set up before syncing save one record. Settings
    /// made before it have a random id; `MacroSettings.inForce` picks between records when there are two.
    public static let singletonID = UUID(uuid: (0, 0, 0, 0, 0, 0, 0x50, 0, 0x80, 0, 0, 0, 0, 0, 0x5E, 0x77))
}

extension FoodEntry: StoredRecord {
    public static var kind: String { "entry" }
    public static var schemaVersion: Int { 1 }
}

extension WeighIn: StoredRecord {
    public static var kind: String { "weigh-in" }
    public static var schemaVersion: Int { 1 }
}

extension DayStatus: StoredRecord {
    public static var kind: String { "day-status" }
    public static var schemaVersion: Int { 1 }
}

extension PhasePlan: StoredRecord {
    public static var kind: String { "plan" }
    public static var schemaVersion: Int { 1 }
}

extension CheckIn: StoredRecord {
    public static var kind: String { "check-in" }
    public static var schemaVersion: Int { 1 }
}

extension Supplement: StoredRecord {
    public static var kind: String { "supplement" }
    public static var schemaVersion: Int { 1 }
}

extension SupplementLog: StoredRecord {
    public static var kind: String { "supplement-log" }
    public static var schemaVersion: Int { 1 }
}

extension WaterLog: StoredRecord {
    public static var kind: String { "water" }
    public static var schemaVersion: Int { 1 }
}

extension Fast: StoredRecord {
    public static var kind: String { "fast" }
    public static var schemaVersion: Int { 1 }
}

extension SavedMeal: StoredRecord {
    public static var kind: String { "saved-meal" }
    public static var schemaVersion: Int { 1 }
}
