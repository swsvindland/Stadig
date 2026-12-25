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

extension SetPart {
    /// As it was written, within what a set could be, as `LoggedSet`'s own numbers are.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        loadKg = Self.heldLoad(try c.decode(Double.self, forKey: .loadKg))
        reps = Self.heldReps(try c.decode(Int.self, forKey: .reps))
    }

    /// Ten tonnes at most, over six times the most the logger takes. Under a gram is nothing: divided by, it made a number past any.
    static func heldLoad(_ kg: Double) -> Double { kg < 0.001 ? 0 : min(kg, 10_000) }

    static func heldReps(_ reps: Int) -> Int { clamp(reps, 0, 10_000) }
}
