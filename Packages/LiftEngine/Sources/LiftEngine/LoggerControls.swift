import ExerciseLibrary
import Foundation

/// Which controls the logger shows for the set in front, by what the exercise is: its own for conditioning and the sauna, a
/// clock for a timed set or a drill, and load and reps for a lift. The order is the rule: conditioning wins over the others.
public enum LoggerControls: String, Sendable, CaseIterable {
    case conditioning, heat, timed, strength

    public static func of(_ item: LiveItem, exercise: Exercise) -> LoggerControls {
        if item.plan.conditioning != nil { return .conditioning }
        if item.plan.role == .recovery { return .heat }
        if !item.plan.isStrength || exercise.timed { return .timed }
        return .strength
    }
}
