import Foundation
import SystemCore

extension ManagedPlan {
    /// A tolerance on the distance: what's left under it is the line reached, not another round.
    static let closeEnoughKg = 0.01
    /// What a mini-cut is sized to lose past the distance. Sized to it exactly, one ends a few
    /// millimetres short whenever the tape or the scale reads a little off its forecast, and a
    /// slow gain and another cut follow for those millimetres; a mini-cut a week longer is cheaper.
    static let miniCutMarginKg = 0.5
    /// A backstop on the rounds of cut and slow gain one forecast lays out. Each round closes at
    /// least a block's distance, so only a broken weight could get near it.
    static let forecastRounds = 12

    /// The phases from `day` to the finish line, with `blocksDone` blocks of cutting already behind
    /// it: a reverse diet first when the diet history calls for one (and `reverseFirst` allows it),
    /// then the forecast's rounds.
    static func forecast(from day: Day, input: ManagedInput, blocksDone: Int, reverseFirst: Bool = true) -> [PlannedPhase] {
        var forecast = Forecast(input: input, from: day)
        if blocksDone == 0, reverseFirst, input.planner.startsWithReverseDiet { forecast.reverseDiet() }
        forecast.toTheLine(blocksDone: blocksDone)
        return forecast.phases
    }

    /// The weekly rate, as a fraction of body weight, that a phase's calories deliver once its
    /// resting-burn floor has had its say.
    static func delivered(_ kind: PhaseKind, rate: Double, input: ManagedInput) -> Double {
        let planner = input.planner
        guard planner.weightKg > 0 else { return rate }
        let phase = PlannedPhase(id: PlannedPhase.stableID(start: planner.today), kind: kind, ratePerWeek: rate, weeks: 1, start: planner.today)
        let maintenance = planner.maintenance.kcal
        let kcal = Targets.calories(maintenance: maintenance, phase: phase, weightKg: planner.weightKg, restingKcal: input.restingKcal)
        return Targets.deliveredRate(kcal: kcal, maintenance: maintenance, weightKg: planner.weightKg)
    }

    /// The weekly rate to show for a cut asked to run at `rate`: that rate, or the one its calories
    /// deliver when resting burn holds them up. Resting burn over a low maintenance estimate can
    /// leave no deficit at all, which is 0%, not a gain shown as a loss.
    static func shownRate(cut rate: Double, input: ManagedInput) -> Double {
        floored(.cut, rate: rate, input: input) ? min(0, delivered(.cut, rate: rate, input: input)) : rate
    }

    /// Whether resting burn, not the rate, sets a phase's calories.
    static func floored(_ kind: PhaseKind, rate: Double, input: ManagedInput) -> Bool {
        let planner = input.planner
        guard let floor = Targets.floor(kind, restingKcal: input.restingKcal) else { return false }
        let phase = PlannedPhase(id: PlannedPhase.stableID(start: planner.today), kind: kind, ratePerWeek: rate, weeks: 1, start: planner.today)
        return Targets.unfloored(maintenance: planner.maintenance.kcal, phase: phase, weightKg: planner.weightKg) < floor
    }

    /// A phase over exactly `start` through `end`: whole weeks rounded up, ended early on `end`
    /// when they aren't whole, with the id its start gives it.
    static func phase(_ kind: PhaseKind, rate: Double, from start: Day, through end: Day) -> PlannedPhase {
        let days = max(1, start.days(until: end) + 1)
        return PlannedPhase(
            id: PlannedPhase.stableID(start: start), kind: kind, ratePerWeek: rate, weeks: (days + 6) / 7, start: start,
            endedEarly: days % 7 == 0 ? nil : end)
    }

    /// The finish line's own units for a distance in kilograms: the inverse of `toGoKg`.
    static func toGo(_ line: FinishLine, kg: Double, weightKg: Double) -> Double {
        switch line.measure {
        case .waist: kg / kgPerWaistCm
        case .bodyFat: weightKg > 0 ? kg / weightKg * 100 : 0
        }
    }
}

/// Lays a managed plan's phases end to end from a day, keeping count of the kilograms still to
/// lose. Only cuts and mini-cuts close the distance, at the rate their calories deliver once
/// resting burn has had its say, which can be slower than the rate asked for. A slow gain leaves
/// it where it was, since what it adds is meant to be muscle, and the weight and maintenance each
/// rate applies to stay today's.
struct Forecast {
    let input: ManagedInput
    let line: FinishLine
    let weightKg: Double
    let blockWeeks: Int
    private(set) var phases: [PlannedPhase] = []
    /// The day the next phase starts.
    private(set) var next: Day
    /// Kilograms still to lose; nil with nothing to measure the distance by.
    private(set) var toGoKg: Double?
    /// The rate the first cut keeps when the tape is too old to pace it; later cuts go by what's left.
    private var previousRate: Double?

