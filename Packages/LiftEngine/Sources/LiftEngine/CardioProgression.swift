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

    /// How long this much takes at that intensity, going by the exercise's own `logs` where the machine doesn't say. An
    /// hour's window is what their clocks are judged by.
    static func minutes(_ numbers: CardioNumbers, of exercise: Exercise, logs: [ConditioningLog]) -> Double {
        CardioRates(exercise, window: 10...20, logs: logs, distance: .km)?.minutes(numbers) ?? 0
    }
}

/// The exercise's own logs with the numbers that can't be right taken out, and how much of its amount a minute holds by the rest.
private struct CardioRates {
    /// A piece as a rate: what was done, and the minutes the clock gave it.
    struct Piece {
        /// Where it is in `logs`.
        var log: Int
        var level: Double
        var amount: Double
        var minutes: Double
        var counts: Bool

        var rate: Double { amount / minutes }
    }

    let spec: CardioSpec
    /// A round is its work and the easy part after it.
    let roundMinutes: Double
    /// Oldest first. One whose numbers are damaged or a slip has none, like a piece only marked done.
    private(set) var logs: [ConditioningLog]
    private let window: ClosedRange<Int>
    private let intensity: CardioScale
    private var pieces: [Piece] = []

    init?(_ exercise: Exercise, window: ClosedRange<Int>, logs: [ConditioningLog], distance: DistanceUnit) {
        guard let conditioning = exercise.conditioning, let spec = conditioning.progression else { return nil }
        self.spec = spec
        self.window = window
        roundMinutes = Double(max(1, (conditioning.workSeconds ?? 60) + (conditioning.restSeconds ?? 60))) / 60
        let intensity = CardioScale(spec.intensity, distance: distance)
        self.intensity = intensity
        // Months of pieces. What someone did before that says little about now, and each one is weighed against the rest.
        self.logs = logs.filter { $0.exerciseID == exercise.id }.suffix(60).map { log in
            var log = log
            log.numbers = log.numbers.flatMap { Self.read($0, spec, intensity) }
            log.asked = log.asked.flatMap { Self.read($0, spec, intensity) }
            return log
        }
        pieces = self.logs.enumerated().compactMap { index, log in
            guard let numbers = log.numbers, log.time > 0 else { return nil }
            return Piece(log: index, level: numbers.intensity, amount: numbers.amount, minutes: log.time, counts: log.counts != false)
        }
        for piece in pieces where isSlip(piece) {
            self.logs[piece.log].numbers = nil
            pieces.removeAll { $0.log == piece.log }
        }
        // The target a slip led to is still in the next log, and nobody can get near it: coming down from it a step at a
        // time would take weeks of misses. With it gone, what was done says what's next. Where the numbers state their own
        // rate a slip never gets that far: a target past the window there is from a longer session.
        for (index, log) in self.logs.enumerated() {
            guard let asked = log.asked, fixedRate(at: asked.intensity) == nil, let rate = shownRate(at: asked.intensity) else { continue }
            if asked.amount / rate > Double(window.upperBound) * Self.leeway { self.logs[index].asked = nil }
        }
        // A first piece has no other to show that its clock was left running, so it took no longer than it was asked to.
        // The easy and held ones after it go by its target, and don't show it either.
        let counting = pieces.indices.filter { pieces[$0].counts }
        if counting.count == 1 { pieces[counting[0]].minutes = min(pieces[counting[0]].minutes, Double(window.upperBound)) }
    }

    /// The numbers with an intensity the machine or the person can be asked for; nil for a damaged store's, which no control lets in.
    private static func read(_ numbers: CardioNumbers, _ spec: CardioSpec, _ scale: CardioScale) -> CardioNumbers? {
        let range = spec.intensity.range
        // An end of the range in miles is up to a tenth off it: 9 km/h is set as 5.6 mph, which is 9.01.
        let tenth = spec.intensity.unit == .speed ? scale.stored(0.1) : 0
        guard (range.lowerBound - tenth...range.upperBound + tenth).contains(numbers.intensity), spec.amount.range.contains(numbers.amount)
        else { return nil }
        var numbers = numbers
        switch spec.intensity.unit {
        // A pace is measured, not set: someone asked for 5:50 who ran 5:53 did it.
        case .pace, .splitPace: numbers.intensity = scale.rounded(numbers.intensity)
        // A treadmill is set in tenths, and 5.5 km/h is 3.42 mph: left so, the 3.4 they'd walk at would count as easier than asked.
        case .speed:
            let set = scale.stored((scale.shown(numbers.intensity) * 10).rounded() / 10)
            numbers.intensity = clamp(set, range.lowerBound, range.upperBound)
        default: break
        }
        return numbers
    }

