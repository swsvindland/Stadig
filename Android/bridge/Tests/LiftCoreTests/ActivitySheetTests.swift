import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// A class or activity logged from Today (`SheetSuite`).
    @Suite("Today's activity sheet")
    struct ActivitySheetTests: SheetSuite {
        @discardableResult
        static func activity(
            _ app: LiftApp, save: Bool = false, declared: String? = nil, start: Int64? = nil, week: String? = nil, draft: ActivityDraftView? = nil,
            at millis: Int64 = now
        ) throws -> ActivityScreen {
            let request = ActivityRequest(save: save, declaredID: declared, startMillis: start, week: week, draft: draft)
            return try decoded(app.activityJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: Today.oslo))
        }

        static func logs(_ app: LiftApp) throws -> [ActivityLog] { try app.database.all(ActivityRecord.self).map(\.log) }

        /// Set up with a class on Wednesday evenings, declared at 75 minutes and 7.
        static func withAClass() throws -> LiftApp {
            var answers = Today.answers
            answers.recurring = [
                RecurringAnswer(id: Today.bjjID, activity: "bjj", weekdays: [3], minutes: 75, intensity: 7, timeOfDay: "evening")
            ]
            return try Today.setUp(answers)
        }

        @Test func aDeclaredClassOpensAsDeclared() throws {
            let app = try Self.withAClass()
            let sheet = try Self.activity(app, declared: Today.bjjID)
            #expect(sheet.draft.type == "bjj" && sheet.draft.minutes == 75 && sheet.draft.intensity == 7)
            #expect(sheet.draft.declaredID == Today.bjjID && sheet.draft.startMillis == Self.now && sheet.martialArt)
            #expect(try sheet.done == nil && Self.logs(app).isEmpty)
            let draft = Self.with(sheet.draft) {
                $0.classType = "sparring"
                $0.rounds = 5
                $0.gassed = 3
                $0.note = "No gi"
                $0.startMillis = Self.now - 3_600_000
            }
            let done = try #require(try Self.activity(app, save: true, draft: draft, at: Self.now + 1_000).done)
            #expect(done.revision == app.revision)
            let log = try #require(try Self.logs(app).first)
            #expect(log.source == .declared(try #require(UUID(uuidString: Today.bjjID))) && log.start == Self.date(Self.now - 3_600_000))
            #expect(log.martialArts == MartialArtsDetails(classType: .sparring, sparringRounds: 5, roundsBeforeGassed: 3) && log.note == "No gi")
            #expect(try Today.today(app, Self.now + 2_000).declared.map(\.logged) == [true])
        }

        @Test func anActivitySavedTwiceIsOneLog() throws {
            let app = try Today.setUp()
            let opened = try Self.activity(app)
            #expect(opened.draft.type == "bjj" && opened.draft.minutes == 60 && opened.draft.declaredID == nil)
            // Another activity keeps the effort, as on iOS, and leaves a class's rounds behind.
            let draft = Self.with(opened.draft) {
                $0.type = "running"
                $0.rounds = 3
            }
            let shown = try Self.activity(app, draft: draft)
            #expect(shown.draft.intensity == opened.draft.intensity && !shown.martialArt)
            for millis in [0, 300] as [Int64] { #expect(try Self.activity(app, save: true, draft: draft, at: Self.now + millis).done != nil) }
            let logs = try Self.logs(app)
            #expect(logs.count == 1 && logs.first?.type == .running && logs.first?.source == .manual && logs.first?.martialArts == nil)
            #expect(logs.first?.id.uuidString == draft.id)
            #expect(try Today.today(app, Self.now + 1_000).logged.count == 1)
        }

        @Test func aStartInTheFutureIsNow() throws {
            let app = try Today.setUp()
            let sheet = try Self.activity(app, start: Self.now + 3_600_000)
            #expect(sheet.draft.startMillis == Self.now && sheet.latestStartMillis == Self.now)
            #expect(try Self.activity(app, start: Self.now - 3_600_000).draft.startMillis == Self.now - 3_600_000)
            // Moved there in the sheet, the same.
            let later = try Self.activity(app, draft: Self.with(sheet.draft) { $0.startMillis = Self.now + 60_000 }, at: Self.now + 1_000)
            #expect(later.draft.startMillis == Self.now + 1_000)
        }

        /// "Log something else" starts on the evening of the last day of the week the page shows, whatever week it is by the time it opens.
        @Test func somethingElseStartsInTheWeekItNames() throws {
            let app = try Today.setUp()
            #expect(try Self.activity(app, week: "2026-12-07").draft.startMillis == Today.decemberAt(13, 18))
            #expect(try Self.activity(app, week: "2026-11-30").draft.startMillis == Today.decemberAt(6, 18))
            // On the Sunday itself, before the evening, it's now.
            let sunday = try Today.decemberAt(13, 10)
            #expect(try Self.activity(app, week: "2026-12-07", at: sunday).draft.startMillis == sunday)
        }

        @Test func theEffortWordFollows() throws {
            let app = try Today.setUp()
            let draft = try Self.activity(app).draft
            for (intensity, word) in [(2, "easy"), (5, "moderate"), (8, "hard"), (9, "allOut")] {
                #expect(try Self.activity(app, draft: Self.with(draft) { $0.intensity = intensity }).effort == word)
            }
            // Out of range, it's kept in it.
            let wild = try Self.activity(
                app,
                draft: Self.with(draft) {
                    $0.intensity = 40
                    $0.minutes = 2
                    $0.rounds = 99
                })
            #expect(
                wild.draft.intensity == wild.intensity.upper && wild.draft.minutes == wild.minutes.lower && wild.draft.rounds == wild.rounds.upper)
        }

        @Test func gassedAfterNeedsRounds() throws {
            let app = try Today.setUp()
            let draft = try Self.activity(app).draft
            let none = try Self.activity(app, draft: Self.with(draft) { $0.gassed = 2 })
            #expect(none.gassedAfter.isEmpty && none.draft.gassed == nil)
            let three = try Self.activity(
                app,
                draft: Self.with(draft) {
                    $0.rounds = 3
                    $0.gassed = 2
                })
            #expect(three.gassedAfter == [1, 2, 3] && three.draft.gassed == 2)
        }

        @Test func theActivitysChoicesAreTheEngines() throws {
            let app = try Today.setUp()
            let sheet = try Self.activity(app)
            #expect(sheet.activities == ActivityType.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) })
            #expect(sheet.classTypes == MartialArtsClass.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) })
            #expect(sheet.minutes == Bounds(lower: 5, upper: 300, step: 5) && sheet.intensity == Bounds(lower: 1, upper: 10, step: 1))
            #expect(sheet.rounds == Bounds(lower: 0, upper: 30, step: 1))
            for type in [ActivityType.bjj, .climbing, .yoga] {
                let shown = try Self.activity(app, draft: Self.with(sheet.draft) { $0.type = type.rawValue })
                #expect(shown.credits == type.creditedStats.map(\.label), "\(type)")
            }
            #expect(sheet.credits == ["Endurance"], "never Agility, which comes from the tests alone")
        }

        @Test func anActivityRequestThatSaysTooLittleIsRefused() throws {
            let app = try Self.withAClass()
            let draft = try Self.activity(app).draft
            func refused(_ what: String, _ change: @escaping (inout ActivityDraftView) -> Void) -> (String, () throws -> Void) {
                (what, { try Self.activity(app, save: true, draft: Self.with(draft, change)) })
            }
            try Self.expectInvalid(
                app,
                [
                    ("nothing to save", { try Self.activity(app, save: true) }), ("not a class", { try Self.activity(app, declared: "bjj") }),
                    ("no such class", { try Self.activity(app, declared: UUID().uuidString) }),
                    ("not a Monday", { try Self.activity(app, week: "2026-12-09") }), refused("an id", { $0.id = "one" }),
                    refused("an activity", { $0.type = "chess" }), refused("a class type", { $0.classType = "dance" }),
                    refused("a class", { $0.declaredID = "bjj" }),
                ])
            // One taken out of the profile since the sheet opened: what was typed is still an activity.
            let gone = Self.with(draft) { $0.declaredID = UUID().uuidString }
            #expect(try Self.activity(app, save: true, draft: gone).done != nil)
            #expect(try Self.logs(app).map(\.source) == [.manual])
        }
    }
}
