import Foundation
import SystemCore

/// Everything the managed fat-loss plan reads to decide: the planner's measurements plus what the
/// weekly check-ins, Stadig Lift's calendar and the person's settings add.
public struct ManagedInput: Sendable {
    public var planner: PlannerInput
    /// Oldest first, with the one that's due among them.
    public var checkIns: [CheckIn]
    /// Deload weeks from `SystemCalendar`; empty without Stadig Lift.
    public var deloads: [DayRange]
    /// The person's own finish waist, when they set one.
    public var finishWaistCm: Double?
    /// The day of Stadig Lift's latest measurements.
    public var waistDay: Day?
    public var restingKcal: Double
    public var completeDays: Set<Day>
    public var lifeModes: [LifeModePeriod]

    public init(
        planner: PlannerInput, checkIns: [CheckIn] = [], deloads: [DayRange] = [], finishWaistCm: Double? = nil, waistDay: Day? = nil,
        restingKcal: Double, completeDays: Set<Day> = [], lifeModes: [LifeModePeriod] = []
    ) {
        self.planner = planner
        self.checkIns = checkIns
        self.deloads = deloads
        self.finishWaistCm = finishWaistCm
        self.waistDay = waistDay
        self.restingKcal = restingKcal
        self.completeDays = completeDays
        self.lifeModes = lifeModes
    }
}

/// Where a cut ends, and how far off it is: a waist measurement when Stadig Lift has one, body fat
/// when there's an estimate, and nothing to measure by otherwise.
public struct FinishLine: Hashable, Sendable {
    public enum Measure: Hashable, Sendable {
        case waist(cm: Double)
        case bodyFat(percent: Double)
    }

    public var measure: Measure
    /// True when the finish is the default rather than one the person chose.
    public var isDefault: Bool
    /// Centimetres (waist) or percentage points (body fat) to go; never negative. Nil with nothing to measure by.
    public var toGo: Double?
    /// The tape is too old to say how far off the person is.
    public var stale: Bool

    public init(measure: Measure, isDefault: Bool, toGo: Double?, stale: Bool) {
        self.measure = measure
        self.isDefault = isDefault
        self.toGo = toGo
        self.stale = stale
    }

    static let fallbackHeightCm = 177.0
    static let fallbackHeightCmWomen = 165.0
    static let waistToHeight = 0.46

    /// The profile's height, or the usual one for the person's sex when it's missing.
    static func height(_ heightCm: Double?, sex: BiologicalSex) -> Double {
        if let heightCm, heightCm > 0 { return heightCm }
        return sex == .female ? fallbackHeightCmWomen : fallbackHeightCm
    }

    /// 0.46 of height, to the nearest half centimetre.
    public static func defaultWaist(heightCm: Double) -> Double {
        (heightCm * waistToHeight * 2).rounded() / 2
    }

    static func defaultBodyFat(sex: BiologicalSex) -> Double {
        switch sex {
        case .male: 14
        case .female: 22
        case .unspecified: 18
        }
    }

    public static func make(_ input: ManagedInput) -> FinishLine {
        let planner = input.planner
        let sex = planner.profile.sex
        let waistFinish = input.finishWaistCm ?? defaultWaist(heightCm: height(planner.profile.heightCm, sex: sex))
        if let waist = planner.waistCm {
            let stale = input.waistDay.map { $0.days(until: planner.today) > ManagedPlan.staleTapeDays } ?? false
            return FinishLine(
                measure: .waist(cm: waistFinish), isDefault: input.finishWaistCm == nil, toGo: max(0, waist - waistFinish), stale: stale)
        }
        if let bodyFat = planner.bodyFatPercent {
            let finish = defaultBodyFat(sex: sex)
            return FinishLine(measure: .bodyFat(percent: finish), isDefault: true, toGo: max(0, bodyFat - finish), stale: false)
        }
        // Nothing to measure by: the line is still the waist's, with no distance to it.
        return FinishLine(measure: .waist(cm: waistFinish), isDefault: input.finishWaistCm == nil, toGo: nil, stale: false)
    }

    /// Two tapes on different days at or under a waist finish line. One day measured twice is one reading.
    public static func reached(_ input: ManagedInput) -> Bool {
        guard case .waist(let finish) = make(input).measure else { return false }
        var days = Set(input.checkIns.compactMap(\.waist).filter { $0.cm <= finish }.map(\.day))
        if let tape = input.planner.waistCm, tape <= finish { days.insert(input.waistDay ?? input.planner.today) }
        return days.count >= 2
    }
}

/// The managed fat-loss plan: cuts paced by the distance to the finish line, with slow-gain blocks between.
public enum ManagedPlan {
    /// Cut blocks before a slow gain.
    public static let cutBlocks = 3
    public static let slowGainWeeks = 5
    /// Fractions of body weight a week.
    public static let slowGainRate = 0.0025
    public static let reverseRate = 0.001
    public static let miniCutRate = -0.015
    public static let miniCutWeeks = 2...6
    public static let finishMaintenanceWeeks = 10
    /// Days between decisions, when no deload is ahead.
    public static let decisionEvery = 35
    /// A rough guide: a centimetre off the waist is about a kilogram of weight.
    public static let kgPerWaistCm = 1.0
    /// A tape older than this says nothing about where the person is now.
    public static let staleTapeDays = 56

    /// A tenth of height off the waist, or ten points of body fat, is "far": the cut runs at 1% a week
    /// that far out and eases to 0.5% at the line.
    static let farFractionOfHeight = 0.1
    static let farBodyFatPoints = 10.0
    static let slowestCut = 0.005
    static let fastestCut = 0.01
    static let rateStep = 0.0005

    /// The weekly rate for a cut: negative, from 1% a week far from the line to 0.5% at it. A stale
    /// tape keeps the last rate when there is one.
    public static func cutRate(_ line: FinishLine, heightCm: Double?, sex: BiologicalSex, previous: Double?) -> Double {
        if line.stale, let previous { return previous }
        guard let toGo = line.toGo else { return -slowestCut }
        let far =
            switch line.measure {
            case .waist: farFractionOfHeight * FinishLine.height(heightCm, sex: sex)
            case .bodyFat: farBodyFatPoints
            }
        let fraction = min(1, max(0, toGo / far))
        let rate = slowestCut + (fastestCut - slowestCut) * fraction
        return -(rate / rateStep).rounded() * rateStep
    }

    /// A cut block's length: its loading weeks and the deload week after them.
    public static func blockWeeks(_ experience: TrainingExperience) -> Int {
        BlockScheduler.loadingWeeks(phase: NutritionPhase(kind: .cut, source: .macroTrack).effects, experience: experience) + 1
    }

    /// The weight, in kilograms, that's left to lose to reach the line.
    public static func toGoKg(_ line: FinishLine, weightKg: Double) -> Double? {
        guard let toGo = line.toGo else { return nil }
        switch line.measure {
        case .waist: return toGo * kgPerWaistCm
        case .bodyFat: return toGo * weightKg / 100
        }
    }
}
