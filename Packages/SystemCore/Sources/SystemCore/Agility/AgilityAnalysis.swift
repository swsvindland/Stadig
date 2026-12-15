import Foundation

/// Where someone's mobility stands: what each test counts as today, the weak area, and the test a
/// session takes next.
public struct AgilityAnalysis: Hashable, Sendable {
    /// The result each current test counts as: its best in the last two weeks, else its latest. Keyed
    /// by the current test even where a retired one's result stands in for it.
    public var counted: [MobilityTest: MobilityResult]
    /// The weakest area, when one is under the standard: every session's mobility works on it.
    public var limiter: MobilityTarget?
    /// The weak area's test to take, a current one.
    public var limiterTest: MobilityTest?
    /// One test for each area, the one to take next first: the weak area's, then the others', the
    /// area measured longest ago ahead. An area that hurts isn't in it.
    public var testOrder: [MobilityTest]
    /// 0–100, the average of the tests taken.
    public var score: Double?
    /// Current tests that hurt last time or got worse three weeks running: see a physio, don't stretch harder.
    public var seePhysio: [MobilityTest]

    /// The one test a session's mobility block takes: the weak area's, or with nothing weak the area
    /// measured longest ago. Nil only when every area hurts.
    public var nextTest: MobilityTest? { testOrder.first }

    /// The counted results in the tests' fixed order, never the dictionary's, which changes from
    /// launch to launch.
    public var results: [MobilityResult] { MobilityTest.current.compactMap { counted[$0] } }
}

public enum Agility {
    /// How far back a test's best result still counts: improvement shows the day it happens, a bad
    /// day doesn't drag the score down, and a real loss shows within two weeks.
    public static let bestWithinDays = 14
    /// Under this an area is worth working on.
    static let weakBelow = 90.0

    public static func analyse(_ results: [MobilityResult], today: Day) -> AgilityAnalysis {
        let taken = Dictionary(grouping: results.sorted { $0.day < $1.day }, by: \.test)
        // Each current test's own results, oldest first; a retired test's stand in until there's one.
        var history: [MobilityTest: [MobilityResult]] = [:]
        for test in MobilityTest.current {
            history[test] = taken[test] ?? MobilityTest.allCases.first { $0.replacement == test }.flatMap { taken[$0] }
        }
        let counted = history.compactMapValues { counts($0, today: today) }
        let hurts = Set(history.filter { $0.value.last?.painful == true }.keys)

        // In the tests' fixed order, so a tie always goes to the first test and the plan doesn't
        // change on its own.
        let hurting = Set(hurts.map(\.target))
        let taking = MobilityTest.current.filter { !hurting.contains($0.target) }
        let weakest = taking.compactMap { test in counted[test].map { (test: test, score: $0.score) } }.min { $0.score < $1.score }
        let limiterTest = weakest.flatMap { $0.score < weakBelow ? $0.test : nil }
        let scores = MobilityTest.current.compactMap { counted[$0]?.score }
        return AgilityAnalysis(
            counted: counted, limiter: limiterTest?.target, limiterTest: limiterTest,
            testOrder: (limiterTest.map { [$0] } ?? []) + dueTests(of: taking, history: history).filter { $0.target != limiterTest?.target },
            score: scores.isEmpty ? nil : scores.reduce(0, +) / Double(scores.count),
            seePhysio: MobilityTest.current.filter { hurts.contains($0) || history[$0].map { gettingWorse($0, today: today) } == true })
    }

    /// The best of the last two weeks, the newest of equals; with nothing that recent, the latest.
    private static func counts(_ history: [MobilityResult], today: Day) -> MobilityResult? {
        let since = today.adding(days: -bestWithinDays)
        return history.filter { $0.day > since }.max { ($0.score, $0.day) < ($1.score, $1.day) } ?? history.last
    }

    /// The sessions go round the areas: the one measured longest ago, never measured before any, and
    /// in it the test taken longest ago. Ties keep the tests' order.
    private static func dueTests(of tests: [MobilityTest], history: [MobilityTest: [MobilityResult]]) -> [MobilityTest] {
        func last(_ test: MobilityTest) -> Int { history[test]?.last?.day.ordinal ?? .min }
        var areas: [(test: MobilityTest, measured: Int)] = []
        for test in tests where !areas.contains(where: { $0.test.target == test.target }) {
            let inArea = tests.filter { $0.target == test.target }
            areas.append((inArea.min { last($0) < last($1) } ?? test, inArea.map(last).max() ?? .min))
        }
        return areas.enumerated().sorted { ($0.element.measured, $0.offset) < ($1.element.measured, $1.offset) }.map(\.element.test)
    }

    /// Three weeks with a result, each week's best worse than the one before it. By the week, so
    /// ordinary day-to-day noise can't say it, and a week still running isn't judged before its Sunday.
    private static func gettingWorse(_ history: [MobilityResult], today: Day) -> Bool {
        let bests = Dictionary(grouping: history.filter { $0.day.endOfWeek <= today }, by: \.day.startOfWeek)
            .mapValues { $0.map(\.score).max() ?? 0 }
        let recent = bests.sorted { $0.key < $1.key }.suffix(3).map(\.value)
        return recent.count == 3 && recent[2] < recent[1] && recent[1] < recent[0]
    }
}
