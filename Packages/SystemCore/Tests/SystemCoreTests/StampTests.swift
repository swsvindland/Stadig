import Foundation
import SystemCore
import Testing

/// Which of two copies is the newer goes by a date each carries. A damaged backup or file can hold one that no app wrote and
/// that whole milliseconds have no room for.
@Suite("Stamps")
struct StampTests {
    /// The first date past what whole milliseconds hold: 2^63 of them. The dates out here are two seconds apart.
    static let past = Date(timeIntervalSince1970: 9_223_372_036_854_775_808 / 1000)
    /// The last one they hold on the other side, 2^63 of them before 1970.
    static let first = Date(timeIntervalSince1970: -9_223_372_036_854_775_808 / 1000)
    /// The last one they hold.
    static let last = Date(timeIntervalSinceReferenceDate: past.timeIntervalSinceReferenceDate.nextDown)

    /// Dates that can be written, in order: the first and the last, years either side of now, and parts of one millisecond.
    static let real =
        [first, .distantPast]
        + [-5, 0, 1_780_000_000, 1_780_000_000.000_25, 1_780_000_000.000_5, 1_780_000_000.001].map(Date.init(timeIntervalSince1970:))
        + [.distantFuture, last]
    static let damaged =
        [
            past, Date(timeIntervalSinceReferenceDate: past.timeIntervalSinceReferenceDate.nextUp),
            Date(timeIntervalSinceReferenceDate: first.timeIntervalSinceReferenceDate.nextDown),
        ] + [1e297, -1e297, .infinity, -.infinity, .nan].map(Date.init(timeIntervalSince1970:))

    @Test(arguments: real) func oneThatCanBeWrittenStaysAsItIs(date: Date) {
        #expect(date.asStamp == date)
        #expect(date.storedMilliseconds == Int64((date.timeIntervalSince1970 * 1000).rounded()))
    }

    @Test func theEdgesAreTheLastThereAre() {
        #expect(Self.first.storedMilliseconds == .min)
        #expect(Self.last.storedMilliseconds == 9_223_372_036_854_773_760)
    }

    @Test(arguments: damaged) func oneThatCannotIsTheOldest(date: Date) {
        #expect(date.storedMilliseconds == nil)
        #expect(date.asStamp == Date(timeIntervalSince1970: 0))
    }
}
