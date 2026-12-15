import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

@Suite("Cardio records")
struct CardioRecordTests {
    func spec(_ id: String) -> CardioSpec { ExerciseLibrary.byID[id]!.conditioning!.progression! }

    func plan(
        _ id: String, _ kind: CardioTarget.Kind, intensity: Double? = nil, amount: Double? = nil, setting: Double? = nil, minutes: Int,
        intervals: Bool = false, distance: DistanceUnit = .km
    ) -> ConditioningPlan {
        let target = CardioTarget(
            kind: kind, spec: spec(id), distance: distance, intensity: intensity, amount: amount, setting: setting, slice: minutes, window: 8...12)
        return ConditioningPlan(
            minutes: minutes, zones: 2...2, style: intervals ? .intervals : .steady, workSeconds: intervals ? 60 : nil,
            restSeconds: intervals ? 60 : nil, target: target)
    }

    @Test func theSentences() {
        let none = ConditioningPlan(minutes: 20, zones: 2...2, style: .steady)
        #expect(none.summary == "20 min · steady")
        #expect(
            ConditioningPlan(minutes: 20, zones: 2...4, style: .intervals, workSeconds: 60, restSeconds: 60).summary == "20 min · 60s on / 60s off")
        #expect(plan("stairmaster-zone-2", .baseline, minutes: 12).summary == "12 minutes at a level you can hold")
        #expect(plan("rower-zone-2", .baseline, minutes: 12).summary == "12 minutes at a pace you can hold")
        #expect(plan("treadmill-incline-walk", .baseline, minutes: 12).summary == "12 minutes at a speed you can hold")
        #expect(plan("jump-rope-intervals", .baseline, minutes: 10).summary == "10 minutes at a pace you can hold")
        #expect(
            plan("stairmaster-intervals", .baseline, minutes: 8, intervals: true).summary
                == "4 rounds at a level you can hold · 60s on / 60s off · about 8 min")
        #expect(
            plan("stairmaster-zone-2", .progress, intensity: 8, amount: 120, minutes: 15).summary == "Level 8 until 120 floors · about 15 min")
        #expect(
            plan("rower-zone-2", .progress, intensity: 150, amount: 2500, minutes: 13).summary
                == "2:30 /500 m until \((2500.0).formatted(.number.precision(.fractionLength(0)))) m · about 13 min")
        #expect(
            plan("treadmill-incline-walk", .easy, intensity: 5, amount: 1200, setting: 10, minutes: 14).summary
                == "\((5.0).formatted()) km/h until \((1.2).formatted()) km · 10% incline · about 14 min")
        #expect(
            plan("stairmaster-intervals", .progress, intensity: 10, amount: 5, minutes: 10, intervals: true).summary
                == "Level 10 for 5 rounds · 60s on / 60s off · about 10 min")
        #expect(
            plan("stairmaster-intervals", .held, intensity: 10, amount: 5, minutes: 10, intervals: true).summary
                == "Level 10 for 5 rounds · 60s on / 60s off · about 10 min")
        #expect(plan("stairmaster-zone-2", .held, intensity: 8, minutes: 14).summary == "Level 8 for 14 min")
        #expect(
            plan("treadmill-incline-walk", .held, intensity: 5, setting: 10, minutes: 14).summary
                == "\((5.0).formatted()) km/h for 14 min · 10% incline")
        var asked = plan("stairmaster-intervals", .baseline, minutes: 8, intervals: true)
        asked.target?.amount = 6
        #expect(asked.summary == "6 rounds at a level you can hold · 60s on / 60s off · about 8 min")
    }

    @Test func whatWasDone() {
        let stairs = spec("stairmaster-zone-2")
        var log = ConditioningLog(exerciseID: "stairmaster-zone-2", minutes: 15, zone: 2)
        #expect(log.summary(stairs, distance: .km) == "15 min")
        log.numbers = CardioNumbers(intensity: 8, amount: 120)
        #expect(log.summary(stairs, distance: .km) == "Level 8 · 120 floors · 15 min")
        #expect(log.summary(nil, distance: .km) == "15 min")
    }

    @Test func ratingsReadInPlainWords() {
        #expect(SetRating.allCases.map(CardioText.rating) == ["Easy", "Just right", "Didn't finish"])
    }

    @Test func aLogFromBeforeDecodes() throws {
        let json = #"{"exerciseID":"stairmaster-zone-2","minutes":20,"zoneMinutes":{},"zone":2}"#
        let log = try JSONDecoder().decode(ConditioningLog.self, from: Data(json.utf8))
        #expect(log.numbers == nil && log.setting == nil && log.rating == nil && log.seconds == nil && log.asked == nil && log.counts == nil)
        let keys = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(log)) as? [String: Any]).keys
        #expect(Set(keys) == ["exerciseID", "minutes", "zoneMinutes", "zone"], "nothing is added for a field with no value")
    }

    @Test func aPlanFromBeforeDecodes() throws {
        let json = #"{"minutes":20,"zones":[2,2],"style":"steady"}"#
        let plan = try JSONDecoder().decode(ConditioningPlan.self, from: Data(json.utf8))
        #expect(plan.target == nil && plan.summary == "20 min · steady")
        let keys = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(plan)) as? [String: Any]).keys
        #expect(!keys.contains("target"))
    }

    @Test func aFullLogRoundTrips() throws {
        let log = ConditioningLog(
            exerciseID: "stairmaster-zone-2", minutes: 15, zoneMinutes: [2: 15], zone: 2, numbers: CardioNumbers(intensity: 8, amount: 120),
            setting: 10, rating: .orange, seconds: 905, asked: CardioNumbers(intensity: 8, amount: 130), counts: true)
        #expect(try JSONDecoder().decode(ConditioningLog.self, from: JSONEncoder().encode(log)) == log)
        let withTarget = plan("treadmill-incline-walk", .progress, intensity: 5, amount: 1200, setting: 10, minutes: 14)
        #expect(try JSONDecoder().decode(ConditioningPlan.self, from: JSONEncoder().encode(withTarget)) == withTarget)
    }
}
