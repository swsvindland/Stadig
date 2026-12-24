import Foundation
import SystemCore

/// What today asks for. Some days ask for nothing at all.
public struct DailyTargets: Hashable, Codable, Sendable {
    public enum Mode: String, Codable, Sendable {
        /// The assessment: eat as usual and log; no deficit or surplus.
        case assessment
        /// The planned phase.
        case phase
        /// Calories back to maintenance in a cut or mini-cut: during a system-wide deload, a managed
        /// plan's week at maintenance after a "No" far from its next decision, and a managed
        /// mini-cut's last week.
        case dietBreak
        /// Calories just under maintenance during a system-wide deload in a lean bulk: a week's rest
        /// from the surplus for the gut, as the deload is for the joints.
        case bulkDeload
        /// Crunch mode: protein first, maintenance calories, rough logging is fine.
        case crunch
        /// Ill: eat what you can, fluids, some protein. Nothing is flagged.
        case illness
        /// Away: no logging expected.
        case vacation
        /// The person's own targets (`OwnTargets`): the plan's check-ins leave them as they are.
        case own
    }

    public var mode: Mode
    /// Nil when there's no calorie target today.
    public var kcal: Double?
    public var protein: Double?
    public var carbs: Double?
    public var fat: Double?
    public var note: String

    public init(mode: Mode, kcal: Double?, protein: Double?, carbs: Double?, fat: Double?, note: String) {
        self.mode = mode
        self.kcal = kcal
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.note = note
    }

    /// The note as Today's hero says it: when something other than the phase sets the day, the person's own targets
    /// among them, since the hero has no other line for why the numbers are what they are.
    public var noteOnToday: String? { mode == .phase || note.isEmpty ? nil : note }

    /// The note as Plan's targets card says it. Not for the person's own targets, unlike `noteOnToday`: the card has
    /// a line of its own for them, with the day they began and what the plan would set.
    public var noteOnPlan: String? { mode == .own ? nil : noteOnToday }

    /// Whether the day's intake met the targets: protein at least 90%, calories within 10%.
    public func hits(_ intake: Nutrients) -> (protein: Bool?, calories: Bool?) {
        let p = protein.map { intake.protein >= $0 * 0.9 }
        let c = kcal.map { abs(intake.kcal - $0) <= $0 * 0.1 }
        return (p, c)
    }

    /// The targets most of `days` (in day order) share, for something sized once for all of them, as
    /// a meal plan is: a week that starts on the last days of a deload off the weeks, at maintenance,
    /// is cooked for the cut the rest of it runs on. Days share targets when their numbers are the
    /// same, whatever their notes say; a tie goes to the earliest. Nil for no days.
    public static func mostShared(_ days: [DailyTargets]) -> DailyTargets? {
        func numbers(_ targets: DailyTargets) -> [Double?] { [targets.kcal, targets.protein, targets.carbs, targets.fat] }
        let counts = Dictionary(days.map { (numbers($0), 1) }, uniquingKeysWith: +)
        guard let most = counts.values.max() else { return nil }
        return days.first { counts[numbers($0)] == most }
    }
}

public enum Targets {
    /// The most a target moves from one week to the next.
    public static let weeklyStep = 150.0

    /// A lean bulk's deload week: about 0.1% of body weight a week under maintenance. Coming off the
    /// surplus is the rest; the small deficit only keeps the week from turning into a slower bulk.
    public static let bulkDeloadRate = -0.001

    /// Weight protein is scaled to: actual weight, or a healthy weight for the height when
    /// waist-to-height is high, so targets stay sensible.
    public static func referenceWeight(kg: Double, heightCm: Double?, waistToHeight: Double?) -> Double {
        guard let h = heightCm, let wth = waistToHeight, wth >= 0.55 else { return kg }
        let meters = h / 100
        return min(kg, 25 * meters * meters)
    }

    public static func proteinPerKg(_ kind: PhaseKind?) -> Double {
        switch kind?.energy {
        case .deficit: 2.0
        case .surplus: 1.7
        default: kind == .recomp ? 2.0 : 1.8
        }
    }

    /// Whether a check-in was made for this phase: on or after the day it began, and, when it says
    /// which phase it was made for, that one. A check-in from an earlier phase only lends its
    /// maintenance, and so does Sunday's when Monday's phase turned out to be another.
    static func belongs(_ checkIn: CheckIn, to phase: PlannedPhase?) -> Bool {
        guard let phase else { return true }
        return checkIn.day >= phase.start && (checkIn.madeFor.map { $0 == PhaseStamp(phase) } ?? true)
    }

    /// The least a phase's calories go to: resting burn in a cut, and four fifths of it in a mini-cut,
    /// which is short enough to run harder. Nil where nothing is cut.
    public static func floor(_ kind: PhaseKind?, restingKcal: Double) -> Double? {
        switch kind {
        case .cut: restingKcal
        case .miniCut: restingKcal * 0.8
        default: nil
        }
    }

