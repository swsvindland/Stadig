import Foundation
import LiftEngine
import SystemCore

// Progress, Your shape and each score's own page as Kotlin receives them: `BridgeJSON` of these values, decoded into `:lift:shared`'s
// `ProgressContract.kt`, which mirrors them field for field. Internal, so jextract makes no Java for them; `progress-screen.json`,
// `shape-screen.json`, the `score-screen-*.json` files and the rest in `Android/bridge/Contract` hold the two sides to one shape
// (ContractTests says how to change it).
//
// The facts are LiftEngine's (`ProgressFacts`, `ScoreStandings`) and its analysis'. What the engine names or writes (a lift, a level, why
// something comes first) crosses as text; the sentences made of the facts are Kotlin's, as they are iOS's views'.

/// What a score has moved by, over one stretch of time.
struct ScoreChangeView: Codable, Equatable {
    /// Whole points, down below zero. 0 is steady: under a point either way.
    var points: Int
    /// thisMonth, thisYear, since (with `since`) or sinceCheckIn.
    var period: String
    /// The first day of the month it's measured since, "2026-08-01": said by the month's name.
    var since: String?
    /// Whether the month is said with its year, being a year back or more.
    var withYear: Bool
}

/// One of the six scores.
struct StatLineView: Codable, Equatable {
    /// `StatKind`'s raw value, "strength", and what it's called.
    var stat: String
    var label: String
    /// Nil with nothing to go on.
    var score: Int?
    /// The same along its ruler, 0 to 1.
    var fraction: Double?
    /// `Trajectory`'s raw value: "onPace", "notEnoughData" and the rest. Said only while there's a score and no `change`.
    var trend: String
    /// How far it has moved over the range asked for; nil with nothing to measure from yet.
    var change: ScoreChangeView?
    /// Whose it is, by `AppID`'s raw value: "liftTrack", "macroTrack" or both, in that order. Before any app has measured it, the one that
    /// would.
    var apps: [String]
}

/// Progress. Before onboarding there's the range and nothing else.
struct ProgressScreen: Codable, Equatable {
    /// What the changes are over, as it was asked for: "month" or "year".
    var range: String
    /// Nil with no block under way.
    var block: BlockWeekView?
    var strength: StrengthView?
    /// Endurance, Agility and Discipline.
    var others: [StatLineView]
    var ratings: RatingsView?
    /// How many there are in History.
    var sessions: Int
    var activities: Int
}

/// "Upper / lower · week 2 of 4", over the title.
struct BlockWeekView: Codable, Equatable {
    var split: String
    /// 1-based.
    var week: Int
    var weeks: Int
}

struct StrengthView: Codable, Equatable {
    /// Its score and `fraction` are the overall score's own. Without one, a sentence says when it comes.
    var line: StatLineView
    var level: String?
    /// Its place among the five a ruler marks, from 0; nil before the first, and with nothing scored.
    var reached: Int?
    /// Nil at the top level, and with nothing scored.
    var next: NextLevelView?
    /// Every lift, strongest first and what isn't scored after.
    var lifts: [LiftScoreView]
}

/// "3 points to Intermediate.", and what gets there fastest, when one thing stands out: a sentence of the engine's, or the weakest lift by
/// name. Never both.
struct NextLevelView: Codable, Equatable {
    var points: Int
    var level: String
    var reason: String?
    var weakest: String?
}

/// A lift's row. One that isn't scored has its name and nothing to open.
struct LiftScoreView: Codable, Equatable {
    /// `StrengthCategory`'s raw value, and what it's called.
    var category: String
    var label: String
    /// The exercise its score is from, whose page it opens.
    var exerciseID: String?
    var score: Int?
    /// The same along its ruler, 0 to 1, unrounded.
    var fraction: Double?
    var level: String?
    /// The estimated one-rep max, in the gym's unit.
    var estimate: LoadView?
    var weakest: Bool
}

