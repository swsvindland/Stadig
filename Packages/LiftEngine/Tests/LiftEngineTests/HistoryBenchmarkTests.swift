import ExerciseLibrary
import Foundation
import SystemCore
import SystemRecords
import Testing

@testable import LiftEngine

/// Reports what Stadig Lift's work over a long history costs: what opening it and saving a session
/// wait for, and the export. Never fails on timing. Debug builds are several times slower than the
/// app ships, so read it with `-Xswiftc -O` (docs/testing.md). BENCHMARKS=1 turns it on.
@Suite("History latency", .enabled(if: ProcessInfo.processInfo.environment["BENCHMARKS"] != nil, "set BENCHMARKS=1"), .serialized)
struct HistoryBenchmarkTests {
    /// Median and slowest of `runs` calls, in milliseconds.
    private static func report(_ name: String, runs: Int = 20, _ work: () throws -> Void) rethrows -> String {
        let clock = ContinuousClock()
        var times: [Double] = []
        for _ in 0..<runs { times.append(try clock.measure(work) / .milliseconds(1)) }
        times.sort()
        return String(format: "  %@: median %.2f ms, max %.2f ms", name, times[times.count / 2], times.last ?? 0)
    }

    @Test("analysis, history, reading and export", arguments: [1, 3, 5])
    func latency(years: Int) throws {
        let state = LongTraining(years: years).state
        let analysis = Analyst.analyse(state)
        let payloads = try state.sessions.map { try SystemJSON.encoder().encode($0) }
        var lines = ["Lift over \(years) years: \(state.sessions.count) sessions, \(state.sessions.map(\.sets.count).reduce(0, +)) sets"]
        lines.append(Self.report("analyse") { _ = Analyst.analyse(state) })
        lines.append(Self.report("summary") { _ = Analyst.summary(state, analysis) })
        lines.append(
            Self.report("history rows") {
                _ = HistoryRow.rows(sessions: state.sessions, activities: state.activities, catalog: state.catalog, trust: analysis.trust)
            })
        lines.append(
            try Self.report("read sessions") {
                let decoder = SystemJSON.decoder()
                for payload in payloads { _ = try decoder.decode(SessionRecord.self, from: payload) }
            })
        lines.append(Self.report("export") { _ = Export.tables(state) })
        lines.append(
            Self.report("search as it's typed") {
                for text in ["i", "in", "inc", "incl", "incline"] { _ = ExerciseSearch.search(state.catalog.all, text) }
            })
        print(lines.joined(separator: "\n"))
        // Only a check that the history reads as a real one: every number here is reported.
        #expect(state.sessions.count >= years * 150)
    }
}

/// What the analysis works out once and shares, over a year of training.
@Suite("Session bests kept")
struct SessionBestsTests {
    static let state = LongTraining(years: 1).state
    let state = Self.state

    @Test func theAnalysisKeepsEveryLiftsBests() {
        let analysis = Analyst.analyse(state)
        #expect(analysis.history.count > 10)
        #expect(analysis.bests.count == analysis.history.count)
        for (id, sets) in analysis.history {
            let fresh = StrengthEstimator.sessionBests(sets, basis: state.catalog.resolve(id).loadBasis, trust: analysis.trust)
            #expect(analysis.bests[id]?.map(\.day) == fresh.map(\.day), "\(id)")
            #expect(analysis.bests[id]?.map(\.e1rm) == fresh.map(\.e1rm), "\(id)")
        }
    }

    /// The trust the analysis reads backwards is the one every session in turn builds up.
    @Test func trustIsWhatEverySessionInTurnGives() {
        var trust = TrustState(experience: state.profile.experience)
        for session in state.sessions.sorted(by: { $0.start < $1.start }) {
            for log in session.exercises {
                for group in log.sets.groupedByExercise() {
                    trust.record(Calibration.observations(sets: group.sets, exercise: state.catalog.resolve(group.exerciseID)))
                }
            }
        }
        #expect(trust.evidenceCount > 0)
        #expect(Analyst.analyse(state).trust == trust)
    }
}
