import Foundation
import SystemCore

/// The check-in while it's being taken: the mobility tests and a conditioning benchmark, and what Save keeps of them.
public struct CheckInDraft: Hashable, Sendable {
    /// The tests offered, in order (`MobilityTest.current`).
    public var tests: [MobilityTestDraft]
    /// The ids the tests' results are saved under, made when the sheet opens, so saving twice writes the same rows.
    public var ids: [MobilityTest: UUID]
    /// Changed with `choose(_:)`, which drops what was entered for the last one.
    public private(set) var benchmark: EnduranceBenchmark
    /// Metres or floors, for a benchmark measured in them.
    public var benchmarkValue: Double?
    /// Whether a timed benchmark is recorded: its time always reads something, so it's said. Switched with `record(_:)`.
    public private(set) var recordTime: Bool
    public var minutes: Int
    public var seconds: Int
    public var benchmarkID: UUID

    public static let minutesRange = 3...29
    public static let secondsRange = 0...59

    /// As the sheet opens: `benchmark` the one last used, its time at 8:00, and nothing entered.
    public init(benchmark: EnduranceBenchmark) {
        tests = MobilityTest.current.map(MobilityTestDraft.init)
        ids = Dictionary(uniqueKeysWithValues: MobilityTest.current.map { ($0, UUID()) })
        self.benchmark = benchmark
        benchmarkValue = nil
        recordTime = false
        minutes = 8
        seconds = 0
        benchmarkID = UUID()
    }

    /// Whether Save keeps the benchmark, and what "Record it" shows.
    public var hasBenchmark: Bool { benchmark.measure == .timeSeconds ? recordTime : benchmarkValue != nil }

    /// Something to save, and nothing that saving would lose: a hold still counting, or pain without a result.
    public var canSave: Bool { (hasBenchmark || tests.contains { $0.value != nil }) && tests.allSatisfy(\.isSettled) }

    /// Another benchmark. A value for one means nothing for another: 80 floors aren't 80 metres.
    public mutating func choose(_ benchmark: EnduranceBenchmark) {
        guard benchmark != self.benchmark else { return }
        self.benchmark = benchmark
        benchmarkValue = nil
        recordTime = false
    }

    /// "Record it", switched on or off. Off clears a typed value, so the switch shows what Save will do.
    public mutating func record(_ on: Bool) {
        recordTime = on
        if !on { benchmarkValue = nil }
    }

    /// What was managed in each test taken, each under its own id.
    public func results(day: Day) -> [MobilityResult] {
        tests.compactMap { draft in
            guard var result = draft.result(on: day) else { return nil }
            if let id = ids[draft.test] { result.id = id }
            return result
        }
    }

    public func benchmarkResult(day: Day) -> BenchmarkResult? {
        guard hasBenchmark else { return nil }
        let value = benchmark.measure == .timeSeconds ? Double(minutes * 60 + seconds) : (benchmarkValue ?? 0)
        return BenchmarkResult(id: benchmarkID, benchmark: benchmark, day: day, value: value)
    }

    /// The settings with this benchmark as the one to open on next time, when it's recorded and isn't already;
    /// nil when there's nothing to change.
    public func remembering(in settings: LiftSettings) -> LiftSettings? {
        guard hasBenchmark, benchmark != settings.benchmark else { return nil }
        var settings = settings
        settings.benchmark = benchmark
        return settings
    }
}
