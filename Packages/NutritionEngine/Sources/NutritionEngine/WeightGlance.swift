import Foundation
import SystemCore

/// What Today's Weight tile says: weigh in, with the last reading to go by, or today's reading and the trend's weekly change.
public enum WeightGlance: Hashable, Sendable {
    case weighIn(last: WeighIn?)
    case weighed(WeighIn, weeklyChange: Double?)

    /// The last of today's readings that isn't ignored, once there's one. `weighIns` are in order of time, and a reading's day is
    /// its `day`, on the device's clock.
    public init(_ weighIns: [WeighIn], today: Day, weeklyChange: Double?) {
        if let reading = weighIns.last(where: { $0.day == today && !$0.excluded }) {
            self = .weighed(reading, weeklyChange: weeklyChange)
        } else {
            self = .weighIn(last: WeighInForm.latest(weighIns))
        }
    }
}

extension PhasePace.Verdict {
    /// "on pace", "slower than planned": the verdict as the end of a line.
    public var asEnding: String {
        let label = label.hasSuffix(".") ? String(label.dropLast()) : label
        return label.prefix(1).lowercased() + label.dropFirst()
    }

    /// The verdict in a word or two: "slower", "off course".
    public var asWord: String {
        switch self {
        case .faster: "faster"
        case .slower: "slower"
        default: asEnding
        }
    }
}
