import ExerciseLibrary
import Foundation
import SystemCore

/// What a cardio piece asks for next, worked out each time from its own logs: the amount goes up while the
/// pieces get done, and when the next one would take longer than the session has for it the intensity goes
/// up a step and the amount starts again from the window's bottom. "Level 8 until 120 floors", then 130, and
/// after 160 "level 9 until 90". Nothing here is stored, so correcting a log corrects what follows from it.
public enum CardioProgression {
    /// Today's target from the piece's own logs, oldest first; nil when the exercise has no progression.
    /// `logs` can hold other exercises' too: each machine has its own progression.
    public static func target(
        for exercise: Exercise, slice: Int, window: ClosedRange<Int>, easy: Bool, logs: [ConditioningLog], distance: DistanceUnit
    ) -> CardioTarget? {
        CardioRules(exercise, window: window, logs: logs, distance: distance)?.target(slice: slice, easy: easy)
    }

    /// The whole plan for a piece: its exercise's style, zones and intervals, the target, and the minutes the target takes.
    public static func plan(
        for exercise: Exercise, slice: Int, window: ClosedRange<Int>, easy: Bool, logs: [ConditioningLog], distance: DistanceUnit
    ) -> ConditioningPlan {
        let spec = exercise.conditioning ?? ConditioningSpec(style: .steady, zones: 2...3)
        var plan = ConditioningPlan(
            minutes: slice, zones: spec.zones, style: spec.style, workSeconds: spec.workSeconds, restSeconds: spec.restSeconds)
        guard let rules = CardioRules(exercise, window: window, logs: logs, distance: distance) else { return plan }
        let target = rules.target(slice: slice, easy: easy)
        plan.target = target
        plan.minutes = rules.minutes(target, easy: easy)
        return plan
    }

    /// The block's window: `ProgramGenerator.cardioWindow`'s bottom, and as its top the longest cardio any of its days has.
    /// A session's lifts can leave every day less than the window's own top, and a target no day has room for would never
    /// be asked: the progression would stop there.
    public static func window(of mesocycle: Mesocycle, goals: [OutcomeGoal]) -> ClosedRange<Int> {
        let window = ProgramGenerator.cardioWindow(minutes: mesocycle.minutesPerSession, raised: goals.contains(.fitter)) ?? 8...12
        let longest = mesocycle.days.flatMap(\.blocks).filter { $0.kind == .conditioning }.map(\.minutes).max()
        return window.lowerBound...max(window.lowerBound, longest ?? window.upperBound)
    }

    /// How long this much takes at that intensity, going by the exercise's own `logs` where the machine doesn't say.
    static func minutes(_ numbers: CardioNumbers, of exercise: Exercise, logs: [ConditioningLog]) -> Double {
        CardioRates(exercise, logs: logs)?.minutes(numbers) ?? 0
    }
}

/// How much of a piece's amount a minute holds.
private struct CardioRates {
    let spec: CardioSpec
    /// A round is its work and the easy part after it.
    let roundMinutes: Double
    private let intensity: CardioScale
    /// What each piece with numbers and a time did a minute, oldest first.
    private let pieces: [(level: Double, rate: Double)]

    init?(_ exercise: Exercise, logs: [ConditioningLog]) {
        guard let conditioning = exercise.conditioning, let spec = conditioning.progression else { return nil }
        self.spec = spec
        roundMinutes = Double(max(1, (conditioning.workSeconds ?? 60) + (conditioning.restSeconds ?? 60))) / 60
        // Only levels and skips are looked up here, which read the same in kilometres and miles.
        intensity = CardioScale(spec.intensity, distance: .km)
        let timed = logs.filter { $0.exerciseID == exercise.id && $0.time > 0 && ($0.numbers?.amount ?? 0) > 0 }
        // A clock left running teaches a rate nobody climbs at, and the next target would shrink to match. So a piece over
        // half as long again as the usual one is left out; if it really was that long, the others' rate is about the same.
        let times = timed.suffix(8).map(\.time).sorted()
        let usual = times.isEmpty ? 0 : times[(times.count - 1) / 2]
        pieces = timed.filter { $0.time <= usual * 1.5 }.compactMap { log in log.numbers.map { ($0.intensity, $0.amount / log.time) } }
    }

    func minutes(_ numbers: CardioNumbers) -> Double { numbers.amount / rate(at: numbers.intensity) }

    /// Amount a minute, in stored units. Speed and pace say it themselves; a level is worth what the person does at it.
    func rate(at value: Double) -> Double {
        if spec.amount.unit == .rounds { return 1 / roundMinutes }
        let value = clamp(value, spec.intensity.range.lowerBound, spec.intensity.range.upperBound)
        switch spec.intensity.unit {
        case .speed: return value * 1000 / 60
        case .splitPace: return 500 * 60 / value
        case .pace: return 1000 * 60 / value
        default: return ownRate(at: value)
        }
    }

