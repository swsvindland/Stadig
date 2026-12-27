import Foundation
import SystemCore

/// Body weight as a trend: daily weigh-ins are mostly water, so only the smoothed line means much.
public struct WeightTrend: Hashable, Sendable {
    public struct Point: Hashable, Sendable {
        public var day: Day
        public var trend: Double
        /// The day's own weigh-in, when there was one.
        public var scale: Double?
        /// Whether that weigh-in counts (not a day just back from a trip or ill).
        public var counted: Bool
    }

    /// One point per day from the first weigh-in to the last day asked for.
    public var points: [Point]
    /// Scatter of weigh-ins around the trend, kg.
    public var noise: Double
    /// Readings far from the days on both sides: likely misreads, left out of the trend.
    public var outliers: [WeighIn]

    public subscript(day: Day) -> Double? { points.first { $0.day == day }?.trend }
    public var latest: Point? { points.last }

    /// Change per week over the last `days`, from a least-squares line through the trend.
    public func weeklyChange(days: Int = 14, ending: Day? = nil) -> Double? {
        let end = ending ?? points.last?.day
        guard let end else { return nil }
        let window = points.filter { $0.day > end.adding(days: -days) && $0.day <= end }
        guard window.count >= max(5, days / 3), let first = window.first else { return nil }
        let xs = window.map { Double(first.day.days(until: $0.day)) }
        let ys = window.map(\.trend)
        let n = Double(window.count)
        let mx = xs.reduce(0, +) / n
        let my = ys.reduce(0, +) / n
        var num = 0.0
        var den = 0.0
        for (x, y) in zip(xs, ys) {
            num += (x - mx) * (y - my)
            den += (x - mx) * (x - mx)
        }
        return den == 0 ? 0 : num / den * 7
    }

    public static let empty = WeightTrend(points: [], noise: 0.6, outliers: [])
}

public enum Weight {
    /// How quickly the trend's level follows the scale: half of a reading's surprise is absorbed
    /// after this many days.
    public static let levelHalfLife = 4.0
    /// How quickly the trend's rate of change follows: slower, so a few water days don't tilt it.
    public static let slopeHalfLife = 14.0
    /// Past this many days without a reading the trend stops extrapolating and holds.
    public static let projectionDays = 7

    /// A weight a person could be, in kg: anything else is a typo or a misread.
    public static func isPlausible(kg: Double) -> Bool { kg > 20 && kg < 400 }

    /// A reading the trend can use: not ignored by the person, and a plausible weight.
    public static func counts(_ weighIn: WeighIn) -> Bool { !weighIn.excluded && isPlausible(kg: weighIn.kg) }

