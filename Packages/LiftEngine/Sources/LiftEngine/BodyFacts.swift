import SystemCore

// What Body decides before any words: when the last check-in was, how the tape has moved, which side
// lags and how fast the waist is going. Each platform words and draws them.

/// The facts behind Body and the check-in's tape.
public enum BodyFacts {
    /// When the last check-in was, for Body's header.
    public enum LastCheckIn: Hashable, Sendable {
        case today
        /// Under a week ago, so its weekday names it.
        case thisWeek(Day)
        case earlier(Day)
    }

    /// Nil with nothing measured.
    public static func lastCheckIn(_ measurements: [BodyMeasurements], today: Day) -> LastCheckIn? {
        guard let day = measurements.map(\.day).max() else { return nil }
        let days = day.days(until: today)
        if days == 0 { return .today }
        return days < 7 ? .thisWeek(day) : .earlier(day)
    }

    /// The last measurements' day while they still count for this week's check-in, a week ago at the furthest.
    /// `measurements` are oldest first, as `LiftReading` gives them.
    public static func measuredThisWeek(_ measurements: [BodyMeasurements], today: Day) -> Day? {
        guard let last = measurements.last, last.day >= today.adding(days: -7) else { return nil }
        return last.day
    }

    // MARK: The tape

    /// The sizes Body's row of the latest tape has, in its order.
    public enum TapeField: String, CaseIterable, Sendable {
        case chest, waist, hips, arm, thigh

        func read(_ measurements: BodyMeasurements) -> Double? {
            switch self {
            case .chest: measurements.chestCm
            case .waist: measurements.waistCm
            case .hips: measurements.hipsCm
            case .arm: measurements.size(.arm)
            case .thigh: measurements.size(.thigh)
            }
        }
    }

    /// A size as last measured, and its change since the first time it was.
    public struct TapeReading: Hashable, Sendable {
        public var field: TapeField
        public var cm: Double
        /// Nil with one reading: there's nothing to have changed from.
        public var changeCm: Double?
    }

    /// The last reading of each size, which can be from different check-ins; one never measured is left out.
    public static func latestTape(_ measurements: [BodyMeasurements]) -> [TapeReading] {
        let sorted = measurements.sorted { $0.day < $1.day }
        return TapeField.allCases.compactMap { field in
            let values = sorted.compactMap(field.read)
            guard let last = values.last else { return nil }
            return TapeReading(field: field, cm: last, changeCm: values.count > 1 ? last - values[0] : nil)
        }
    }

    // MARK: Waist to height

    public struct WaistToHeight: Hashable, Sendable {
        public var ratio: Double
        /// Under half the height.
        public var healthy: Bool
        /// Where it stands on a ruler from 0.40 to 0.60, 0 to 1.
        public var fraction: Double
    }

    public static func waistToHeight(_ physique: PhysiqueAnalysis) -> WaistToHeight? {
        physique.waistToHeight.map { WaistToHeight(ratio: $0, healthy: $0 < 0.5, fraction: clamp(($0 - 0.4) / 0.2, 0, 1)) }
    }

    // MARK: Proportions

    /// What's beside a ratio: how it closes, or its target.
    public enum RatioCaption: Hashable, Sendable {
        /// Fat loss closes it.
        case fatLoss
        /// The target, said plainly ("0.72 or under").
        case target(String)
        case onTarget
    }

    public static func caption(_ reading: ProportionReading, sex: BiologicalSex) -> RatioCaption {
        switch reading.cause {
        case .fat: .fatLoss
        case .build: .target(reading.rule.targetText(sex: sex))
        case nil: reading.magnitude == 0 ? .onTarget : .target(reading.rule.targetText(sex: sex))
        }
    }

    /// A limb's left against its right, and the side that has lagged (`Asymmetry`), if one has.
    public struct Sides: Hashable, Sendable {
        public var limb: Limb
        public var leftCm: Double
        public var rightCm: Double
        public var laggingLeft: Bool
        public var laggingRight: Bool
    }

    /// Each limb measured on both sides.
    public static func sides(_ physique: PhysiqueAnalysis) -> [Sides] {
        Limb.allCases.compactMap { limb in
            guard let sides = physique.latest?.sides(limb) else { return nil }
            let lagging = physique.asymmetries.first { $0.limb == limb }?.smaller
            return Sides(
                limb: limb, leftCm: sides.left, rightCm: sides.right, laggingLeft: lagging == .left, laggingRight: lagging == .right)
        }
    }

    // MARK: The waist over the weeks

    public struct WaistPoint: Hashable, Sendable {
        public var day: Day
        public var value: Double
    }

    /// The waist from the first check-in to the last, in the unit asked for.
    public struct WaistTrend: Hashable, Sendable {
        /// Oldest first; at least two.
        public var points: [WaistPoint]
        /// Between the first and the last, to the nearest week, and never none.
        public var weeks: Int
        /// The last less the first: negative is smaller.
        public var change: Double
        /// How much it moves in a week, whichever way.
        public var perWeek: Double
        /// What a chart of it covers: the first mark to the last, every point inside but for the rounding error an
        /// inch kept in centimetres comes back with.
        public var domain: ClosedRange<Double>
        /// Two to four round values to draw lines at, lowest first.
        public var marks: [Double]
    }

    /// Nil until the waist has been measured twice.
    public static func waistTrend(_ measurements: [BodyMeasurements], unit: LengthUnit) -> WaistTrend? {
        let points = measurements.sorted { $0.day < $1.day }.compactMap { m in
            m.waistCm.map { WaistPoint(day: m.day, value: unit.fromCentimetres($0)) }
        }
        guard points.count >= 2, let first = points.first, let last = points.last else { return nil }
        let weeks = max(1, Int((Double(first.day.days(until: last.day)) / 7).rounded()))
        let change = last.value - first.value
        let values = points.map(\.value)
        let marks = Self.marks(from: values.min() ?? first.value, to: values.max() ?? last.value)
        return WaistTrend(
            points: points, weeks: weeks, change: change, perWeek: abs(change) / Double(weeks),
            domain: (marks.first ?? first.value)...(marks.last ?? last.value), marks: marks)
    }

    /// Round values around a line from its lowest to its highest: the finest steps of 0.5, 1, 2, 5, 10 and
    /// so on that take four marks or fewer. They start near the line, not at zero, where a waist's change
    /// couldn't be seen. Only a lowest value under one step starts them there, and that takes a highest over
    /// twice the lowest (1.8 beside 86, a slip of the tape), or a waist of half a unit: no real one does.
    /// A line that's flat on a mark gets one either side.
    static func marks(from lowest: Double, to highest: Double) -> [Double] {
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
