import SystemCore

// What Progress decides before any words: the block's week over its title, how far Strength's next level
// is, the lifts' order, and what each score says of itself. Each platform words and draws them.

/// What Progress's changes are measured over, from the switch in its header: the month, as Today
/// and Body have them, or the year.
public enum ProgressRange: String, CaseIterable, Sendable {
    case month, year
}

/// The facts behind Progress and Your shape.
public enum ProgressFacts {
    /// "Upper / lower · week 2 of 4", over Progress's title.
    public struct BlockWeek: Hashable, Sendable {
        public var split: String
        /// Counted from 1 and kept within the block.
        public var week: Int
        public var weeks: Int
    }

    /// Nil with no block under way.
    public static func blockWeek(_ analysis: LiftAnalysis, today: Day) -> BlockWeek? {
        guard let mesocycle = analysis.mesocycle, let block = analysis.block else { return nil }
        return BlockWeek(split: mesocycle.split.label, week: PlanFacts.week(of: block, today: today), weeks: block.weeksTotal)
    }

    // MARK: Strength

    /// What gets Strength to its next level soonest.
    public enum Fastest: Hashable, Sendable {
        /// The first priority's own sentence.
        case reason(String)
        /// The weakest lift, by name, should no priority speak for it.
        case weakest(String)
    }

    /// The points to Strength's next level, and what gets there fastest, when one thing stands out.
    public struct NextLevel: Hashable, Sendable {
        public var step: LevelStep
        public var fastest: Fastest?
    }

    /// Nil at the top level, and with nothing scored yet.
    public static func nextLevel(_ analysis: LiftAnalysis) -> NextLevel? {
        guard let overall = analysis.strength.overall, let step = LevelStep(after: overall) else { return nil }
        return NextLevel(step: step, fastest: fastest(analysis.strength.priorities, weakest: analysis.strength.weakest))
    }

    static func fastest(_ priorities: [TrainingPriority], weakest: CategoryScore?) -> Fastest? {
        priorities.first.map { .reason($0.reason) } ?? weakest.map { .weakest($0.category.label) }
    }

    /// The lifts strongest first, so the weakest, flagged, ends the list; what isn't scored yet after.
    public static func liftOrder(_ analysis: LiftAnalysis) -> [StrengthCategory] {
        StrengthCategory.allCases.sorted { (analysis.strength[$0]?.score ?? -1) > (analysis.strength[$1]?.score ?? -1) }
    }

    // MARK: Your shape

    /// Whether the sixth score, Vitality, waits for Stadig Macro to be set up (`StatsBoard.isSetUp`).
    public static func waitsForMacro(_ lines: [StatLine], macroSetUp: Bool) -> Bool {
        lines.first { $0.stat == .vitality }?.score == nil && !macroSetUp
    }

    /// What Your shape says over its figure.
    public enum ShapeIntro: Hashable, Sendable {
        /// Every score is known, or none has been read yet: what the figure is.
        case whole
        /// Stadig Macro is set up too, and this many scores are known so far.
        case some(known: Int)
        /// It isn't, and this many are known without it.
        case waiting(known: Int)
    }

    public static func intro(_ lines: [StatLine], macroSetUp: Bool) -> ShapeIntro {
        // Counted as Stadig Macro counts them.
        guard case .both(let known) = ShapeFacts(lines, bothApps: true).summary else { return .whole }
        return waitsForMacro(lines, macroSetUp: macroSetUp) ? .waiting(known: known) : .some(known: known)
    }

    /// One line on what moves a score, from what the app knows.
    public enum ShapeCaption: Hashable, Sendable {
        /// The lift or the area that holds the score back, by name.
        case limiter(String)
        /// Why Endurance lags, as a sentence.
        case lagging(String)
        /// The cardio done in a week.
        case cardioMinutes(Int)
        case measuredByMacro
        /// The score's own label; its nutrition half joins with Stadig Macro.
        case nutritionJoins(String)
        case tapeWaist
        case notMeasured
        /// The score's own label.
        case label(String)
    }

    public static func caption(_ stat: StatKind, line: StatLine?, analysis: LiftAnalysis, macroSetUp: Bool) -> ShapeCaption {
        switch stat {
        case .strength:
            if let weakest = analysis.strength.weakest { return .limiter(weakest.category.label) }
        case .agility:
            if let limiter = analysis.agility.limiter { return .limiter(limiter.label) }
        case .endurance:
            if let reason = analysis.endurance.laggingReason { return .lagging(reason) }
            return .cardioMinutes(Int(analysis.endurance.weeklyConditioningMinutes))
        case .vitality:
            if line?.score == nil, !macroSetUp { return .measuredByMacro }
        case .discipline:
            if let line, line.score != nil, !macroSetUp { return .nutritionJoins(line.label) }
        case .physique:
            if line?.score == nil { return .tapeWaist }
        }
        guard let line, line.isKnown else { return .notMeasured }
        return .label(line.label)
    }

    // MARK: Endurance

    /// What to do about a lagging engine, with why it lags.
    public enum EnduranceAdvice: Hashable, Sendable {
        /// Cardio after lifting can run longer.
        case longerCardio(String)
        /// Sessions too short for cardio have no slice to raise (`SessionLength`).
        case sessionsTooShort(String)
    }

    /// Nil when nothing lags. `minutesPerSession` is the schedule's, nil without a profile.
    public static func enduranceAdvice(_ analysis: LiftAnalysis, minutesPerSession: Int?) -> EnduranceAdvice? {
        guard let reason = analysis.endurance.laggingReason else { return nil }
        let cardio = SessionLength.hasCardio(minutes: minutesPerSession ?? SessionLength.hour)
        return cardio ? .longerCardio(reason) : .sessionsTooShort(reason)
    }
}