    /// The trend through `through`: same-day weigh-ins averaged, then smoothed for both level and
    /// rate (Holt's method), so a steady loss or gain is followed without the lag a plain average
    /// has. Readings marked excluded, days in `ignored` (just back from a trip, or ill: that's
    /// water) and lone misreads don't move it.
    public static func trend(_ weighIns: [WeighIn], through: Day, ignored: Set<Day> = []) -> WeightTrend {
        let usable = weighIns.filter(counts)
        var byDay: [Day: Double] = [:]
        for (day, list) in Dictionary(grouping: usable, by: \.day) { byDay[day] = list.map(\.kg).reduce(0, +) / Double(list.count) }
        // A spike more than 3% away from both neighbours, on the same side of both, is a likely
        // misread. A reading between a higher one and a lower one is a trend, however sparse.
        let days = byDay.keys.sorted()
        var outliers: [WeighIn] = []
        for (i, day) in days.enumerated() {
            guard let kg = byDay[day] else { continue }
            let neighbours = [i > 0 ? byDay[days[i - 1]] : nil, i + 1 < days.count ? byDay[days[i + 1]] : nil].compactMap { $0 }
            guard neighbours.count == 2, neighbours.allSatisfy({ abs($0 - kg) > kg * 0.03 }) else { continue }
            if (neighbours[0] - kg) * (neighbours[1] - kg) > 0 {
                outliers += usable.filter { $0.day == day }
                byDay[day] = nil
            }
        }
        guard let start = byDay.keys.min(), start <= through else { return WeightTrend(points: [], noise: 0.6, outliers: outliers) }
        // Start from the median of the first week so one odd first reading doesn't skew it.
        let opening = byDay.filter { $0.key < start.adding(days: 7) }.values.sorted()
        var level = opening[opening.count / 2]
        var slope = 0.0
        var points: [WeightTrend.Point] = []
        var residuals: [Double] = []
        var last = start
        for day in stride(from: start, through: through, by: 1) {
            let scale = byDay[day]
            if let scale, !ignored.contains(day) {
                let gap = Double(max(1, last.days(until: day)))
                let projected = level + slope * min(gap, Double(projectionDays))
                let alpha = 1 - pow(0.5, gap / levelHalfLife)
                let beta = 1 - pow(0.5, gap / slopeHalfLife)
                residuals.append(scale - projected)
                let next = projected + alpha * (scale - projected)
                slope += beta * ((next - level) / gap - slope)
                level = next
                last = day
            }
            let ahead = Double(min(last.days(until: day), projectionDays))
            points.append(
                WeightTrend.Point(
                    day: day, trend: level + slope * ahead, scale: scale,
                    counted: scale != nil && !ignored.contains(day)))
        }
        let noise = residuals.count >= 5 ? sqrt(residuals.map { $0 * $0 }.reduce(0, +) / Double(residuals.count)) : 0.6
        return WeightTrend(points: points, noise: max(0.2, noise), outliers: outliers)
    }
}

/// Maintenance calories: a formula guess first, then what intake and the weight trend reveal.
public struct MaintenanceEstimate: Hashable, Codable, Sendable {
    public enum Basis: String, Codable, Sendable {
        /// Only the formula: no data yet.
        case formula
        /// Formula and data blended.
        case blended
        /// The data dominates.
        case data
    }

    public var kcal: Double
    public var low: Double
    public var high: Double
    public var basis: Basis
    /// Usable days of intake behind it.
    public var days: Int
    /// The formula's guess, for comparison ("maintenance looks lower than expected").
    public var formula: Double

    public var spread: Double { (high - low) / 2 }

    public var label: String {
        switch spread {
        case 350...: "Early estimate, still learning"
        case 200..<350: "Getting there"
        default: "Solid"
        }
    }
}

/// Energy balance over a window: mean intake on usable days against the slope of the weigh-ins.
public struct EnergyObservation: Hashable, Sendable {
    /// Usable days: complete with entries, or fasting with none. Gaps and partial days are unknown, never zero.
    public var used: Int
    /// Mean intake on the usable days.
    public var intake: Double
    /// Day-to-day scatter of that intake.
    public var intakeSpread: Double
    /// Weight change in kg a day, from a straight line through the weigh-ins.
    public var slope: Double
    /// Standard error of that slope.
    public var slopeError: Double
    public var weighInDays: Int
    /// Days from the first weigh-in in the window to the last.
    public var span: Int

    /// What maintenance must have been.
    public var raw: Double { intake - slope * Energy.kcalPerKg }
    public var weeklyKg: Double { slope * 7 }
    /// Standard error of ``raw``: scale scatter, intake scatter, and a floor for logging error.
    public var rawError: Double {
        let fromWeight = slopeError * Energy.kcalPerKg
        let fromIntake = intakeSpread / Double(max(1, used)).squareRoot()
        return (fromWeight * fromWeight + fromIntake * fromIntake + Energy.loggingError * Energy.loggingError).squareRoot()
    }
}

public enum Energy {
    /// kcal in a kg of body-weight change, mixed fat and lean tissue.
    public static let kcalPerKg = 7700.0
    /// The floor on how well logs can know intake, kcal a day: labels and portions are never exact.
    public static let loggingError = 75.0

    /// Mifflin–St Jeor resting energy.
    public static func restingEnergy(sex: BiologicalSex, kg: Double, heightCm: Double, age: Int) -> Double {
        let base = 10 * kg + 6.25 * heightCm - 5 * Double(age)
        switch sex {
        case .male: return base + 5
        case .female: return base - 161
        case .unspecified: return base - 78
        }
    }

