import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// The cardio rules over weeks, on someone who gets a little fitter. They climb faster at a higher level and
/// last less long at it, and say how a piece went by how much of that it took.
private struct SimulatedClimber {
    static let stairs = ExerciseLibrary.byID["stairmaster-zone-2"]!
    /// A block's days: three with the hour's slice, one whose lifts leave it less.
    static let slices = [20, 14, 20, 20]
    static let window = 10...20

    struct Piece {
        var week: Int
        var target: CardioTarget
        var log: ConditioningLog
        /// What the whole target takes them.
        var needed: Double

        var done: CardioNumbers { log.numbers! }
        var missed: Bool { log.rating == .red }
    }

    /// 1 lasts 25 minutes at level 6. Two percent more of it each week.
    var endurance: Double
    var baseline: Double
    var logs: [ConditioningLog] = []
    var pieces: [Piece] = []

    init(endurance: Double, baseline: Double? = nil) {
        self.endurance = endurance
        // "A level you can hold", for the first day's twenty minutes.
        self.baseline = 1
        while Self.lasts(self.baseline + 1, endurance) >= 20 { self.baseline += 1 }
        if let baseline { self.baseline = baseline }
    }

    static func floorsAMinute(_ level: Double) -> Double { 0.8 * (level + 2) }
    static func lasts(_ level: Double, _ endurance: Double) -> Double { 25 * endurance * pow(8 / (level + 2), 2) }

    mutating func train(weeks: Int, easy: Set<Int>) {
        for week in 1...weeks {
            for slice in Self.slices { session(week: week, slice: slice, easy: easy.contains(week)) }
            endurance *= 1.02
        }
    }

    private mutating func session(week: Int, slice: Int, easy: Bool) {
        let plan = CardioProgression.plan(for: Self.stairs, slice: slice, window: Self.window, easy: easy, logs: logs, distance: .km)
        guard let target = plan.target else { return }
        let level = target.intensity ?? baseline
        let rate = Self.floorsAMinute(level)
        let lasts = Self.lasts(level, endurance)
        let needed = target.amount.map { $0 / rate } ?? Double(plan.minutes)
        let missed = needed > lasts
        let time = min(needed, lasts)
        let log = ConditioningLog(
            exerciseID: Self.stairs.id, minutes: Int(time.rounded()), zone: 2,
            numbers: CardioNumbers(intensity: level, amount: missed ? (rate * time).rounded(.down) : (rate * time).rounded()),
            rating: missed ? .red : needed < 0.6 * lasts ? .green : .orange, seconds: Int((time * 60).rounded()), asked: target.numbers,
            counts: target.counts)
        logs.append(log)
        pieces.append(Piece(week: week, target: target, log: log, needed: needed))
    }

    /// The pieces that move the target.
    var scored: [Piece] { pieces.filter(\.target.counts) }

    var longestRunOfMisses: Int {
        var run = 0
        var longest = 0
        for piece in scored {
            run = piece.missed ? run + 1 : 0
            longest = max(longest, run)
        }
        return longest
    }
}

@Suite("Simulated climber")
struct CardioSimulationTests {
    @Test("a lifter on the StairMaster for twelve weeks", arguments: [0.7, 1, 1.5])
    func twelveWeeks(endurance: Double) throws {
        var climber = SimulatedClimber(endurance: endurance)
        climber.train(weeks: 12, easy: [6, 12])
        let pieces = climber.pieces
        let scored = climber.scored

        let first = try #require(scored.first)
        let last = try #require(scored.last)
        #expect(first.target.kind == .baseline)
        #expect(last.done.intensity >= first.done.intensity + 2)

        // Nothing asked for takes longer than the session has for it, by how fast they really climb, within a step of ten floors.
        for piece in pieces where piece.target.amount != nil {
            let step = 10 / SimulatedClimber.floorsAMinute(piece.done.intensity)
            #expect(piece.needed <= 20 + step, "week \(piece.week): \(piece.done)")
        }

        // An easy week, and the short days, leave the target where it was.
        let before = climber.logs.prefix(5 * 4)
        let from = CardioProgression.target(
            for: SimulatedClimber.stairs, slice: 20, window: SimulatedClimber.window, easy: false, logs: Array(before), distance: .km)
        #expect(pieces.first { $0.week == 7 }?.target.numbers == from?.numbers)
        #expect(pieces.filter { [6, 12].contains($0.week) }.allSatisfy { $0.target.kind == .easy && !$0.missed })

        // A miss gets another go, and a second one comes down.
        for (index, piece) in scored.enumerated().dropLast() where piece.missed {
            let asked = try #require(piece.target.numbers)
            let next = try #require(scored[index + 1].target.numbers)
            if index > 0, scored[index - 1].missed, scored[index - 1].target.numbers == asked {
                #expect(next.intensity < asked.intensity || (next.intensity == asked.intensity && next.amount < asked.amount))
            } else {
                #expect(next == asked)
            }
        }
        #expect(climber.longestRunOfMisses <= 3)

        // More work, at a level at least as high.
        func met(_ weeks: ClosedRange<Int>) -> [SimulatedClimber.Piece] { scored.filter { weeks.contains($0.week) && !$0.missed } }
        func average(_ values: [Double]) -> Double { values.reduce(0, +) / Double(max(1, values.count)) }
        let early = met(1...4)
        let late = met(9...12)
        #expect(average(late.map(\.done.amount)) > average(early.map(\.done.amount)))
        #expect(average(late.map(\.done.intensity)) >= average(early.map(\.done.intensity)))
    }

    /// Someone who starts at a level they last five to nine minutes at is never left missing for weeks on the way down from it.
    @Test("a first level far too high", arguments: [11, 13, 16])
    func tooHardAStart(level: Double) throws {
        var climber = SimulatedClimber(endurance: 1, baseline: level)
        climber.train(weeks: 12, easy: [6, 12])
        #expect(climber.longestRunOfMisses <= 3)
        let last = try #require(climber.scored.last { !$0.missed })
        #expect(last.week >= 10 && last.done.intensity <= level)
        #expect(last.needed >= 8)
    }
}
