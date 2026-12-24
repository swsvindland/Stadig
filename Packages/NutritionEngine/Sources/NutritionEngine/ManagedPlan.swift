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
    /// The weight trend on the days a decision reads it: each tape's and today. Empty without one,
    /// and then a tape is taken as it is.
    public var trendKg: [Day: Double]

    public init(
        planner: PlannerInput, checkIns: [CheckIn] = [], deloads: [DayRange] = [], finishWaistCm: Double? = nil, waistDay: Day? = nil,
        restingKcal: Double, completeDays: Set<Day> = [], lifeModes: [LifeModePeriod] = [], trendKg: [Day: Double] = [:]
    ) {
        self.planner = planner
        self.checkIns = checkIns
        self.deloads = deloads
        self.finishWaistCm = finishWaistCm
        self.waistDay = waistDay
        self.restingKcal = restingKcal
        self.completeDays = completeDays
        self.lifeModes = lifeModes
        self.trendKg = trendKg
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

    /// Whether there's a line to show the person, and set: where Stadig Lift's measurements can be had, or a
    /// check-in carries a tape. Without either it's a waist nothing can be measured against.
    public static func canBeSeen(_ input: ManagedInput) -> Bool {
        input.planner.readsLift || input.checkIns.contains { $0.waist != nil }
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

    /// The waist line, in centimetres: the person's own (`own`), else 0.46 of their height, or of the
    /// usual height for their sex when the profile has none. It's the line whatever's been measured,
    /// though with only a body-fat estimate `make` measures by body fat's.
    public static func waistCm(own: Double?, profile: SharedProfile) -> Double {
        own ?? defaultWaist(heightCm: height(profile.heightCm, sex: profile.sex))
    }

    public static func make(_ input: ManagedInput) -> FinishLine {
        let planner = input.planner
        let sex = planner.profile.sex
        let waistFinish = waistCm(own: input.finishWaistCm, profile: planner.profile)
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

    /// Two tapes on different days at or under a waist finish line, in the latest run of them: from
    /// the newest tape back, until one over the line. Tapes under it before a bulk, or before a
    /// later one over it, say nothing about the waist now, and nor does a run whose newest tape is
    /// too old to pace a cut (`ManagedPlan.staleTapeDays`).
    public static func reached(_ input: ManagedInput) -> Bool {
        guard case .waist(let finish) = make(input).measure else { return false }
        let newestFirst = tapes(input).sorted { $0.key > $1.key }
        guard let newest = newestFirst.first?.key, newest.days(until: input.planner.today) <= ManagedPlan.staleTapeDays else { return false }
        return newestFirst.prefix { $0.value <= finish }.count >= 2
    }

    /// The body-fat estimate at or under its line, with no tape to go by: the finish line a body-fat
    /// line stands for.
    static func bodyFatAtLine(_ input: ManagedInput) -> Bool {
        let line = make(input)
        guard case .bodyFat = line.measure, let toGo = line.toGo else { return false }
        return toGo <= 0
    }

    /// The tapes in centimetres by the day each was taken, through today: the check-ins' (one
    /// check-in a day, its newest), and Stadig Lift's latest measurement over any check-in's on
    /// its day. One day measured twice is one reading.
    static func tapes(_ input: ManagedInput) -> [Day: Double] {
        let today = input.planner.today
        var byDay: [Day: Double] = [:]
        for tape in ManagedPlan.byDay(input.checkIns, through: today).compactMap(\.waist) where tape.day <= today {
            byDay[tape.day] = tape.cm
        }
        if let cm = input.planner.waistCm { byDay[input.waistDay ?? today] = cm }
        return byDay
    }

    /// The newest tape: Stadig Lift's latest measurement or the latest check-in's (one check-in a
    /// day, through today), whichever was taken later, and Lift's on the same day.
    static func latestTape(_ input: ManagedInput) -> TapeReading? {
        tapes(input).max { $0.key < $1.key }.map { TapeReading(cm: $0.value, day: $0.key) }
    }

    /// The waist now: the newest tape, moved by the trend weight gained or lost since its day at a
    /// centimetre a kilogram (`kgPerWaistCm`). Without the trend on both days, the tape as it is.
    static func waistNow(_ input: ManagedInput) -> Double? {
        guard let tape = latestTape(input) else { return nil }
        guard let then = input.trendKg[tape.day], let now = input.trendKg[input.planner.today] else { return tape.cm }
        return tape.cm + (now - then) / ManagedPlan.kgPerWaistCm
    }

    /// The waist now at or under a waist finish line. Only a decision reads it: one tape is within
    /// the tape's noise of a line that's approximate itself, a tape up to a fortnight old misses the
    /// loss since, and a decision that waited for a second tape would send someone already at their
    /// line into a slow gain and another cut.
    static func waistNowAtLine(_ input: ManagedInput) -> Bool {
        guard case .waist(let finish) = make(input).measure, let waist = waistNow(input) else { return false }
        return waist <= finish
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

    /// A managed plan's block: Stadig Lift's for the person's experience while one of its deloads
    /// is running or ahead, else the weeks between Stadig Macro's own decisions. Without Stadig
    /// Lift only those decisions mark the blocks, and a longer block would end a cut off their grid.
    public static func blockWeeks(_ input: ManagedInput) -> Int {
        followsLift(input) ? blockWeeks(input.planner.profile.experience) : decisionEvery / 7
    }

    /// Whether one of Stadig Lift's deloads is running or ahead, so its blocks are the plan's.
    static func followsLift(_ input: ManagedInput) -> Bool {
        let today = input.planner.today
        return input.deloads.contains { $0.end >= today }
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

extension ManagedPlan {
    /// The plan for the person's goals. With Leaner among them, a plan Stadig Macro runs from today
    /// to the finish line. With the line already reached, Stadig Lift's physique at its lean floor,
    /// or other goals, the usual recommendation, which the person runs.
    public static func recommend(_ input: ManagedInput) -> PhasePlan { recommend(input, reverseFirst: true) }

    /// The recommendation, its reverse diet left out when `reverseFirst` is false.
    static func recommend(_ input: ManagedInput, reverseFirst: Bool) -> PhasePlan {
        guard runs(input) else { return usual(input) }
        return described(forecast(from: input.planner.today, input: input, blocksDone: 0, reverseFirst: reverseFirst), input: input)
    }

    /// What Replan carried on from the phase in force, so the plan can say so.
    enum Carried: Equatable {
        /// A cut, in this block of its run.
        case cut(block: Int)
        case miniCut
    }

    /// The recommendation from today, for a plan already running. When the recommendation is a
    /// managed one, a cut or mini-cut in force carries on, so neither it nor its count of blocks
    /// starts over: a mini-cut as it was planned when the recommendation also starts with one (the
    /// line is close), else as a cut. Any other phase the recommendation would change runs to its
    /// own end when that comes before its next decision week, else to the Sunday nearest that
    /// week's end (`landing`), so the change lands on a Monday between Stadig Lift's blocks without
    /// stretching a short phase.
    public static func replan(_ current: PhasePlan?, input: ManagedInput) -> PhasePlan {
        let today = input.planner.today
        let inForce = current?.phase(on: today).flatMap { $0.range.contains(today) ? $0 : nil }
        // A slow gain in force is the rest a reverse diet would give: the long cut the diet history
        // still counts is behind it, so Replan doesn't stack another block of it on top.
        let reverseFirst = ![.leanBulk, .reverseDiet].contains(inForce?.kind)
        let recommended = recommend(input, reverseFirst: reverseFirst)
        guard let inForce, let first = recommended.phases.first else { return recommended }
        if recommended.isManaged, inForce.kind == .miniCut, first.kind == .miniCut {
            return keptMiniCut(inForce, input: input)
        }
        if recommended.isManaged, inForce.kind == .cut || inForce.kind == .miniCut {
            return carriedOn(inForce, input: input)
        }
        guard inForce.kind != first.kind, let week = decisionWeek(for: inForce, input: input) else { return recommended }
        // The phase runs to its own end when that's before the decision week; else to the week's landing.
        let end = inForce.end < week.start ? inForce.end : landing(after: week).adding(days: -1)
        let after = end.adding(days: 1)
        let held = phase(inForce.kind, rate: inForce.ratePerWeek, from: inForce.start, through: end)
        var plan = recommended
        if recommended.isManaged {
            plan.phases = [held] + forecast(from: after, input: input, blocksDone: 0, reverseFirst: reverseFirst)
        } else {
            // `PhasePlanner`'s phases run end to end from today: the same kinds, rates and lengths laid
            // again from the day after, each snapped to the weeks from where the one before ended, so
            // a shift that isn't whole weeks doesn't take their ends off Sundays.
            var next = after
            var laid: [PlannedPhase] = []
            for phase in recommended.phases {
                let snapped = PlannedPhase.snapped(phase.kind, ratePerWeek: phase.ratePerWeek, weeks: phase.weeks, start: next, id: phase.id)
                laid.append(snapped)
                next = snapped.end.adding(days: 1)
            }
            plan.phases = [held] + laid
        }
        let what = held.kind.label.lowercased()
        let reason =
            if end == inForce.end {
                "Your \(what) runs to its planned end, then the new plan starts."
            } else if input.deloads.contains(week) {
                "Your \(what) runs on to the Sunday nearest the end of Stadig Lift's next deload, so the change lands between training blocks."
            } else {
                "Your \(what) runs on to the end of its current \(decisionEvery / 7)-week block, so the change lands between blocks."
            }
        plan.reasons.insert(reason, at: 0)
        return plan
    }

    /// The week a phase's next decision falls in: Stadig Lift's deload running today or next to
    /// start (one that began no later than the phase isn't its), or without one, the last 7 days of
    /// the 35-day span, counted from the Monday nearest the phase's start, that's running today or
    /// next. A phase that's over has none. As of `day` when given (a Sunday's check-in looks from
    /// the Monday it's dated), else today.
    public static func decisionWeek(for phase: PlannedPhase, asOf day: Day? = nil, input: ManagedInput) -> DayRange? {
        let today = day ?? input.planner.today
        guard today <= phase.end else { return nil }
        return decisionWeek(after: phase.start, from: max(today, phase.start), deloads: input.deloads)
    }

    /// The decision week, running on `day` or next, of a phase that starts on `start`. A deload
    /// that began no later than the phase isn't one of its weeks: the phase hasn't run a block by
    /// then, and won't be decided there.
    static func decisionWeek(after start: Day, from day: Day, deloads: [DayRange]) -> DayRange {
        if let deload = deloads.filter({ $0.start > start && $0.end >= day }).min(by: { $0.start < $1.start }) { return deload }
        // From the Monday nearest the start, so the grid's Sunday is the snapped phase's own.
        let anchor = start.nearestMonday
        let span = max(0, anchor.days(until: day)) / decisionEvery
        let end = anchor.adding(days: (span + 1) * decisionEvery - 1)
        return DayRange(end.adding(days: -6), end)
    }

    /// A managed mini-cut's decision week, its own last: when it's long enough to shape a Stadig
    /// Lift block (4 weeks or more), the deload that ends that block, found as the one running into
    /// its last seven days; else, and with no such deload, those seven days. Either way the week is
    /// eaten at maintenance (`Targets.today`), so the decision comes after all of its loss.
    static func miniCutWeek(_ miniCut: PlannedPhase, deloads: [DayRange]) -> DayRange {
        let last = lastWeek(miniCut)
        guard miniCut.range.count >= BlockScheduler.shortestPhase else { return last }
        return deloads.filter { $0.start > miniCut.start && $0.overlaps(last) }.min { $0.start < $1.start } ?? last
    }

    /// A phase's last seven days: a managed mini-cut's at maintenance.
    static func lastWeek(_ phase: PlannedPhase) -> DayRange {
        DayRange(phase.end.adding(days: -6), phase.end)
    }

    /// Whether `day` is in a managed mini-cut's last week, which `Targets.today` sets at maintenance
    /// whether or not it's Stadig Lift's deload: the end of the mini-cut, not a break inside it.
    public static func miniCutEnds(_ plan: PhasePlan?, on day: Day) -> Bool {
        guard let plan, plan.isManaged, let phase = plan.phase(on: day), phase.kind == .miniCut else { return false }
        return lastWeek(phase).contains(day)
    }

    /// Whether there's a finish line for a managed plan to run to: Leaner among the goals, the line
    /// not yet reached, and Stadig Lift's physique not at its lean floor. With nothing to measure
    /// by, the line is still there, just not how far off it is.
    static func runs(_ input: ManagedInput) -> Bool {
        let planner = input.planner
        guard planner.profile.goals.contains(.leaner), planner.physique?.atLeanFloor != true, !FinishLine.reached(input) else {
            return false
        }
        return FinishLine.make(input).toGo.map { $0 > 0 } ?? true
    }

    /// `PhasePlanner`'s recommendation, stamped with the goals it was made for.
    static func usual(_ input: ManagedInput) -> PhasePlan {
        var plan = PhasePlanner.recommend(input.planner)
        plan.goals = input.planner.profile.goals
        return plan
    }

    /// A cut carried on through Replan: from the day the phase in force began, at the distance's
    /// pace, its blocks counted from the check-ins' run of cutting, then the forecast after it.
    static func carriedOn(_ inForce: PlannedPhase, input: ManagedInput) -> PhasePlan {
        let today = input.planner.today
        let runStart = CutRun.current(input.checkIns, through: today)?.start ?? inForce.start
        // A mini-cut's rate isn't a cut's, so only a cut's is kept for a tape too old to pace it.
        var forecast = Forecast(input: input, from: inForce.start, previousRate: inForce.kind == .cut ? inForce.ratePerWeek : nil)
        forecast.toTheLine(blocksDone: 0, carrying: runStart)
        let week = decisionWeek(after: inForce.start, from: today, deloads: input.deloads)
        let block = max(1, CutRun(start: runStart).blocks(through: week.end, blockWeeks: forecast.blockWeeks))
        return described(forecast.phases, input: input, carrying: .cut(block: block))
    }

    /// A mini-cut carried on through Replan close to the line: its start, rate and length as they
    /// were, then the forecast from its end.
    static func keptMiniCut(_ inForce: PlannedPhase, input: ManagedInput) -> PhasePlan {
        var forecast = Forecast(input: input, from: inForce.start)
        forecast.keep(inForce)
        forecast.onward()
        return described(forecast.phases, input: input, carrying: .miniCut)
    }

    /// A managed plan of `phases` and what it says about itself: the headline for its first phase,
    /// why, and the long view. `carrying` is what Replan carried on, if anything.
    static func described(_ phases: [PlannedPhase], input: ManagedInput, carrying: Carried? = nil) -> PhasePlan {
        let planner = input.planner
        let line = FinishLine.make(input)
        let measured = Forecast(input: input, from: planner.today).toGoKg != nil
        let by =
            switch line.measure {
            case .waist: "your waist"
            case .bodyFat: "your body fat"
            }
        let hasCut = phases.contains { $0.kind == .cut }
        let cuts = phases.filter { $0.kind == .cut || $0.kind == .miniCut }.count
        let slowGains = zip(phases, phases.dropFirst()).contains { $0.kind == .cut && ($1.kind == .leanBulk || $1.kind == .reverseDiet) }
        // Resting burn at or over maintenance holds a cut's calories at or over it, whatever its
        // rate: a cut that closes nothing, which the plan says rather than "0% a week".
        let noDeficit = hasCut && (shownRate(cut: -fastestCut, input: input) / rateStep).rounded() == 0
        var reasons: [String] = []
        if case .cut(let block) = carrying {
            reasons.append(
                "Counting the weeks you've been cutting, this is block \(block) of the cut, so it carries on from there rather than starting over.")
        }

        let headline: String
        let first = phases.first
        switch first?.kind {
        case .reverseDiet:
            let weeks = first?.weeks ?? slowGainWeeks
            let then = measured ? "then a cut paced by \(by)" : "then a cut"
            headline =
                planner.lowMaintenance
                ? "Your maintenance looks lower than expected after your cut, so calories rise gradually for \(weeks) weeks, \(then)."
                : "After a long cut, calories rise gradually for \(weeks) weeks, \(then)."
            reasons.append(PhasePlanner.reverseDietReason)
        case .miniCut:
            let weeks = first?.weeks ?? MiniCuts.weeks.lowerBound
            let then =
                phases.dropFirst().first?.kind == .maintenance
                ? "\(finishMaintenanceWeeks) weeks of maintenance to hold it" : "a slow gain before the next cut"
            headline =
                carrying == .miniCut
                ? "Your mini-cut carries on to the end of its \(weeks) weeks, then \(then)."
                : "A mini-cut of about \(weeks) weeks to your finish line, then \(then)."
            reasons.append(
                floored(.miniCut, rate: miniCutRate, input: input)
                    ? "A mini-cut aims at 1.5% a week; 80% of your resting burn holds this one to about \(percent(delivered(.miniCut, rate: miniCutRate, input: input)))%."
                    : "Close to the line, a short, sharp cut finishes it without a long grind.")
        default:
            let rate = first?.ratePerWeek ?? -slowestCut
            let resting = floored(.cut, rate: rate, input: input)
            let shown = percent(shownRate(cut: rate, input: input))
            if noDeficit {
                let lead = carrying == nil ? "A cut" : "Your cut carries on"
                headline =
                    "\(lead)\(measured ? " paced by \(by)" : ""), but your maintenance is at or under your resting burn, so calories hold at it: there's no deficit to cut with yet."
            } else if !measured {
                let lead = carrying == nil ? "A cut" : "Your cut carries on"
                let pace = "\(lead) at about \(shown)% a week\(resting ? ", as fast as your resting burn allows" : "")"
                headline = planner.readsLift ? "\(pace)\(resting ? "," : "") until a waist measurement can set the pace." : "\(pace)."
            } else {
                let lead = carrying == nil ? "A cut paced by \(by)" : "Your cut carries on, paced by \(by)"
                headline =
                    resting
                    ? "\(lead): about \(shown)% a week, as fast as your resting burn allows."
                    : "\(lead): about \(shown)% a week now, slowing as you near your finish line."
            }
        }

        if measured, let toGo = line.toGo {
            switch line.measure {
            case .waist(let finish):
                let unit = planner.profile.units.length
                let ofHeight = line.isDefault ? ", 0.46 of your height" : ""
                reasons.append("Your waist is \(length(toGo, unit)) from your finish line of \(length(finish, unit))\(ofHeight).")
            case .bodyFat(let finish):
                reasons.append(
                    "Without a waist measurement, body fat stands in: about \(points(toGo)) points above the finish line of \(points(finish))%.")
            }
            if hasCut {
                reasons.append("The further from the line, the faster the cut: 1% of body weight a week when it's far, easing to 0.5% near it.")
            }
        } else if planner.readsLift {
            reasons.append("A waist measurement in Stadig Lift would set the pace and show how far there is to go.")
        }
        if line.stale { reasons.append("Your last waist measurement is over 8 weeks old; a new one in Stadig Lift keeps the pace right.") }
        if hasCut {
            let every = "every \(decisionEvery / 7) weeks"
            let landing = planner.readsLift ? "a deload week (\(every) without Stadig Lift)" : every
            reasons.append(
                "Each cut runs for three training blocks at most, and changes land at the end of \(landing), so a block is never cut short. The forecast is redrawn each time."
            )
        }
        if slowGains { reasons.append("A slow gain between cuts lets hunger and training recover before the next one.") }
        if let note = first?.weeksNote { reasons.append(note) }
        reasons.append(PhasePlanner.maintenanceReason(planner.maintenance))

        let ending = phases.last?.kind == .maintenance ? ", then \(finishMaintenanceWeeks) weeks of maintenance to hold it" : ""
        let arc =
            noDeficit
            ? "Calories can't get under your maintenance yet, so there's no telling how many cuts it takes."
            : !measured
                ? "Cuts with a slow gain between them\(planner.readsLift ? "; a waist measurement would show how many it takes" : "")."
                : cuts <= 1
                    ? "One cut to your finish line\(ending)." : "About \(cuts) cuts to your finish line, with a slow gain between each\(ending)."
        let confidence: String? =
            planner.thin ? "Early read: maintenance is still firming up, so the weekly check-ins will move the calories as it does." : nil
        return PhasePlan(
            phases: phases, headline: headline, reasons: reasons, confidence: confidence, arc: arc, managed: true, goals: planner.profile.goals)
    }

    /// A weekly rate as a percentage, to the nearest 0.05.
    static func percent(_ rate: Double) -> String {
        ((abs(rate) / rateStep).rounded() * rateStep * 100).formatted(.number.precision(.fractionLength(0...2)))
    }

    static func length(_ cm: Double, _ unit: LengthUnit) -> String {
        "\(unit.fromCentimetres(cm).formatted(.number.precision(.fractionLength(0...1)))) \(unit.symbol)"
    }

    static func points(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...1))) }
}
