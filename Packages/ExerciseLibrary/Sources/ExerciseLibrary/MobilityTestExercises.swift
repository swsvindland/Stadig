import Foundation
import SystemCore

// A session takes a mobility test in its mobility block, where everything it shows is an exercise: its
// name, its cue, the joints an injury rules it out by. So each test reads as one. They aren't in the
// library: nobody browses them, swaps to them or gets one as a drill.
extension MobilityTest {
    private static let prefix = "mobility-test-"

    /// The id a session's test goes by. Stored in sessions, so it never changes.
    public var exerciseID: String { Self.prefix + rawValue }

    /// The test an exercise id stands for, or nil for any other exercise's.
    public init?(exerciseID: String) {
        guard exerciseID.hasPrefix(Self.prefix) else { return nil }
        self.init(rawValue: String(exerciseID.dropFirst(Self.prefix.count)))
    }

    /// The test as an exercise: a hold for the longest it's timed, or the move and then a rating.
    public var exercise: Exercise {
        Exercise(
            id: exerciseID, name: label, kind: .mobility, pattern: .mobility, equipment: .bodyweight, muscles: [],
            joints: joints.map { JointLoad($0, $1) }, fatigue: FatigueProfile(systemic: 0.02, local: 0.05, stimulus: 0.3),
            safetyTier: .safeToFail, loadBasis: .none, reps: RepDefaults(strength: RepRange(1, 1), hypertrophy: RepRange(1, 1)),
            rest: RestDefaults(strength: 0, hypertrophy: 0), mobilityTargets: [target], timed: measure == .seconds,
            seconds: measure == .seconds ? Self.longestHold : nil, cue: instructions)
    }

    private var joints: [(Joint, JointStress)] {
        switch self {
        case .hip9090: [(.hip, .low), (.knee, .low)]
        case .deepSquatHold: [(.hip, .low), (.knee, .moderate), (.ankle, .low)]
        case .kneeToWall, .kneeToWallFist: [(.ankle, .low), (.knee, .low)]
        case .sitAndReach, .toeTouch: [(.hip, .low), (.lowerBack, .low)]
        case .overheadReach: [(.shoulder, .low)]
        case .openBook: [(.upperBack, .low), (.shoulder, .low)]
        }
    }
}
