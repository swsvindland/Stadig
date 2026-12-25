import Foundation
import SystemCore

/// What the line over Progress's title says of where the plan is.
public enum ProgressPlace: Hashable, Sendable {
    /// Which week of the phase in force today is in, from 1.
    case phase(PhaseKind, week: Int, weeks: Int)
    /// How far the assessment is, while it runs.
    case assessment(day: Int, of: Int)
    /// Neither: the line is about the trend.
    case trend
}

extension MacroAnalysis {
    /// Where the plan is, by the same choice as the line over Plan's title (`planPlace`), so the two never differ.
    public func progressPlace(today: Day) -> ProgressPlace {
        switch planPlace {
        case .phase: phase.map { .phase($0.kind, week: $0.week(on: today), weeks: $0.weeks) } ?? .trend
        case .assessment(let day, let total): .assessment(day: day, of: total)
        case .plan: .trend
        }
    }
}

/// How far back Progress's charts go, in days.
public enum ProgressRange: Int, CaseIterable, Sendable {
    case month = 30, twoMonths = 60, half = 182, year = 365

    public var days: Int { rawValue }
}

/// What the trend's weekly change means, under the weight: which sentence, and what it names. Each app words it.
public struct PaceSentence: Hashable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        /// The person's own targets aim to hold their weight, and it's too soon to say how that's going: maintenance is still the
        /// formula's guess.
        case ownHoldingSoFar
        case ownHolding
        /// Own targets that aim to hold, and the weight moves, either way.
        case ownDrifting
        /// Own targets with a rate, and too soon to say.
        case ownSoFar
        case ownOnPace
        case ownFaster
        case ownSlower
        case ownOffCourse
        /// No phase: what the line and the dots are.
        case swings
        /// A phase with nothing to aim at, maintenance or one past its last day (`PhasePace.aim`).
        case holding
        case drifting
        case onPace
        case faster
        case slower
        case offCourse
    }

    /// Where the phase's own rate takes the trend by its last day.
    public struct Target: Hashable, Sendable {
        public var kg: Double
        public var day: Day
    }

    public var kind: Kind
    /// With `onPace`, `faster`, `slower` and `offCourse`.
    public var target: Target?
    /// The phase in force, with `offCourse`: the only sentence that names it.
    public var phase: PhaseKind?
    /// The weekly change the person's own targets aim for, where they have one.
    public var rateKg: Double?

    /// Nil without a trend or a weekly change, and in a phase with a rate that has no verdict yet.
    init?(_ analysis: MacroAnalysis, today: Day) {
        guard let latest = analysis.trend.latest, analysis.weeklyChange != nil else { return nil }
        let verdict = analysis.pace
        if let aim = analysis.ownAim {
            self = Self.own(aim: aim, verdict: verdict)
            return
        }
        guard let phase = analysis.phase else {
            self.init(kind: .swings)
            return
        }
        guard let aim = PhasePace.aim(trendKg: latest.trend, phase: phase, today: today) else {
            self.init(kind: verdict == .onPace ? .holding : .drifting)
            return
        }
        let kind: Kind
        switch verdict {
        case .onPace: kind = .onPace
        case .faster: kind = .faster
        case .slower: kind = .slower
        case .offCourse: kind = .offCourse
        case nil: return nil
        }
        self.init(kind: kind, target: Target(kg: aim.kg, day: aim.day), phase: kind == .offCourse ? phase.kind : nil)
    }

    private init(kind: Kind, target: Target? = nil, phase: PhaseKind? = nil, rateKg: Double? = nil) {
        self.kind = kind
        self.target = target
        self.phase = phase
        self.rateKg = rateKg
    }

    /// Under the person's own targets: what their calories aim for from maintenance (0 holds), and how the trend sits against it
    /// once maintenance rests on data.
    static func own(aim: Double, verdict: PhasePace.Verdict?) -> PaceSentence {
        if aim == 0 {
            guard let verdict else { return PaceSentence(kind: .ownHoldingSoFar) }
            return PaceSentence(kind: verdict == .onPace ? .ownHolding : .ownDrifting)
        }
        let kind: Kind =
            switch verdict {
            case .onPace: .ownOnPace
            case .faster: .ownFaster
            case .slower: .ownSlower
            case .offCourse: .ownOffCourse
            case nil: .ownSoFar
            }
        return PaceSentence(kind: kind, rateKg: aim)
    }
}