    private func ownRate(at level: Double) -> Double {
        if let rate = learned(at: level) { return rate }
        // The nearest level they've done, the lower of two as near. With nothing timed at all, the numbers a blank
        // control starts from stand for ten minutes.
        let known = pieces.map(\.level).min { (abs($0 - level), $0) < (abs($1 - level), $1) } ?? spec.intensity.start
        let rate = learned(at: known) ?? spec.amount.start / 10
        // A stair machine's steps come faster by about the same for each level, from a level 1 that isn't nothing.
        // A bike's level is how hard it is to turn, and people turn it about as fast.
        return spec.amount.unit == .floors ? rate * (level + 2) / (known + 2) : rate
    }

    /// The middle of the last three at that level; of two, the newer.
    private func learned(at level: Double) -> Double? {
        let rates = pieces.filter { intensity.isSame($0.level, level) }.suffix(3).map(\.rate)
        return rates.count < 3 ? rates.last : rates.sorted()[1]
    }
}

/// The rules for one exercise, window and person's units.
private struct CardioRules {
    let window: ClosedRange<Int>
    let distance: DistanceUnit
    let intensity: CardioScale
    let amount: CardioScale
    let rates: CardioRates
    let intervals: Bool
    /// The pieces that move the target, oldest first: numbers given, and neither a held nor an easy one.
    let scored: [ConditioningLog]
    let setting: Double?

    init?(_ exercise: Exercise, window: ClosedRange<Int>, logs: [ConditioningLog], distance: DistanceUnit) {
        guard let conditioning = exercise.conditioning, let spec = conditioning.progression else { return nil }
        var own = logs.filter { $0.exerciseID == exercise.id }
        // A first piece has no others to show that its clock was left running (`CardioRates`), so the window has to.
        let numbered = own.indices.filter { own[$0].numbers != nil }
        if numbered.count == 1, own[numbered[0]].time > Double(window.upperBound * 2) {
            own[numbered[0]].seconds = window.upperBound * 60
        }
        guard let rates = CardioRates(exercise, logs: own) else { return nil }
        self.window = window
        self.distance = distance
        self.rates = rates
        intensity = CardioScale(spec.intensity, distance: distance)
        amount = CardioScale(spec.amount, distance: distance)
        intervals = conditioning.style == .intervals
        scored = own.filter { $0.numbers != nil && $0.counts != false }
        setting = own.last { $0.setting != nil }?.setting
    }

    // MARK: Today

    func target(slice: Int, easy: Bool) -> CardioTarget {
        var target = CardioTarget(kind: .baseline, spec: rates.spec, distance: distance, setting: setting, slice: slice, window: window)
        let bottom = min(window.lowerBound, slice)
        guard let last = scored.last, let done = last.numbers else {
            if intervals { target.amount = worth(bottom, at: rates.spec.intensity.start) }
            return target
        }
        let next = fitted(next(after: last, done: done))
        target.intensity = next.intensity
        target.amount = next.amount
        if easy {
            target.kind = .easy
            let level = settable(done.intensity)
            // Not a level they were about to try for the first time.
            if intensity.isHarder(next.intensity, than: level) { target.intensity = level }
            let short = worth(bottom, at: target.intensity ?? level)
            target.amount = target.intensity == next.intensity ? min(short, next.amount) : short
        } else if !fits(next, in: slice) {
            target.kind = .held
            target.amount = intervals ? holds(Double(slice), at: next.intensity) : nil
        } else {
            target.kind = .progress
        }
        return target
    }

    func minutes(_ target: CardioTarget, easy: Bool) -> Int {
        if let numbers = target.numbers { return max(1, Int(rates.minutes(numbers).rounded())) }
        if let rounds = target.amount { return max(1, Int((rounds * rates.roundMinutes).rounded())) }
        return target.kind == .baseline && easy ? min(window.lowerBound, target.slice) : target.slice
    }

    // MARK: From one piece to the next

    private func next(after last: ConditioningLog, done: CardioNumbers) -> CardioNumbers {
        let asked = last.asked.map(inTodaysUnits)
        // A baseline has only what was done to go by, and no more than that.
        let same = asked ?? CardioNumbers(intensity: settable(done.intensity), amount: amount.roundedDown(done.amount))
        guard let rating = last.rating else { return same }
        let steps = rating == .green ? 2 : 1
        guard fellShort(last) else { return up(from: done, steps: steps) }
        guard let asked, let before = scored.dropLast().last, fellShort(before), let askedBefore = before.asked.map(inTodaysUnits),
            isSame(asked, askedBefore)
        else { return same }
        // Twice at a level below the one asked, and not too much: that's the level they've chosen.
        if rating != .red, wasEasier(last), wasEasier(before) { return up(from: done, steps: steps) }
        return down(from: asked, managed: max(rates.minutes(done), before.numbers.map(rates.minutes) ?? 0))
    }

    private func fellShort(_ log: ConditioningLog) -> Bool {
        guard let done = log.numbers, let asked = log.asked else { return log.rating == .red }
        return log.rating == .red || !reached(asked, done)
    }

