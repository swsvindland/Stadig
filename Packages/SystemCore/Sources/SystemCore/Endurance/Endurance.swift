import Foundation

/// A fixed, repeatable conditioning test, taken about every four weeks at the end of a deload.
public enum EnduranceBenchmark: String, CaseIterable, Codable, Sendable, Identifiable {
    case row2k, bike12min, stairs10min
    /// Stored as "run2_4k", the name it had first.
    case run2400m = "run2_4k"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .row2k: "2 km row"
        case .bike12min: "12-minute bike"
        case .stairs10min: "10-minute StairMaster"
        case .run2400m: "2.4 km run"
        }
    }

    public var instructions: String {
        switch self {
        case .row2k: "Row 2,000 m as fast as you can hold. Same damper every time."
        case .bike12min: "Ride as far as you can in 12 minutes. Same bike and resistance every time."
        case .stairs10min: "Climb as many floors as you can in 10 minutes at a level you choose once and keep."
        case .run2400m: "Run 2.4 km as fast as you can hold, on the same route or treadmill incline."
        }
    }

    public enum Measure: String, Codable, Sendable { case timeSeconds, distanceMeters, floors }

    public var measure: Measure {
        switch self {
        case .row2k, .run2400m: .timeSeconds
        case .bike12min: .distanceMeters
        case .stairs10min: .floors
        }
    }

    /// Lower times are better; higher distances and floors are better.
    public var lowerIsBetter: Bool { measure == .timeSeconds }

    public var equipment: Equipment {
        switch self {
        case .row2k: .rower
        case .bike12min: .bike
        case .stairs10min: .stairClimber
        case .run2400m: .treadmill
        }
    }

    /// Relative improvement from one result to the next, positive when better.
    public func improvement(from old: Double, to new: Double) -> Double {
        guard old > 0, new > 0 else { return 0 }
        return lowerIsBetter ? (old - new) / old : (new - old) / old
    }
}

public struct BenchmarkResult: Hashable, Codable, Sendable, Identifiable {
    public var id: UUID
    public var benchmark: EnduranceBenchmark
    public var day: Day
    public var value: Double
    public var averageHeartRate: Double?

    public init(id: UUID = UUID(), benchmark: EnduranceBenchmark, day: Day, value: Double, averageHeartRate: Double? = nil) {
        self.id = id
        self.benchmark = benchmark
        self.day = day
        self.value = value
        self.averageHeartRate = averageHeartRate
    }
}

extension BenchmarkResult {
    /// The most seconds, metres or floors one is held to, which nobody has done.
    static let most = 1_000_000.0

    /// Whether it's one somebody did, and not a damaged one held at either end. 0 metres and 0 floors can be typed, but a time can't
    /// be 0.
    public var isReal: Bool { value < Self.most && (value > 0 || benchmark.measure != .timeSeconds) }

    /// As it was written, within a million seconds, metres or floors: a time is said in whole seconds, and the next result is divided by
    /// it. More, or next to nothing, is from a damaged backup.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        benchmark = try c.decode(EnduranceBenchmark.self, forKey: .benchmark)
        day = try c.decode(Day.self, forKey: .day)
        let result = try c.decode(Double.self, forKey: .value)
        value = result < 0.001 ? 0 : min(result, Self.most)
        averageHeartRate = try c.decodeIfPresent(Double.self, forKey: .averageHeartRate).flatMap { (0...1_000).contains($0) ? $0 : nil }
    }
}

/// Heart-rate zones from heart-rate reserve (Karvonen).
public struct HeartRateZones: Hashable, Codable, Sendable {
    public var resting: Double
    public var maximum: Double

    public init(resting: Double, maximum: Double) {
        self.resting = resting
        self.maximum = max(maximum, resting + 40)
    }

    /// Tanaka's age-predicted maximum.
    public static func estimated(age: Int?, resting: Double?) -> HeartRateZones {
        let max = 208 - 0.7 * Double(age ?? 35)
        return HeartRateZones(resting: resting ?? 62, maximum: max)
    }

    public func bpm(atReserve fraction: Double) -> Double { resting + (maximum - resting) * fraction }

    /// Zone 1–5 for a heart rate.
    public func zone(for bpm: Double) -> Int {
        let fraction = (bpm - resting) / (maximum - resting)
        switch fraction {
        case ..<0.6: return 1
        case ..<0.7: return 2
        case ..<0.8: return 3
        case ..<0.9: return 4
        default: return 5
        }
    }