/// How far the person's ratings can be believed.
struct RatingsView: Codable, Equatable {
    var label: String
    /// Which way they lean, once enough has shown it.
    var tendency: String?
    /// The rep-outs and pushes that have checked them.
    var checks: Int
}

/// Your shape: the six as one figure, and a row each.
struct ShapeScreen: Codable, Equatable {
    /// As Progress's.
    var range: String
    /// Whether Vitality waits for Stadig Macro to be set up.
    var waiting: Bool
    /// How many scores are known so far; nil when it's all of them, or none, and there's nothing to count.
    var known: Int?
    /// In the figure's order, clockwise from the top. Empty before onboarding.
    var rows: [ShapeRowView]
    /// The figure as it was, dashed behind; nil when nothing was kept before this month.
    var earlier: EarlierView?
}

struct ShapeRowView: Codable, Equatable {
    var line: StatLineView
    var caption: ShapeCaptionView
    /// What a tap opens: "strength", which is Progress itself, "score", its own page, or "body". Nil: it's no button.
    var opens: String?
    /// Whether it says where to get Stadig Macro, which measures it.
    var getMacro: Bool
}

/// The line under a score's name, on what moves it.
struct ShapeCaptionView: Codable, Equatable {
    /// `text`, for the first four: "limiter" (the lift or the area holding it back, by name), "lagging" (why, as a sentence),
    /// "nutritionJoins" and "label" (the score's own). `minutes`: "cardioMinutes" (a week). Neither: "measuredByMacro", "tapeWaist" and
    /// "notMeasured".
    var kind: String
    var text: String?
    var minutes: Int?
}

/// The scores that were kept when the look-back began, and when that was, said as a change's is.
struct EarlierView: Codable, Equatable {
    /// In the figure's order. A score that isn't in it has no corner on the dashed line.
    var scores: [EarlierScoreView]
    var period: String
    var since: String?
    var withYear: Bool
}

struct EarlierScoreView: Codable, Equatable {
    var stat: String
    var score: Int
}

/// One score's own page: the one asked for, and the others nil. All of them are before onboarding.
struct ScoreScreen: Codable, Equatable {
    /// "endurance", and what it's called in `label`.
    var stat: String
    var label: String
    var endurance: EnduranceView?
    var agility: AgilityView?
    var discipline: DisciplineView?
}

struct EnduranceView: Codable, Equatable {
    var score: Int?
    /// The same along its ruler, 0 to 1, unrounded.
    var fraction: Double?
    /// The newest Health Connect has: in ml/kg/min, and in beats a minute.
    var vo2Max: Double?
    var restingHeartRate: Int?
    /// In a week.
    var cardioMinutes: Int
    /// How the heart settles between sets: nil without the heart rate to tell.
    var recoveryImproving: Bool?
    /// The latest test of the engine.
    var benchmark: BenchmarkView?
    /// Nil when nothing lags.
    var advice: AdviceView?
}

struct BenchmarkView: Codable, Equatable {
    var label: String
    /// What `value` is: "time" (seconds), "metres" or "floors".
    var measure: String
    var value: Double
    /// Against the one before of the same kind, over zero when it's better; nil for a first.
    var changePercent: Int?
}

/// What to do about an engine that lags.
struct AdviceView: Codable, Equatable {
    /// "longerCardio", or "sessionsTooShort" for sessions with no cardio in them to make longer.
    var kind: String
    /// Why it lags.
    var reason: String
}

struct AgilityView: Codable, Equatable {
    /// The area that holds it back, by name.
    var limiter: String?
    /// The tests taken, in their fixed order. Empty: none yet.
    var tests: [AgilityTestView]
    /// How many days back a test's best counts.
    var withinDays: Int
    /// The tests that hurt or get worse, by name: for a physio.
    var seePhysio: [String]
}

