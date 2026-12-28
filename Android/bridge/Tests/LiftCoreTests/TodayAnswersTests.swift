import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// What a tap on Today saves, sent as Kotlin sends it, and the debug launches that bring the questions up: the sample lifter, a
    /// forgotten class and the sauna's question. At noon on Wednesday 2026-12-16 in Oslo, unless a test says otherwise.
    @Suite("Today's answers")
    struct TodayAnswersTests {
        typealias Today = TodayScreenTests
        static let now = Today.december16
        static let zone = TimeZone(identifier: Today.oslo)

        @discardableResult
        static func answer(_ app: LiftApp, _ request: TodayRequest, at millis: Int64 = now) throws -> AppStatus {
            try LiftAppTests.status(app.todayAnswerJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: Today.oslo))
        }

        static func request(
            _ action: String, rooms: [String]? = nil, week: String? = nil, session: String? = nil, effort: String? = nil,
            recovered: String? = nil, recurring: String? = nil, day: String? = nil, went: Bool? = nil, id: String? = nil
        ) -> TodayRequest {
            TodayRequest(
                action: action, rooms: rooms, week: week, sessionID: session, effort: effort, recovered: recovered, recurringID: recurring,
                day: day, went: went, actionID: id)
        }

        static func date(_ millis: Int64) -> Date { Date(timeIntervalSince1970: Double(millis) / 1000) }

        // MARK: The sauna

        /// An app whose gym was never asked about a sauna.
        static func unasked() throws -> LiftApp {
            let app = try Today.setUp()
            try debug(app) { $0.askRecovery = true }
            return app
        }

        @Test func theSaunaAnsweredTwiceSavesOnce() throws {
            let app = try Self.unasked()
            #expect(try Today.today(app, Self.now).recovery != nil)
            let tap = Self.request("recovery", rooms: ["sauna"])
            let first = try Self.answer(app, tap, at: Self.now + 60_000)
            let second = try Self.answer(app, tap, at: Self.now + 61_000)
            #expect(first.revision > 0 && second == first)
            let gym = try #require(try app.database.all(Gym.self).first)
            #expect(try app.database.all(Gym.self).count == 1)
            #expect(gym.apparatus.contains(.sauna) && !gym.apparatus.contains(.steamRoom) && gym.recoveryAnswered)
            #expect(gym.updatedAt == Self.date(Self.now + 60_000))
            #expect(try Today.today(app, Self.now + 62_000).recovery == nil)
            // A steam room, tapped on a screen that still asked, changes nothing either.
            #expect(try Self.answer(app, Self.request("recovery", rooms: ["steamRoom"]), at: Self.now + 63_000) == first)
        }

        @Test func neitherIsAnAnswer() throws {
            let app = try Self.unasked()
            #expect(try Today.today(app, Self.now).recovery != nil)
            let before = try #require(app.read).gym.apparatus
            try Self.answer(app, Self.request("recovery", rooms: []))
            let gym = try #require(try app.database.all(Gym.self).first)
            #expect(gym.recoveryAnswered && gym.apparatus == before)
            #expect(try Today.today(app, Self.now).recovery == nil)
        }

        /// The gym is kept and the settings that point at it aren't: the answer is in all the same. Answered again it saves nothing
        /// more, and it isn't asked about any more.
        @Test func aSaunaAnsweredWhenOnlyTheGymIsKept() throws {
            let app = try Self.unasked()
            // The gym found is the one there is; the settings name another, so the answer saves them too.
            var settings = try #require(app.read).settings
            settings.gymID = UUID()
            settings.updatedAt = Self.date(Self.now + 1_000)
            try app.save([settings])
            #expect(try Today.today(app, Self.now + 1_000).recovery != nil)
            let before = app.revision

            app.beforeSave = { type in
                if type == LiftSettings.self { app.database.nextCommitFailure = .database(code: 13, message: "disk full") }
            }
            let tap = Self.request("recovery", rooms: ["sauna"])
            #expect(throws: LiftCoreError.self) { try Self.answer(app, tap, at: Self.now + 2_000) }
            app.beforeSave = nil
            let gyms = try app.database.all(Gym.self)
            #expect(gyms.count == 1 && gyms.first?.recoveryAnswered == true && gyms.first?.apparatus.contains(.sauna) == true)
            #expect(app.revision == before + 1)

            #expect(try Self.answer(app, tap, at: Self.now + 3_000).revision == before + 1)
            #expect(try app.database.all(Gym.self) == gyms)
            #expect(try Today.today(app, Self.now + 4_000).recovery == nil)
        }

        // MARK: The week's questions

        /// Monday 2026-11-30 12:00 in Oslo.
        static let monday: Int64 = now - 16 * 86_400_000

        /// Set up on that Monday with a class on Thursday evenings, and a session in each of the two weeks from then.
        static func twoWeeks() throws -> LiftApp {
            var answers = Today.answers
            answers.recurring = [
                RecurringAnswer(id: Today.bjjID, activity: "bjj", weekdays: [4], minutes: 90, intensity: 8, timeOfDay: "evening")
            ]
            return try Today.setUp(at: monday, answers) { app in
                try app.save([try Today.session(2, "Upper A"), try Today.session(8, "Lower A")])
                try app.save([try Today.log(.bjj, 3, 18)])
            }
        }

        static func weeks(_ app: LiftApp) throws -> [WeekAnswers] { try app.database.all(WeekAnswers.self).sorted { $0.week < $1.week } }

        @Test func anEffortTapSetsAndASecondTakesBack() throws {
            let app = try Self.twoWeeks()
            let asked = try #require(try Today.today(app, Self.now).weekQuestions)
            let session = try #require(asked.sessions.first)
            #expect(asked.week == "2026-12-07" && asked.sessions.count == 1 && session.effort == nil)
            let tap = Self.request("effort", week: asked.week, session: session.id, effort: "hard")
            let set = try Self.answer(app, tap)
            #expect(try Today.today(app, Self.now).weekQuestions?.sessions.first?.effort == "hard")
            #expect(try Self.weeks(app).map(\.updatedAt) == [Self.date(Self.now)])
            let back = try Self.answer(app, tap, at: Self.now + 1_000)
            #expect(back.revision == set.revision + 1)
            #expect(try Today.today(app, Self.now + 1_000).weekQuestions?.sessions.first?.effort == nil)
            // Another replaces it, and recovering answers beside it.
            try Self.answer(app, tap, at: Self.now + 2_000)
            try Self.answer(app, Self.request("effort", week: asked.week, session: session.id, effort: "easy"), at: Self.now + 3_000)
            try Self.answer(app, Self.request("recovered", week: asked.week, recovered: "mostly"), at: Self.now + 4_000)
            let answered = try #require(try Today.today(app, Self.now + 5_000).weekQuestions)
            #expect(answered.sessions.first?.effort == "easy" && answered.recovered == "mostly")
            #expect(try Self.weeks(app).count == 1)
            try Self.answer(app, Self.request("recovered", week: asked.week, recovered: "mostly"), at: Self.now + 6_000)
            #expect(try Today.today(app, Self.now + 7_000).weekQuestions?.recovered == nil)
        }

        /// On Saturday Today asks about the week before; from midnight, about the week that ends that day. The tap lands late.
        @Test func aWeekTapLandsInTheWeekItNamed() throws {
            let app = try Self.twoWeeks()
            let shown = try #require(try Today.today(app, Today.decemberAt(12)).weekQuestions)
            #expect(shown.week == "2026-11-30")
            let session = try #require(shown.sessions.first)
            let midnight = try Today.decemberAt(13, 0, 0, second: 30)
            try Self.answer(app, Self.request("effort", week: shown.week, session: session.id, effort: "aboutRight"), at: midnight)
            try Self.answer(app, Self.request("recovered", week: shown.week, recovered: "yes"), at: midnight + 1_000)
            let saved = try Self.weeks(app)
            #expect(saved.map(\.week) == [Day(year: 2026, month: 11, day: 30)])
            #expect(saved.first?.effort(for: try #require(UUID(uuidString: session.id))) == .aboutRight && saved.first?.recovered == .yes)
            // The week asked about now is untouched.
            let next = try #require(try Today.today(app, midnight + 2_000).weekQuestions)
            #expect(next.week == "2026-12-07" && next.sessions.first?.effort == nil && next.recovered == nil)
        }

        static func classTap(_ went: Bool) -> TodayRequest {
            request("class", week: "2026-12-07", recurring: Today.bjjID, day: "2026-12-10", went: went)
        }

        @Test func wentTwiceLogsOnce() throws {
            let app = try Self.twoWeeks()
            #expect(try Today.today(app, Self.now).weekQuestions?.classes.map(\.day) == ["2026-12-10"])
            let first = try Self.answer(app, Self.classTap(true))
            #expect(try Self.answer(app, Self.classTap(true), at: Self.now + 1_000) == first)
            let logs = try app.database.all(ActivityRecord.self).filter { $0.log.start > Self.date(try Today.decemberAt(4)) }
            let log = try #require(logs.first?.log)
            #expect(logs.count == 1)
            #expect(log.start == Self.date(try Today.decemberAt(10, 18)))
            #expect(log.type == .bjj && log.minutes == 90 && log.intensity == 8)
            #expect(log.source == .declared(try #require(UUID(uuidString: Today.bjjID))))
            #expect(try Self.weeks(app).isEmpty)
            #expect(try Today.today(app, Self.now + 2_000).weekQuestions?.classes.isEmpty == true)
        }

        /// From a screen that hadn't heard it was logged: kept as the answer it is, as iOS does, and the log stays.
        @Test func didntOnALoggedClassIsKept() throws {
            let app = try Self.twoWeeks()
            let went = try Self.answer(app, Self.classTap(true))
            let logs = try app.database.all(ActivityRecord.self).count
            let didnt = try Self.answer(app, Self.classTap(false), at: Self.now + 1_000)
            #expect(didnt.revision == went.revision + 1)
            let skipped = [ClassDay(recurringID: try #require(UUID(uuidString: Today.bjjID)), day: Today.december(10))]
            #expect(try Self.weeks(app).map(\.skipped) == [skipped])
            #expect(try app.database.all(ActivityRecord.self).count == logs)
            // Said again, it's the answer there is.
            #expect(try Self.answer(app, Self.classTap(false), at: Self.now + 2_000) == didnt)
        }

        @Test func didntTwiceSkipsOnce() throws {
            let app = try Self.twoWeeks()
            let first = try Self.answer(app, Self.classTap(false))
            #expect(try Self.answer(app, Self.classTap(false), at: Self.now + 1_000) == first)
            let saved = try #require(try Self.weeks(app).first)
            #expect(try Self.weeks(app).count == 1 && saved.week == Day(year: 2026, month: 12, day: 7))
            #expect(saved.skipped == [ClassDay(recurringID: try #require(UUID(uuidString: Today.bjjID)), day: Today.december(10))])
            #expect(try app.database.all(ActivityRecord.self).count == 1, "last week's class alone")
            #expect(try Today.today(app, Self.now + 2_000).weekQuestions?.classes.isEmpty == true)
        }

        /// A class taken out of the profile since the screen was drawn.
        @Test func aClassNoLongerDeclaredIsLeftAlone() throws {
            let app = try Today.setUp()
            let before = try LiftAppTests.status(app.statusJSON(nowMillis: Self.now, zoneID: Today.oslo))
            for went in [true, false] { #expect(try Self.answer(app, Self.classTap(went)) == before) }
        }

        @Test func putAwayEndsTheQuestions() throws {
            let app = try Self.twoWeeks()
            let session = try #require(try Today.today(app, Self.now).weekQuestions?.sessions.first)
            try Self.answer(app, Self.request("effort", week: "2026-12-07", session: session.id, effort: "hard"))
            let done = Self.request("putAway", week: "2026-12-07")
            let first = try Self.answer(app, done, at: Self.now + 1_000)
            #expect(try Today.today(app, Self.now + 1_000).weekQuestions == nil)
            #expect(try Self.answer(app, done, at: Self.now + 2_000) == first)
            // What was answered before is kept.
            let saved = try #require(try Self.weeks(app).first)
            #expect(saved.putAway && saved.efforts.count == 1)
        }

        // MARK: Deload now

        @Test func deloadNowWithoutAnOfferChangesNothing() throws {
            let app = try Today.setUp()
            let before = try LiftAppTests.status(app.statusJSON(nowMillis: Self.now, zoneID: Today.oslo))
            let blocks = try app.database.all(Mesocycle.self)
            #expect(try Self.answer(app, Self.request("deloadNow", id: "deload-early")) == before)
            #expect(try app.database.all(Mesocycle.self) == blocks)
        }

        /// Four weeks into a block, beaten up: two sessions in the last days that left the person sore, drained and with a sore
        /// knee, and a week of classes after three without any. Android has no sleep to judge by, so it takes all of that.
        static func beatUp(in folder: URL) throws -> LiftApp {
            try Today.seeded(in: folder) { app in
                try Today.addStandardBlock(app)
                var sessions = [try Today.session(12, "Upper A"), try Today.session(15, "Lower A")]
                for index in sessions.indices { sessions[index].feedback = SessionFeedback(soreness: 3, jointPain: [.knee], energy: 1) }
                try app.save(sessions)
                try app.save(try (10...15).map { try Today.log(.bjj, $0, 12, minutes: 150, intensity: 9) })
            }
        }

        @Test func anOfferedDeloadIsTakenOnce() throws {
            let folder = try Today.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Self.beatUp(in: folder)
            let screen = try Today.today(app, Self.now)
            #expect(screen.session?.stage == "week")
            let offer = try #require(screen.actions.first { $0.kind == "deloadEarly" })
            #expect(offer.actionable)
            // Another action's id is not this offer.
            let before = app.revision
            try Self.answer(app, Self.request("deloadNow", id: "baseline-tests"))
            #expect(app.revision == before)

            let tap = Self.request("deloadNow", id: offer.id)
            let first = try Self.answer(app, tap)
            #expect(first.revision == before + 1)
            let block = try #require(try app.database.all(Mesocycle.self).first { $0.block.kind == .standard })
            #expect(block.block.deloadStart == Today.december(16) && block.block.endOverride == Today.december(20))
            #expect(block.block.deloadReason == offer.detail && block.updatedAt == Self.date(Self.now))
            let after = try Today.today(app, Self.now + 1_000)
            #expect(after.session?.stage == "deload" && !after.actions.contains { $0.kind == "deloadEarly" })
            // Tapped again, on the screen from before: the deload it started stays as it is.
            #expect(try Self.answer(app, tap, at: Self.now + 2_000) == first)
            #expect(try Self.answer(app, tap, at: Self.now + 86_400_000).revision == first.revision)
            #expect(try app.database.all(Mesocycle.self).first { $0.block.kind == .standard } == block)
        }

        // MARK: Requests

        @Test func aRequestThatSaysTooLittleIsRefused() throws {
            let app = try Self.twoWeeks()
            _ = try Today.today(app, Self.now)
            let before = app.revision
            let session = UUID().uuidString
            let refused = [
                Self.request("dance"), Self.request("recovery"), Self.request("recovery", rooms: ["pool"]), Self.request("putAway"),
                Self.request("putAway", week: "2026-12-09"), Self.request("effort", week: "2026-12-07", session: session),
                Self.request("effort", week: "2026-12-07", session: "one", effort: "hard"),
                Self.request("effort", week: "2026-12-07", session: session, effort: "brutal"),
                Self.request("recovered", week: "2026-12-07", recovered: "maybe"),
                Self.request("class", week: "2026-12-07", recurring: Today.bjjID, day: "2026-12-10"),
                Self.request("class", week: "2026-12-07", recurring: Today.bjjID, day: "Thursday", went: true),
                Self.request("class", recurring: Today.bjjID, day: "2026-12-10", went: true),
                Self.request("class", recurring: Today.bjjID, day: "2026-12-10", went: false),
                Self.request("class", week: "2026-12-10", recurring: Today.bjjID, day: "2026-12-10", went: true),
                Self.request("class", week: "2026-12-10", recurring: Today.bjjID, day: "2026-12-10", went: false),
            ]
            for request in refused {
                let error = #expect(throws: LiftCoreError.self) { try Self.answer(app, request) }
                guard case .invalidRequest = error else {
                    Issue.record("\(request) was \(String(describing: error))")
                    continue
                }
            }
            #expect(app.revision == before)
        }

        /// Kotlin logs the words, and the day somebody trained is nobody's business there.
        @Test func aRefusedDayIsntInTheWords() throws {
            let app = try Self.twoWeeks()
            _ = try Today.today(app, Self.now)
            func classOn(_ day: String?, week: String? = "2026-12-07") -> TodayRequest {
                Self.request("class", week: week, recurring: Today.bjjID, day: day, went: true)
            }
            for (request, words) in [
                (classOn("Thursday"), "Not a class's day"), (classOn(nil), "A class's day is missing"),
                (classOn("2026-12-10", week: "2026-12-10"), "Not a Monday"), (classOn("2026-12-10", week: "soon"), "Not a week's day"),
                (classOn("2026-12-10", week: nil), "A week's day is missing"),
            ] {
                #expect(throws: LiftCoreError.invalidRequest(words)) { try Self.answer(app, request) }
            }
        }

        /// A write that fails is said, and nothing is kept of it: the same tap works the next time.
        @Test func aTapThatFailsCanBeTakenAgain() throws {
            let app = try Self.twoWeeks()
            _ = try Today.today(app, Self.now)
            app.database.nextCommitFailure = .database(code: 13, message: "disk full")
            #expect(throws: LiftCoreError.self) { try Self.answer(app, Self.classTap(true)) }
            #expect(try Today.today(app, Self.now).weekQuestions?.classes.count == 1)
            try Self.answer(app, Self.classTap(true))
            #expect(try Today.today(app, Self.now).weekQuestions?.classes.isEmpty == true)
        }

        // MARK: The debug launches

        @discardableResult
        static func debug(_ app: LiftApp, at millis: Int64 = now, _ ask: (inout DebugSession) -> Void) throws -> AppStatus {
            var arguments = DebugSession(
                seedSampleData: false, outOfStep: false, strengthBlock: false, forgotClass: false, askRecovery: false, startSession: false,
                sessionAt: nil, gymSauna: false, macro: nil, sharedProfile: false)
            ask(&arguments)
            return try LiftAppTests.status(
                app.debugSession(argumentsJSON: BridgeJSON.string(arguments), nowMillis: millis, zoneID: Today.oslo))
        }

        /// The sample's day in Oslo, as a date: 26 is November's, the rest December's.
        static func at(_ day: Int, _ hour: Int, _ minute: Int = 0) throws -> Date {
            Day(year: 2026, month: day >= 26 ? 11 : 12, day: day).at(hour: hour, minute: minute, timeZone: try #require(zone))
        }

        @Test func theSeedIsTheSampleLifter() throws {
            let app = try LiftApp(path: "", inMemory: true)
            let status = try Self.debug(app) { $0.seedSampleData = true }
            #expect(status.onboarded && status.today == "2026-12-16")
            let state = try #require(app.read)
            #expect(state.settings.assessmentStart == Day(year: 2026, month: 11, day: 26))
            #expect(state.mesocycles.map(\.block.start) == [Day(year: 2026, month: 11, day: 26)])
            #expect(state.mesocycles.first?.block.kind == .assessment)
            let classes = try [26, 1, 3, 8, 10, 15].map { try Self.at($0, 19) }
            #expect(state.activities.map(\.start) == classes)
            #expect(state.activities.allSatisfy { $0.type == .bjj })

            let training = try #require(state.profile).schedule.trainingDays
            let days = (0..<20).map { Day(year: 2026, month: 11, day: 26).adding(days: $0) }.filter { training.contains($0.weekday) }
            let zone = try #require(Self.zone)
            #expect(state.sessions.count == 12)
            #expect(state.sessions.map(\.start) == days.map { $0.at(hour: 17, minute: 30, timeZone: zone) })
            #expect(state.sessions.allSatisfy { $0.device == "Android" })
            #expect(state.mobility.count == 6 && state.mobility.allSatisfy { $0.day == Day(year: 2026, month: 11, day: 29) })
            #expect(state.benchmarks.map(\.value) == [52] && state.benchmarks.map(\.day) == [Day(year: 2026, month: 11, day: 30)])
            #expect(state.measurements.map(\.day) == [Day(year: 2026, month: 11, day: 26), Today.december(14)])
            #expect(state.gymIsSaved && state.settings.gymID == state.gym.id)
            // The scores since the first day, today's the last.
            #expect(state.scoreDays.map(\.day).sorted() == (0...20).map { Day(year: 2026, month: 11, day: 26).adding(days: $0) })

            // Again leaves the store alone, and so does asking for it over someone's own.
            #expect(try Self.debug(app, at: Self.now + 1_000) { $0.seedSampleData = true } == status)
            let own = try Today.setUp()
            let revision = own.revision
            #expect(try Self.debug(own) { $0.seedSampleData = true }.revision == revision + 1, "the sample's steps, which are in no record")
            #expect(try Self.debug(own) { $0.seedSampleData = true }.revision == revision + 1)
            #expect(try own.database.all(SessionRecord.self).isEmpty)
        }

        /// What the person does next has to win over what was seeded, even in the same second.
        @Test func anEditStraightAfterTheSeedIsKept() throws {
            let app = try LiftApp(path: "", inMemory: true)
            try Self.debug(app) {
                $0.seedSampleData = true
                $0.gymSauna = true
            }
            #expect(try Today.today(app, Self.now).recovery == nil)
            #expect(app.read?.sessions.count == 12 && app.read?.gym.apparatus.contains(.sauna) == true)
        }

        /// Asked for together, the session is the sample lifter's: its cardio has a target from the weeks before, not a first time.
        @Test func theSeedComesBeforeTheSession() throws {
            let app = try LiftApp(path: "", inMemory: true)
            try Self.debug(app) {
                $0.seedSampleData = true
                $0.startSession = true
                $0.sessionAt = "cardio"
            }
            let live = try #require(app.live)
            let current = try #require(live.current)
            let target = try #require(live.items[current.item].plan.conditioning?.target)
            #expect(target.kind != .baseline)
            #expect(app.read?.sessions.count == 12)
        }

        @Test func forgotClassLeavesThursdaysClassToAsk() throws {
            let app = try LiftApp(path: "", inMemory: true)
            try Self.debug(app) {
                $0.seedSampleData = true
                $0.forgotClass = true
            }
            let questions = try #require(try Today.today(app, Self.now).weekQuestions)
            #expect(questions.week == "2026-12-07" && questions.classes.map(\.day) == ["2026-12-10"])
            #expect(questions.classes.map(\.activity) == [ActivityType.bjj.label] && !questions.sessions.isEmpty)
            #expect(app.read?.activities.count == 5)
            // Went, on the seeded class: the question goes.
            let item = try #require(questions.classes.first)
            try Self.answer(
                app, Self.request("class", week: questions.week, recurring: item.recurringID, day: item.day, went: true), at: Self.now + 1_000)
            #expect(try Today.today(app, Self.now + 2_000).weekQuestions?.classes.isEmpty == true)
            // With nobody set up there's no class to forget, and onboarding still finishes.
            let empty = try LiftApp(path: "", inMemory: true)
            #expect(try Self.debug(empty) { $0.forgotClass = true }.revision == 0)
        }

        @Test func askRecoveryMakesTodayAsk() throws {
            let app = try LiftApp(path: "", inMemory: true)
            try Self.debug(app) {
                $0.seedSampleData = true
                $0.askRecovery = true
            }
            let question = try #require(try Today.today(app, Self.now).recovery)
            #expect(question.popUp)
            // It comes after -gymSauna, as on iOS: asked for both, the gym is asked about.
            let both = try Today.setUp()
            try Self.debug(both) {
                $0.gymSauna = true
                $0.askRecovery = true
            }
            #expect(try Today.today(both, Self.now).recovery?.popUp == true)
        }
    }
}
