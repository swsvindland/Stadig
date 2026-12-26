import Foundation

/// Simple, repeatable mobility tests: one in a session's mobility block, all of them at the check-in
/// at the end of a deload. Each is a hold the app times or a rating against your own body, so none
/// needs a tape measure.
public enum MobilityTest: String, CaseIterable, Codable, CodingKeyRepresentable, Sendable, Identifiable {
    case hip9090, deepSquatHold
    /// Retired: measured in centimetres. Kept so their results still read, and stand in for the
    /// tests that replaced them (`replacement`) until those are taken.
    case kneeToWall, sitAndReach
    case overheadReach
    case kneeToWallFist, toeTouch, openBook

    public var id: String { rawValue }

    /// The tests offered, in order: hips, ankles, hamstrings, shoulders, upper back. Ties go to the first.
    public static let current: [MobilityTest] = [.hip9090, .deepSquatHold, .kneeToWallFist, .toeTouch, .overheadReach, .openBook]

    /// For a retired test, the one taken instead.
    public var replacement: MobilityTest? {
        switch self {
        case .kneeToWall: .kneeToWallFist
        case .sitAndReach: .toeTouch
        default: nil
        }
    }

    public var label: String {
        switch self {
        case .hip9090: "90/90 hip switch"
        case .deepSquatHold: "Deep squat hold"
        case .kneeToWall, .kneeToWallFist: "Knee to wall"
        case .sitAndReach: "Sit-and-reach"
        case .toeTouch: "Toe touch"
        case .overheadReach: "Overhead reach"
        case .openBook: "Open book"
        }
    }

    public var instructions: String {
        switch self {
        case .hip9090: "Sit in 90/90. Switch sides without hands, ten times. Rate how it went."
        case .deepSquatHold:
            "Heels down, feet about shoulder width. Hold the bottom of a bodyweight squat as long as you comfortably can, up to 60 seconds."
        case .kneeToWall: "Facing a wall, keep the heel down and touch the knee to the wall. Measure the toe-to-wall distance; take the worse side."
        case .kneeToWallFist:
            "Face a wall, toes a fist's width away. Keep the heel down and touch the knee to the wall. Rate the worse side."
        case .sitAndReach: "Legs straight, reach toward the toes. Measure fingertips past the toes (negative if short)."
        case .toeTouch: "Stand with your feet together and knees straight. Fold forward slowly and see how far down your fingertips reach."
        case .overheadReach:
            "Back flat against a wall, arms straight, raise them overhead. Rate how close the thumbs get to the wall without the ribs flaring."
        case .openBook:
            "Lie on your side, knees bent and stacked. Open the top arm behind you until the back of the hand reaches the floor, knees together. Rate the worse side."
        }
    }

    public var target: MobilityTarget {
        switch self {
        case .hip9090, .deepSquatHold: .hips
        case .kneeToWall, .kneeToWallFist: .ankles
        case .sitAndReach, .toeTouch: .hamstrings
        case .overheadReach: .shoulders
        case .openBook: .thoracicSpine
        }
    }

    public enum Measure: String, Codable, Sendable {
        /// The place in the test's own `ratings`, from 0.
        case quality
        case seconds
        case centimetres
    }

    public var measure: Measure {
        switch self {
        case .hip9090, .overheadReach, .kneeToWallFist, .toeTouch, .openBook: .quality
        case .deepSquatHold: .seconds
        case .kneeToWall, .sitAndReach: .centimetres
        }
    }

    public var unit: String {
        switch measure {
        case .quality: ""
        case .seconds: "s"
        case .centimetres: "cm"
        }
    }

    /// What a rated test is rated as, worst first: a result's value is the place in this list. The
    /// fourth is the standard, 100. Empty for a test that's timed or measured.
    public var ratings: [String] {
        switch self {
        case .hip9090, .overheadReach: ["Can't", "With effort", "Mostly clean", "Clean"]
        case .kneeToWallFist: ["Can't", "Heel lifts", "With effort", "Clean"]
        case .toeTouch: ["Knees", "Shins", "Ankles", "Toes", "Palms flat"]
        case .openBook: ["Can't", "Knees lift", "With effort", "Clean"]
        case .deepSquatHold, .kneeToWall, .sitAndReach: []
        }
    }

    /// How long a hold is timed for: past it counts no more, so the clock stops there.
    public static let longestHold = 60

    /// The raw value mapped to 0–100, where 100 meets a healthy standard and beyond counts no more.
    public func score(_ value: Double) -> Double {
        switch self {
        case .hip9090, .overheadReach, .kneeToWallFist, .toeTouch, .openBook: clamp(value / 3, 0, 1) * 100
        case .deepSquatHold: clamp(value / Double(Self.longestHold), 0, 1) * 100
        // 10 cm toe-to-wall is a common healthy ankle standard.
        case .kneeToWall: clamp(value / 10, 0, 1) * 100
        // From 20 cm short (0) to 5 cm past the toes (100).
        case .sitAndReach: clamp((value + 20) / 25, 0, 1) * 100
        }
    }
}

public struct MobilityResult: Hashable, Codable, Sendable, Identifiable {
    public var id: UUID
    public var test: MobilityTest
    public var day: Day
    public var value: Double
    /// Pain during the test: the answer is a physio, not more stretching.
    public var painful: Bool

    public init(id: UUID = UUID(), test: MobilityTest, day: Day, value: Double, painful: Bool = false) {
        self.id = id
        self.test = test
        self.day = day
        self.value = value
        self.painful = painful
    }

    public var score: Double { test.score(value) }
}

extension MobilityResult {
    /// The most one is held to either way, which nobody has managed.
    static let most = 1_000_000.0

    /// Whether it's one somebody did, and not a damaged one held at either end.
    public var isReal: Bool { abs(value) < Self.most }

    /// As it was written, within a million either way (a reach can stop short of the toes): a rating is a place in its list, a whole
    /// number, and more is from a damaged backup.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        test = try c.decode(MobilityTest.self, forKey: .test)
        day = try c.decode(Day.self, forKey: .day)
        value = clamp(try c.decode(Double.self, forKey: .value), -Self.most, Self.most)
        painful = try c.decode(Bool.self, forKey: .painful)
    }
}