    /// The phase's calories before any floor: maintenance and the planned rate, with a surplus
    /// capped at 500 kcal.
    static func unfloored(maintenance: Double, phase: PlannedPhase?, weightKg: Double) -> Double {
        guard let phase else { return maintenance }
        let delta = phase.ratePerWeek * weightKg * Energy.kcalPerKg / 7
        return maintenance + min(delta, 500)
    }

    /// Calories for the phase from maintenance, capped at a 500 kcal surplus and, in a deficit, held
    /// at the floor. A number the floor set rounds up to the next 10, so it never lands under it.
    public static func calories(maintenance: Double, phase: PlannedPhase?, weightKg: Double, restingKcal: Double) -> Double {
        let wanted = unfloored(maintenance: maintenance, phase: phase, weightKg: weightKg)
        if let floor = floor(phase?.kind, restingKcal: restingKcal), wanted < floor {
            return (floor / 10).rounded(.up) * 10
        }
        return (wanted / 10).rounded() * 10
    }

    /// The weekly change in body weight, as a fraction of it, that these calories deliver from maintenance.
    public static func deliveredRate(kcal: Double, maintenance: Double, weightKg: Double) -> Double {
        (kcal - maintenance) * 7 / Energy.kcalPerKg / weightKg
    }

    /// Splits calories into protein, fat (at least 0.6 g/kg and about 27% of calories) and carbs.
    public static func macros(kcal: Double, referenceKg: Double, phase: PhaseKind?) -> (protein: Double, carbs: Double, fat: Double) {
        let protein = (referenceKg * proteinPerKg(phase) / 5).rounded() * 5
        let fat = (max(referenceKg * 0.6, kcal * 0.27 / 9) / 5).rounded() * 5
        let carbs = max(0, ((kcal - protein * 4 - fat * 9) / 4 / 5).rounded() * 5)
        return (protein, carbs, fat)
    }

    /// What the day's targets say while the person's own are on.
    public static let ownNote = "Your own targets. The weekly check-in keeps learning your maintenance and leaves them as they are."

