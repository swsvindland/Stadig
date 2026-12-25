import Foundation

extension Date {
    /// Whole milliseconds since 1970, which is how every record and shared file keeps its dates. Nil for a date there's no room for
    /// in them, some 292 million years off: no app has written one, but a damaged or hand-edited backup can hold any number.
    public var storedMilliseconds: Int64? { Int64(exactly: (timeIntervalSince1970 * 1000).rounded()) }

    /// The whole milliseconds of the last date before 2^63 of them, the dates there being two seconds apart: what a date further on
    /// is written as. (One before the first is written as `Int64.min`, 2^63 of them before 1970.)
    public static let furthestMilliseconds: Int64 = 9_223_372_036_854_773_760

    /// This date as the stamp that says which of two copies is the newer. One that can't be written doesn't say when, so it's the
    /// oldest there is. Held to the furthest date that can be, it would beat every other copy for ever, and no edit would replace it.
    /// Nor does one at either end say when: it's what such a stamp was written as by an app that didn't look at it first.
    public var asStamp: Date {
        guard let written = storedMilliseconds, written > .min, written < Self.furthestMilliseconds else { return Date(timeIntervalSince1970: 0) }
        return self
    }
}
