import Foundation
import SystemCore
import Testing

@testable import ExerciseLibrary

@Suite("Cardio spec")
struct CardioSpecTests {
    let conditioning = ExerciseLibrary.bundled.filter { $0.kind == .conditioning }
    let eleven = [
        "stairmaster-zone-2", "stairmaster-intervals", "bike-zone-2", "bike-30-30-intervals", "rower-zone-2", "rower-500m-repeats",
        "treadmill-incline-walk", "treadmill-intervals", "outdoor-run", "brisk-walk", "jump-rope-intervals",
    ]

    @Test func everyConditioningEntryHasAProgression() throws {
        for entry in conditioning {
            let spec = try #require(entry.conditioning, "\(entry.id)")
            let progression = try #require(spec.progression, "\(entry.id) has no progression")
            for measure in [progression.intensity, progression.amount] {
                #expect(measure.step > 0, "\(entry.id) \(measure.unit)")
                #expect(measure.range.contains(measure.start), "\(entry.id) \(measure.unit) starts outside its range")
            }
            #expect((spec.style == .intervals) == (progression.amount.unit == .rounds), "\(entry.id)")
            #expect(![.floors, .metres, .distance, .rounds].contains(progression.intensity.unit), "\(entry.id)")
            #expect(![.level, .speed, .splitPace, .pace, .skips].contains(progression.amount.unit), "\(entry.id)")
        }
    }

    @Test func namesDropTheZoneAndIdsStay() {
        let byID = ExerciseLibrary.byID
        #expect(byID["stairmaster-zone-2"]?.name == "StairMaster")
        #expect(byID["bike-zone-2"]?.name == "Bike")
        #expect(byID["rower-zone-2"]?.name == "Rower")
        #expect(conditioning.allSatisfy { !$0.name.contains("Zone") })
        #expect(Set(conditioning.map(\.id)) == Set(eleven))
    }

    @Test func theOldNameStillFindsIt() {
        for (query, id) in [("StairMaster Zone 2", "stairmaster-zone-2"), ("Bike Zone 2", "bike-zone-2"), ("Rower Zone 2", "rower-zone-2")] {
            #expect(ExerciseSearch.search(ExerciseLibrary.bundled, query).first?.id == id, "\(query)")
        }
    }

    @Test func anEntryFromBeforeDecodes() throws {
        let spec = try JSONDecoder().decode(ConditioningSpec.self, from: Data(#"{"style":"steady","zones":[2,2]}"#.utf8))
        #expect(spec.progression == nil)
    }

    @Test func aProgressionRoundTrips() throws {
        let spec = try #require(ExerciseLibrary.byID["treadmill-incline-walk"]?.conditioning)
        let back = try JSONDecoder().decode(ConditioningSpec.self, from: JSONEncoder().encode(spec))
        #expect(back == spec)
        #expect(back.progression?.setting == .incline)
    }

    @Test func eachIntervalPieceHasItsMachinesSteadyTwin() throws {
        let catalog = ExerciseLibrary.bundled
        func twin(_ id: String, refusing: Set<String> = []) throws -> String? {
            let entry = try #require(ExerciseLibrary.byID[id])
            return Drills.steadyTwin(of: entry, in: catalog) { !refusing.contains($0.id) }?.id
        }
        #expect(try twin("stairmaster-intervals") == "stairmaster-zone-2")
        #expect(try twin("bike-30-30-intervals") == "bike-zone-2")
        #expect(try twin("rower-500m-repeats") == "rower-zone-2")
        #expect(try twin("treadmill-intervals") == "treadmill-incline-walk")
        #expect(try twin("jump-rope-intervals") == "brisk-walk")
        #expect(try twin("brisk-walk") == nil)
        #expect(try twin("jump-rope-intervals", refusing: ["brisk-walk"]) == "outdoor-run")
    }
}
