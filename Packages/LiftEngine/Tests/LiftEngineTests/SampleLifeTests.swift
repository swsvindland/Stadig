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
