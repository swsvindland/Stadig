import Foundation
import SystemCore

/// What the line over Plan's title says.
public enum PlanPlace: Hashable, Sendable {
    /// The dates of the phase in force, which a finished plan's last one still is.
    case phase(start: Day, end: Day)
    /// How far the assessment is, while it runs.
    case assessment(day: Int, of: Int)
    /// Neither: the assessment is over and no plan has started, or a plan starts later.
    case plan
}

/// The change to the plan offered at the top of Plan.
public enum OfferedPlanChange: Hashable, Sendable {
    /// What the week's check-in found (`MacroAnalysis.planCheck`).
    case check(PhasePlan)
    /// What comes next, the plan being over (`PlanOffers.nextPlan`).
    case next(PhasePlan)
}

extension MacroAnalysis {
    public var planPlace: PlanPlace {
        if let phase { return .phase(start: phase.start, end: phase.end) }
        if let assessment, !assessment.complete { return .assessment(day: assessment.day, of: assessment.totalDays) }
        return .plan
    }

    /// Whether the recommendation is ready to start, or an early look while the assessment finishes.
    public var recommendationIsReady: Bool { assessment?.complete ?? true }

    /// What there is to decide about the plan's phases: the change the week's check-in found, or once
    /// the plan is over, what comes next. Never both.
    public func planChange(nextPlan: PhasePlan?) -> OfferedPlanChange? {
        if let planCheck { return .check(planCheck) }
        return nextPlan.map(OfferedPlanChange.next)
    }

    /// Whether starting `plan`, one on offer, puts the plan's targets in place of the person's own
    /// today: theirs are on, and the start changes today (`PlanStart.changesToday`), which a plan check
    /// used midweek leaves for Monday. An early look can't be started, so nothing gives way to it. The
    /// iPhone's cards say it of every plan that can be started while the person's own are on.
    public func ownTargetsGiveWay(to plan: PhasePlan, fromPlanCheck: Bool, today: Day) -> Bool {
        guard own != nil, recommendationIsReady else { return false }
        return PlanStart.changesToday(plan, fromPlanCheck: fromPlanCheck, current: self.plan, today: today)
    }
}

extension PhasePlan {
    /// The phases still to run on `day`, the one in force then included: what a plan check shows of the
    /// plan, and the year card.
    public func phases(from day: Day) -> [PlannedPhase] { phases.filter { $0.end >= day } }
}

/// The phase in force as Plan's phase card shows it: which week it's in, how full each week's ruler
/// is, which weeks have a label, and its pace.
public struct PhaseFacts: Hashable, Sendable {
    public var kind: PhaseKind
    /// Which week today is in, from 1, and how many the phase has.
    public var week: Int
    public var weeks: Int
    /// A ruler a week, each 0 to 1. Today counts: the first day of a phase is a seventh of its first
    /// week.
    public var filled: [Double]
    /// The weeks with a label, from 1. Over 12 weeks only the first and the current, there being no room
    /// for them all, and the first gives way while the current is one it would run into (week 2 or 3).
    public var labels: [Int]
    /// Over 12 weeks, so not every week has a label, and one can run on over those left out beside it.
    public var sparse: Bool
    /// The pace the card shows, a fraction of body weight a week (`pace`); nil when it shows none. A
    /// cut's shows at 0 too: resting burn at or over maintenance holds its calories there, and a cut
    /// with no pace on its card would look like one going to plan.
    public var pace: Double?

    /// `deliveredRate` is the analysis's (`MacroAnalysis.deliveredRate`).
    public init(_ phase: PlannedPhase, today: Day, deliveredRate: Double?) {
        let week = phase.week(on: today)
        let into = Double(max(0, phase.start.days(until: today) + 1)) / 7
        let sparse = phase.weeks > 12
        let pace = Self.pace(phase, deliveredRate: deliveredRate)
        kind = phase.kind
        self.week = week
        weeks = phase.weeks
        filled = (0..<phase.weeks).map { min(1, max(0, into - Double($0))) }
        self.sparse = sparse
        labels = (0..<phase.weeks).filter { !sparse || $0 + 1 == week || ($0 == 0 && !(2...3).contains(week)) }.map { $0 + 1 }
        self.pace = pace != 0 || phase.kind.energy == .deficit ? pace : nil
    }

