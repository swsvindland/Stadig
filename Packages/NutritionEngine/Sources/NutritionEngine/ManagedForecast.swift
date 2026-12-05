import Foundation
import SystemCore

extension ManagedPlan {
    /// A tolerance on the distance: what's left under it is the line reached, not another round.
    static let closeEnoughKg = 0.01
    /// A backstop on the rounds of cut and slow gain one forecast lays out. Each round closes at
    /// least a block's distance, so only a broken weight could get near it.
    static let forecastRounds = 12

    /// The phases from `day` to the finish line, with `blocksDone` blocks of cutting already behind
    /// it: a reverse diet first when the diet history calls for one, then the forecast's rounds.
    static func forecast(from day: Day, input: ManagedInput, blocksDone: Int) -> [PlannedPhase] {
        var forecast = Forecast(input: input, from: day)
        if blocksDone == 0, input.planner.startsWithReverseDiet { forecast.reverseDiet() }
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
    /// Stadig Lift's blocks set the plan's, so a mini-cut long enough to shape one ends in its deload.
    let withLift: Bool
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
        withLift = ManagedPlan.followsLift(input)
        next = day
        // Without a weight there's no telling how long a distance takes, so it plans as if there were none.
        let distance = weightKg > 0 && weightKg.isFinite ? ManagedPlan.toGoKg(line, weightKg: weightKg) : nil
        toGoKg = distance.flatMap { $0.isFinite ? $0 : nil }
        self.previousRate = previousRate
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
    /// a mini-cut and maintenance once the distance fits in one; else a cut and, with kilos still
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
                losing(.miniCut, rate: ManagedPlan.miniCutRate) * Double(MiniCuts.losingWeeks(MiniCuts.weeks.upperBound, withLift: withLift))
            if runStart == nil, toGo <= miniCutReach {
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
    /// taken off from today to its end.
    mutating func keep(_ phase: PlannedPhase) {
        append(ManagedPlan.phase(phase.kind, rate: phase.ratePerWeek, from: phase.start, through: phase.end))
        if let toGo = toGoKg {
            toGoKg = toGo - losing(phase.kind, rate: phase.ratePerWeek) * Double(Self.days(from: max(today, phase.start), through: phase.end)) / 7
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
        let byWeek = blocksDone + CutRun(start: runStart ?? start).blocks(through: week.end, blockWeeks: blockWeeks)
        var more = Double(max(0, ManagedPlan.cutBlocks - byWeek))
        let perWeek = losing(.cut, rate: rate)
        if let toGo = toGoKg, perWeek > 0 {
            let lostByWeek = perWeek * Double(Self.days(from: from, through: week.end)) / 7
            let needed = ((toGo - lostByWeek - ManagedPlan.closeEnoughKg) / (perWeek * Double(blockWeeks))).rounded(.up)
            more = min(more, max(0, needed))
        }
        more = max(more, Double(atLeast))
        let end = week.end.adding(days: Int(more) * blockWeeks * 7)
        append(ManagedPlan.phase(.cut, rate: rate, from: start, through: end))
        // The days before today are already in the tape.
        if let toGo = toGoKg { toGoKg = toGo - perWeek * Double(Self.days(from: from, through: end)) / 7 }
        previousRate = nil
    }

    /// A mini-cut sized to close the distance at the pace its calories deliver, in the weeks that
    /// lose: with Stadig Lift, not the deload that ends one of 4 weeks or more.
    mutating func miniCut() {
        let weeks = MiniCuts.weeks(toLoseKg: toGoKg ?? 0, ratePerWeek: miniCutPace, weightKg: weightKg, withLift: withLift)
        append(.miniCut, rate: ManagedPlan.miniCutRate, weeks: weeks)
        if let toGo = toGoKg {
            toGoKg = toGo - losing(.miniCut, rate: ManagedPlan.miniCutRate) * Double(MiniCuts.losingWeeks(weeks, withLift: withLift))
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
        append(ManagedPlan.phase(kind, rate: rate, from: next, through: next.adding(days: weeks * 7 - 1)))
    }

    mutating func append(_ phase: PlannedPhase) {
        phases.append(phase)
        next = phase.end.adding(days: 1)
    }

    static func days(from start: Day, through end: Day) -> Int { max(0, start.days(until: end) + 1) }
}
