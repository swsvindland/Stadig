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

    @Test func feelingsOutsideTheScaleAreHeldToIt() {
        #expect([-3, 0, 1, 2, 3, 4, 5, 6, 99].map(SessionDetailFacts.energyIndex) == [0, 0, 0, 1, 2, 3, 4, 4, 4])
        #expect([-3, -1, 0, 1, 2, 3, 4, 99].map(SessionDetailFacts.sorenessIndex) == [0, 0, 0, 1, 2, 3, 3, 3])
    }
}