    /// Today's targets from the plan, the latest check-in and what life is doing. A check-in of the
    /// person's own targets is in force over the assessment, the phase and a deload, but not over a
    /// life mode they turned on; with `keepsOwn` false it lends only the plan's numbers carried
    /// under it, for what the plan would set.
    ///
    /// Stadig Lift's deload week is a deload here too, and a deload is maintenance: a cut comes up to
    /// it and a lean bulk down to just under it. The phases already at maintenance, and a reverse
    /// diet climbing back to it, keep their numbers. A managed plan's break week (a "No" far from a
    /// deload) brings a cut up to maintenance the same way, and so does a managed mini-cut's last
    /// week, Stadig Lift's deload or not, so its decision sees where the loss left the person.
    public static func today(
        day: Day, assessing: Bool, plan: PhasePlan?, override: PhaseKind?, maintenance: MaintenanceEstimate,
        checkIn: CheckIn?, weightKg: Double, restingKcal: Double, heightCm: Double?, waistToHeight: Double?,
        life: LifeModeEffects, deload: Bool, keepsOwn: Bool = true
    ) -> DailyTargets {
        let reference = referenceWeight(kg: weightKg, heightCm: heightCm, waistToHeight: waistToHeight)
        var phase = plan?.phase(on: day)
        if let override, override != phase?.kind {
            phase = PlannedPhase(kind: override, weeks: 8, start: day)
        }

        if life.active.contains(where: { if case .vacation = $0.kind { true } else { false } }) {
            return DailyTargets(
                mode: .vacation, kcal: nil, protein: nil, carbs: nil, fat: nil,
                note: "Enjoy the trip. No logging expected, and the first days back won't count against the scale.")
        }
        if life.active.contains(where: { if case .illness = $0.kind { true } else { false } }) {
            let protein = (reference * 1.2 / 5).rounded() * 5
            return DailyTargets(
                mode: .illness, kcal: nil, protein: protein, carbs: nil, fat: nil,
                note: "Eat what you can: fluids first, some protein if it's easy. A soup day is fine.")
        }
        if life.minimumEffectiveDose {
            let kcal = (maintenance.kcal / 10).rounded() * 10
            let m = macros(kcal: kcal, referenceKg: reference, phase: .maintenance)
            return DailyTargets(
                mode: .crunch, kcal: kcal, protein: m.protein, carbs: nil, fat: nil,
                note: "Busy stretch: protein first, maintenance calories. Rough restaurant estimates are fine.")
        }
        if keepsOwn, let checkIn, checkIn.isOwn {
            return DailyTargets(
                mode: .own, kcal: checkIn.kcal, protein: checkIn.protein, carbs: checkIn.carbs, fat: checkIn.fat, note: ownNote)
        }
        if assessing {
            let m = macros(kcal: maintenance.kcal, referenceKg: reference, phase: .maintenance)
            return DailyTargets(
                mode: .assessment, kcal: nil, protein: m.protein, carbs: nil, fat: nil,
                note: "Eat as you normally do and log everything. No deficit or surplus yet.")
        }

        // The weekly check-in sets the numbers. Without one, or with one from before this phase began
        // (a late check-in, or the day a diet break starts), they come from the phase and the
        // maintenance the check-in was built on. Under the person's own targets, the plan's numbers
        // are the ones carried with them.
        let kcal: Double
        let m: (protein: Double, carbs: Double, fat: Double)
        if let planned = checkIn?.planned, override == nil, belongs(planned, to: phase) {
            kcal = planned.kcal
            m = (planned.protein, planned.carbs, planned.fat)
        } else {
            kcal = calories(maintenance: checkIn?.expenditure ?? maintenance.kcal, phase: phase, weightKg: weightKg, restingKcal: restingKcal)
            m = macros(kcal: kcal, referenceKg: reference, phase: phase?.kind)
        }

        let breakWeek = plan?.breakWeek?.contains(day) ?? false
        let miniCutEnding = override == nil && ManagedPlan.miniCutEnds(plan, on: day)
        if deload || breakWeek || miniCutEnding, let phase {
            let maintenanceKcal = checkIn?.expenditure ?? maintenance.kcal
            switch phase.kind {
            case .cut, .miniCut:
                let kcal = (maintenanceKcal / 10).rounded() * 10
                let m = macros(kcal: kcal, referenceKg: reference, phase: .dietBreak)
                let what = phase.kind == .miniCut ? "mini-cut" : "cut"
                return DailyTargets(
                    mode: .dietBreak, kcal: kcal, protein: m.protein, carbs: m.carbs, fat: m.fat,
                    note: miniCutEnding
                        ? "The mini-cut's last week is at maintenance, so the scale and the tape show where it left you before what comes next."
                        : deload
                            ? "Deload week, so calories go back to maintenance. A stalled scale now is water and expected"
                                + following(phase, in: plan, on: day, resumes: "the \(what) resumes next week")
                            : "A week at maintenance, since you said you couldn't keep going. The \(what) carries on to its next decision, then a slow gain."
                )
            case .leanBulk where deload:
                // Never more than the bulk itself asks, which a capped check-in can hold under maintenance.
                let under = ((maintenanceKcal + bulkDeloadRate * weightKg * Energy.kcalPerKg / 7) / 10).rounded() * 10
                let kcal = min(under, kcal)
                let m = macros(kcal: kcal, referenceKg: reference, phase: .dietBreak)
                return DailyTargets(
                    mode: .bulkDeload, kcal: kcal, protein: m.protein, carbs: m.carbs, fat: m.fat,
                    note:
                        "Deload week, so calories come down to just under maintenance. "
                        + "A dip on the scale is food and water" + following(phase, in: plan, on: day, resumes: "the bulk resumes next week"))
            case .leanBulk, .maintenance, .dietBreak, .recomp, .reverseDiet:
                // At maintenance already, or climbing back to it: the deload asks nothing more. A
                // break week is only ever for a cut.
                break
            }
        }

        let note: String =
            switch phase?.kind {
            case .cut, .miniCut: "In a cut. The scale is read as a trend across the block, not day to day."
            case .reverseDiet: "Calories rise a little each week while weight stays roughly stable."
            case .leanBulk: "A slow surplus. Gaining faster than planned eases it back."
            case .recomp: "Around maintenance with plenty of protein."
            case .dietBreak: "A diet break at maintenance."
            default: "Maintenance."
            }
        return DailyTargets(mode: .phase, kcal: kcal, protein: m.protein, carbs: m.carbs, fat: m.fat, note: note)
    }

    /// The end of a deload's note, from "; ": what comes after the week. A phase running on past it
    /// `resumes`; one ending with it (a managed plan's decision ends it on the Sunday nearest the
    /// deload's end, the day before the decision lands) says what the plan has next, and with nothing
    /// next, nothing about next week.
    static func following(_ phase: PlannedPhase, in plan: PhasePlan?, on day: Day, resumes: String) -> String {
        guard phase.end < day.adding(days: 7) else { return "; \(resumes)." }
        guard let next = plan?.phases.first(where: { $0.start > phase.end }) else { return "." }
        switch next.kind {
        case .leanBulk, .reverseDiet: return "; then a slow gain starts."
        case .cut: return "; the cut starts next week."
        case .miniCut: return "; the mini-cut starts next week."
        case .maintenance:
            let finished =
                plan?.decision.map { $0.outcome == .finish && ManagedPlan.landing(after: $0.deload).adding(days: -1) == phase.end } ?? false
            return finished ? "; then maintenance: you've reached your finish line." : "; then maintenance."
        case .dietBreak: return "; then a diet break."
        case .recomp: return "; then a recomp."
        }
    }
}