    /// 500 typed for 50: by the rate its level is known to have, it took far longer than the clock says and than the window
    /// has room for. When the clock is too short to be a piece's, or there was none and the minutes are the plan's, that's
    /// the likelier mistake, so the amount has to be past twice the window.
    private func isSlip(_ piece: Piece) -> Bool {
        guard let rate = fixedRate(at: piece.level) ?? shownRate(at: piece.level, without: piece) else { return false }
        let minutes = piece.amount / rate
        let clocked = logs[piece.log].seconds != nil && piece.minutes * Self.leeway >= Double(window.lowerBound)
        return minutes > piece.minutes * Self.disagreement && minutes > Double(window.upperBound) * (clocked ? Self.leeway : 2)
    }

    /// The rate the counting pieces at that very level show, to judge numbers by. Nothing else is a measure: an easy piece
    /// is slower, another level's rate is only a guess at this one's, and a piece whose own clock can't be a piece's says
    /// nothing.
    private func shownRate(at level: Double, without piece: Piece? = nil) -> Double? {
        let own = pieces.filter { $0.log != piece?.log && $0.counts && intensity.isSame($0.level, level) }
        return settled(own, other: nil).flatMap { fits($0) ? $0.rate : nil }
    }

    /// Rates further apart than this aren't the same person at the same level: a clock or an amount is wrong.
    private static let disagreement = 1.5
    /// How far past the window's ends a piece can be and still be one it asked for.
    private static let leeway = 1.25

    /// Whether the clock's minutes are a piece's.
    private func fits(_ piece: Piece) -> Bool {
        piece.minutes * Self.leeway >= Double(window.lowerBound) && piece.minutes <= Double(window.upperBound) * Self.leeway
    }

    func minutes(_ numbers: CardioNumbers) -> Double { numbers.amount / rate(at: numbers.intensity) }

    /// Amount a minute, in stored units. With nothing timed at all, the numbers a blank control starts from stand for ten minutes.
    func rate(at value: Double) -> Double {
        let start = Piece(log: 0, level: spec.intensity.start, amount: spec.amount.start, minutes: 10, counts: true)
        return fixedRate(at: value) ?? (learned(at: value) ?? scaled(start, to: value)).rate
    }

    /// Speed and pace say it themselves, and so does a round; a level is worth what the person does at it.
    private func fixedRate(at value: Double) -> Double? {
        if spec.amount.unit == .rounds { return 1 / roundMinutes }
        switch spec.intensity.unit {
        case .speed: return value * 1000 / 60
        case .splitPace: return 500 * 60 / value
        case .pace: return 1000 * 60 / value
        default: return nil
        }
    }

    /// What the pieces say of a level: its own last three, and while there are fewer, the nearest other level too.
    private func learned(at level: Double) -> Piece? {
        // The lower of two as near.
        let nearest = pieces.map(\.level).filter { !intensity.isSame($0, level) }.min { (abs($0 - level), $0) < (abs($1 - level), $1) }
        let other = nearest.flatMap { near in settled(pieces.filter { intensity.isSame($0.level, near) }, other: nil) }
        return settled(pieces.filter { intensity.isSame($0.level, level) }, other: other.map { scaled($0, to: level) })
    }

    /// The newest, when nothing disagrees with it. Of three the middle one, and of two the one as long as a piece is, then
    /// the faster, as a clock left running is the common mistake.
    private func settled(_ pieces: [Piece], other: Piece?) -> Piece? {
        var last = pieces
        // An easy or a held piece is often done slower than one that counts, so it only speaks for a level that has none.
        if last.contains(where: \.counts) { last.removeAll { !$0.counts } }
        // Nor does a clock that can't be a piece's, beside one that can.
        if last.contains(where: fits) { last.removeAll { !fits($0) } }
        last = last.suffix(3)
        guard let newest = last.last else { return other }
        if last.count < 3 {
            if let other { last.insert(other, at: 0) }
            let agree = last.allSatisfy { max($0.rate, newest.rate) <= min($0.rate, newest.rate) * Self.disagreement }
            if agree { return newest }
        }
        if last.count == 3 { return last.sorted { $0.rate < $1.rate }[1] }
        return last.max { (fits($0) ? 1 : 0, $0.rate) < (fits($1) ? 1 : 0, $1.rate) }
    }

    private func scaled(_ piece: Piece, to level: Double) -> Piece {
        var piece = piece
        // A stair machine's steps come faster by about the same for each level, from a level 1 that isn't nothing.
        // A bike's level is how hard it is to turn, and people turn it about as fast.
        if spec.amount.unit == .floors { piece.amount *= (level + 2) / (piece.level + 2) }
        piece.level = level
        return piece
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
        guard let rates = CardioRates(exercise, window: window, logs: logs, distance: distance) else { return nil }
        self.window = window
        self.distance = distance
        self.rates = rates
        intensity = CardioScale(rates.spec.intensity, distance: distance)
        amount = CardioScale(rates.spec.amount, distance: distance)
        intervals = exercise.conditioning?.style == .intervals
        scored = rates.logs.filter { $0.numbers != nil && $0.counts != false }
        setting = rates.logs.last { $0.setting?.isFinite == true }?.setting
    }