    /// Resting energy for a profile on a day, with the formula's fallbacks for what isn't known:
    /// 177 cm (165 for women) and 35 years.
    public static func restingEnergy(profile: SharedProfile, kg: Double, on day: Day) -> Double {
        restingEnergy(
            sex: profile.sex, kg: kg, heightCm: profile.heightCm ?? (profile.sex == .female ? 165 : 177), age: profile.age(on: day) ?? 35)
    }

    /// Activity multiplier from training days and other weekly activity. With a step count,
    /// everyday movement comes from it (0.02 of resting energy per 1,000 steps either side of
    /// 7,500) instead of an assumed average.
    public static func activityFactor(trainingDays: Int, otherActiveMinutes: Double, dailySteps: Double? = nil) -> Double {
        let everyday = dailySteps.map { clamp(1.35 + 0.02 * ($0 - 7_500) / 1_000, 1.2, 1.6) } ?? 1.35
        return clamp(everyday + 0.04 * Double(trainingDays) + otherActiveMinutes / 60 * 0.012, 1.2, 1.8)
    }

    /// The formula guess, with a typical error of about 15%.
    public static func formula(
        sex: BiologicalSex, kg: Double, heightCm: Double?, age: Int?, trainingDays: Int,
        otherActiveMinutes: Double, dailySteps: Double? = nil
    ) -> Double {
        let height = heightCm ?? (sex == .female ? 165 : 177)
        return restingEnergy(sex: sex, kg: kg, heightCm: height, age: age ?? 35)
            * activityFactor(trainingDays: trainingDays, otherActiveMinutes: otherActiveMinutes, dailySteps: dailySteps)
    }

    /// Energy balance over a window. The weight change comes from a least-squares line through
    /// the weigh-ins themselves, not the smoothed trend, which lags. Intake is the mean of usable
    /// days, so a missing or partial day is unknown rather than zero.
    public static func observe(trend: WeightTrend, usable: [Day: Double], window: DayRange) -> EnergyObservation {
        let intakes = window.days.compactMap { usable[$0] }
        let used = intakes.count
        let intake = used == 0 ? 0 : intakes.reduce(0, +) / Double(used)
        let intakeSpread = used < 2 ? 400 : (intakes.map { ($0 - intake) * ($0 - intake) }.reduce(0, +) / Double(used - 1)).squareRoot()

        let readings = trend.points.filter { window.contains($0.day) && $0.counted }.compactMap { p in p.scale.map { (p.day, $0) } }
        guard readings.count >= 2, let first = readings.first?.0, let last = readings.last?.0 else {
            return EnergyObservation(
                used: used, intake: intake, intakeSpread: intakeSpread, slope: 0, slopeError: 1,
                weighInDays: readings.count, span: 0)
        }
        let xs = readings.map { Double(first.days(until: $0.0)) }
        let ys = readings.map(\.1)
        let n = Double(readings.count)
        let mx = xs.reduce(0, +) / n
        let my = ys.reduce(0, +) / n
        var sxy = 0.0
        var sxx = 0.0
        for (x, y) in zip(xs, ys) {
            sxy += (x - mx) * (y - my)
            sxx += (x - mx) * (x - mx)
        }
        let slope = sxx == 0 ? 0 : sxy / sxx
        // Scatter around the line, inflated by a third: water swings run for days at a time, so
        // weigh-ins are less independent than they look. A floor for when the points happen to line up.
        let residual = zip(xs, ys).map { x, y in y - (my + slope * (x - mx)) }
        let fitted = readings.count > 2 ? (residual.map { $0 * $0 }.reduce(0, +) / (n - 2)).squareRoot() : 0.6
        let sigma = max(fitted * 1.3, readings.count >= 8 ? 0.3 : 0.6)
        let slopeError = sxx == 0 ? 1 : sigma / sxx.squareRoot()
        return EnergyObservation(
            used: used, intake: intake, intakeSpread: intakeSpread, slope: slope, slopeError: slopeError,
            weighInDays: readings.count, span: first.days(until: last))
    }

