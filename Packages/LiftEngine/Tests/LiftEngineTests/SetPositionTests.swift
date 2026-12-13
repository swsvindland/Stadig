import SystemCore
import Testing

@testable import LiftEngine

@Suite("Which set this is")
struct SetPositionTests {
    private func sets(_ kinds: [SetKind]) -> [LiveSet] {
        kinds.map { LiveSet(prescription: SetPrescription(kind: $0, loadKg: 60, targetReps: 5, targetRIR: 2)) }
    }

    @Test("Warm-ups count apart from the work")
    func warmUpsCountApart() {
        let all = sets([.warmup, .warmup, .working, .working, .working])
        #expect(SetPosition(0, in: all) == SetPosition(isWarmup: true, number: 1, count: 2))
        #expect(SetPosition(1, in: all) == SetPosition(isWarmup: true, number: 2, count: 2))
        #expect(SetPosition(2, in: all) == SetPosition(isWarmup: false, number: 1, count: 3))
        #expect(SetPosition(4, in: all) == SetPosition(isWarmup: false, number: 3, count: 3))
    }

    @Test("Every other kind counts as work")
    func everyOtherKindCountsAsWork() {
        let all = sets([.warmup, .findingWeight, .working])
        #expect(SetPosition(2, in: all) == SetPosition(isWarmup: false, number: 2, count: 2))
    }

    @Test("Without warm-ups every set is work")
    func noWarmUps() {
        let all = sets([.working, .working, .working])
        #expect(SetPosition(1, in: all) == SetPosition(isWarmup: false, number: 2, count: 3))
    }
}

extension SetPositionTests {
    @Test("A single set is one of one")
    func aSingleSetIsOneOfOne() {
        #expect(SetPosition(0, in: sets([.working])) == SetPosition(isWarmup: false, number: 1, count: 1))
        #expect(SetPosition(0, in: sets([.warmup])) == SetPosition(isWarmup: true, number: 1, count: 1))
    }

    @Test("A list of only warm-ups counts the warm-ups")
    func aWarmupOnlyListCountsWarmups() {
        let all = sets([.warmup, .warmup, .warmup])
        #expect((0..<3).map { SetPosition($0, in: all) } == (1...3).map { SetPosition(isWarmup: true, number: $0, count: 3) })
    }
}
