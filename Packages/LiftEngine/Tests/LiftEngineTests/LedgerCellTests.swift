import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What a cell of the program desk says of its load.
@Suite("A cell of the ledger")
struct LedgerCellTests {
    func cell(_ loadKg: Double?, change: Double? = nil) -> ProgramLayout.LedgerCell {
        ProgramLayout.LedgerCell(
            week: .loading(1), state: .next, sets: 3, reps: "6", loadKg: loadKg, seconds: nil, ratings: [], changeKg: change)
    }

    @Test func aLoadsChangeIsInTheGymsUnit() throws {
        #expect(cell(82.5, change: 2.5).change(unit: .kg) == .by(2.5))
        #expect(cell(80, change: -2.5).change(unit: .kg) == .by(-2.5))
        guard case .by(let pounds) = try #require(cell(47.62719885, change: 2.26796185).change(unit: .lb)) else {
            Issue.record("five pounds are a change")
            return
        }
        #expect(abs(pounds - 5) < 1e-9)
        #expect(cell(80).change(unit: .kg) == nil, "nothing to compare it with")
    }

    /// A load worked out in pounds and kept in kilograms is a hair off another way round.
    @Test func aHairOfAKilogramIsTheSame() {
        for change in [0, 0.009, -0.009] { #expect(cell(80, change: change).change(unit: .lb) == .same) }
        for change in [0.01, -0.01] { #expect(cell(80, change: change).change(unit: .kg) == .by(change)) }
    }

    @Test func aShareIsOfALoadLikeTheEstimates() {
        #expect(cell(80).share(ofEstimateKg: 100, basis: .external) == 0.8)
        #expect(cell(nil).share(ofEstimateKg: 100, basis: .external) == nil)
        #expect(cell(80).share(ofEstimateKg: nil, basis: .external) == nil && cell(80).share(ofEstimateKg: 0, basis: .external) == nil)
        // The estimate counts the body, or both hands, and the load doesn't.
        for basis in [LoadBasis.bodyweightPlus, .assisted, .perHand, .none] { #expect(cell(20).share(ofEstimateKg: 100, basis: basis) == nil) }
    }
}
