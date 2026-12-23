import Foundation
import Testing

@testable import SystemCore

/// The shorter ways to trust and to session bests give what working through everything does.
@Suite("Trust read once")
struct TrustReadingTests {
    static let day = Day(year: 2026, month: 1, day: 5)
    static let ratings: [SetRating] = [.orange, .green, .red]

    /// Sixty pieces of evidence of nought to three observations each, no two the same.
    static let pieces: [[CalibrationObservation]] = (0..<60).map { i in
        (0..<(i % 4)).map { j in
            CalibrationObservation(
                day: day.adding(days: i), exerciseID: "lift-\(i)-\(j)", rating: ratings[(i + j) % 3], error: Double((i * 7 + j) % 5) - 2,
                source: j == 0 ? .repOut : .laterSet, tier: i.isMultiple(of: 3) ? .failWithSetup : .safeToFail)
        }
    }

    @Test func readingBackwardsRecordsWhatRecordingInOrderDoes() {
        for count in [0, 1, 5, 30, 60] {
            let pieces = Self.pieces.prefix(count)
            var forwards = TrustState(prior: 0.5)
            for piece in pieces { forwards.record(piece) }
            var backwards = TrustState(prior: 0.5)
            backwards.record(newestFirst: pieces.reversed()) { $0 }
            #expect(backwards == forwards, "\(count) pieces")
        }
    }

    @Test func readingBackwardsStopsOnceNoMoreIsKept() {
        var asked = 0
        var trust = TrustState(prior: 0.5)
        trust.record(newestFirst: Self.pieces.reversed()) { piece in
            asked += 1
            return piece
        }
        #expect(asked < Self.pieces.count / 2 + 1)
    }

    @Test func aReadingIsTheTrustItWasTakenFrom() {
        var trust = TrustState(prior: 0.4)
        for piece in Self.pieces { trust.record(piece) }
        let reading = trust.reading
        #expect(reading.score == trust.score)
        #expect(reading.bias == trust.bias)
        for rating in Self.ratings { #expect(reading.reserve(for: rating) == trust.reserve(for: rating)) }
    }

    @Test func setsOutOfOrderGiveTheSameSessionBests() {
        let start = Date(timeIntervalSince1970: 1_767_600_000)
        // A session every other day, three sets each.
        let sets = (0..<90).map { (i: Int) -> LoggedSet in
            let (session, set) = i.quotientAndRemainder(dividingBy: 3)
            let date = start.addingTimeInterval(Double(session * 2 * 86_400 + set * 180))
            return LoggedSet(
                exerciseID: "press", date: date, kind: .working, loadKg: Double(60 + i % 7), reps: 6 + i % 5, rating: Self.ratings[set])
        }
        let trust = TrustState(prior: 0.6)
        let bests = StrengthEstimator.sessionBests(sets, basis: .external, trust: trust)
        let mixed = StrengthEstimator.sessionBests(sets.reversed(), basis: .external, trust: trust)
        #expect(bests.count == 30)
        #expect(bests.map(\.day) == mixed.map(\.day))
        #expect(bests.map(\.e1rm) == mixed.map(\.e1rm))
        #expect(StrengthEstimator.sessions(sets.reversed()) == StrengthEstimator.sessions(sets))
        // Each is the best of its session's sets, estimated one at a time.
        #expect(bests.first?.e1rm == sets.prefix(3).compactMap { StrengthEstimator.estimate($0, basis: .external, trust: trust) }.max())
    }
}
