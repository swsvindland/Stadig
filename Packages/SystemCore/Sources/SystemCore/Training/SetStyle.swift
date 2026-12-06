import Foundation

/// How a set was pushed past its first burst. Saved on the one ``LoggedSet`` it belongs to.
public enum SetStyle: String, Codable, Sendable, CaseIterable {
    /// Short rests, same load, a few more reps each time.
    case restPause
    /// Load comes off straight away and the set goes on.
    case dropSet

    public var label: String {
        switch self {
        case .restPause: "Rest-pause"
        case .dropSet: "Drop set"
        }
    }

    /// For running text: "finish with rest-pause", "finish with a drop set".
    public var phrase: String {
        switch self {
        case .restPause: "rest-pause"
        case .dropSet: "a drop set"
        }
    }
}

/// One burst or drop after a styled set's first set.
public struct SetPart: Codable, Hashable, Sendable {
    public var loadKg: Double
    public var reps: Int

    public init(loadKg: Double, reps: Int) {
        self.loadKg = loadKg
        self.reps = reps
    }
}
