import ExerciseLibrary
import Foundation
import SystemCore
import SystemRecords
import Testing

@testable import LiftEngine

/// The sample lifter's three weeks (`SampleLifter.life`), which both apps' debug builds put into an empty store.
@Suite("The sample lifter's life")
struct SampleLifeTests {
    static let oslo = TimeZone(identifier: "Europe/Oslo")!
    static let today = Day(year: 2026, month: 12, day: 16)

    static func life(device: String = "iPhone", today: Day = today) -> SampleLifter.Life {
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

    /// The assessment is the one a person who set up twenty days ago has now, whichever weekday it is today: in its third week, and
    /// ending on the Sunday nearest four weeks on, so five weeks long when it began late in a week.
    @Test func itsAssessmentIsTheOneBegunTwentyDaysAgo() {
        let expected: [(began: Weekday, weeks: Int, end: Day, reason: String?)] = [
            (.tuesday, 4, Day(year: 2026, month: 12, day: 20), "December 20, a day early"),
            (.wednesday, 4, Day(year: 2026, month: 12, day: 20), "December 20, two days early"),
            (.thursday, 4, Day(year: 2026, month: 12, day: 20), "December 20, three days early"),
            (.friday, 5, Day(year: 2026, month: 12, day: 27), "December 27, three days late"),
            (.saturday, 5, Day(year: 2026, month: 12, day: 27), "December 27, two days late"),
            (.sunday, 5, Day(year: 2026, month: 12, day: 27), "December 27, a day late"),
            (.monday, 4, Day(year: 2026, month: 12, day: 27), nil),
        ]
        let monday = Day(year: 2026, month: 12, day: 14)
        for (offset, pinned) in expected.enumerated() {
            let today = monday.adding(days: offset)
            let block = Self.life(today: today).block.block
            #expect(block.start == today.adding(days: -20) && block.start.weekday == pinned.began, "\(today.weekday)")
            #expect(PlanFacts.week(of: block, today: today) == 3, "\(today.weekday)")
            #expect(block.weeksTotal == pinned.weeks, "\(today.weekday)")
            #expect(block.end == pinned.end && block.end.weekday == .sunday, "\(today.weekday)")
            #expect(
                block.deloadReason == pinned.reason.map { "This block ends on Sunday, \($0), so the next starts on a Monday." },
                "\(today.weekday)")
        }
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

    /// The scores behind the sample's changes, on one fixed day.
    @Test func itsScoresArriveAtTodays() {
        let start = Self.today.adding(days: -20)
        let now = Self.december(16, 12)
        func summary(_ app: AppID, _ scores: KeyValuePairs<StatKind, Double?>) -> AppSummary {
            AppSummary(
                app: app, updated: now, stats: scores.map { StatReading(stat: $0.key, score: $0.value, label: "", trend: .onPace, updated: now) })
        }
        // Stadig Macro's own readings, and a stat with no score yet, aren't in them.
        let lines = StatsBoard.lines(
            lift: summary(.liftTrack, [.strength: 61.34, .physique: 58.26, .endurance: 47.9, .agility: 52.5, .discipline: 88.1]),
            macro: summary(.macroTrack, [.vitality: 70, .discipline: 40]), today: Self.today, timeZone: Self.oslo)
        let days = SampleLifter.scores(arrivingAt: lines, since: start, today: Self.today, timeZone: Self.oslo)
        #expect(days.map(\.day) == (0..<20).map { start.adding(days: $0) })
        #expect(days.allSatisfy { $0.updatedAt == $0.day.at(hour: 21, minute: 0, timeZone: Self.oslo) && $0.scores.count == 5 })
        let expected: [StatKind: [Double]] = [
            .strength: [
                55.9, 56.1, 56.6, 57.1, 57.5, 57.6, 57.5, 57.7, 58.0, 58.6, 59.0, 59.2, 59.2, 59.2, 59.5, 60.1, 60.6, 60.8, 60.8, 60.8,
            ],
            .physique: Array(repeating: 57.1, count: 18) + [58.3, 58.3],
            .endurance: [
                46.2, 46.4, 46.8, 47.0, 47.0, 46.8, 46.6, 46.8, 47.1, 47.4, 47.5, 47.3, 47.1, 47.1, 47.4, 47.8, 47.9, 47.8, 47.6, 47.5,
            ],
            .agility: [
                52.1, 51.9, 51.9, 52.1, 52.4, 52.5, 52.3, 52.0, 52.0, 52.2, 52.5, 52.6, 52.5, 52.2, 52.1, 52.2, 52.5, 52.7, 52.7, 52.4,
            ],
            .discipline: [
                83.6, 84.0, 84.5, 84.7, 84.7, 84.6, 84.8, 85.3, 85.7, 86.0, 86.0, 86.0, 86.1, 86.5, 87.0, 87.3, 87.4, 87.3, 87.4, 87.7,
            ],
        ]
        for (stat, scores) in expected { #expect(days.map { $0.scores[stat] } == scores, "\(stat)") }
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
