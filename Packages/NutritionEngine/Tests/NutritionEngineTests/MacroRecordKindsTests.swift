import Foundation
import SystemCore
import SystemRecords
import Testing

@testable import NutritionEngine

/// Record kinds and schema versions are written into every stored row, backup and synced record: a change
/// strands what is already there. This pins each one, so changing it means changing this test on purpose.
@Suite("Record kinds")
struct MacroRecordKindsTests {
    @Test func macroKindsAndVersionsNeverChange() {
        #expect(MacroSettings.kind == "settings" && MacroSettings.schemaVersion == 1)
        #expect(FoodEntry.kind == "entry" && FoodEntry.schemaVersion == 1)
        #expect(WeighIn.kind == "weigh-in" && WeighIn.schemaVersion == 1)
        #expect(DayStatus.kind == "day-status" && DayStatus.schemaVersion == 1)
        #expect(PhasePlan.kind == "plan" && PhasePlan.schemaVersion == 1)
        #expect(CheckIn.kind == "check-in" && CheckIn.schemaVersion == 1)
        #expect(Supplement.kind == "supplement" && Supplement.schemaVersion == 1)
        #expect(SupplementLog.kind == "supplement-log" && SupplementLog.schemaVersion == 1)
        #expect(WaterLog.kind == "water" && WaterLog.schemaVersion == 1)
        #expect(Fast.kind == "fast" && Fast.schemaVersion == 1)
        #expect(SavedMeal.kind == "saved-meal" && SavedMeal.schemaVersion == 1)
    }

    @Test func kindsAreDistinct() {
        let kinds = [
            MacroSettings.kind, FoodEntry.kind, WeighIn.kind, DayStatus.kind, PhasePlan.kind, CheckIn.kind, Supplement.kind,
            SupplementLog.kind, WaterLog.kind, Fast.kind, SavedMeal.kind, LifeModeRecord.kind, ProfileRecord.kind,
        ]
        #expect(Set(kinds).count == kinds.count)
    }

    /// Every device saves new settings under it, so a changed id would give a person a second record.
    @Test func theSettingsIDNeverChanges() {
        #expect(MacroSettings.singletonID.uuidString == "00000000-0000-5000-8000-000000005E77")
    }
}