    public func range(zone: Int) -> ClosedRange<Double> {
        let bounds: [Int: (Double, Double)] = [1: (0.5, 0.6), 2: (0.6, 0.7), 3: (0.7, 0.8), 4: (0.8, 0.9), 5: (0.9, 1)]
        let b = bounds[clamp(zone, 1, 5)]!
        return bpm(atReserve: b.0)...bpm(atReserve: b.1)
    }
}

/// How long to rest, and whether heart rate may end the rest early.
public struct RestPlan: Hashable, Codable, Sendable {
    /// The rest prescribed for this set.
    public var target: Int
    /// The rest can never end before this, whatever the heart rate says.
    public var minimum: Int
    /// Whether a recovered heart rate may end the rest early.
    public var heartRateGuided: Bool

    public init(target: Int, minimum: Int, heartRateGuided: Bool) {
        self.target = target
        self.minimum = min(minimum, target)
        self.heartRateGuided = heartRateGuided
    }
}

extension RestPlan {
    /// As it was written, within a day: a session's time is worked out from its rests, and more is from a damaged file.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        target = clamp(try c.decode(Int.self, forKey: .target), 0, 86_400)
        minimum = clamp(try c.decode(Int.self, forKey: .minimum), 0, 86_400)
        heartRateGuided = try c.decode(Bool.self, forKey: .heartRateGuided)
    }
}

public enum RestRole: String, Codable, Sendable {
    /// The deadlift off the floor, the blocks or the rack: the one lift that starts past two minutes.
    case deadlift
    /// The other heavy barbell lifts: recovery is mostly local and neural, so a minimum rest always holds.
    case heavyCompound
    case compound
    case accessory

    /// The rests a lift may be planned as it adapts to the person (`RestHabits`): long enough to come
    /// close to the last set, never so long that the time would be better spent on another set. Where it
    /// starts is the exercise's own (`RestDefaults`); isolation work never goes past that.
    public func range(start seconds: Int) -> ClosedRange<Int> {
        switch self {
        case .deadlift: 120...240
        case .heavyCompound: 90...180
        case .compound: 75...180
        case .accessory: min(45, seconds)...seconds
        }
    }
}

public enum Rest {
    /// A rest of `seconds` for a set, to the timer's quarter-minute and inside its role's range.
    /// Accessories and hypertrophy work may end early on a recovered heart rate; heavy compounds and
    /// sets of six or fewer never do.
    public static func plan(role: RestRole, reps: Int, seconds: Int, hrGuidance: Bool) -> RestPlan {
        let range = role.range(start: seconds)
        let target = min(range.upperBound, max(range.lowerBound, Int((Double(seconds) / 15).rounded() * 15)))
        let guided =
            switch role {
            case .deadlift, .heavyCompound: false
            case .compound: reps > 6
            case .accessory: true
            }
        return RestPlan(target: target, minimum: range.lowerBound, heartRateGuided: hrGuidance && guided)
    }

    /// Whether rest may end now: past the minimum and heart rate back to the recovered threshold.
    /// The threshold is about 55% of heart-rate reserve, or within 12 bpm of where the set began.
    public static func recovered(heartRate: Double, preSet: Double?, zones: HeartRateZones, elapsed: Int, plan: RestPlan) -> Bool {
        guard plan.heartRateGuided, elapsed >= plan.minimum else { return false }
        let threshold = max(zones.bpm(atReserve: 0.55), (preSet ?? 0) + 12)
        return heartRate <= threshold
    }
}

public enum HeartRateRecovery {
    /// The drop in the minute after a set: peak within ten seconds of the set's end, minus the
    /// heart rate at sixty seconds. Faster recovery means a better engine.
    public static func drop(samples: [(date: Date, bpm: Double)], setEnd: Date) -> (peak: Double, drop: Double)? {
        let peakWindow = samples.filter { abs($0.date.timeIntervalSince(setEnd)) <= 10 }
        guard let peak = peakWindow.map(\.bpm).max() else { return nil }
        let later = samples.filter { (50...75).contains($0.date.timeIntervalSince(setEnd)) }
        guard let after = later.min(by: { abs($0.date.timeIntervalSince(setEnd) - 60) < abs($1.date.timeIntervalSince(setEnd) - 60) }) else {
            return nil
        }
        return (peak, peak - after.bpm)
    }

