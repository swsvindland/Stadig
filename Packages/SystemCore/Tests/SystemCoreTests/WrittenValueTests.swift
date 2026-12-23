import Foundation
import Testing

@testable import SystemCore

/// Days and numbers are written and read digit by digit, which must give what the general way gives.
@Suite("Written values")
struct WrittenValueTests {
    @Test func everyDayIsWrittenAsAFormatWritesItAndReadBack() {
        var wrong: [String] = []
        for day in stride(from: Day(year: 1899, month: 12, day: 30), through: Day(year: 2101, month: 1, day: 2), by: 1) {
            let c = day.components
            if day.iso != String(format: "%04d-%02d-%02d", c.year, c.month, c.day) || Day(iso: day.iso) != day { wrong.append(day.iso) }
        }
        #expect(wrong.isEmpty, "\(wrong.prefix(3))")
    }

    @Test func aYearWithoutFourDigitsKeepsItsText() {
        #expect(Day(year: 33, month: 4, day: 3).iso == "0033-04-03")
        #expect(Day(year: 12026, month: 4, day: 3).iso == "12026-04-03")
        #expect(Day(iso: "12026-04-03") == Day(year: 12026, month: 4, day: 3))
    }

    /// What was read before it was read digit by digit still is, and what wasn't still isn't.
    @Test func otherTextForADayIsReadAsItWas() {
        #expect(Day(iso: "2026-1-9") == Day(year: 2026, month: 1, day: 9))
        #expect(Day(iso: "02026-01-9") == Day(year: 2026, month: 1, day: 9))
        #expect(Day(iso: "+026-01-09") == Day(year: 26, month: 1, day: 9))
        for text in ["", "2026-01", "2026/01/09", "2026-01-0a", "2026-01-32", "2026-13-01", "2025-02-29", "２０２６-01-09", "2026-01-09 "] {
            #expect(Day(iso: text) == nil, "\(text)")
        }
    }

    @Test func numbersAreWrittenAsTheFormatStyleWritesThem() {
        let style = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...2)).grouping(.never)
            .locale(Locale(identifier: "en_US_POSIX"))
        var values: [Double] = [
            0, -0.0, .nan, .infinity, -.infinity, 1e300, 1e-300, -0.004, -0.006, 0.005, 0.015, 0.125, 1.005, 2.675, -2.675, 0.995, 99.995,
            0.1 + 0.2, 9_999_999.99, 10_000_000.01, 123_456_789.125,
        ]
        for i in 0..<4000 { values += [Double(i) / 8, Double(i) * 0.005, Double(i) * -0.37, Double(i) / 3, Double(i) * 1234.5678] }
        let wrong = values.filter { PlainNumber.text($0) != $0.formatted(style) }
        #expect(wrong.isEmpty, "\(wrong.prefix(5))")
    }
}