struct AgilityTestView: Codable, Equatable {
    /// The test that was taken, which a newer one may have replaced since.
    var label: String
    /// The result, "35 s" or "Clean".
    var words: String
    var score: Int
    var fraction: Double
    /// Whether it's the one that holds Agility back.
    var limiter: Bool
}

struct DisciplineView: Codable, Equatable {
    /// How much of what was planned was done; nil when nothing was.
    var percent: Int?
    /// The same along its ruler, 0 to 1, unrounded.
    var fraction: Double?
    /// The zone to be in, in percent: the ruler's mark is where it starts.
    var zoneFrom: Int
    var zoneTo: Int
    var below: Bool
    /// "In the zone"; nil when nothing was planned.
    var band: String?
    var completed: Int
    var planned: Int
    var exemptDays: Int
    var note: String
}

// MARK: - Of the analysis

extension ScoreChangeView {
    init(_ change: ScoreChange) {
        let (period, since, withYear) = Self.said(change.period)
        self.init(points: change.whole, period: period, since: since, withYear: withYear)
    }

    /// A period as it crosses, a change's and the earlier shape's alike.
    static func said(_ period: ScoreChange.Period) -> (period: String, since: String?, withYear: Bool) {
        switch period {
        case .thisMonth: ("thisMonth", nil, false)
        case .thisYear: ("thisYear", nil, false)
        case .since(let month, let withYear): ("since", month.iso, withYear)
        case .sinceCheckIn: ("sinceCheckIn", nil, false)
        }
    }
}

extension StatLineView {
    init(_ line: StatLine, change: ScoreChange?) {
        self.init(
            stat: line.stat.rawValue, label: line.stat.label, score: line.score, fraction: line.score.map { Self.fraction(Double($0)) },
            trend: line.trend.rawValue, change: change.map(ScoreChangeView.init),
            apps: (line.apps.isEmpty ? [line.app] : line.apps).map(\.rawValue))
    }

    /// Where a score is along its ruler, which ends at 100: a lift can score more.
    static func fraction(_ score: Double) -> Double { min(1, max(0, score / 100)) }
}

extension ProgressScreen {
    init(_ state: LiftApp.ReadState, range: ProgressRange, today: Day) throws(LiftCoreError) {
        self.init(
            range: range.rawValue, block: nil, strength: nil, others: [], ratings: nil, sessions: state.sessions.count,
            activities: state.activities.count)
        guard let analysis = state.analysis, let standings = state.standings else { return }
        let changes = standings.changes(over: range)
        func line(_ stat: StatKind) -> StatLineView? {
            standings.lines.first { $0.stat == stat }.map { StatLineView($0, change: changes[stat]) }
        }
        block = ProgressFacts.blockWeek(analysis, today: today).map { BlockWeekView(split: $0.split, week: $0.week, weeks: $0.weeks) }
        if let line = line(.strength) { strength = try StrengthView(analysis, line: line, unit: state.gym.unit) }
        others = [.endurance, .agility, .discipline].compactMap(line)
        ratings = RatingsView(label: analysis.trust.label, tendency: analysis.trust.tendency, checks: analysis.trust.evidenceCount)
    }
}

extension StrengthView {
    init(_ analysis: LiftAnalysis, line: StatLineView, unit: WeightUnit) throws(LiftCoreError) {
        let overall = analysis.strength.overall
        var line = line
        // The card shows the overall score as it is, over 100 too, where a line of the shape stops there.
        line.score = overall.map { Int($0.rounded()) }
        line.fraction = overall.map(StatLineView.fraction)
        var lifts: [LiftScoreView] = []
        for category in ProgressFacts.liftOrder(analysis) {
            lifts.append(
                try LiftScoreView(
                    category, analysis.strength[category], weakest: analysis.strength.weakest?.category == category, unit: unit))
        }
        self.init(
            line: line, level: overall.map(StrengthStandards.level), reached: overall.flatMap(StrengthStandards.reached),
            next: ProgressFacts.nextLevel(analysis).map(NextLevelView.init), lifts: lifts)
    }
}

