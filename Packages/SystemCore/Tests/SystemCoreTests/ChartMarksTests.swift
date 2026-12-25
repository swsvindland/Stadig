import Foundation
import Testing

@testable import SystemCore

/// The round values a chart's scale is marked at, as Stadig Lift's waist line has them (`BodyFactsTests`).
struct ChartMarksTests {
    /// The marks for a line through `values`, with what's true of all of them checked: two to four, lowest first, every value between
    /// the first and the last (to a rounding error), and from 50 up never one at zero.
    private func marks(_ values: Double...) throws -> [Double] {
        let low = try #require(values.min())
        let high = try #require(values.max())
        let marks = ChartMarks.marks(from: low, to: high)
        #expect((2...4).contains(marks.count) && marks == marks.sorted(), "\(values): \(marks)")
        let first = try #require(marks.first)
        let last = try #require(marks.last)
        #expect(first - 1e-6 <= low && high <= last + 1e-6, "\(values): \(marks)")
        if low >= 50 { #expect(first > 0, "\(values): \(marks)") }
        return marks
    }

    @Test func theScaleHoldsTheLine() throws {
        #expect(try marks(86, 85) == [85, 85.5, 86])
        #expect(try marks(86, 84.2, 82.5) == [82, 84, 86])
        #expect(try marks(110, 104, 85.5) == [80, 90, 100, 110])
        // A line that hasn't moved still has a scale.
        #expect(try marks(86, 86) == [85.5, 86, 86.5])
        #expect(try marks(86.2, 86.2) == [86, 86.5])
        for tenths in stride(from: 500, through: 1500, by: 37) {
            for change in [0, 1, 4, 9, 23, 58, 140, 333] {
                _ = try marks(Double(tenths) / 10, Double(tenths - change) / 10)
                _ = try marks(Double(tenths) / 25.4, Double(tenths - change) / 25.4)
            }
        }
        _ = try marks(1.8, 1000)
    }

    @Test func aWeightsScaleInBothUnits() throws {
        #expect(try marks(80.2, 84.6) == [80, 82, 84, 86])
        #expect(try marks(176, 190) == [175, 180, 185, 190])
    }

    /// 26 in is kept as 66.04 cm, which comes back as 26.000000000000004: that's 26, not a hair past the mark.
    @Test func inchesKeptAsCentimetresStillSitOnTheirMark() throws {
        func inches(_ first: Double, _ last: Double) throws -> [Double] {
            try marks(
                LengthUnit.inch.fromCentimetres(LengthUnit.inch.toCentimetres(first)),
                LengthUnit.inch.fromCentimetres(LengthUnit.inch.toCentimetres(last)))
        }
        #expect(try inches(26, 26) == [25.5, 26, 26.5])
        for half in 40...120 {
            let waist = Double(half) / 2
            #expect(try inches(waist, waist) == [waist - 0.5, waist, waist + 0.5], "flat at \(waist) in")
        }
        // 31 comes back a hair under itself: no mark is spent below it.
        #expect(try inches(32.5, 31) == [31, 31.5, 32, 32.5])
        #expect(try inches(26, 24.5) == [24.5, 25, 25.5, 26])
    }

    /// A line with no lowest or no highest has no scale, and asking for one comes back.
    @Test(arguments: [Double.nan, .infinity, -.infinity]) func anEndThatIsNoNumberHasNoMarks(end: Double) {
        #expect(ChartMarks.marks(from: end, to: 86).isEmpty)
        #expect(ChartMarks.marks(from: 84, to: end).isEmpty)
        #expect(ChartMarks.marks(from: end, to: end).isEmpty)
    }

    @Test func onlyALowestUnderHalfTheHighestStartsTheScaleAtZero() throws {
        #expect(try marks(86, 1.8) == [0, 50, 100])
        #expect(try marks(101, 49) == [0, 50, 100, 150])
        for lowest in 1...150 {
            for highest in lowest...(2 * lowest) {
                let marks = ChartMarks.marks(from: Double(lowest), to: Double(highest))
                #expect((marks.first ?? 0) > 0, "\(lowest) to \(highest): \(marks)")
            }
        }
    }
}