    // MARK: Today

    func target(slice: Int, easy: Bool) -> CardioTarget {
        var target = CardioTarget(kind: .baseline, spec: rates.spec, distance: distance, setting: setting, slice: slice, window: window)
        // The window's bottom, or what the day has room for.
        func short(at level: Double) -> Double { min(worth(window.lowerBound, at: level), holds(Double(slice), at: level)) }
        guard let last = scored.last, let done = last.numbers else {
            if intervals { target.amount = short(at: rates.spec.intensity.start) }
            return target
        }
        let next = fitted(next(after: last, done: done))
        target.intensity = next.intensity
        target.amount = next.amount
        if easy {
            target.kind = .easy
            // Not a level they were about to try for the first time.
            let harder = intensity.isHarder(next.intensity, than: done.intensity)
            target.intensity = harder ? done.intensity : next.intensity
            target.amount = harder ? short(at: done.intensity) : min(short(at: next.intensity), next.amount)
        } else if !fits(next, in: slice) {
            target.kind = .held
            target.amount = intervals ? holds(Double(slice), at: next.intensity) : nil
        } else {
            target.kind = .progress
        }
        return target
    }

    func minutes(_ target: CardioTarget, easy: Bool) -> Int {
        // No day is longer, and a damaged clock's rate can say anything.
        func whole(_ minutes: Double) -> Int { Int(clamp(minutes.rounded(), 1, 24 * 60)) }
        if let numbers = target.numbers { return whole(rates.minutes(numbers)) }
        if let rounds = target.amount { return whole(rounds * rates.roundMinutes) }
        return target.kind == .baseline && easy ? min(window.lowerBound, target.slice) : target.slice
    }

    // MARK: From one piece to the next

    private func next(after last: ConditioningLog, done: CardioNumbers) -> CardioNumbers {
        let asked = last.asked.map(inTodaysUnits)
        // A baseline has only what was done to go by, and no more than that.
        let same = asked ?? CardioNumbers(intensity: done.intensity, amount: amount.roundedDown(done.amount))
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
        // Less of it counts when it was harder and still what the window's bottom asks for there.
        return intensity.isHarder(done.intensity, than: asked.intensity)
            && !amount.isHarder(worth(window.lowerBound, at: done.intensity), than: done.amount)
    }

    private func wasEasier(_ log: ConditioningLog) -> Bool {
        guard let done = log.numbers, let asked = log.asked else { return false }
        return intensity.isHarder(asked.intensity, than: done.intensity)
    }

    private func up(from done: CardioNumbers, steps: Int) -> CardioNumbers {
        let level = done.intensity
        // Only a slip gets to the end of an amount's range inside a window, on a first piece with no other to judge it by
        // (`CardioRates.isSlip`). It's no reason to go up a level.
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
    /// half of what's asked would otherwise miss for weeks on the way down. Two pieces cut short don't take it under the
    /// window's bottom, though. `managed` is in minutes.
    private func down(from asked: CardioNumbers, managed: Double) -> CardioNumbers {
        let bottom = worth(window.lowerBound, at: asked.intensity)
        let less = amount.easier(asked.amount)
        // Already under the window's bottom, or with nothing less to ask, it's the intensity that's too hard.
        if less == nil || amount.isHarder(bottom, than: asked.amount), let easier = intensity.easier(asked.intensity) {
            return CardioNumbers(intensity: easier, amount: after(managed, at: easier))
        }
        return CardioNumbers(intensity: asked.intensity, amount: min(less ?? asked.amount, max(bottom, holds(managed * 4 / 3, at: asked.intensity))))
    }

    /// The amount to come down a level to: the piece they went up from, if they're still near it. The last pieces say more
    /// than an old best, so it's no more than twice the minutes they're managing at the harder level; and with none
    /// finished here, those minutes.
    private func after(_ managed: Double, at level: Double) -> Double {
        let finished = scored.filter { !fellShort($0) }.compactMap(\.numbers).filter { intensity.isSame($0.intensity, level) }
        guard let most = finished.map(\.amount).max() else { return holds(managed, at: level) }
        let wentUpFrom = min(amount.harder(most, by: 1) ?? most, worth(window.upperBound, at: level))
        return min(wentUpFrom, max(worth(window.lowerBound, at: level), holds(managed * 2, at: level)))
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
        CardioNumbers(intensity: asked.intensity, amount: amount.rounded(asked.amount))
    }
}

extension ConditioningLog {
    /// Minutes it took: to the second when the clock ran.
    fileprivate var time: Double {
        if let seconds, seconds > 0 { Double(seconds) / 60 } else { Double(minutes) }
    }
}
