import Foundation

extension Date {
    /// Whole milliseconds since 1970, which is how every record and shared file keeps its dates. Nil for a date there's no room for
    /// in them, some 292 million years off: no app has written one, but a damaged or hand-edited backup can hold any number.
    public var storedMilliseconds: Int64? { Int64(exactly: (timeIntervalSince1970 * 1000).rounded()) }

    /// This date as the stamp that says which of two copies is the newer. One that can't be written doesn't say when, so it's the
    /// oldest there is. Held to the furthest date that can be, it would beat every other copy for ever, and no edit would replace it.
    public var asStamp: Date { storedMilliseconds == nil ? Date(timeIntervalSince1970: 0) : self }
}