    init(input: ManagedInput, from day: Day, previousRate: Double? = nil) {
        self.input = input
        line = FinishLine.make(input)
        weightKg = input.planner.weightKg
        blockWeeks = ManagedPlan.blockWeeks(input)
        next = day
        // Without a weight there's no telling how long a distance takes, so it plans as if there were none.
        let distance = weightKg > 0 && weightKg.isFinite ? Self.distanceKg(line, input: input) : nil
        toGoKg = distance.flatMap { $0.isFinite ? $0 : nil }
        self.previousRate = previousRate
    }

    /// Kilograms to the line from where the person is now: a waist line's from the waist now (the
    /// newest tape moved by the trend since, as a decision reads it), so a tape a few weeks old
    /// doesn't size what follows by a waist that's already gone; a body-fat line's from the estimate.
    static func distanceKg(_ line: FinishLine, input: ManagedInput) -> Double? {
        guard case .waist(let finish) = line.measure, line.toGo != nil, let now = FinishLine.waistNow(input) else {
            return ManagedPlan.toGoKg(line, weightKg: input.planner.weightKg)
        }
        return max(0, now - finish) * ManagedPlan.kgPerWaistCm
    }

    var today: Day { input.planner.today }

    /// The rate a mini-cut's calories deliver after the floor at 80% of resting burn: what sizes it,
    /// and what says whether one can close the distance.
    var miniCutPace: Double { ManagedPlan.delivered(.miniCut, rate: ManagedPlan.miniCutRate, input: input) }

    /// Kilograms a week a deficit phase asked to run at `rate` takes off: what its calories deliver.
    func losing(_ kind: PhaseKind, rate: Double) -> Double {
        max(0, -ManagedPlan.delivered(kind, rate: rate, input: input)) * weightKg
    }

    /// Rounds of cut and slow gain from `next`, with `blocksDone` blocks of cutting behind them:
    /// a mini-cut and maintenance once the distance and its margin (`miniCutMarginKg`) fit in one,
    /// since a mini-cut held to its six weeks can't run longer to make up a shortfall the way a
    /// cut carries on at its decision; else a cut and, with kilos still
    /// to go, a slow gain and round again, or maintenance at the line. With no distance known, a
    /// cut, a slow gain and another cut. `carrying` is the day a run of cutting began when the
    /// first cut carries it on (Replan partway through a cut, or a decision to carry on): that
    /// one's a cut whatever the distance, its blocks counted from there, and runs at least
    /// `atLeast` blocks past its decision week.
    mutating func toTheLine(blocksDone: Int, carrying runStart: Day? = nil, atLeast: Int = 0) {
        var blocksDone = blocksDone
        var runStart = runStart
        var rounds = 0
        while true {
            guard let toGo = toGoKg else {
                cut(blocksDone: blocksDone, runStart: runStart, atLeast: rounds == 0 ? atLeast : 0)
                slowGain()
                cut(blocksDone: 0, runStart: nil)
                return
            }
            let miniCutReach =
                losing(.miniCut, rate: ManagedPlan.miniCutRate) * Double(MiniCuts.losingWeeks(MiniCuts.weeks.upperBound, endsAtMaintenance: true))
            if runStart == nil, toGo + ManagedPlan.miniCutMarginKg <= miniCutReach {
                miniCut()
                maintenance()
                return
            }
            cut(blocksDone: blocksDone, runStart: runStart, atLeast: rounds == 0 ? atLeast : 0)
            guard let left = toGoKg, left > ManagedPlan.closeEnoughKg else {
                maintenance()
                return
            }
            rounds += 1
            // Calories that can't get under maintenance close nothing: round after round would
            // only repeat the cut, and the decision at its deload ends it.
            guard rounds < ManagedPlan.forecastRounds, left < toGo else { return }
            slowGain()
            blocksDone = 0
            runStart = nil
        }
    }

    /// After a cut or mini-cut: maintenance at the line, and with kilos still to go, a slow gain and
    /// round again. With no distance known, a slow gain and another cut, as a plan without one has.
    mutating func onward() {
        guard let left = toGoKg else {
            slowGain()
            cut(blocksDone: 0, runStart: nil)
            return
        }
        guard left > ManagedPlan.closeEnoughKg else {
            maintenance()
            return
        }
        slowGain()
        toTheLine(blocksDone: 0)
    }

