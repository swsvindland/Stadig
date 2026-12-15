import ExerciseLibrary
import Foundation
import SystemCore

// A cardio piece in the session: swapped for another machine before it's done, and put right after.

extension LiveItem {
    /// Whether it can still be another exercise. A mobility test can't, and a cardio piece only until it's done: it's logged
    /// whole, so there'd be nothing left to do on the other machine.
    var takesSwap: Bool { mobilityTest == nil && (plan.conditioning == nil || !isDone) }
}

extension LiveSession {
    // MARK: Another machine

    /// Does the session's cardio on another machine: it asks what that machine's own logs say, in the same minutes and
    /// window, and easy where the week is. One already logged or skipped stays as it is.
    mutating func swapConditioning(item index: Int, to exercise: Exercise, environment: SessionEnvironment, now: Date) {
        guard items[index].takesSwap, let before = items[index].plan.conditioning, exercise.conditioning != nil else { return }
        var item = items[index]
        let slice = before.target?.slice ?? max(1, before.minutes)
        let piece = CardioProgression.plan(
            for: exercise, slice: slice,
            // A plan with no target doesn't say: its own minutes, from an hour's shortest piece.
            window: before.target?.window ?? min(10, slice)...slice,
            easy: plan.deload || Self.isEasy(before, of: environment.catalog.resolve(item.exerciseID)),
            logs: environment.cardio[exercise.id] ?? [],
            // Nor does it say the person's distance, and a gym in pounds is the nearest thing to it here.
            distance: before.target?.distance ?? (environment.gym.unit == .lb ? .mile : .km))
        let planned = item.plan.substitutedFor ?? item.exerciseID
        item.plan.substitutedFor = planned == exercise.id ? nil : planned
        item.exerciseID = exercise.id
        item.plan.conditioning = piece
        item.plan.seconds = piece.minutes * 60
        // A new set, so a clock started for the old machine isn't this one's.
        item.sets = [
            LiveSet(prescription: SetPrescription(kind: .working, loadKg: nil, targetReps: 1, targetRIR: 3, seconds: piece.minutes * 60))
        ]
        items[index] = item
        undo = nil
        updatedAt = now
    }

    /// Whether a piece was planned for an easy week. The first week back isn't kept with the session as a deload is, so it's
    /// read from the piece: an easy target, intervals done steady, or a first time shorter than the day has room for.
    private static func isEasy(_ piece: ConditioningPlan, of exercise: Exercise) -> Bool {
        guard let target = piece.target else { return exercise.conditioning.map { $0.style != piece.style } ?? false }
        return target.kind == .easy || (target.kind == .baseline && piece.style == .steady && piece.minutes < target.slice)
    }

    // MARK: Putting one right

    /// A piece logged in this session, not skipped, whose exercise has a progression: only the library's have one.
    public func canCorrectConditioning(item index: Int) -> Bool {
        guard items.indices.contains(index), !items[index].skipped, items[index].conditioning != nil else { return false }
        return ExerciseLibrary.byID[items[index].exerciseID]?.conditioning?.progression != nil
    }

    /// Rewrites what was done: minutes, numbers, setting, rating, seconds. What was asked, whether it counts, the heart rate
    /// and the zones stay. The rest, `undo`, `message` and which exercise is in front don't change. A piece that asks for no
    /// numbers (`ConditioningPlan.spec`) takes none here either.
    public mutating func correctConditioning(item index: Int, minutes: Int, result: CardioResult, now: Date = Date()) {
        guard canCorrectConditioning(item: index), var log = items[index].conditioning, let exercise = ExerciseLibrary.byID[log.exerciseID]
        else { return }
        let takesNumbers = items[index].plan.conditioning?.spec(for: exercise) != nil
        log.minutes = minutes
        log.numbers = takesNumbers ? result.numbers : nil
        log.setting = takesNumbers ? result.setting : nil
        log.rating = result.rating
        log.seconds = result.seconds
        items[index].conditioning = log
        for set in items[index].sets.indices { items[index].sets[set].logged?.seconds = minutes * 60 }
        updatedAt = now
    }
}