    /// Blends the formula with energy balance by how much each can be trusted. The first week
    /// of weigh-ins is skipped: early changes are water.
    public static func estimate(trend: WeightTrend, usable: [Day: Double], formula: Double, through: Day, window: Int = 28) -> MaintenanceEstimate {
        let formulaSD = formula * 0.15
        guard let firstDay = trend.points.first?.day else {
            return estimate(formula, sd: formulaSD, basis: .formula, days: 0, formula: formula)
        }
        let start = max(firstDay.adding(days: 7), through.adding(days: -(window - 1)))
        guard start < through else { return estimate(formula, sd: formulaSD, basis: .formula, days: 0, formula: formula) }
        let observation = observe(trend: trend, usable: usable, window: DayRange(start, through))
        guard observation.used >= 5, observation.weighInDays >= 4, observation.span >= 6 else {
            return estimate(formula, sd: formulaSD, basis: .formula, days: observation.used, formula: formula)
        }
        let dataSD = max(50, observation.rawError)
        let wf = 1 / (formulaSD * formulaSD)
        let wd = 1 / (dataSD * dataSD)
        let blended = (formula * wf + observation.raw * wd) / (wf + wd)
        let sd = 1 / (wf + wd).squareRoot()
        return estimate(blended, sd: sd, basis: wd > wf * 3 ? .data : .blended, days: observation.used, formula: formula)
    }

    private static func estimate(_ kcal: Double, sd: Double, basis: MaintenanceEstimate.Basis, days: Int, formula: Double) -> MaintenanceEstimate {
        func round50(_ x: Double) -> Double { (x / 50).rounded() * 50 }
        return MaintenanceEstimate(
            kcal: round50(kcal), low: round50(kcal - 1.5 * sd), high: round50(kcal + 1.5 * sd), basis: basis,
            days: days, formula: round50(formula))
    }
}

// MARK: - Weekly check-ins

/// The targets in force from a day on: set at onboarding's end and by each weekly check-in.
public struct CheckIn: Hashable, Codable, Sendable, Identifiable {
    public enum Status: String, Codable, Sendable, CaseIterable {
        /// Updated from the data.
        case updated
        /// Not enough data yet; the previous numbers stand.
        case learning
        /// Something looked off (a jump, a fast change); the previous numbers stand.
        case holding
        /// Set by the person.
        case manual
        /// Maintenance dropped mostly because steps fell: targets hold once while they come back.
        case steps
    }

    public var id: UUID
    public var day: Day
    /// The maintenance the targets are built on.
    public var expenditure: Double
    public var kcal: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double
    public var status: Status
    public var reason: String
    /// With the person's own targets in force (`.manual`), the targets the plan would have set from
    /// this day, so its weekly steps carry on underneath them (`OwnTargets`). Nil on the plan's own
    /// check-ins, on the person's set before the plan had calories (the assessment), and in records
    /// from before own targets: optional, so those read as they are and older builds skip it.
    public var plan: MacroTargets?
    /// The change to the plan this check-in found worth making (`PhasePlanner.check`), in its own
    /// words: Plan and Today offer it until it's used or the person keeps their plan, so a rule
    /// that holds is asked about once a week rather than every day. Nil when the plan stood, once
    /// it's kept, and in check-ins from before the plan check was weekly: optional, so those read
    /// as they are and older builds skip it.
    public var planCheck: String?
    /// The week's three answers, when the person gave them at this check-in. Nil in records from
    /// before the questions: optional, so those read as they are and older builds skip it.
    public var answers: WeekAnswers?
    /// The latest tape reading Macro saw that week. Optional for the same reason as `answers`.
    public var waist: TapeReading?
    /// The phase this check-in set targets for: a check-in made on Sunday is for the phase that
    /// starts Monday, whatever is in force that day. Nil in records from before check-ins said, and
    /// then the day alone says which phase it belongs to: optional, so those read as they are and
    /// older builds skip it.
    public var madeFor: PhaseStamp?
    /// How many weeks in a row a flat scale in a lean bulk has been let wait while strength climbs.
    /// Nil on every other check-in, and in older records.
    public var graceWeeks: Int?
    public var updatedAt: Date

