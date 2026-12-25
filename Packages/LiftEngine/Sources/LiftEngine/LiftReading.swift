import Foundation
import SystemCore
import SystemRecords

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
        byDay(records, \.measurements.day).map(\.measurements)
    }

    public static func photos(_ records: [ProgressPhoto]) -> [ProgressPhoto] { byDay(records, \.day) }

    // A damaged one is held at the end of its range where it's read. It isn't a result: a test's score sets the mobility work, and a
    // benchmark's the next block's intervals.
    public static func mobility(_ records: [MobilityRecord]) -> [MobilityResult] {
        byDay(records, \.result.day).map(\.result).filter { abs($0.value) < MobilityResult.most }
    }

    public static func benchmarks(_ records: [BenchmarkRecord]) -> [BenchmarkResult] {
        byDay(records, \.result.day).map(\.result).filter { $0.value < BenchmarkResult.most }
    }

    /// Oldest first, for what's read by its day and whose last one counts. Of two on one day, the one saved last is the latest: these
    /// records keep no time but `updatedAt`, so one that's put right, or deleted and brought back, becomes its day's latest. The stores list
    /// the newest first, the other way round. What was saved in the same millisecond goes by id, so that every device has it in one order.
    private static func byDay<Record: StoredRecord>(_ records: [Record], _ day: (Record) -> Day) -> [Record] {
        records.sorted { a, b in
            let (first, second) = (day(a), day(b))
            if first != second { return first < second }
            if a.updatedAt != b.updatedAt { return a.updatedAt < b.updatedAt }
            return a.id.uuidString < b.id.uuidString
        }
    }

    public static func weeks(_ records: [WeekAnswers]) -> [WeekAnswers] { records.sorted { $0.week < $1.week } }

    public static func mesocycles(_ records: [Mesocycle]) -> [Mesocycle] { records.sorted { $0.block.start < $1.block.start } }

    /// The mesocycles to save so blocks planned before weeks began on Mondays end on a Sunday and
    /// the next starts on the Monday: the current one (picked as the analysis picks it) and every
    /// later one, each with only its block changed. Before its deload a block is aligned whole
    /// (`BlockScheduler.aligned`), the deload its last Monday-to-Sunday week. Once the deload has
    /// begun, or the week the aligned one would take has, the deload keeps its start and only the
    /// end moves to the nearest Sunday, so a deload Wednesday to Tuesday ends on the Sunday and the
    /// sessions missed in it don't hold the next block back; unless that Sunday is already behind
    /// the Monday, which is Replan's to answer. A block with dates of its own (shaped by a trip, a
    /// replan or by hand) is left as it is unless it's in its deload: an early deload taken before
    /// weeks began on Mondays. A block planned to start the day after one that moved starts the day
    /// after its new end. One already ending on a Sunday, or over, isn't touched. Empty when nothing
    /// qualifies, so saving them makes it a no-op.
    public static func weekAligned(_ mesocycles: [Mesocycle], today: Day) -> [Mesocycle] {
        let ordered = mesocycles.sorted { ($0.block.start, $0.createdAt) < ($1.block.start, $1.createdAt) }
        guard let current = ordered.last(where: { $0.block.start <= today }) ?? ordered.last(where: { $0.block.start == ordered.first?.block.start })
        else { return [] }
        var changed: [Mesocycle] = []
        // The block before's last day, as it was and as it is now, when it moved.
        var moved: (from: Day, to: Day)?
        for mesocycle in ordered where mesocycle.block.start >= current.block.start {
            var block = mesocycle.block
            if let moved, block.start == moved.from.adding(days: 1) { block.start = moved.to.adding(days: 1) }
            block = onTheWeeks(block, today: today) ?? block
            moved = block.end == mesocycle.block.end ? nil : (mesocycle.block.end, block.end)
            guard block != mesocycle.block else { continue }
            var aligned = mesocycle
            aligned.block = block
            aligned.updatedAt = mesocycle.updatedAt.addingTimeInterval(0.001)
            changed.append(aligned)
        }
        return changed
    }

    /// `block` ending on a Sunday as `weekAligned` moves it, or nil where it stays as it is.
    private static func onTheWeeks(_ block: TrainingBlock, today: Day) -> TrainingBlock? {
        guard block.end.weekday != .sunday, today <= block.end else { return nil }
        let aligned = BlockScheduler.aligned(block)
        let ownDates = block.deloadStart != nil || block.endOverride != nil
        if !ownDates, today < block.effectiveDeloadStart, today < aligned.effectiveDeloadStart { return aligned }
        // Begun: the days already lived as the deload, or as the end of the loading, stay as they were.
        guard let deload = block.deloadRange, !ownDates || deload.contains(today),
            aligned.end >= today.adding(days: -1), aligned.end >= deload.start
        else { return nil }
        var kept = aligned
        kept.deloadStart = block.deloadStart
        return kept
    }

    /// The merged periods still in force (deletes are kept as tombstones, so they keep spreading),
    /// with the end after the start.
    public static func lifeModesInForce(_ merged: [LifeModePeriod]) -> [LifeModePeriod] {
        merged.live.map { $0.normalized() }
    }

    /// The injuries in force today, as their periods, so an override can be saved on the right one.
    public static func activeInjuries(_ lifeModes: [LifeModePeriod], today: Day) -> [LifeModePeriod] {
        lifeModes.filter { period in
            guard case .injury = period.kind else { return false }
            return period.canEnd(today: today)
        }
    }

    /// Set up: there's a profile and the setup finished.
    public static func onboarded(profile: SharedProfile?, settings: LiftSettings) -> Bool {
        profile != nil && settings.onboardedAt != nil
    }
}
