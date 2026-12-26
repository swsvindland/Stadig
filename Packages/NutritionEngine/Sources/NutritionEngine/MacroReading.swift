import Foundation
import SystemCore

/// How Stadig Macro reads its stored records: which one counts, and the order each kind is read in.
/// The iOS app model and the Android bridge both call these, so a person's records mean the same on
/// either. The Watch app doesn't: it has its own copies of these rules (`WristModel.reload`), so a
/// change here has to be made there too.
public enum MacroReading {
    /// The person's profile: the first record, as the store orders them.
    public static func profile(_ records: [ProfileRecord]) -> SharedProfile? {
        records.first?.profile
    }

    /// The settings in force (`MacroSettings.inForce`), else new ones under the fixed id.
    public static func settings(_ all: [MacroSettings]) -> MacroSettings {
        MacroSettings.inForce(all) ?? MacroSettings(id: MacroSettings.singletonID)
    }

    /// The plan: the first record, as the store orders them. Starting one deletes the others.
    public static func plan(_ all: [PhasePlan]) -> PhasePlan? { all.first }

    public static func entries(_ all: [FoodEntry]) -> [FoodEntry] { all.sorted { $0.date < $1.date } }

    public static func weighIns(_ all: [WeighIn]) -> [WeighIn] { all.sorted { $0.date < $1.date } }

    public static func supplementLogs(_ all: [SupplementLog]) -> [SupplementLog] { all.sorted { $0.date < $1.date } }

    public static func water(_ all: [WaterLog]) -> [WaterLog] { all.sorted { $0.date < $1.date } }

    public static func fasts(_ all: [Fast]) -> [Fast] { all.sorted { $0.start < $1.start } }

    /// The stack by name, as a person sorts names: "Vitamin 9" before "Vitamin 10". Two bottles of one name go by their ids, as their doses
    /// do on the day (``SupplementPlan/due(on:stack:logs:training:calendar:)``): the store has the last one changed first.
    public static func supplements(_ all: [Supplement]) -> [Supplement] {
        all.sorted { a, b in
            let order = a.name.localizedStandardCompare(b.name)
            return order == .orderedSame ? a.id.uuidString < b.id.uuidString : order == .orderedAscending
        }
    }

    /// Check-ins by day, and within a day oldest first, as the analysis orders them: the last of a
    /// day is the one in force (a plan started after the day's check-in, or two devices before they synced).
    public static func checkIns(_ all: [CheckIn]) -> [CheckIn] {
        all.sorted { $0.day != $1.day ? $0.day < $1.day : $0.updatedAt < $1.updatedAt }
    }

    /// Set up: there's a profile and the setup finished.
    public static func onboarded(profile: SharedProfile?, settings: MacroSettings) -> Bool {
        profile != nil && settings.onboardedAt != nil
    }
}