    /// The trend in recovery for comparable sets, bpm per week; positive is improving.
    public static func trend(_ points: [(day: Day, drop: Double)]) -> Double? {
        guard points.count >= 4, let first = points.first?.day else { return nil }
        return leastSquaresSlope(x: points.map { Double(first.days(until: $0.day)) / 7 }, y: points.map(\.drop))
    }
}

/// The Endurance stat from the passive engine (VO2 max, resting heart rate) and benchmark trends.
public struct EnduranceAnalysis: Hashable, Sendable {
    public var vo2Max: Double?
    public var restingHeartRate: Double?
    public var latestBenchmark: BenchmarkResult?
    /// Change since the previous benchmark of the same kind, positive when better.
    public var benchmarkChange: Double?
    public var heartRateRecoveryTrend: Double?
    /// Weekly minutes of conditioning and declared cardio over the last four weeks.
    public var weeklyConditioningMinutes: Double
    public var score: Double?
    /// A lagging engine: Zone 2 belongs in a free block.
    public var engineLagging: Bool
    /// A lagging benchmark: intervals belong in the post-lift conditioning block.
    public var benchmarkLagging: Bool

    /// Why the engine lags, for a line of its own: too little cardio, or with enough of it, a low
    /// VO₂ max. Nil when it doesn't.
    public var laggingReason: String? {
        guard engineLagging else { return nil }
        return weeklyConditioningMinutes < Endurance.lightWeek ? "Under an hour of cardio a week" : "VO₂ max is on the low side for your age"
    }
}

public enum Endurance {
    /// Fewer minutes of cardio a week than this leave the aerobic base light.
    static let lightWeek = 60.0

    /// VO2 max (ml/kg/min) for "fair" and "excellent", by sex and age: lines through the treadmill
    /// percentiles of Kaminsky et al., 2015 (`SystemSources.endurance`). Fair is the 25th percentile of
    /// each decade from 30 on, and excellent falls between the 75th and the 90th.
    static func vo2Range(_ sex: BiologicalSex, age: Int?) -> ClosedRange<Double> {
        let past30 = Double(max(0, (age ?? 35) - 30))
        switch sex {
        case .female: return (26.5 - past30 * 0.25)...(40 - past30 * 0.4)
        case .male: return (37 - past30 * 0.4)...(52 - past30 * 0.4)
        case .unspecified: return (31.75 - past30 * 0.325)...(46 - past30 * 0.4)
        }
    }

    public static func analyse(
        vo2Max: Double?, restingHeartRate: Double?, benchmarks: [BenchmarkResult],
        hrrTrend: Double?, weeklyConditioningMinutes: Double, sex: BiologicalSex, age: Int?
    ) -> EnduranceAnalysis {
        let sorted = benchmarks.sorted { $0.day < $1.day }
        let latest = sorted.last
        var change: Double?
        if let latest, let previous = sorted.dropLast().last(where: { $0.benchmark == latest.benchmark }) {
            change = latest.benchmark.improvement(from: previous.value, to: latest.value)
        }
        var parts: [Double] = []
        if let vo2Max {
            let range = vo2Range(sex, age: age)
            parts.append(clamp((vo2Max - range.lowerBound + 10) / (range.upperBound - range.lowerBound + 10), 0, 1.1) * 100)
        }
        if let rhr = restingHeartRate { parts.append(clamp((85 - rhr) / 35, 0, 1) * 100) }
        // Zone 2 guidance: ~150 minutes a week is a solid base.
        parts.append(clamp(weeklyConditioningMinutes / 150, 0, 1) * 100)
        let score = parts.reduce(0, +) / Double(parts.count)
        let engineLagging = weeklyConditioningMinutes < lightWeek || (vo2Max.map { $0 < vo2Range(sex, age: age).lowerBound } ?? false)
        let benchmarkLagging = (change.map { $0 < 0.005 } ?? false)
        return EnduranceAnalysis(
            vo2Max: vo2Max, restingHeartRate: restingHeartRate, latestBenchmark: latest, benchmarkChange: change,
            heartRateRecoveryTrend: hrrTrend, weeklyConditioningMinutes: weeklyConditioningMinutes,
            score: score, engineLagging: engineLagging, benchmarkLagging: benchmarkLagging)
    }
}
