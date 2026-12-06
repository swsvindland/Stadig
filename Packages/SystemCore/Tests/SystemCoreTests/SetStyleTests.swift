import Foundation
import Testing

@testable import SystemCore

@Suite("Rest-pause and drop sets in the records") struct SetStyleTests {
    private let traits = TestExercise.chestPress

    /// A set as an older build saved it: every required key, and neither `style` nor `parts`.
    private var oldLoggedSetJSON: String { Self.loggedSetJSON(style: nil, parts: nil) }

    private static func loggedSetJSON(style: String?, parts: String?) -> String {
        var json =
            #"{"id":"11111111-1111-1111-1111-111111111111","exerciseID":"cable-curl","date":0,"kind":"working","loadKg":20,"reps":10,"stoppedAtFormBreakdown":false"#
        if let style { json += #","style":\#(style)"# }
        if let parts { json += #","parts":\#(parts)"# }
        return json + "}"
    }

    @Test func aStraightSetEncodesAsBefore() throws {
        let json = try String(decoding: JSONEncoder().encode(LoggedSet(exerciseID: "cable-curl", loadKg: 20, reps: 10)), as: UTF8.self)
        #expect(!json.contains("\"style\"") && !json.contains("\"parts\""))
    }

    @Test func oldRecordsReadAsStraight() throws {
        let set = try JSONDecoder().decode(LoggedSet.self, from: Data(oldLoggedSetJSON.utf8))
        #expect(set.style == nil && set.parts == nil && set.volumeSets == 1)
        let planned = try JSONDecoder().decode(
            SetPrescription.self, from: Data(#"{"kind":"working","loadKg":40,"targetReps":10,"targetRIR":1,"stopAtFormBreakdown":false}"#.utf8))
        #expect(planned.style == nil && planned.volumeSets == 1)
    }

    @Test func anUnknownStyleReadsAsNone() throws {
        // A later build's third style: the set still reads, as its first set and its parts.
        let set = try JSONDecoder().decode(
            LoggedSet.self, from: Data(Self.loggedSetJSON(style: "\"cluster\"", parts: #"[{"loadKg":40,"reps":3}]"#).utf8))
        #expect(set.style == nil)
        #expect(set.parts == [SetPart(loadKg: 40, reps: 3)])
    }

    @Test func aStyledSetRoundTrips() throws {
        let set = LoggedSet(exerciseID: "x", loadKg: 45, reps: 12, style: .dropSet, parts: [SetPart(loadKg: 35, reps: 8)])
        let back = try JSONDecoder().decode(LoggedSet.self, from: JSONEncoder().encode(set))
        #expect(back == set)
        #expect(SetStyle.restPause.label == "Rest-pause" && SetStyle.dropSet.phrase == "a drop set")
    }

    @Test func styledSetsCountTwiceOnceLogged() {
        var set = LoggedSet(exerciseID: "lat-pulldown", loadKg: 60, reps: 12, style: .restPause, parts: [SetPart(loadKg: 60, reps: 4)])
        #expect(set.volumeSets == 2)
        set.kind = .warmup
        #expect(set.volumeSets == 0)
    }

    @Test func emptyPartsCountOnce() {
        // Missed on the first set, no bursts done: one set.
        let set = LoggedSet(exerciseID: "lat-pulldown", loadKg: 60, reps: 9, rating: .red, style: .restPause, parts: [])
        #expect(set.volumeSets == 1)
        #expect(set.liftedKg == 540)
    }

    @Test func plannedStyledSetsCountTwo() {
        #expect(SetPrescription(kind: .working, loadKg: 45, targetReps: 12, targetRIR: 0.5, style: .dropSet).volumeSets == 2)
        #expect(SetPrescription(kind: .warmup, loadKg: 20, targetReps: 5, targetRIR: 5).volumeSets == 0)
        #expect(SetPrescription(kind: .working, loadKg: 45, targetReps: 12, targetRIR: 0.5).volumeSets == 1)
    }

    @Test func liftedCountsEveryPart() {
        let set = LoggedSet(
            exerciseID: "seated-leg-curl", loadKg: 45, reps: 12, style: .dropSet,
            parts: [SetPart(loadKg: 35, reps: 8), SetPart(loadKg: 25, reps: 7)])
        #expect(set.liftedKg == 995)
    }

    @Test func partsCostOneMoreSetToFailure() {
        let first = LoggedSet(exerciseID: "x", loadKg: 45, reps: 12, rating: .orange)
        var styled = first
        styled.style = .dropSet
        styled.parts = [SetPart(loadKg: 35, reps: 8)]
        let toFailure = LoggedSet(exerciseID: "x", loadKg: 45, reps: 12, rating: .red)
        let expected = FatigueBudget.cost(of: first, exercise: traits).systemic + FatigueBudget.cost(of: toFailure, exercise: traits).systemic
        #expect(abs(FatigueBudget.cost(of: styled, exercise: traits).systemic - expected) < 1e-9)
    }
}
