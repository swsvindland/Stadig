import Foundation

/// The round values a chart's scale is marked at.
public enum ChartMarks {
    /// Round values around a line from its lowest to its highest: the finest steps of 0.5, 1, 2, 5, 10 and
    /// so on that take four marks or fewer. They start near the line, not at zero, where a waist's change
    /// couldn't be seen. Only a lowest value under one step starts them there, and that takes a highest over
    /// twice the lowest (1.8 beside 86, a slip of the tape), or a waist of half a unit: no real one does.
    /// A line that's flat on a mark gets one either side, and one with an end that isn't a number has none.
    public static func marks(from lowest: Double, to highest: Double) -> [Double] {
        guard lowest.isFinite, highest.isFinite else { return [] }
        var step = 0.5
        var decade = 1.0
        var next = 0
        // A hair past a mark is on it: 26 in is kept as 66.04 cm and comes back as 26.000000000000004, and the
        // mark above that would leave a flat line on the chart's edge.
        let hair = 1e-9
        func ends() -> (low: Double, high: Double) { ((lowest / step + hair).rounded(.down), (highest / step - hair).rounded(.up)) }
        while ends().high - ends().low > 3 {
            step = [1, 2, 5][next] * decade
            next += 1
            if next == 3 { (next, decade) = (0, decade * 10) }
        }
        var (low, high) = ends()
        if low == high { (low, high) = (low - 1, high + 1) }
        return stride(from: low, through: high, by: 1).map { $0 * step }
    }
}