    public init(
        id: UUID = UUID(), day: Day, expenditure: Double, kcal: Double, protein: Double, carbs: Double, fat: Double,
        status: Status, reason: String, plan: MacroTargets? = nil, planCheck: String? = nil,
        answers: WeekAnswers? = nil, waist: TapeReading? = nil, graceWeeks: Int? = nil,
        madeFor: PhaseStamp? = nil, updatedAt: Date = Date()
    ) {
        self.id = id
        self.day = day
        self.expenditure = expenditure
        self.kcal = kcal
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.status = status
        self.reason = reason
        self.plan = plan
        self.planCheck = planCheck
        self.answers = answers
        self.waist = waist
        self.graceWeeks = graceWeeks
        self.madeFor = madeFor
        self.updatedAt = updatedAt
    }

    /// One check-in a day, whichever device makes it: the id comes from the day, so two devices
    /// that check in before syncing save one record, and the newer save wins.
    public static func id(for day: Day) -> UUID { UUID(checkInNamespace, salt: day.ordinal) }
}

extension CheckIn {
    /// As it was written, with targets no lower than none and within a million, and a thousand weeks of waiting at most: more is from a
    /// damaged backup. A tape outside a centimetre and ten metres is none: held to a centimetre, it would be at any finish line.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func amount(_ key: CodingKeys) throws -> Double { clamp(try c.decode(Double.self, forKey: key), 0, 1_000_000) }
        id = try c.decode(UUID.self, forKey: .id)
        day = try c.decode(Day.self, forKey: .day)
        expenditure = try amount(.expenditure)
        kcal = try amount(.kcal)
        protein = try amount(.protein)
        carbs = try amount(.carbs)
        fat = try amount(.fat)
        status = try c.decode(Status.self, forKey: .status)
        reason = try c.decode(String.self, forKey: .reason)
        plan = try c.decodeIfPresent(MacroTargets.self, forKey: .plan)
        planCheck = try c.decodeIfPresent(String.self, forKey: .planCheck)
        answers = try c.decodeIfPresent(WeekAnswers.self, forKey: .answers)
        waist = try c.decodeIfPresent(TapeReading.self, forKey: .waist).flatMap { (1...1_000).contains($0.cm) ? $0 : nil }
        madeFor = try c.decodeIfPresent(PhaseStamp.self, forKey: .madeFor)
        graceWeeks = try c.decodeIfPresent(Int.self, forKey: .graceWeeks).map { clamp($0, 0, 1_000) }
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
    }

    /// Whether an amount is one somebody worked out, and not a damaged one held at either end.
    static func isReal(_ amount: Double) -> Bool { amount > 0 && amount < 1_000_000 }
}

/// Which phase a check-in was made for: its kind and the day it starts, which is what tells one phase
/// from another when a plan is rebuilt (its length and rate change; the id may not survive a sync).
public struct PhaseStamp: Hashable, Codable, Sendable {
    public var kind: PhaseKind
    public var start: Day

    public init(_ phase: PlannedPhase) {
        kind = phase.kind
        start = phase.start
    }
}

/// Stable ids for check-ins, apart from the day summaries' so the two can't collide.
let checkInNamespace = UUID(uuidString: "3B9F6E2C-8A41-4D7E-B5C0-1E6A9D4F2C87")!

/// Stable ids for the phases a managed plan makes, apart from the check-ins' and the day summaries'.
let phaseNamespace = UUID(uuidString: "84528D7C-CEDE-46D7-911B-61F050507CFF")!

public enum CheckIns {
    /// How far the expenditure moves toward a new observation each week.
    public static let damping = 0.35

    /// The day of the week check-ins are dated: the first of the app's week (the Week desk's and meal
    /// prep's), so a week on the desk runs on one set of targets and the plan is looked at once, for
    /// the week ahead. Each is made the day before, on Sunday, so the week's numbers are known before
    /// it starts.
    public static let weekday = Weekday.monday

