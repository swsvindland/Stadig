import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What a finished session's detail decides before any words.
@Suite("A session's detail")
struct SessionDetailFactsTests {
    @Test func warmUpsAndFastSetsAreNotNumbered() {
        let kinds: [SetKind] = [.warmup, .warmup, .findingWeight, .working, .fast, .fast, .repOut, .deload]
        let sets = kinds.map { LoggedSet(exerciseID: "barbell-bench-press", kind: $0, loadKg: 60, reps: 5) }
        #expect(
            sets.indices.map { SessionDetailFacts.badge($0, in: sets) }
                == [.warmup, .warmup, .number(1), .number(2), .fast, .fast, .number(3), .number(4)])
    }

    /// Every set is offered where there's something the summary doesn't have already.
    @Test func aSummaryOffersEverySetThereIs() {
        let start = Date(timeIntervalSince1970: 1_780_000_000)
        let nothing = SessionRecord(start: start, end: start.addingTimeInterval(1800), title: "Extra", updatedAt: start)
        var lifting = nothing
        lifting.exercises = [
            ExerciseLog(slotID: UUID(), exerciseID: "barbell-bench-press", sets: [LoggedSet(exerciseID: "barbell-bench-press", loadKg: 60, reps: 5)])
        ]
        var cardio = nothing
        cardio.conditioning = [ConditioningLog(exerciseID: "bike-zone-2", minutes: 20, zone: 2)]
        var sauna = nothing
        sauna.heat = [HeatLog(exerciseID: "sauna", date: start, minutes: 12, temperatureC: nil, rating: nil)]
        var test = nothing
        test.mobilityTests = MobilityTestResults([MobilityResult(test: .hip9090, day: Fixture.start, value: 3)])
        #expect([lifting, sauna, test].allSatisfy(SessionDetailFacts.offersEverySet))
        #expect(!SessionDetailFacts.offersEverySet(cardio))
    }

    @Test func feelingsOutsideTheScaleAreHeldToIt() {
        #expect([-3, 0, 1, 2, 3, 4, 5, 6, 99].map(SessionDetailFacts.energyIndex) == [0, 0, 0, 1, 2, 3, 4, 4, 4])
        #expect([-3, -1, 0, 1, 2, 3, 4, 99].map(SessionDetailFacts.sorenessIndex) == [0, 0, 0, 1, 2, 3, 3, 3])
    }
}
