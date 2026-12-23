import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// The sample lifter's three weeks (`SampleLifter.life`), which both apps' debug builds put into an empty store.
@Suite("The sample lifter's life")
struct SampleLifeTests {
    static let oslo = TimeZone(identifier: "Europe/Oslo")!
    static let today = Day(year: 2026, month: 12, day: 16)

    static func life(device: String = "iPhone") -> SampleLifter.Life {
        SampleLifter.life(today: today, timeZone: oslo, device: device, catalog: Fixture.catalog, nutrition: nil, zones: nil)
    }

    static func december(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        Day(year: 2026, month: 12, day: day).at(hour: hour, minute: minute, timeZone: oslo)
    }

    /// Everything in a life as text: each id as the number it first appears as, and a list of names in order, since a set writes its own
    /// in any.
    private func text(_ life: SampleLifter.Life) throws -> String {
        var ids: [String: String] = [:]
        func named(_ text: String) -> String {
            guard UUID(uuidString: text) != nil else { return text }
            if let seen = ids[text] { return seen }
            let id = "id-\(ids.count)"
            ids[text] = id
            return id
        }
        func plain(_ value: Any) -> Any {
            switch value {
            case let object as [String: Any]:
                var out: [String: Any] = [:]
                for (key, inner) in object.sorted(by: { $0.key < $1.key }) { out[named(key)] = plain(inner) }
                return out
            case let names as [String]: return names.map(named).sorted()
            case let list as [Any]: return list.map(plain)
            case let text as String: return named(text)
            default: return value
            }
        }
        let parts: [any Encodable] = [
            life.profile, life.settings, life.gym, life.measurements, life.block, life.sessions, life.activities, life.mobility, life.benchmark,
            life.start,
        ]
        let values = try parts.map { plain(try JSONSerialization.jsonObject(with: JSONEncoder().encode($0), options: .fragmentsAllowed)) }
        return String(decoding: try JSONSerialization.data(withJSONObject: values, options: [.sortedKeys, .prettyPrinted]), as: UTF8.self)
    }

    @Test func theSampleIsTheSameTwice() throws {
        let life = try text(Self.life())
        #expect(try text(Self.life()) == life)
        #expect(life.count > 50_000, "the sessions are in it")
    }

    @Test func itTrainsEveryTrainingDay() throws {
        let life = Self.life(device: "Android")
        #expect(life.start == Day(year: 2026, month: 11, day: 26))
        let days = (0..<20).map { life.start.adding(days: $0) }
        let training = days.filter { life.profile.schedule.trainingDays.contains($0.weekday) }
        #expect(training.count == 12)
        #expect(life.sessions.map(\.start) == training.map { $0.at(hour: 17, minute: 30, timeZone: Self.oslo) })
        #expect(life.sessions.allSatisfy { $0.device == "Android" && $0.timeZoneID == "Europe/Oslo" && $0.mesocycleID == life.block.id })
        #expect(life.sessions.allSatisfy { !$0.workSets.isEmpty })
        #expect(
            life.activities.map(\.start) == [
                Day(year: 2026, month: 11, day: 26).at(hour: 19, minute: 0, timeZone: Self.oslo), Self.december(1, 19), Self.december(3, 19),
                Self.december(8, 19), Self.december(10, 19), Self.december(15, 19),
            ])
        #expect(life.block.block.kind == .assessment && life.block.block.start == life.start && life.block.block.end.weekday == .sunday)
        #expect(life.settings.gymID == life.gym.id && life.settings.assessmentStart == life.start)
    }

    /// What each session was, with the work sets among all it logged and each lift's heaviest work: a change to the generator, the
    /// planner or the sample lifter shows here.
    @Test func itsSessionsArePinned() {
        let sessions = Self.life().sessions.map { session in
            let tops = session.exercises.map { log in
                "\(log.exerciseID) \(log.sets.filter(\.kind.countsAsWork).map(\.loadKg).max() ?? -1)"
            }
            return "\(session.day.iso.dropFirst(5)) \(session.title): \(session.workSetCount) of \(session.sets.count) sets, "
                + tops.joined(separator: ", ")
        }
        let expected = [
            "11-26 Upper A: 9 of 16 sets, barbell-bench-press 67.5, barbell-row 60.0, barbell-overhead-press 40.0",
            "11-27 Lower A: 11 of 16 sets, barbell-back-squat 102.5, barbell-rdl 80.0, machine-hip-thrust 42.5, donkey-calf-raise 40.0",
            "11-30 Upper B: 9 of 11 sets, barbell-incline-bench-press 57.5, pull-up 0.0, cable-row 80.0",
            "12-01 Lower B: 9 of 13 sets, conventional-deadlift 120.0, db-reverse-lunge 24.0, lying-leg-curl 45.0",
            "12-03 Upper A: 9 of 17 sets, barbell-bench-press 70.0, barbell-row 62.5, barbell-overhead-press 42.5",
            "12-04 Lower A: 11 of 20 sets, barbell-back-squat 105.0, barbell-rdl 82.5, machine-hip-thrust 45.0, donkey-calf-raise 40.0",
            "12-07 Upper B: 9 of 13 sets, barbell-incline-bench-press 60.0, pull-up 3.75, cable-row 80.0",
            "12-08 Lower B: 9 of 16 sets, conventional-deadlift 125.0, db-reverse-lunge 24.0, lying-leg-curl 45.0",
            "12-10 Upper A: 9 of 17 sets, barbell-bench-press 72.5, barbell-row 62.5, barbell-overhead-press 42.5",
            "12-11 Lower A: 11 of 21 sets, barbell-back-squat 107.5, barbell-rdl 85.0, machine-hip-thrust 45.0, donkey-calf-raise 40.0",
            "12-14 Upper B: 9 of 13 sets, barbell-incline-bench-press 62.5, pull-up 3.75, cable-row 80.0",
            "12-15 Lower B: 9 of 16 sets, conventional-deadlift 127.5, db-reverse-lunge 24.0, lying-leg-curl 45.0",
        ]
        #expect(sessions.count == expected.count)
        for (session, pinned) in zip(sessions, expected) { #expect(session == pinned) }
    }

    /// A record saved over one with a later stamp is ignored, so a stamp after the moment of seeding would lose the next edit.
    @Test func nothingIsStampedLaterThanToday() {
        let life = Self.life()
        let stamps = [
            life.profile.createdAt, life.profile.updatedAt, life.gym.updatedAt, life.settings.updatedAt, life.block.createdAt,
            life.block.updatedAt,
        ]
        #expect(stamps == Array(repeating: Self.december(16), count: stamps.count))
        #expect(life.settings.onboardedAt == Self.december(16))
        #expect(life.sessions.allSatisfy { $0.updatedAt < Self.december(16) })
    }
}