    /// The Monday the check-in after one dated `day` starts: the Monday nearest a week on, four to ten
    /// days later. It's due the Sunday before (`isDue`). A plan started midweek gets its first on
    /// whichever Monday is closer to a week, so it's never a day or two after the targets were set,
    /// and a check-in made late (the app wasn't opened on the Sunday or the Monday) is followed by
    /// the next Monday's, not by one a week after it.
    public static func next(after day: Day) -> Day {
        let earliest = day.adding(days: 4)
        return earliest.adding(days: (weekday.rawValue - earliest.weekday.rawValue + 7) % 7)
    }

    /// The day the check-in made `today` is dated: the Monday it's due, or today when that's later. A
    /// check-in made on Sunday is dated the Monday its targets start, so the check-in in force on a
    /// day needs no change anywhere.
    public static func dueDay(last: CheckIn?, today: Day) -> Day {
        last.map { max(today, next(after: $0.day)) } ?? today
    }

    /// The week's check-in: the last of `checkIns` (oldest first) dated on or before tomorrow, so
    /// next week's counts from Sunday, once it's made.
    public static func newest(_ checkIns: [CheckIn], today: Day) -> CheckIn? {
        checkIns.last { $0.day <= today.adding(days: 1) }
    }

    /// Whether the week's check-in is due today: from the Sunday before the Monday it starts, so
    /// next week's numbers are made and seen on Sunday (`dueDay` dates it Monday). `last` is the
    /// newest check-in (`newest`), not the one in force: once Sunday's is made, it isn't due again.
    public static func isDue(last: CheckIn?, today: Day) -> Bool {
        guard let last else { return true }
        return today >= next(after: last.day).adding(days: -1)
    }

    /// A plan's first targets, straight from the maintenance estimate: nothing in this plan came
    /// before them to step from. It replaces any check-in already made today.
    public static func start(
        _ plan: PhasePlan, today: Day, maintenance: Double, weightKg: Double, referenceKg: Double, restingKcal: Double
    ) -> CheckIn {
        let phase = plan.phase(on: today)
        let kcal = Targets.calories(maintenance: maintenance, phase: phase, weightKg: weightKg, restingKcal: restingKcal)
        let m = Targets.macros(kcal: kcal, referenceKg: referenceKg, phase: phase?.kind)
        return CheckIn(
            id: CheckIn.id(for: today), day: today, expenditure: maintenance, kcal: kcal, protein: m.protein, carbs: m.carbs,
            fat: m.fat, status: .updated,
            reason: "Starting \(phase?.kind.label.lowercased() ?? "the plan") from maintenance of about \(Int(maintenance)) kcal.",
            madeFor: phase.map(PhaseStamp.init))
    }

    /// The week's review, made `today` for the check-in dated `day` (today unless it's Sunday's, for
    /// Monday): observe the last 21 days before today, move expenditure part of the way, and move
    /// targets at most 150 kcal (or 7.5%). Holds rather than reacting to a jump or a lone misread.
    /// In a deficit, when fewer steps explain most of a lower maintenance, it holds once and says
    /// to walk back up before calories come down. During a long fast and the few days after it, it
    /// holds: the fast's days count at what was eaten, but the scale hasn't caught up with them yet.
    /// With the person's own targets in force, the review runs on the plan's numbers carried under
    /// them, and the check-in keeps the person's (`OwnTargets`).
    public static func review(
        previous: CheckIn?, trend: WeightTrend, usable: [Day: Double], today: Day, on day: Day? = nil,
        phase: PlannedPhase?, weightKg: Double, referenceKg: Double, fallbackExpenditure: Double, restingKcal: Double,
        strengthTrend: Trajectory? = nil, steps: StepSummary? = nil, longFast: FastRun? = nil
    ) -> CheckIn {
        let planned = reviewPlan(
            previous: previous, trend: trend, usable: usable, today: today, on: day ?? today, phase: phase, weightKg: weightKg,
            referenceKg: referenceKg, fallbackExpenditure: fallbackExpenditure, restingKcal: restingKcal,
            strengthTrend: strengthTrend, steps: steps, longFast: longFast)
        guard let previous, previous.isOwn else { return planned }
        return OwnTargets.kept(previous, planned: planned)
    }

