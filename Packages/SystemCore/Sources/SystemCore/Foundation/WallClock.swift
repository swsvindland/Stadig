import Foundation

/// One time zone's clock, for reading the day or the time of many moments in a row.
///
/// Asking a time zone its offset is slow (it goes through the system's zone rules each time), and a
/// log of a few years asks thousands of times over. The offset only moves when the clocks change, so
/// this keeps the one it found, with the span it holds for, and asks again only outside it. The
/// answers are `Day(_:timeZone:)`'s and a Gregorian calendar's hour and minute, always.
public struct WallClock: Sendable {
    public let timeZone: TimeZone
    private var span = Date.distantPast..<Date.distantPast
    private var offset = 0.0

    /// Far enough before a moment that the clocks have usually changed since, so the span found
    /// reaches back as well as on: records are read newest first as often as oldest first.
    private static let lookBack: TimeInterval = 200 * 86_400
    /// The moments a span is looked for: 1970 to 2100. Any other (a corrupt date) is asked about by itself.
    private static let known = Date(timeIntervalSince1970: 0)..<Date(timeIntervalSince1970: 4_102_444_800)

    public init(_ timeZone: TimeZone = .current) { self.timeZone = timeZone }

    /// The day `date` falls on: `Day(date, timeZone:)`.
    public mutating func day(of date: Date) -> Day {
        guard Self.known.contains(date) else { return Day(date, timeZone: timeZone) }
        return Day(ordinal: Int(((date.timeIntervalSince1970 + offset(at: date)) / 86_400).rounded(.down)))
    }

    /// The time of day on the clock in hours, to the minute: 13.5 is 1:30 PM.
    public mutating func hour(of date: Date) -> Double {
        let offset = Self.known.contains(date) ? offset(at: date) : Double(timeZone.secondsFromGMT(for: date))
        // From 2001, as dates are kept, so nothing is rounded on the way; it began at midnight too.
        let local = date.timeIntervalSinceReferenceDate + offset
        // A remainder is exact however far off a damaged date is; the days taken off weren't, and left a number past any time of day.
        let since = local.truncatingRemainder(dividingBy: 86_400)
        let minutes = ((since < 0 ? since + 86_400 : since) / 60).rounded(.down)
        return (minutes / 60).rounded(.down) + minutes.truncatingRemainder(dividingBy: 60) / 60
    }

    private mutating func offset(at date: Date) -> Double {
        if !span.contains(date) { find(date) }
        return offset
    }

    /// The offset at `date` and the span around it with no clock change in it.
    private mutating func find(_ date: Date) {
        offset = Double(timeZone.secondsFromGMT(for: date))
        var start = date.addingTimeInterval(-Self.lookBack)
        while let change = timeZone.nextDaylightSavingTimeTransition(after: start), change > start {
            if change > date {
                span = start..<change
                return
            }
            start = change
        }
        span = start..<Self.known.upperBound
    }
}
