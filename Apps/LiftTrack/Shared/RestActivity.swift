#if os(iOS)
import ActivityKit
import Foundation

/// The session on the Lock Screen and in the Dynamic Island: the rest countdown, or the next set.
nonisolated struct SessionActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        /// The exercise up next, and its set ("Set 2 of 3 · 122.5 kg × 7", "Drop set · set 2 of 2 · 45 kg × 12"), or a cardio
        /// piece's target ("Level 8 until 120 floors").
        var exercise: String
        var detail: String
        /// The detail in a word or two, for beside the camera, when its own first words would be cut ("Level 8").
        var short: String?
        /// When resting: when the rest ends.
        var restEndsAt: Date?
        /// When resting: when the rest began, so its ruler drains by itself toward the end. Nil from
        /// an app that didn't send it, whose ruler stays the session's.
        var restStartedAt: Date?
        /// The adjustment just made ("Easy, so the weight goes up.").
        var message: String?
        var progress: Double
    }

    var title: String
}

/// The activity's set split for setting: "Set 3 of 3 · 70 kg × 7" is the label "Set 3 of 3" and the
/// target "70 kg × 7", and "Drop set · set 2 of 2 · 45 kg × 12" the label "Drop set · set 2 of 2"
/// (`LiveActivityBridge.content` joins them). A target never has a " · " in it, so the label is
/// everything before the last.
nonisolated struct SetLine {
    let label: String
    let target: String?

    init(_ detail: String) {
        var parts = detail.components(separatedBy: " · ")
        target = parts.count > 1 ? parts.removeLast() : nil
        label = parts.joined(separator: " · ")
    }

    /// The label's first part, where there's room for one: "Set 2 of 3", or a styled set's style.
    var short: String { label.components(separatedBy: " · ").first ?? label }
}

/// A target split for setting large: "70 kg × 7" is the load "70" and the reps "7" (the unit goes, as
/// the design's StandBy has it); a target without a "×" ("45 s", "12 reps") is the load alone.
nonisolated struct TargetParts {
    let load: String
    let reps: String?

    init(_ target: String) {
        let sides = target.components(separatedBy: " × ")
        reps = sides.count > 1 ? sides.dropFirst().joined(separator: " × ") : nil
        let words = sides[0].split(separator: " ")
        load = reps != nil && words.count == 2 && ["kg", "lb"].contains(words[1]) ? String(words[0]) : sides[0]
    }
}
#endif
