import Foundation
import SystemCore

extension Drills {
    /// Least recently done first, so each session gets the next ones and every one comes round: those
    /// never done, then by the day each was last done (`lastDone`, by exercise id). Equals keep the
    /// order they're given in, so the same day and history always give the same drills.
    public static func rotating(_ exercises: [Exercise], lastDone: [String: Day]) -> [Exercise] {
        exercises.enumerated().sorted { a, b in
            let (first, second) = (lastDone[a.element.id]?.ordinal ?? .min, lastDone[b.element.id]?.ordinal ?? .min)
            return first == second ? a.offset < b.offset : first < second
        }.map(\.element)
    }

    /// The warm-up moves and stretches that are for the wrists alone, in library order: what a
    /// pressing day's mobility block takes one of, since no test or drill looks after the wrists.
    public static func wristWork(in catalog: [Exercise], availability: Availability?) -> [Exercise] {
        catalog.filter {
            ($0.kind == .warmup || $0.kind == .stretch) && !$0.joints.isEmpty && $0.joints.allSatisfy { $0.joint == .wrist }
                && (availability?.allows($0) ?? true)
        }
    }
}