    /// The weekly pace of a phase. In a cut or mini-cut it's the one the calories in force deliver, to
    /// the nearest 0.05%, since resting burn can hold them over what the phase asks (and a cut's is
    /// never shown as a gain); else the phase's own.
    public static func pace(_ phase: PlannedPhase, deliveredRate: Double?) -> Double {
        guard let deliveredRate else { return phase.ratePerWeek }
        let pace = (min(0, deliveredRate) / 0.0005).rounded() * 0.0005
        // A loss that rounds to nothing leaves −0, which JSON would carry as "-0".
        return pace == 0 ? 0 : pace
    }
}

/// The plan's phases from today on, as the year card draws them on one line.
public struct YearFacts: Hashable, Sendable {
    public struct Part: Hashable, Sendable, Identifiable {
        /// The phase's own.
        public var id: UUID
        public var kind: PhaseKind
        /// Today is in it.
        public var now: Bool
        public var weeks: Int
        /// Its share of the line: as long as it runs, but a short phase keeps room for its name.
        public var weight: Double
        public var start: Day
        /// It starts within 45 days, so its date is said, not only its month.
        public var near: Bool
    }

    public var parts: [Part]
    /// The last phase's end, for "To December"; nil with one phase, whose weeks say it.
    public var until: Day?

    public init(_ plan: PhasePlan, today: Day) {
        let phases = plan.phases(from: today)
        parts = phases.map { phase in
            Part(
                id: phase.id, kind: phase.kind, now: phase.range.contains(today), weeks: phase.weeks, weight: Double(max(5, phase.weeks)),
                start: phase.start, near: today.days(until: phase.start) <= 45)
        }
        until = phases.count > 1 ? phases.last?.end : nil
    }
}

extension MacroAnalysis.NextWeek {
    /// The numbers said of next week's targets, "From Monday · 2,300 kcal · 180 P · 230 C · 60 F", each
    /// nil when it isn't said. The day they start is `day`.
    public struct Numbers: Hashable, Sendable {
        public var kcal: Double?
        public var protein: Double?
        public var carbs: Double?
        public var fat: Double?
    }

    /// Calories and protein, and carbs and fat where the macros above show them (`allMacros`). Nil
    /// without a number to show (a trip from Monday, say).
    public func shown(allMacros: Bool) -> Numbers? {
        let numbers = Numbers(
            kcal: targets.kcal, protein: targets.protein, carbs: allMacros ? targets.carbs : nil, fat: allMacros ? targets.fat : nil)
        return numbers == Numbers() ? nil : numbers
    }
}

/// What the line under Plan's targets says of the weight's trend. Changes are in kg a week.
public enum TrendLine: Hashable, Sendable {
    /// No trend yet: weigh in each morning and it shows.
    case none
    /// How the weight is changing, and how that sits against what's aimed for once there's a verdict:
    /// the phase's rate, or with `own`, the person's own targets (`PhasePace.Verdict.ownLabel`).
    case change(Double, PhasePace.Verdict?, own: Bool)
    /// How it's changing, and the change the person's own targets aim for (0 holds), while maintenance
    /// is still the formula's guess and there's no verdict to give.
    case aims(Double, Double)

    /// Which way a week's change goes, in the unit it's shown in: nil for one that comes to nothing at the
    /// two decimals changes are shown to, so "0.00" has no sign.
    public static func sign(of change: Double) -> FloatingPointSign? {
        if change > 0.005 { return .plus }
        return change < -0.005 ? .minus : nil
    }
}

/// What the line under the person's own targets sets them against, in kcal and grams.
public enum OwnTargetsLine: Hashable, Sendable {
    /// What the plan would set today.
    case plan(kcal: Double, protein: Double)
    /// The assessment sets no calories, so it's maintenance so far.
    case maintenance(kcal: Double)
}

extension MacroAnalysis {
    /// The trend against the phase, or under the person's own targets, against what they aim for.
    public var trendLine: TrendLine {
        guard let change = weeklyChange else { return .none }
        if let aim = ownAim {
            guard let pace else { return .aims(change, aim) }
            return .change(change, pace, own: true)
        }
        return .change(change, pace, own: false)
    }

