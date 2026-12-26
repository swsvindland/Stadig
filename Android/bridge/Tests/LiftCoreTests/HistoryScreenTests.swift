import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// History and a session's detail through the bridge, asked as Kotlin asks. The months, the badges and the words are LiftEngine's, with
    /// tests of their own: these are which records they're asked about, and what crosses. At noon on Wednesday 2026-12-16 in Oslo.
    @Suite("History and a session's detail")
    struct HistoryScreenTests: SheetSuite {
        typealias Exercises = LiftCoreSuites.ExerciseScreenTests

        static func history(_ app: LiftApp, _ limit: Int32 = 60, zone: String = Today.oslo) throws -> HistoryScreen {
            try decoded(app.historyJSON(limit: limit, nowMillis: now, zoneID: zone))
        }

        static func detail(_ app: LiftApp, _ id: UUID, zone: String = Today.oslo) throws -> SessionDetailScreen {
            try decoded(app.sessionDetailJSON(sessionID: id.uuidString, nowMillis: now, zoneID: zone))
        }

        /// An hour's climbing from 17:30.
        static func climb(_ day: Day, _ source: ActivitySource = .manual) throws -> ActivityRecord {
            let start = day.at(hour: 17, minute: 30, timeZone: try #require(TimeZone(identifier: Today.oslo)))
            return ActivityRecord(log: ActivityLog(type: .climbing, start: start, minutes: 60, intensity: 7, source: source), updatedAt: start)
        }

        static func set(
            _ kind: SetKind, _ kg: Double = 100, _ reps: Int = 5, _ rating: SetRating? = nil, style: SetStyle? = nil, parts: [SetPart]? = nil
        ) throws -> LoggedSet {
            LoggedSet(
                exerciseID: "barbell-bench-press", date: date(try Today.decemberAt(15, 18)), kind: kind, loadKg: kg, reps: reps, rating: rating,
                style: style, parts: parts)
        }

        /// A session yesterday evening with these sets of the bench press.
        static func benched(_ sets: [LoggedSet]) throws -> SessionRecord {
            let start = date(try Today.decemberAt(15, 18))
            return SessionRecord(
                start: start, end: start.addingTimeInterval(3000), title: "Upper A",
                exercises: [ExerciseLog(slotID: UUID(), exerciseID: "barbell-bench-press", sets: sets)], device: "Android",
                timeZoneID: Today.oslo)
        }

        /// The bench press in `session`, as its page has it.
        static func sets(_ session: SessionRecord) throws -> [DetailSetView] {
            let app = try Today.setUp { try $0.save([session]) }
            let screen = try detail(app, session.id)
            #expect(screen.found && screen.exercises.map(\.name) == ["Barbell Bench Press"])
            return try #require(screen.exercises.first).sets
        }

        // MARK: History

        @Test func rowsComeNewestFirstByMonth() throws {
            let session = try Exercises.session("barbell-bench-press", 9, 100)
            let climbs = try [Day(year: 2026, month: 11, day: 28), Today.december(2), Today.december(12)].map { try Self.climb($0) }
            let app = try Today.setUp { app in
                try app.save([session])
                try app.save(climbs)
            }
            let revision = app.revision
            let screen = try Self.history(app)
            #expect(screen.sessions == 1 && screen.activities == 3 && !screen.more)
            #expect(screen.months.map(\.month) == ["2026-12-01", "2026-11-01"] && screen.months.map(\.count) == [3, 1])
            #expect(screen.months.map { $0.rows.map(\.day) } == [["2026-12-12", "2026-12-09", "2026-12-02"], ["2026-11-28"]])
            let rows = try #require(screen.months.first).rows
            #expect(
                rows[0]
                    == HistoryRowView(
                        id: climbs[2].id.uuidString, kind: "activity", day: "2026-12-12", startMillis: try Today.decemberAt(12, 17, 30),
                        title: "Climbing", minutes: 60, sets: nil, device: nil, effort: 7, source: nil, activity: "climbing"))
            #expect(
                rows[1]
                    == HistoryRowView(
                        id: session.id.uuidString, kind: "session", day: "2026-12-09", startMillis: try Today.decemberAt(9, 18), title: "Extra",
                        minutes: 10, sets: 1, device: "iPhone", effort: nil, source: nil, activity: nil))
            #expect(app.revision == revision, "asking changes nothing")
        }

        @Test func aMonthSaysAllItHoldsWhenSomeAreSent() throws {
            let app = try Today.setUp { app in
                try app.save(try (1...5).map { try Self.climb(Today.december($0)) })
                try app.save(try (1...3).map { try Self.climb(Day(year: 2026, month: 11, day: $0)) })
            }
            for (limit, rows, more) in [(4, [4], true), (5, [5], true), (6, [5, 1], true), (8, [5, 3], false), (60, [5, 3], false)] {
                let screen = try Self.history(app, Int32(limit))
                #expect(screen.months.map(\.rows.count) == rows && screen.more == more, "\(limit)")
                #expect(screen.months.map(\.count) == Array([5, 3].prefix(rows.count)), "\(limit)")
                #expect(screen.activities == 8)
            }
        }

        @Test func sixtyThenMore() throws {
            let first = Day(year: 2026, month: 6, day: 1)
            let app = try Today.setUp { app in try app.save(try (0..<130).map { try Self.climb(first.adding(days: $0)) }) }
            let ids = { (screen: HistoryScreen) in screen.months.flatMap(\.rows).map(\.id) }
            let sixty = try Self.history(app, 60)
            let all = try Self.history(app, 130)
            #expect(ids(sixty).count == 60 && sixty.more)
            #expect(ids(all).count == 130 && !all.more)
            #expect(Array(ids(all).prefix(60)) == ids(sixty), "the same list, further down")
            #expect(try Self.history(app, 5000) == all)
            try Self.expectInvalid(app, [("none", { _ = try Self.history(app, 0) }), ("too many", { _ = try Self.history(app, 5001) })])
        }

        @Test func anEmptyHistoryIsEmpty() throws {
            #expect(try Self.history(try Today.setUp()) == HistoryScreen(sessions: 0, activities: 0, months: [], more: false))
            #expect(try Self.history(try LiftApp(path: "", inMemory: true)).months.isEmpty, "before onboarding too")
        }

        @Test func anotherDevicesSessionSaysWhich() throws {
            var (own, watch) = (try Exercises.session("barbell-bench-press", 9, 100), try Exercises.session("barbell-bench-press", 10, 100))
            own.device = LiftApp.deviceName
            watch.device = "Apple Watch"
            let app = try Today.setUp { app in
                try app.save([own, watch])
                try app.save([try Self.climb(Today.december(11), .health(UUID(), sourceName: "Rock Log"))])
            }
            let rows = try #require(try Self.history(app).months.first).rows
            #expect(rows.map(\.device) == [nil, "Apple Watch", nil] && rows.map(\.source) == ["Rock Log", nil, nil])
            #expect(try Self.detail(app, own.id).device == nil)
            #expect(try Self.detail(app, watch.id).device == "Apple Watch")
        }

        /// Half past midnight on 1 December in Oslo is still November in New York, for the row, the month and the page.
        @Test func aLateSessionIsOnThePhonesDay() throws {
            let session = try Exercises.session("barbell-bench-press", 1, hour: 0, minute: 30, 100)
            let app = try Today.setUp { try $0.save([session]) }
            for (zone, day, month) in [(Today.oslo, "2026-12-01", "2026-12-01"), ("America/New_York", "2026-11-30", "2026-11-01")] {
                let screen = try Self.history(app, zone: zone)
                #expect(screen.months.map(\.month) == [month] && screen.months.first?.rows.map(\.day) == [day], "\(zone)")
                #expect(try Self.detail(app, session.id, zone: zone).day == day, "\(zone)")
            }
        }

        @Test func aListIsOneToFiveThousandRows() throws {
            let app = try LiftApp(path: "", inMemory: true)
            for limit: Int32 in [-1, 0, 5001] {
                #expect(throws: LiftCoreError.invalidRequest("That many rows isn't a list")) { try Self.history(app, limit) }
            }
        }

        // MARK: A session's detail

        @Test func aSessionsSetsAreBadgedAsIOSBadgesThem() throws {
            let sets = try Self.sets(
                try Self.benched([
                    try Self.set(.warmup, 60, 5), try Self.set(.working, 100, 5, .green), try Self.set(.working, 100, 5, .orange),
                    try Self.set(.fast, 60, 3), try Self.set(.repOut, 90, 12), try Self.set(.working, 100, 3, .red),
                ]))
            #expect(sets.map(\.badge) == ["warmup", "number", "number", "fast", "number", "number"])
            #expect(sets.map(\.number) == [nil, 1, 2, nil, 3, 4])
            #expect(sets.map(\.quiet) == [true, false, false, true, false, false])
            #expect(sets.map(\.rating) == [nil, "green", "orange", nil, nil, "red"])
            #expect(sets.map(\.ratingLabel) == [nil, "Easy", "Just right", nil, nil, "Missed"])
            #expect(sets.map(\.kindLabel) == [nil, nil, nil, "Fast", "Rep-out", nil])
            #expect(sets.map(\.line.reps) == [5, 5, 5, 3, 12, 3] && sets.map(\.line.load?.amount) == [60, 100, 100, 60, 90, 100])
        }

        @Test func aDropSetKeepsItsParts() throws {
            let parts = [SetPart(loadKg: 80, reps: 6), SetPart(loadKg: 60, reps: 8)]
            let app = try Self.benched([try Self.set(.working, 100, 8, .orange, style: .dropSet, parts: parts)])
            let line = try #require(try Self.sets(app).first).line
            #expect(line.kind == "load" && line.reps == 8 && line.parts.map(\.reps) == [6, 8] && line.parts.map(\.amount) == [80, 60])
        }

        /// As its row draws it on iOS, and on the exercise's page: a set of a timed exercise has nothing after it.
        @Test func aSetIsDrawnAsItsRowIs() throws {
            let parts = [SetPart(loadKg: 0, reps: 6)]
            var session = try Self.benched([])
            session.exercises = [
                ExerciseLog(
                    slotID: UUID(), exerciseID: "plank",
                    sets: [LoggedSet(exerciseID: "plank", date: session.start, loadKg: 0, reps: 10, rating: .orange, style: .restPause, parts: parts)]
                )
            ]
            let app = try Today.setUp { try $0.save([session]) }
            let line = try #require(try Self.detail(app, session.id).exercises.first?.sets.first).line
            #expect(line.reps == 10 && line.parts.isEmpty)
        }

        @Test func aWarmUpHasNoRatingOrLabel() throws {
            let set = try #require(try Self.sets(try Self.benched([try Self.set(.warmup, 60, 5)])).first)
            #expect(set.badge == "warmup" && set.rating == nil && set.ratingLabel == nil && set.kindLabel == nil)
        }

        /// A session with everything there can be in one, done on a Watch in the evening.
        static func everything() throws -> SessionRecord {
            let start = date(try Today.decemberAt(15, 18))
            var session = SessionRecord(
                start: start, end: start.addingTimeInterval(3600), title: "Upper A",
                exercises: [
                    ExerciseLog(
                        slotID: UUID(), exerciseID: "barbell-bench-press",
                        sets: [
                            try set(.warmup, 60, 5), try set(.working, 100, 5, .green), try set(.fast, 60, 3),
                            try set(.working, 100, 8, .orange, style: .dropSet, parts: [SetPart(loadKg: 80, reps: 6)]),
                        ])
                ],
                conditioning: [
                    ConditioningLog(
                        exerciseID: "stairmaster-zone-2", minutes: 15, averageHeartRate: 142.6, zone: 2,
                        numbers: CardioNumbers(intensity: 8, amount: 120), rating: .red),
                    ConditioningLog(exerciseID: "stairmaster-zone-2", minutes: 10, zone: 2),
                ],
                feedback: SessionFeedback(soreness: 2, jointPain: [.shoulder], energy: 4), device: "Apple Watch",
                heat: [
                    HeatLog(exerciseID: "sauna", date: start, minutes: 12.5, temperatureC: 80, rating: .orange),
                    HeatLog(exerciseID: "sauna", date: start, minutes: 5, temperatureC: nil, rating: nil),
                ], timeZoneID: Today.oslo)
            session.mobilityTests = MobilityTestResults([
                MobilityResult(test: .deepSquatHold, day: Today.december(15), value: 35, painful: true)
            ])
            return session
        }

        static let contractSession = UUID(uuid: (0xA0, 0x9E, 0x73, 0x45, 0x4F, 0x85, 0x47, 0x30, 0xA1, 0xD8, 0x07, 0xCC, 0x4D, 0xE0, 0x35, 0x65))

        /// Two sessions and an activity from elsewhere in December, and one in November, for the contract's files: the same ids each time.
        static func contractApp() throws -> LiftApp {
            func id(_ last: UInt8) -> UUID {
                UUID(uuid: (0x5B, 0x0C, 0x1D, 0x2E, 0x3F, 0x40, 0x41, 0x52, 0x83, 0x64, 0x75, 0x86, 0x97, 0xA8, 0xB9, last))
            }
            var (own, everything) = (try Exercises.session("barbell-bench-press", 9, 100), try everything())
            (own.id, own.device, everything.id) = (id(1), LiftApp.deviceName, contractSession)
            var climbs = [
                try climb(Today.december(12), .health(id(9), sourceName: "Rock Log")), try climb(Day(year: 2026, month: 11, day: 28)),
            ]
            for index in climbs.indices {
                let log = climbs[index].log
                climbs[index] = ActivityRecord(
                    log: ActivityLog(
                        id: id(UInt8(index) + 2), type: log.type, start: log.start, minutes: log.minutes, intensity: log.intensity,
                        source: log.source), updatedAt: climbs[index].updatedAt)
            }
            let (sessions, activities) = ([own, everything], climbs)
            return try Today.setUp { app in
                try app.save(sessions)
                try app.save(activities)
            }
        }

        @Test func cardioATestAndTheSaunaAreThere() throws {
            let session = try Self.everything()
            let app = try Today.setUp { try $0.save([session]) }
            let screen = try Self.detail(app, session.id)
            #expect(screen.found && screen.id == session.id.uuidString && screen.title == "Upper A" && screen.day == "2026-12-15")
            #expect(screen.minutes == 60 && screen.workSets == session.workSetCount && screen.device == "Apple Watch")
            #expect(screen.feeling == FeelingView(energy: 3, soreness: 2, jointPain: [Joint.shoulder.label]))
            let name = try #require(ExerciseLibrary.byID["stairmaster-zone-2"]).name
            #expect(
                screen.cardio == [
                    DetailCardioView(name: name, summary: "Level 8 · 120 floors · 15 min", averageBpm: 142, howItWent: "Didn't finish"),
                    DetailCardioView(name: name, summary: "10 min", averageBpm: nil, howItWent: nil),
                ])
            #expect(screen.tests == [DetailTestView(name: MobilityTest.deepSquatHold.label, words: "35 s · it hurt")])
            #expect(screen.heat.map(\.minutes) == [12.5, 5] && screen.heat.map(\.temperature) == [80, nil])
            #expect(screen.heat.map(\.rating) == ["orange", nil] && screen.heat.allSatisfy { !$0.fahrenheit })
        }

        /// What's in a session from a cardio alone, which ended by itself.
        @Test func aSessionWithNothingAskedHasNoFeeling() throws {
            var session = try Exercises.session("barbell-bench-press", 9, 100)
            session.exercises = []
            session.conditioning = [ConditioningLog(exerciseID: "stairmaster-zone-2", minutes: 10, zone: 2)]
            let app = try Today.setUp { try $0.save([session]) }
            let screen = try Self.detail(app, session.id)
            #expect(screen.feeling == nil && screen.exercises.isEmpty && screen.workSets == 0 && screen.cardio.count == 1)
            #expect(screen.tests.isEmpty && screen.heat.isEmpty)
        }

        /// Weights are in the gym's unit, and the thermometer is by the person's: someone who weighs in pounds, at a gym with plates in kilograms.
        @Test func aSessionIsInTheGymsUnitAndItsHeatInThePersons() throws {
            let session = try Self.everything()
            var answers = Today.answers
            answers.weightUnit = "lb"
            let app = try Today.setUp(answers) { try $0.save([session]) }
            func amounts() throws -> (load: LoadView, heat: DetailHeatView) {
                let screen = try Self.detail(app, session.id)
                return (try #require(screen.exercises.first?.sets[1].line.load), try #require(screen.heat.first))
            }
            let pounds = try amounts()
            let amount = try #require(pounds.load.amount)
            #expect(pounds.load.unit == "lb" && abs(amount - 220.46) < 0.01 && pounds.heat.temperature == 176 && pounds.heat.fahrenheit)

            var gym = try #require(app.read).gym
            gym.unit = .kg
            gym.updatedAt = Self.date(Self.now)
            try app.save([gym])
            let kilograms = try amounts()
            #expect(kilograms.load.unit == "kg" && kilograms.load.amount == 100 && kilograms.heat.temperature == 176 && kilograms.heat.fahrenheit)
        }

        @Test func aSessionThatIsGoneIsNotFound() throws {
            let session = try Self.everything()
            let app = try Today.setUp { try $0.save([session]) }
            let gone = { (id: UUID) in
                SessionDetailScreen(
                    found: false, id: id.uuidString, title: "", day: "2026-12-16", minutes: 0, workSets: 0, device: nil, feeling: nil, exercises: [],
                    cardio: [], tests: [], heat: [])
            }
            let other = UUID()
            #expect(try Self.detail(app, other) == gone(other))
            try app.delete(SessionRecord.self, ids: [session.id], now: Self.date(Self.now))
            #expect(try Self.detail(app, session.id) == gone(session.id))
            try Self.expectInvalid(
                app, [("not an id", { _ = try app.sessionDetailJSON(sessionID: "session", nowMillis: Self.now, zoneID: Today.oslo) })])
        }
    }
}
