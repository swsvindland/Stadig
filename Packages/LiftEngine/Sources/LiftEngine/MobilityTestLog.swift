import ExerciseLibrary
import Foundation
import SystemCore

/// The mobility tests taken in a session, as the session keeps them. Reads what it can: a test a later
/// version adds is left out on a device without it, rather than losing the session with it.
public struct MobilityTestResults: Codable, Hashable, Sendable {
    public var results: [MobilityResult]

    public init(_ results: [MobilityResult]) { self.results = results }

    /// Reads past a result that can't be read: a list only moves on when something decodes.
    private struct Anything: Decodable {
        init(from decoder: any Decoder) throws {}
    }

    public init(from decoder: any Decoder) throws {
        var list = try decoder.unkeyedContainer()
        results = []
        while !list.isAtEnd {
            if let result = try? list.decode(MobilityResult.self) { results.append(result) } else { _ = try list.decode(Anything.self) }
        }
    }

    public func encode(to encoder: any Encoder) throws { try results.encode(to: encoder) }
}

extension SessionRecord {
    /// The mobility tests taken in the session: one at most, none in sessions from before they had any.
    public var tests: [MobilityResult] { mobilityTests?.results ?? [] }
}

extension LiftState {
    /// Every mobility result in one history, the check-in's and the sessions' alike. A session's stay
    /// with it, so deleting the session takes its result too, and a damaged one is left out here and not
    /// there (`LiftReading.mobility` leaves out the check-in's).
    public var mobilityResults: [MobilityResult] {
        (mobility + sessions.flatMap(\.tests).filter(\.isReal)).sorted { $0.day < $1.day }
    }
}

extension MobilityTest {
    /// A result of this test as it reads: its rating's word, the seconds held or the centimetres reached.
    public func words(_ value: Double) -> String {
        switch measure {
        case .quality: ratings[clamp(Int(value), 0, ratings.count - 1)]
        case .seconds: "\(value.formatted(.number.precision(.fractionLength(0)))) s"
        case .centimetres: "\(value.formatted(.number.precision(.fractionLength(0...1)))) cm"
        }
    }
}

extension MobilityResult {
    /// A session's mobility test as done: "Clean", or "35 s · it hurt".
    public var words: String { test.words(value) + (painful ? " · it hurt" : "") }
}

extension LiveItem {
    /// The mobility test this is, nil for everything else in a session.
    public var mobilityTest: MobilityTest? { MobilityTest(exerciseID: exerciseID) }

    /// Makes this another test: the sample lifter's, to show a rated one or a hold whatever the day's is.
    mutating func take(_ test: MobilityTest) {
        let seconds = test.measure == .seconds ? MobilityTest.longestHold : nil
        exerciseID = test.exerciseID
        plan.exerciseID = test.exerciseID
        plan.seconds = seconds
        for i in sets.indices { sets[i].prescription.seconds = seconds }
    }
}

extension LiveSession {
    /// Logs the session's mobility test: the seconds held, or the place in its ratings, and whether it
    /// hurt. Undo takes it back as it does a set. Logged again, it's corrected. Anything else in the
    /// session has no result, and nothing happens.
    public mutating func logMobility(item index: Int, value: Double, painful: Bool, now: Date = Date()) {
        guard items.indices.contains(index), let test = items[index].mobilityTest,
            let set = items[index].sets.firstIndex(where: \.isOpen) ?? items[index].sets.indices.last
        else { return }
        let before = items[index]
        undo = LoggedSetUndo(
            itemID: before.id, setID: before.sets[set].id, item: before, rest: rest, message: message, lastAdjustment: lastAdjustment,
            mobilityDone: mobilityDone)
        let value = test.measure == .seconds ? clamp(value, 0, Double(MobilityTest.longestHold)) : value
        // One test a session, so its id comes from the session's: the phone and the Watch make the same result.
        items[index].mobility = MobilityResult(id: UUID(id, salt: 1 << 41), test: test, day: plan.day, value: value, painful: painful)
        items[index].skipped = false
        items[index].sets[set].skipped = false
        items[index].sets[set].logged = LoggedSet(
            exerciseID: items[index].exerciseID, date: now, kind: .working, loadKg: 0, reps: 1,
            seconds: test.measure == .seconds ? Int(value) : nil)
        let stopped = stopRunningCardio(besides: index, at: now)
        undo?.cardioStarts = stopped
        rest = nil
        message = nil
        updatedAt = now
    }

    /// Whether a saved test can be taken again (`retakeMobility`).
    public func canRetakeMobility(item index: Int) -> Bool {
        items.indices.contains(index) && !items[index].skipped && items[index].mobility != nil
    }

    /// Opens a saved test again (the wrong rating tapped, a hold stopped by accident) and brings it in
    /// front, its result gone. A test has no rest after it to hold Undo, and the next drill is up at
    /// once, so this is how one is put right from its own page.
    public mutating func retakeMobility(item index: Int, now: Date = Date()) {
        guard canRetakeMobility(item: index) else { return }
        items[index].mobility = nil
        for set in items[index].sets.indices { items[index].sets[set].logged = nil }
        doNext(item: index, now: now)
    }

    /// The tests as the session's record keeps them, on the day it was done: a plan can be from an
    /// earlier one (the Watch, with the phone left behind).
    func tests(on day: Day) -> MobilityTestResults? {
        let results = items.compactMap { item -> MobilityResult? in
            guard !item.skipped, var result = item.mobility else { return nil }
            result.day = day
            return result
        }
        return results.isEmpty ? nil : MobilityTestResults(results)
    }
}
