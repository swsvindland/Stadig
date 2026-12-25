import Foundation

/// "Not now" on something the week's food calls for: it's gone for a few days, then back if it still holds.
public enum PutAway {
    public static let days: Double = 3

    /// When something put away at `now` comes back. Three times 24 hours, whatever the clocks do meanwhile.
    public static func until(now: Date) -> Date { now.addingTimeInterval(days * 86400) }

    /// Whether it's still away. Nil was never put away.
    public static func isHidden(until: Date?, now: Date) -> Bool { until.map { $0 > now } ?? false }
}
