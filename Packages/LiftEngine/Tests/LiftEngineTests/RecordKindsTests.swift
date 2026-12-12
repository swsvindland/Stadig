import Foundation
import SystemCore
import SystemRecords
import Testing

@testable import LiftEngine

/// Record kinds and schema versions are written into every stored row, backup and synced record: a change
/// strands what is already there. This pins each one, so changing it means changing this test on purpose.
@Suite("Record kinds")
struct RecordKindsTests {
    @Test func liftKindsAndVersionsNeverChange() {
        #expect(LiftSettings.kind == "settings" && LiftSettings.schemaVersion == 2)
        #expect(Gym.kind == "gym" && Gym.schemaVersion == 1)
        #expect(Mesocycle.kind == "mesocycle" && Mesocycle.schemaVersion == 2)
        #expect(SessionRecord.kind == "session" && SessionRecord.schemaVersion == 1)
        #expect(ActivityRecord.kind == "activity" && ActivityRecord.schemaVersion == 1)
        #expect(MeasurementRecord.kind == "measurement" && MeasurementRecord.schemaVersion == 2)
        #expect(ProgressPhoto.kind == "photo" && ProgressPhoto.schemaVersion == 1)
        #expect(MobilityRecord.kind == "mobility" && MobilityRecord.schemaVersion == 1)
        #expect(BenchmarkRecord.kind == "benchmark" && BenchmarkRecord.schemaVersion == 1)
        #expect(WeekAnswers.kind == "week" && WeekAnswers.schemaVersion == 1)
        #expect(LifeModeRecord.kind == "life-mode" && LifeModeRecord.schemaVersion == 2)
        #expect(ProfileRecord.kind == "profile" && ProfileRecord.schemaVersion == 1)
    }

    @Test func kindsAreDistinct() {
        let kinds = [
            LiftSettings.kind, Gym.kind, Mesocycle.kind, SessionRecord.kind, ActivityRecord.kind, MeasurementRecord.kind,
            ProgressPhoto.kind, MobilityRecord.kind, BenchmarkRecord.kind, WeekAnswers.kind, LifeModeRecord.kind, ProfileRecord.kind,
        ]
        #expect(Set(kinds).count == kinds.count)
    }
}
