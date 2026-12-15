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

    /// On the Lock Screen, which splits a line at its last " · " and sets what's after it large: the words alone, and beside the
    /// camera a word or two of them.
    @Test func theLockScreensWordsAreTheTargetsInShort() {
        let none = ConditioningPlan(minutes: 15, zones: 2...2, style: .steady)
        let metres = (2500.0).formatted(.number.precision(.fractionLength(0)))
        for (plan, short, shortest) in [
            (plan("stairmaster-zone-2", .progress, intensity: 8, amount: 120, minutes: 15), "Level 8 until 120 floors", "Level 8"),
            (plan("stairmaster-zone-2", .held, intensity: 8, minutes: 14), "Level 8 for 14 min", "Level 8"),
            (plan("stairmaster-zone-2", .baseline, minutes: 12), "12 minutes at a level you can hold", "12 min"),
            (plan("rower-zone-2", .progress, intensity: 150, amount: 2500, minutes: 13), "2:30 /500 m until \(metres) m", "2:30 /500 m"),
            (
                plan("treadmill-incline-walk", .easy, intensity: 5, amount: 1200, setting: 10, minutes: 14),
                "\((5.0).formatted()) km/h until \((1.2).formatted()) km", "\((5.0).formatted()) km/h"
            ),
            (
                plan("stairmaster-intervals", .progress, intensity: 10, amount: 5, minutes: 10, intervals: true), "Level 10 for 5 rounds",
                "Level 10"
            ),
            (plan("stairmaster-intervals", .baseline, minutes: 8, intervals: true), "4 rounds at a level you can hold", "8 min"),
            (none, "15 min", "15 min"),
        ] {
            #expect(plan.shortSummary == short && plan.shortest == shortest)
        }
    }

    /// A set says which one it is and a mobility test that it's one; a cardio piece is one set, and it's the target that's read
    /// on the machine.
    @Test func theLockScreenSaysWhatHasNoSetsToCount() throws {
        let (live, index) = try CardioSwapTests().session()
        #expect(live.items[index].upNow == "Level 8 until 120 floors")
        for role in [SlotRole.main, .mobility] {
            #expect(try #require(live.items.first { $0.plan.role == role && $0.mobilityTest == nil }).upNow == nil)
        }
        var test = try #require(live.items.first { $0.plan.role == .mobility })
        test.exerciseID = MobilityTest.kneeToWall.exerciseID
        #expect(test.mobilityTest == .kneeToWall && test.upNow == "Mobility test")
        // Kept from before a piece had a plan, it's for its minutes.
        var old = live.items[index]
        old.plan.conditioning = nil
        #expect(old.upNow == "\(max(1, (old.plan.seconds ?? 600) / 60)) min")
        // A sauna is minutes at a temperature, with a dock of its own.
        let heat = PlannedItem(
            slotID: nil, block: .recovery, exerciseID: "sauna", role: .recovery,
            sets: [SetPrescription(kind: .working, loadKg: nil, targetReps: 1, targetRIR: 3)], repRange: RepRange(1, 1),
            rest: live.items[index].plan.rest, seconds: 600)
        #expect(LiveItem(plan: heat).upNow == nil)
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

    // MARK: From a later version

    /// `value` as a later version would send it: `key` says something this one has never heard of, wherever it said `old`.
    func later<T: Codable>(_ value: T, _ key: String, _ old: String) throws -> T {
        var found = false
        func changed(_ json: Any) -> Any {
            if let list = json as? [Any] { return list.map(changed) }
            guard let object = json as? [String: Any] else { return json }
            return Dictionary(
                uniqueKeysWithValues: object.map { name, value in
                    guard name == key, value as? String == old else { return (name, changed(value)) }
                    found = true
                    return (name, "a-later-versions")
                })
        }
        let json = changed(try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)))
        #expect(found, "\(key) \(old) is there to change")
        return try JSONDecoder().decode(T.self, from: JSONSerialization.data(withJSONObject: json))
    }

    /// A kind of target, or a number in a unit, that a later version adds: the piece has no target here, and the session opens
    /// with the rest of it as it was, from the file and from the other device.
    @Test func aTargetFromALaterVersionLeavesTheSession() throws {
        let (live, index) = try CardioSwapTests().session()
        let target = try #require(live.items[index].plan.conditioning?.target)
        var without = live
        without.items[index].plan.conditioning?.target = nil
        for item in without.plan.items.indices { without.plan.items[item].conditioning?.target = nil }
        for (key, old) in [
            ("kind", target.kind.rawValue), ("unit", target.spec.intensity.unit.rawValue), ("unit", target.spec.amount.unit.rawValue),
            ("distance", target.distance.rawValue),
        ] {
            #expect(try later(live, key, old) == without, "\(key)")
            let message = try later(MirrorMessage.session(live, context: nil, sentAt: DockSupport.start), key, old)
            guard case .session(let sent, _, _) = message else {
                Issue.record("not a session")
                return
            }
            #expect(sent == without)
        }
        #expect(without.items[index].plan.conditioning?.summary == "\(live.items[index].plan.conditioning?.minutes ?? 0) min · steady")
    }

    /// The same for how a piece went, wherever a log is kept or sent: the time and the numbers are still read.
    @Test func aRatingFromALaterVersionLeavesTheRest() throws {
        var (live, index) = try CardioSwapTests().session()
        let result = CardioResult(numbers: CardioNumbers(intensity: 8, amount: 120), setting: 2, rating: .orange, seconds: 900)
        let change = SessionChange(
            .logConditioning(item: live.items[index].id, minutes: 15, averageHeartRate: 140, zoneMinutes: [2: 15], result: result),
            session: live.id, sequence: 1, date: DockSupport.at(900))
        live.logConditioning(item: index, minutes: 15, averageHeartRate: 140, zoneMinutes: [2: 15], result: result, now: DockSupport.at(900))
        let record = live.record(feedback: nil, now: DockSupport.at(1000), timeZone: .gmt)

        var (unrated, unratedRecord, unratedResult) = (live, record, result)
        unrated.items[index].conditioning?.rating = nil
        unratedRecord.conditioning[0].rating = nil
        unratedResult.rating = nil
        #expect(try later(live, "rating", "orange") == unrated && live != unrated)
        #expect(try later(record, "rating", "orange") == unratedRecord)
        guard case .logConditioning(_, let minutes, _, _, let sent, _, _) = try later(change, "rating", "orange").kind else {
            Issue.record("not the piece")
            return
        }
        #expect(minutes == 15 && sent == unratedResult)
    }

    /// And numbers said another way, as ones in a unit this version hasn't would be.
    @Test func numbersFromALaterVersionLeaveTheRest() throws {
        let log = #"{"exerciseID":"stairmaster-zone-2","minutes":15,"zone":2,"numbers":{"steps":900},"asked":"more","rating":"green","seconds":900}"#
        let read = try JSONDecoder().decode(ConditioningLog.self, from: Data(log.utf8))
        #expect(read == ConditioningLog(exerciseID: "stairmaster-zone-2", minutes: 15, zone: 2, rating: .green, seconds: 900))
        let result = try JSONDecoder().decode(CardioResult.self, from: Data(#"{"numbers":{"steps":900},"rating":"green","seconds":900}"#.utf8))
        #expect(result == CardioResult(rating: .green, seconds: 900))
    }
}