extension NextLevelView {
    fileprivate init(_ next: ProgressFacts.NextLevel) {
        self.init(points: next.step.points, level: next.step.level, reason: nil, weakest: nil)
        switch next.fastest {
        case .reason(let reason): self.reason = reason
        case .weakest(let lift): weakest = lift
        case nil: break
        }
    }
}

extension LiftScoreView {
    fileprivate init(_ category: StrengthCategory, _ score: CategoryScore?, weakest: Bool, unit: WeightUnit) throws(LiftCoreError) {
        self.init(
            category: category.rawValue, label: category.label, exerciseID: nil, score: nil, fraction: nil, level: nil, estimate: nil,
            weakest: weakest)
        guard let score else { return }
        exerciseID = score.exerciseID
        self.score = Int(score.score.rounded())
        fraction = StatLineView.fraction(score.score)
        level = score.level
        estimate = try LoadView(.external(unit.fromKilograms(score.oneRepMaxKg)), unit: unit)
    }
}

extension ShapeScreen {
    /// Clockwise from the top, as iOS's `ScoreShape.order` draws them.
    static let order: [StatKind] = [.strength, .endurance, .agility, .vitality, .discipline, .physique]

    init(_ state: LiftApp.ReadState, range: ProgressRange) {
        self.init(range: range.rawValue, waiting: false, known: nil, rows: [], earlier: nil)
        guard let analysis = state.analysis, let standings = state.standings else { return }
        let lines = standings.lines
        let macroSetUp = StatsBoard.isSetUp(state.shared.macroSummary, today: state.analysedOn, timeZone: state.analysedIn)
        let changes = standings.changes(over: range)
        waiting = ProgressFacts.waitsForMacro(lines, macroSetUp: macroSetUp)
        switch ProgressFacts.intro(lines, macroSetUp: macroSetUp) {
        case .whole: known = nil
        case .some(let count), .waiting(let count): known = count
        }
        rows = Self.order.compactMap { stat in
            lines.first { $0.stat == stat }.map { line in
                ShapeRowView(
                    line: StatLineView(line, change: changes[stat]),
                    caption: ShapeCaptionView(ProgressFacts.caption(stat, line: line, analysis: analysis, macroSetUp: macroSetUp)),
                    opens: Self.opens(stat), getMacro: stat == .vitality && waiting)
            }
        }
        earlier = standings.earlier.map(EarlierView.init)
    }

    /// Stadig Macro has Vitality's page, and here there's none to open.
    private static func opens(_ stat: StatKind) -> String? {
        switch stat {
        case .strength: "strength"
        case .physique: "body"
        case .endurance, .agility, .discipline: "score"
        case .vitality: nil
        }
    }
}

extension ShapeCaptionView {
    init(_ caption: ProgressFacts.ShapeCaption) {
        switch caption {
        case .limiter(let name): self.init(kind: "limiter", text: name, minutes: nil)
        case .lagging(let reason): self.init(kind: "lagging", text: reason, minutes: nil)
        case .cardioMinutes(let minutes): self.init(kind: "cardioMinutes", text: nil, minutes: minutes)
        case .measuredByMacro: self.init(kind: "measuredByMacro", text: nil, minutes: nil)
        case .nutritionJoins(let label): self.init(kind: "nutritionJoins", text: label, minutes: nil)
        case .tapeWaist: self.init(kind: "tapeWaist", text: nil, minutes: nil)
        case .notMeasured: self.init(kind: "notMeasured", text: nil, minutes: nil)
        case .label(let label): self.init(kind: "label", text: label, minutes: nil)
        }
    }
}

extension EarlierView {
    fileprivate init(_ earlier: EarlierShape) {
        let (period, since, withYear) = ScoreChangeView.said(earlier.period)
        self.init(
            scores: ShapeScreen.order.compactMap { stat in earlier.scores[stat].map { EarlierScoreView(stat: stat.rawValue, score: $0) } },
            period: period, since: since, withYear: withYear)
    }
}

