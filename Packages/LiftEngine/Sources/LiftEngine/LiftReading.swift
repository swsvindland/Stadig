import Foundation
import SystemCore

/// How Stadig Lift reads its stored records, on every platform: which one counts, and the order
/// each kind is read in. The iOS app model and the Android bridge both call these, so a person's
/// records mean the same on either.
public enum LiftReading {
    /// The person's profile: the first record, as the store orders them.
    public static func profile(_ records: [ProfileRecord]) -> SharedProfile? {
        records.first?.profile
    }

    /// The record under the fixed id, which every device saves new settings under; settings saved
    /// before it keep their own id, and the first of those counts until there's one.
    public static func settings(_ all: [LiftSettings]) -> LiftSettings {
        all.first { $0.id == LiftSettings.singletonID } ?? all.first ?? LiftSettings(id: LiftSettings.singletonID)
    }

    /// The gym the settings name, else the first saved, else the preset for the person's equipment
    /// (`isSaved` false: a stand-in, such as on a second device still waiting for iCloud).
    public static func gym(_ gyms: [Gym], settings: LiftSettings, profile: SharedProfile?, units: UnitPreference) -> (gym: Gym, isSaved: Bool) {
        let gym = gyms.first { $0.id == settings.gymID } ?? gyms.first ?? Gym.preset(profile?.equipment ?? .fullGym, unit: units.weight)
        return (gym, gyms.contains { $0.id == gym.id })
    }

    public static func sessions(_ records: [SessionRecord]) -> [SessionRecord] { records.sorted { $0.start < $1.start } }

    public static func activities(_ records: [ActivityRecord]) -> [ActivityLog] { records.map(\.log).sorted { $0.start < $1.start } }

    public static func measurements(_ records: [MeasurementRecord]) -> [BodyMeasurements] {
        records.map(\.measurements).sorted { $0.day < $1.day }
    }

    public static func photos(_ records: [ProgressPhoto]) -> [ProgressPhoto] { records.sorted { $0.day < $1.day } }

    public static func mobility(_ records: [MobilityRecord]) -> [MobilityResult] { records.map(\.result).sorted { $0.day < $1.day } }

    public static func benchmarks(_ records: [BenchmarkRecord]) -> [BenchmarkResult] { records.map(\.result).sorted { $0.day < $1.day } }

    public static func weeks(_ records: [WeekAnswers]) -> [WeekAnswers] { records.sorted { $0.week < $1.week } }

    public static func mesocycles(_ records: [Mesocycle]) -> [Mesocycle] { records.sorted { $0.block.start < $1.block.start } }

    /// The mesocycles to save so blocks planned before weeks began on Mondays end on a Sunday: the
    /// current one (picked as the analysis picks it) and every later one, each with only its block
    /// aligned. A block is left alone once it has a deload of its own or an end override (it was
    /// shaped by a trip or by hand), already ends on a Sunday, or has reached its deload (its old
    /// one or the aligned one) or its end. Empty when nothing qualifies, so saving them makes it a no-op.
    public static func weekAligned(_ mesocycles: [Mesocycle], today: Day) -> [Mesocycle] {
        let ordered = mesocycles.sorted { ($0.block.start, $0.createdAt) < ($1.block.start, $1.createdAt) }
        guard let current = ordered.last(where: { $0.block.start <= today }) ?? ordered.last(where: { $0.block.start == ordered.first?.block.start })
        else { return [] }
        return ordered.filter { $0.block.start >= current.block.start }.compactMap { mesocycle in
            let block = mesocycle.block
            guard block.deloadStart == nil, block.endOverride == nil, block.end.weekday != .sunday else { return nil }
            let aligned = BlockScheduler.aligned(block)
            guard today < block.effectiveDeloadStart, today < aligned.effectiveDeloadStart, today <= aligned.end else { return nil }
            var changed = mesocycle
            changed.block = aligned
            changed.updatedAt = mesocycle.updatedAt.addingTimeInterval(0.001)
            return changed
        }
    }

    /// The merged periods still in force (deletes are kept as tombstones, so they keep spreading),
    /// with the end after the start.
    public static func lifeModesInForce(_ merged: [LifeModePeriod]) -> [LifeModePeriod] {
        merged.live.map { $0.normalized() }
    }

    /// Set up: there's a profile and the setup finished.
    public static func onboarded(profile: SharedProfile?, settings: LiftSettings) -> Bool {
        profile != nil && settings.onboardedAt != nil
    }
}
