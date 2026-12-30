import Foundation
import SystemCore

/// How long since a meal, or a fast, in the parts it's said in: minutes to an hour, hours and minutes to a day, whole hours to two, and
/// days and hours past that.
public struct DurationParts: Hashable, Sendable {
    public var days: Int?
    public var hours: Int?
    public var minutes: Int?

    /// `interval` to the last whole minute; one under zero is none.
    public init(_ interval: TimeInterval) {
        let all = max(0, Int(whole: (interval / 60).rounded(.down)))
        switch all / 60 {
        case 0:
            minutes = all
        case let hours where hours < 48:
            self.hours = hours
            if hours < 24, all % 60 != 0 { minutes = all % 60 }
        case let hours:
            days = hours / 24
            if hours % 24 != 0 { self.hours = hours % 24 }
        }
    }

    /// When the time since `start`, or a fast from it, next reads differently than it does at `now`: at its next whole minute, and past a day
    /// at its next hour.
    public static func change(since start: Date, after now: Date) -> Date {
        let since = max(0, now.timeIntervalSince(start))
        let step: TimeInterval = since < 24 * 3600 ? 60 : 3600
        return start.addingTimeInterval(((since / step).rounded(.down) + 1) * step)
    }

    /// "45 m", "3 h 10 m", "18 h", "2 d 4 h".
    public var label: String {
        [days.map { "\($0) d" }, hours.map { "\($0) h" }, minutes.map { "\($0) m" }].compactMap(\.self).joined(separator: " ")
    }
}

/// A fast's goal as it's said: in hours, and in days from two whole ones on.
public enum FastGoal: Hashable, Sendable {
    case hours(Int)
    case days(Int)

    public init(hours: Double) {
        self = hours >= 48 && hours.truncatingRemainder(dividingBy: 24) == 0 ? .days(Int(whole: hours / 24)) : .hours(Int(whole: hours))
    }

    /// "16 h", "36 h", "3 days".
    public var label: String {
        switch self {
        case .hours(let hours): "\(hours) h"
        case .days(let days): "\(days) days"
        }
    }
}