    /// The line under the person's own targets, while they're on.
    public var ownTargetsLine: OwnTargetsLine {
        switch planSource {
        case .plan: .plan(kcal: planNumbers.kcal, protein: planNumbers.protein)
        case .maintenance, .startingPoint: .maintenance(kcal: maintenance.kcal)
        }
    }

    /// The finish line Plan shows and sets, the waist a managed cut runs to: with Leaner among the
    /// goals, and only where there's a way to tell how far it is (`FinishLine.canBeSeen`). `own` is the
    /// waist the person set, in centimetres (`MacroSettings.finishWaistCm`), and `profile` theirs as it is
    /// now, which can be newer than the one analysed.
    public func finishWaist(own: Double?, profile: SharedProfile) -> FinishWaist? {
        guard profile.goals.contains(.leaner), let managedInput, FinishLine.canBeSeen(managedInput) else { return nil }
        return FinishWaist(own: own, profile: profile)
    }

    /// What the phase card says of the finish line in a cut or mini-cut, with Leaner among the
    /// goals: how far it is, or the ask for a tape (`FinishLine.progress`), which there's no making where
    /// Stadig Lift's measurements can't be had (`MacroState.readsLift`).
    public func finishLineProgress(in unit: LengthUnit) -> String? {
        guard let kind = phase?.kind, kind == .cut || kind == .miniCut, let line = finishLine else { return nil }
        if line.asksForTape, !plannerInput.readsLift { return nil }
        return line.progress(in: unit)
    }
}

extension MaintenanceEstimate {
    /// How sure the estimate is, for the colour of its label (`label`, which turns at the same widths).
    public enum Sureness: String, Sendable { case good, fair, wide }

    public var sureness: Sureness { spread >= 350 ? .wide : spread >= 200 ? .fair : .good }

    /// The likely range on a ruler, each place on it 0 to 1: the range's ends, the estimate, and the
    /// formula's guess, all with 150 kcal of room either side of the widest.
    public struct Bar: Hashable, Sendable {
        public var low: Double
        public var high: Double
        public var value: Double
        public var formula: Double
    }

    public var bar: Bar {
        let lo = min(low, formula) - 150
        let hi = max(high, formula) + 150
        let x = { (v: Double) -> Double in min(1, max(0, (v - lo) / max(1, hi - lo))) }
        return Bar(low: x(low), high: x(high), value: x(kcal), formula: x(formula))
    }
}

/// The next weekly check-in's day, and how Plan says it.
public struct NextCheckInFacts: Hashable, Sendable {
    public enum When: String, Sendable {
        /// It's due.
        case today
        /// Within a week, the day a week on included (as it is once this Sunday's is made): its weekday.
        case week
        /// Further, after a check-in made late: its date.
        case later

        public init(_ next: Day, today: Day) {
            switch today.days(until: next) {
            case ...0: self = .today
            case 1...7: self = .week
            default: self = .later
            }
        }
    }

    public var day: Day
    public var when: When

    /// The day the next weekly check-in is made: a Sunday, or today while one's due. Worked out from
    /// the newest of `checkIns` (oldest first), not the one in force, so once Sunday's is made (dated
    /// Monday) it's the Sunday after, not today again.
    public init(_ checkIns: [CheckIn], today: Day) {
        day = PhasePace.nextCheckIn(last: CheckIns.newest(checkIns, today: today), today: today)
        when = When(day, today: today)
    }
}

/// The weekly check-ins so far, as Plan lists them.
public struct CheckInHistoryFacts: Hashable, Sendable {
    /// The last eight, newest first.
    public var rows: [CheckIn]
    /// There were others before them, so the list says it's the last eight.
    public var more: Bool

    /// `checkIns` is oldest first.
    public init(_ checkIns: [CheckIn]) {
        rows = checkIns.suffix(8).reversed()
        more = checkIns.count > rows.count
    }
}

extension OwnTargets.InForce {
    /// The day Plan says they've been on since: nil when that's today, which it says as "From today".
    public func saidSince(on today: Day) -> Day? { since == today ? nil : since }
}