/// Progress's weight card: the trend's weight, how fast it moves and what that means, and the chart's points.
public struct WeightFacts: Hashable, Sendable {
    /// The trend's weight on its last day, not the scale's.
    public var latestKg: Double?
    public var weeklyKg: Double?
    /// Against the phase's rate, or what the person's own targets aim for, as Plan says it.
    public var verdict: PhasePace.Verdict?
    public var sentence: PaceSentence?
    /// The trend's days in the range, oldest first.
    public var points: [WeightTrend.Point]
    /// The day halfway from the first point to today, for the scale under the chart.
    public var middle: Day?
    /// Readings left out as likely misreads, over the whole trend and not only the range.
    public var misreads: Int

    /// Two days make a line; with fewer the card says how to get one.
    public var hasChart: Bool { points.count >= 2 }

    /// `range` is how many days back the chart goes.
    public init(_ analysis: MacroAnalysis, range: Int, today: Day) {
        let trend = analysis.trend
        let start = today.adding(days: -range)
        latestKg = trend.latest?.trend
        weeklyKg = analysis.weeklyChange
        verdict = analysis.pace
        sentence = PaceSentence(analysis, today: today)
        points = trend.points.filter { $0.day >= start }
        middle = points.first.map { $0.day.adding(days: $0.day.days(until: today) / 2) }
        misreads = trend.outliers.count
    }

    /// The chart's scale, close around the values as they're drawn, in the unit shown: the trend's slope is the story, not zero.
    public static func domain(_ values: [Double]) -> ClosedRange<Double> {
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        let pad = max(0.2, (high - low) * 0.08)
        return (low - pad)...(high + pad)
    }
}

/// Progress's calories: a bar a day against maintenance and the target.
public struct CalorieFacts: Hashable, Sendable {
    public struct Bar: Hashable, Sendable {
        public var day: Day
        /// What was eaten; nil on a day with nothing logged, which has no bar.
        public var kcal: Double?
        /// Logged in full, so the estimate learns from it. A fasted day is too, marked or inside a recorded fast, often with
        /// nothing logged and `kcal` nil, so the days logged in full are those that have both.
        public var full: Bool
    }

    /// The phase that began inside the chart.
    public struct Began: Hashable, Sendable {
        /// How the day is said: a weekday within the week, its date before that.
        public enum When: String, Sendable { case today, yesterday, weekday, date }

        public var kind: PhaseKind
        public var when: When
        public var day: Day
    }

    /// Oldest first, today last.
    public var bars: [Bar]
    public var maintenance: Double
    /// Nil on a day with no calorie target.
    public var target: Double?
    public var began: Began?

    /// The last `days`, today included.
    public init(_ analysis: MacroAnalysis, days: Int, today: Day) {
        let first = today.adding(days: -(days - 1))
        bars = (0..<days).map { offset in
            let day = first.adding(days: offset)
            return Bar(day: day, kcal: analysis.intakeByDay[day]?.kcal, full: analysis.usable[day] != nil)
        }
        maintenance = analysis.maintenance.kcal
        target = analysis.targets.kcal
        began = analysis.phase.flatMap { phase in
            guard phase.start >= first, phase.start <= today else { return nil }
            let when: Began.When =
                switch phase.start.days(until: today) {
                case 0: .today
                case 1: .yesterday
                case 2..<7: .weekday
                default: .date
                }
            return Began(kind: phase.kind, when: when, day: phase.start)
        }
    }
}