extension ScoreScreen {
    /// The scores with a page of their own.
    enum Page: String {
        case endurance, agility, discipline

        fileprivate var kind: StatKind {
            switch self {
            case .endurance: .endurance
            case .agility: .agility
            case .discipline: .discipline
            }
        }
    }

    init(_ page: Page, _ state: LiftApp.ReadState) {
        self.init(stat: page.rawValue, label: page.kind.label, endurance: nil, agility: nil, discipline: nil)
        guard let analysis = state.analysis else { return }
        switch page {
        case .endurance:
            endurance = EnduranceView(
                analysis.endurance, advice: ProgressFacts.enduranceAdvice(analysis, minutesPerSession: state.profile?.schedule.minutesPerSession))
        case .agility: agility = AgilityView(analysis.agility)
        case .discipline: discipline = DisciplineView(analysis.discipline)
        }
    }

    /// A share as a whole percent, a half going to the even one, as iOS's `Format.percent` writes it. The product of a share and 100 can
    /// fall just short of the half it is (0.575), so what's past the ninth decimal is taken for noise first.
    static func percent(_ share: Double) -> Int { Int(((share * 1e9).rounded() / 1e7).rounded(.toNearestOrEven)) }
}

extension EnduranceView {
    fileprivate init(_ analysis: EnduranceAnalysis, advice: ProgressFacts.EnduranceAdvice?) {
        self.init(
            score: analysis.score.map { Int($0.rounded()) }, fraction: analysis.score.map(StatLineView.fraction), vo2Max: analysis.vo2Max,
            restingHeartRate: analysis.restingHeartRate.map { Int($0) }, cardioMinutes: Int(analysis.weeklyConditioningMinutes),
            recoveryImproving: analysis.heartRateRecoveryTrend.map { $0 > 0 },
            benchmark: analysis.latestBenchmark.map { BenchmarkView($0, change: analysis.benchmarkChange) }, advice: advice.map(AdviceView.init))
    }
}

extension BenchmarkView {
    init(_ result: BenchmarkResult, change: Double?) {
        let measure =
            switch result.benchmark.measure {
            case .timeSeconds: "time"
            case .distanceMeters: "metres"
            case .floors: "floors"
            }
        self.init(label: result.benchmark.label, measure: measure, value: result.value, changePercent: change.map(ScoreScreen.percent))
    }
}

extension AdviceView {
    fileprivate init(_ advice: ProgressFacts.EnduranceAdvice) {
        switch advice {
        case .longerCardio(let reason): self.init(kind: "longerCardio", reason: reason)
        case .sessionsTooShort(let reason): self.init(kind: "sessionsTooShort", reason: reason)
        }
    }
}

extension AgilityView {
    fileprivate init(_ analysis: AgilityAnalysis) {
        self.init(
            limiter: analysis.limiter?.label,
            // A retired test's result stands in until the test that replaced it is taken, under its own name.
            tests: MobilityTest.current.compactMap { test in
                analysis.counted[test].map { result in
                    AgilityTestView(
                        label: result.test.label, words: result.test.words(result.value), score: Int(result.score.rounded()),
                        fraction: StatLineView.fraction(result.score), limiter: analysis.limiterTest == test)
                }
            }, withinDays: Agility.bestWithinDays, seePhysio: analysis.seePhysio.map(\.label))
    }
}

extension DisciplineView {
    fileprivate init(_ score: DisciplineScore) {
        self.init(
            percent: score.rate.map(ScoreScreen.percent), fraction: score.rate, zoneFrom: ScoreScreen.percent(Discipline.band.lowerBound),
            zoneTo: ScoreScreen.percent(Discipline.band.upperBound), below: score.band == .below, band: score.band?.label,
            completed: score.completed, planned: score.planned, exemptDays: score.exemptDays, note: score.note)
    }
}