    private func reached(_ asked: CardioNumbers, _ done: CardioNumbers) -> Bool {
        if intensity.isHarder(asked.intensity, than: done.intensity) { return false }
        if !amount.isHarder(asked.amount, than: done.amount) { return true }
        // Less of it counts when it was harder and still a whole piece.
        return intensity.isHarder(done.intensity, than: asked.intensity) && rates.minutes(done) >= Double(window.lowerBound) - Self.slack
    }

    private func wasEasier(_ log: ConditioningLog) -> Bool {
        guard let done = log.numbers, let asked = log.asked else { return false }
        return intensity.isHarder(asked.intensity, than: done.intensity)
    }

    private func up(from done: CardioNumbers, steps: Int) -> CardioNumbers {
        let level = settable(done.intensity)
        // Nobody reaches the end of an amount's range inside a window, so that's a slip in the numbers and not a reason to go up a level.
        let more = amount.harder(done.amount, by: steps) ?? amount.measure.range.upperBound
        if more / rates.rate(at: level) <= Double(window.upperBound) + Self.slack {
            return CardioNumbers(intensity: level, amount: more)
        }
        guard let harder = intensity.harder(level, by: 1) else {
            return CardioNumbers(intensity: level, amount: worth(window.upperBound, at: level))
        }
        return CardioNumbers(intensity: harder, amount: worth(window.lowerBound, at: harder))
    }

    /// One step less, or a third more than the most they managed of the two when that's less still: someone who gets to
    /// half of what's asked would otherwise miss for weeks on the way down. `managed` is in minutes.
    private func down(from asked: CardioNumbers, managed: Double) -> CardioNumbers {
        // Already under the window's bottom, it's the intensity that's too hard, so that comes down instead: back to the
        // piece they went up from, or with none finished there, to the minutes they're managing now.
        let short = amount.isHarder(worth(window.lowerBound, at: asked.intensity), than: asked.amount)
        if short, let easier = intensity.easier(asked.intensity) {
            let finished = scored.filter { !fellShort($0) }.compactMap(\.numbers).filter { intensity.isSame($0.intensity, easier) }
            let most = finished.map(\.amount).max().map { amount.harder($0, by: 1) ?? $0 }
            return CardioNumbers(
                intensity: easier, amount: min(worth(window.upperBound, at: easier), most ?? holds(managed, at: easier)))
        }
        let less = amount.easier(asked.amount) ?? asked.amount
        return CardioNumbers(intensity: asked.intensity, amount: min(less, holds(managed * 4 / 3, at: asked.intensity)))
    }

    // MARK: Minutes and round numbers

    /// Float noise must not decide whether a piece fits.
    private static let slack = 1e-6

    /// To the minute, as the window and the day are measured and the piece says it takes: asked for twenty minutes' worth,
    /// someone a few seconds slower this week still has a twenty-minute piece. (A step up has to fit exactly.)
    private func fits(_ numbers: CardioNumbers, in minutes: Int) -> Bool { rates.minutes(numbers).rounded() <= Double(minutes) }

    /// The window shrank with the session's length, or the rate was wrong when it was asked.
    private func fitted(_ numbers: CardioNumbers) -> CardioNumbers {
        guard !fits(numbers, in: window.upperBound) else { return numbers }
        return CardioNumbers(intensity: numbers.intensity, amount: holds(Double(window.upperBound), at: numbers.intensity))
    }

    /// The whole steps those minutes have time for.
    private func holds(_ minutes: Double, at level: Double) -> Double { amount.roundedDown(rates.rate(at: level) * minutes) }

    /// The amount those minutes hold, to the nearest step that stays inside the window.
    private func worth(_ minutes: Int, at level: Double) -> Double {
        let rate = rates.rate(at: level)
        let nearest = amount.rounded(rate * Double(minutes))
        let top = Double(window.upperBound)
        return nearest / rate <= top + Self.slack ? nearest : holds(top, at: level)
    }

    private func isSame(_ a: CardioNumbers, _ b: CardioNumbers) -> Bool {
        intensity.isSame(a.intensity, b.intensity) && amount.isSame(a.amount, b.amount)
    }

    /// What was asked in kilometres lands on a round number of miles, and the other way; a no-op when the units haven't changed.
    private func inTodaysUnits(_ asked: CardioNumbers) -> CardioNumbers {
        CardioNumbers(intensity: settable(asked.intensity), amount: amount.rounded(asked.amount))
    }

    /// A treadmill is set in tenths, and 5.5 km/h is 3.42 mph: left so, the 3.4 they'd walk at would count as easier than asked.
    private func settable(_ value: Double) -> Double {
        guard intensity.measure.unit == .speed else { return value }
        return intensity.stored((intensity.shown(value) * 10).rounded() / 10)
    }
}

extension ConditioningLog {
    /// Minutes it took: to the second when the clock ran.
    fileprivate var time: Double { seconds.map { Double($0) / 60 } ?? Double(minutes) }
}
