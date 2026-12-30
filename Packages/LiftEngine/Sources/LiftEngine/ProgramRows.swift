import ExerciseLibrary
import Foundation
import SystemCore

/// One slot of a block as the Program table shows it, its columns already worked out.
public struct ProgramRow: Identifiable, Hashable, Sendable {
    /// The slot's id: unique across every block, so one selection serves two tables side by side.
    public let id: UUID
    public let dayID: UUID
    public let exerciseID: String
    public let exercise: String
    public let role: String
    public let blockKind: SessionBlockKind
    /// "3·3·4·4 · 2"; conditioning's minutes and kind; empty for drills and the sauna.
    public let sets: String
    public let reps: String
    public let rest: String
    /// "A", "B": slots that share a letter are done as a superset.
    public let superset: String
    public let why: String
    /// Set aside in Library: today's session swaps it out.
    public let setAside: Bool
    public let isStrength: Bool
}

/// A day of the block and its rows.
public struct ProgramDay: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let name: String
    public let minutes: Int
    public let isNext: Bool
    public let rows: [ProgramRow]
}

public enum ProgramRows {
    /// Every day of a block and its slots, in the order each session runs them: `days` are the
    /// block's days as `LiftSnapshot.shown(_:minutes:)` gives them, which keeps every day's and slot's id
    /// and pairs nothing while supersets are off, so no slot gets a letter then.
    public static func days(
        _ days: [PlannedDay], of mesocycle: Mesocycle, nextDayID: UUID?, catalog: ExerciseCatalog, avoid: Set<String>
    ) -> [ProgramDay] {
        days.map { day in
            let groups = Array(Set(day.slots.compactMap(\.supersetGroup))).sorted()
            let rows = day.blocks.flatMap { block in
                block.slots.map { slot in
                    row(slot, in: block.kind, day: day, block: mesocycle.block, groups: groups, catalog: catalog, avoid: avoid)
                }
            }
            return ProgramDay(id: day.id, name: day.name, minutes: day.minutes, isNext: day.id == nextDayID, rows: rows)
        }
    }

    public static func row(
        _ slot: SlotPlan, in kind: SessionBlockKind, day: PlannedDay, block: TrainingBlock, groups: [Int], catalog: ExerciseCatalog,
        avoid: Set<String>
    ) -> ProgramRow {
        let exercise = catalog.resolve(slot.exerciseID)
        // Conditioning's minutes and kind where the sets go: its reps column has nothing to say.
        let reps: String =
            switch slot.amount {
            case .sets(_, _, let reps): reps
            case .seconds(let seconds): DurationWords.of(seconds)
            case .conditioning, nil: ""
            }
        let letter = slot.supersetGroup.flatMap { groups.firstIndex(of: $0) }.map { String(UnicodeScalar(UInt8(65 + $0 % 26))) } ?? ""
        var why = slot.reason ?? defaultReason(slot.role)
        if let line = FastSets.line(slot) { why += " \(line)." }
        if let filler = slot.restFiller { why += " In the rests: \(catalog.resolve(filler).name)." }
        return ProgramRow(
            id: slot.id, dayID: day.id, exerciseID: exercise.id, exercise: exercise.name, role: kind.label, blockKind: kind,
            sets: slot.conditioning?.summary ?? ProgramLayout.summary(ProgramLayout.setsByWeek(slot, block: block)), reps: reps,
            rest: slot.isLift && slot.restSeconds > 0 ? DurationWords.of(slot.startingRest(exercise)) : "", superset: letter, why: why,
            setAside: avoid.contains(exercise.id), isStrength: slot.isLift)
    }

    /// What a slot is for when the generator gave no reason of its own.
    public static func defaultReason(_ role: SlotRole) -> String {
        switch role {
        case .main: "A main lift: the day's heaviest work, progressed first."
        case .accessory: "An accessory: volume for the muscles the main lifts leave short."
        case .mobility: "Your weak area: a few minutes after the lifting."
        case .warmup: "Warms up what the day trains."
        case .conditioning: "Conditioning after the lifting."
        case .stretch: "Stretches for what you trained, after your hour."
        case .recovery: "Heat after training, outside the session's time."
        }
    }
}