    /// The plan's side of the week's review.
    private static func reviewPlan(
        previous: CheckIn?, trend: WeightTrend, usable: [Day: Double], today: Day, on day: Day, phase: PlannedPhase?,
        weightKg: Double, referenceKg: Double, fallbackExpenditure: Double, restingKcal: Double,
        strengthTrend: Trajectory?, steps: StepSummary?, longFast: FastRun?
    ) -> CheckIn {
        // From the estimate again, and at the phase's own calories, where last week's are a damaged backup's: at a week's step they'd
        // take months to leave.
        let prior = previous.flatMap { CheckIn.isReal($0.expenditure) ? $0.expenditure : nil } ?? fallbackExpenditure
        let window = DayRange(today.adding(days: -21), today.adding(days: -1))
        let observation = Energy.observe(trend: trend, usable: usable, window: window)
        // The numbers the plan steps from: under the person's own targets, the plan's carried with them.
        let base = previous?.planned.flatMap { CheckIn.isReal($0.kcal) ? $0 : nil }
        func make(_ expenditure: Double, _ status: CheckIn.Status, _ reason: String) -> CheckIn {
            var kcal = Targets.calories(maintenance: expenditure, phase: phase, weightKg: weightKg, restingKcal: restingKcal)
            let floor = Targets.floor(phase?.kind, restingKcal: restingKcal)
            let floorKcal = floor.map { ($0 / 10).rounded(.up) * 10 }
            // The cap smooths a noisy estimate within a phase. A planned change of phase (a diet
            // break, a bulk after a mini-cut) starts at its own calories, as the plan says. Calories
            // under the floor (set before it, under the old 25% cap) rise to it at once: a cut never
            // runs under resting burn, so that rise isn't the estimate's noise to smooth.
            if let base, Targets.belongs(base, to: phase) {
                let old = base.kcal
                let step = min(Targets.weeklyStep, old * 0.075)
                kcal = clamp(kcal, old - step, max(old + step, floorKcal ?? 0))
            }
            let m = Targets.macros(kcal: kcal, referenceKg: referenceKg, phase: phase?.kind)
            var reason = reason
            // Said when the floor, not the plan, set the pace, so a slower cut than planned isn't a mystery.
            // The step clamp can leave calories above the floor, so it's the final number that's checked.
            // A floor at or over maintenance leaves no deficit at all, and says so rather than
            // calling no loss (or a gain) a cut.
            if status == .updated, let floor, let floorKcal, Targets.unfloored(maintenance: expenditure, phase: phase, weightKg: weightKg) < floor,
                kcal == floorKcal
            {
                let delivered = Targets.deliveredRate(kcal: kcal, maintenance: expenditure, weightKg: weightKg)
                let rate = (max(0, -delivered) * 100 / 0.05).rounded() * 0.05
                reason +=
                    rate > 0
                    ? " Cutting at \(rate.formatted(.number.precision(.fractionLength(0...2))))% a week, as fast as your resting burn allows."
                    : " Your maintenance is at or under your resting burn, so calories hold at it: there's no deficit to cut with yet."
            }
            return CheckIn(
                id: CheckIn.id(for: day), day: day, expenditure: (expenditure / 10).rounded() * 10, kcal: kcal,
                protein: m.protein, carbs: m.carbs, fat: m.fat, status: status, reason: reason, madeFor: phase.map(PhaseStamp.init))
        }
        if longFast != nil {
            return make(
                prior, .holding,
                "A long fast's weigh-ins are mostly water and glycogen, and they come back with food. Holding until the scale settles.")
        }
        let recentWeighIn = trend.points.last { $0.scale != nil }?.day
        guard let recentWeighIn, recentWeighIn >= window.end.adding(days: -3) else {
            return make(prior, .learning, "Add a recent weigh-in so the plan can use your current trend.")
        }
        guard observation.used >= 12, observation.weighInDays >= 6 else {
            return make(
                prior, .learning,
                "Learning from your logs: 12 complete days and 6 weigh-ins over three weeks. Gaps pause learning without resetting it.")
        }
        // A misread is already out of the math, so it holds once, at the first check-in to see it,
        // to point it out; not every week it stays in the window. It shows once the next reading is
        // in: a reading since the last check-in's day, or on that day when that check-in didn't
        // already hold for it (the reading came after it).
        let misread = "One weigh-in is far from the ones around it, so it was left out. Ignore it if it was a misread."
        let since = previous?.day ?? window.start
        let heldForMisread = previous?.status == .holding && previous?.reason == misread
        let readings = trend.points.filter { $0.scale != nil }.map(\.day)
        let seenFirstNow = trend.outliers.contains { outlier in
            guard window.contains(outlier.day), let seen = readings.first(where: { $0 > outlier.day }) else { return false }
            return seen > since || (seen == since && !heldForMisread)
        }
        if seenFirstNow {
            return make(prior, .holding, misread)
        }
        // The scale is held to the plan: a planned 1% cut losing 1.2% a week is the plan working, but
        // losing half a percent faster than planned is water, and any gain over 1% is too.
        let plannedKg = (phase?.ratePerWeek ?? 0) * weightKg
        let water = "Weight moved more than 1% a week, which is mostly water. Holding until it settles."
        if observation.weeklyKg > weightKg * 0.01 {
            return make(prior, .holding, water)
        }
        if observation.weeklyKg < min(-weightKg * 0.01, plannedKg - weightKg * 0.005) {
            return make(
                prior, .holding,
                phase?.kind.energy == .deficit
                    ? "Weight is falling more than half a percent a week faster than planned, which is mostly water. Holding until it settles."
                    : water)
        }
        let raw = observation.raw
        guard (1200...5000).contains(raw) else {
            return make(prior, .holding, "The numbers don't add up yet (often a few unlogged meals). Holding.")
        }
        // A flat scale in a lean bulk with strength still climbing is the gain going into the work, so
        // calories wait (twice at most) rather than rise at once. Strength is the only signal read.
        let graced = previous?.graceWeeks ?? 0
        if phase?.kind == .leanBulk, strengthTrend == .ahead || strengthTrend == .onPace,
            abs(observation.weeklyKg) <= weightKg * 0.001, raw > prior, graced < 2
        {
            var held = make(prior, .holding, "Weight held, strength is climbing: calories hold.")
            held.graceWeeks = graced + 1
            return held
        }
        let expenditure = prior + damping * clamp(raw - prior, -500, 500)
        let change = expenditure - prior
        if change <= -25, phase?.kind.energy == .deficit, let steps, let fall = Steps.fall(steps.days, window: window) {
            let burned = Double(fall.before - fall.during) * Steps.kcalPerStep(kg: weightKg)
            let fell =
                "Steps fell from \(fall.before.formatted()) to \(fall.during.formatted()) a day, about \(Int((burned / 10).rounded() * 10)) kcal less burned"
            let aim = steps.aim.map { "back toward \($0.formatted()) a day" } ?? "back up"
            if burned >= min(prior - raw, 500) * 0.5, previous?.status != .steps {
                return make(
                    prior, .steps,
                    "\(fell), which is most of the lower maintenance. Maintenance holds this week: walk \(aim) before calories come down. If steps stay down, next week follows the data."
                )
            }
            let lower =
                "Maintenance looks lower than last week (about \(Int((expenditure / 10).rounded() * 10)) kcal), so targets move down a little."
            return make(expenditure, .updated, "\(lower) \(fell); walking \(aim) would win some of it back.")
        }
        let reason =
            abs(change) < 25
            ? "Maintenance holding at about \(Int((expenditure / 10).rounded() * 10)) kcal."
            : "Maintenance looks \(change > 0 ? "higher" : "lower") than last week (about \(Int((expenditure / 10).rounded() * 10)) kcal), so targets move \(change > 0 ? "up" : "down") a little."
        return make(expenditure, .updated, reason)
    }
}
