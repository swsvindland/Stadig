import ExerciseLibrary
import Foundation
import SystemCore

/// Which controls the logger shows for the set in front, by what the exercise is: its own for conditioning, the sauna and a
/// mobility test, a clock for a timed set or a drill, and load and reps for a lift. The order is the rule: conditioning wins
/// over the others.
public enum LoggerControls: String, Sendable, CaseIterable {
    case conditioning, heat, test, timed, strength

    public static func of(_ item: LiveItem, exercise: Exercise) -> LoggerControls {
        if item.plan.conditioning != nil { return .conditioning }
        if item.plan.role == .recovery { return .heat }
        if item.mobilityTest != nil { return .test }
        if !item.plan.isStrength || exercise.timed { return .timed }
        return .strength
    }

    /// Whether the compact logger (the phone's) writes "Weight", "Added" and the like above the load stepper: only when the
    /// load isn't the plain bar the lifter knows. The regular layouts always do.
    public static func compactShowsLoadTitle(basis: LoadBasis) -> Bool { basis != .external }

    /// Whether the compact logger writes "Reps done" above the reps stepper: only for a rep-out set, where it says what the
    /// number is. The regular layouts always do.
    public static func compactShowsRepsTitle(kind: SetKind) -> Bool { kind == .repOut }
}