    /// A deficit phase kept as it was planned (a mini-cut carried on through Replan), its kilos
    /// taken off from today to the start of its last week, which is at maintenance.
    mutating func keep(_ phase: PlannedPhase) {
        append(ManagedPlan.phase(phase.kind, rate: phase.ratePerWeek, from: phase.start, through: phase.end))
        if let toGo = toGoKg {
            let losingEnd = phase.kind == .miniCut ? ManagedPlan.lastWeek(phase).start.adding(days: -1) : phase.end
            toGoKg = toGo - losing(phase.kind, rate: phase.ratePerWeek) * Double(Self.days(from: max(today, phase.start), through: losingEnd)) / 7
        }
    }

    /// A cut from `next` at the distance's pace. Its first block ends at its decision week, and as
    /// many blocks follow as the distance still needs at the rate its calories deliver, up to
    /// `cutBlocks` in the run. Blocks are counted as `CutRun` counts them, from `runStart` (the
    /// cut's own start when nil) with `blocksDone` before that, so a first block that's short or
    /// long by Stadig Lift's calendar counts the way the decision at its deload will. A cut decided
    /// to carry on runs `atLeast` more blocks even when the distance says fewer: the tape decides
    /// when it's done, not the forecast.
    mutating func cut(blocksDone: Int, runStart: Day?, atLeast: Int = 0) {
        let start = next
        let rate = pace()
        let from = max(today, start)
        let week = ManagedPlan.decisionWeek(after: start, from: from, deloads: input.deloads)
        let landing = ManagedPlan.landing(after: week)
        let byWeek = blocksDone + CutRun(start: runStart ?? start).blocks(through: week.end, blockWeeks: blockWeeks)
        var more = Double(max(0, ManagedPlan.cutBlocks - byWeek))
        let perWeek = losing(.cut, rate: rate)
        if let toGo = toGoKg, perWeek > 0 {
            let lostByWeek = perWeek * Double(Self.days(from: from, through: landing.adding(days: -1))) / 7
            let needed = ((toGo - lostByWeek - ManagedPlan.closeEnoughKg) / (perWeek * Double(blockWeeks))).rounded(.up)
            more = min(more, max(0, needed))
        }
        more = max(more, Double(atLeast))
        let end = landing.adding(days: -1 + Int(more) * blockWeeks * 7)
        append(ManagedPlan.phase(.cut, rate: rate, from: start, through: end))
        // The days before today are already in the tape.
        if let toGo = toGoKg { toGoKg = toGo - perWeek * Double(Self.days(from: from, through: end)) / 7 }
        previousRate = nil
    }

    /// A mini-cut sized to close the distance, and a margin past it (`miniCutMarginKg`), at the pace
    /// its calories deliver, in the weeks that lose: not its last, at maintenance before its decision.
    mutating func miniCut() {
        let weeks = MiniCuts.weeks(
            toLoseKg: (toGoKg ?? 0) + ManagedPlan.miniCutMarginKg, ratePerWeek: miniCutPace, weightKg: weightKg, endsAtMaintenance: true)
        append(.miniCut, rate: ManagedPlan.miniCutRate, weeks: weeks)
        if let toGo = toGoKg {
            toGoKg = toGo - losing(.miniCut, rate: ManagedPlan.miniCutRate) * Double(MiniCuts.losingWeeks(weeks, endsAtMaintenance: true))
        }
    }

    /// The slow-gain block between cuts: a reverse diet when measured maintenance has fallen well
    /// under the formula's, else a slow lean bulk.
    mutating func slowGain() {
        if input.planner.lowMaintenance {
            reverseDiet()
        } else {
            append(.leanBulk, rate: ManagedPlan.slowGainRate, weeks: ManagedPlan.slowGainWeeks)
        }
    }

    mutating func reverseDiet() { append(.reverseDiet, rate: ManagedPlan.reverseRate, weeks: ManagedPlan.slowGainWeeks) }

    /// Two blocks of maintenance at the finish line.
    mutating func maintenance() { append(.maintenance, rate: 0, weeks: ManagedPlan.finishMaintenanceWeeks) }

    /// A cut's pace: `cutRate` for the distance left by the time it starts.
    func pace() -> Double {
        let profile = input.planner.profile
        var left = line
        left.toGo = toGoKg.map { max(0, ManagedPlan.toGo(line, kg: $0, weightKg: weightKg)) }
        return ManagedPlan.cutRate(left, heightCm: profile.heightCm, sex: profile.sex, previous: previousRate)
    }

    mutating func append(_ kind: PhaseKind, rate: Double, weeks: Int) {
        append(ManagedPlan.phase(kind, rate: rate, from: next, through: next.adding(days: weeks * 7 - 1).nearestSunday))
    }

    mutating func append(_ phase: PlannedPhase) {
        phases.append(phase)
        next = phase.end.adding(days: 1)
    }

    static func days(from start: Day, through end: Day) -> Int { max(0, start.days(until: end) + 1) }
}
