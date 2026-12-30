import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// History's table and an activity in full, asked as Kotlin asks. The order and the search are LiftEngine's, with tests of their own. At
    /// noon on Wednesday 2026-12-16 in Oslo.
    @Suite("History as a table")
    struct HistoryTableScreenTests: SheetSuite {
        typealias History = LiftCoreSuites.HistoryScreenTests
        typealias Plan = LiftCoreSuites.PlanScreenTests

        static func table(
            _ app: LiftApp, _ query: String = "", by column: String = "date", descending: Bool = true, limit: Int = 200, zone: String = Today.oslo
        ) throws -> HistoryTableScreen {
            let request = HistoryTableRequest(query: query, column: column, descending: descending, limit: limit)
            return try decoded(app.historyTableJSON(requestJSON: BridgeJSON.string(request), nowMillis: now, zoneID: zone))
        }

        static func activity(_ app: LiftApp, _ id: UUID) throws -> ActivityDetailScreen {
            try decoded(app.activityDetailJSON(activityID: id.uuidString, nowMillis: now, zoneID: Today.oslo))
        }

        // MARK: The table

        /// Its rows are the phone's list's, and what the wide window has room for beside them.
        @Test func aRowIsTheListsWithItsTopSet() throws {
            let sets = [try History.set(.warmup, 120, 1), try History.set(.working, 90, 5), try History.set(.working, 80, 5)]
            let session = try History.benched(sets)
            let climb = try History.climb(Today.december(12), .health(UUID(), sourceName: "Rock Log"))
            let app = try Today.setUp { app in
                try app.save([session])
                try app.save([climb])
            }
            let revision = app.revision
            let screen = try Self.table(app)
            #expect(screen.sessions == 1 && screen.activities == 1 && screen.matches == 2 && !screen.more)
            #expect(screen.rows.map(\.row) == (try History.history(app)).months.flatMap(\.rows))
            #expect(screen.rows.map(\.recordedOn) == ["Android", "Health · Rock Log"])
            let top = try #require(screen.rows.first?.top)
            #expect(top.exercise == "Barbell Bench Press")
            // The heaviest work, as its page draws that set.
            #expect(top.line == (try History.detail(app, session.id)).exercises.first?.sets[1].line)
            #expect(screen.rows.last?.top == nil && screen.rows.last?.row.effort == 7)
            #expect(app.revision == revision, "asking changes nothing")
        }

        /// The whole sample in each column's order, and both ways.
        @Test(arguments: HistoryRow.Column.allCases) func eachColumnSortsAsTheEngine(column: HistoryRow.Column) throws {
            let app = try Plan.seeded()
            let state = try app.current(LiftApp.Moment(nowMillis: Self.now, zoneID: Today.oslo))
            let rows = HistoryRow.rows(
                sessions: state.sessions, activities: state.activities, catalog: app.catalog, trust: try #require(state.analysis).trust)
            #expect(rows.count > 10)
            for descending in [false, true] {
                let ids = try Self.table(app, by: column.rawValue, descending: descending).rows.map(\.row.id)
                #expect(ids == rows.sorted(by: column, descending: descending).map(\.id.uuidString))
            }
        }

        @Test func aSearchThenASort() throws {
            let climbs = try [(3, 60), (5, 90), (9, 45)].map { day, minutes in
                var climb = try History.climb(Today.december(day))
                climb.log.minutes = minutes
                return climb
            }
            let bench = try History.benched([try History.set(.working)])
            let app = try Today.setUp { app in
                try app.save(climbs)
                try app.save([bench])
            }
            let found = try Self.table(app, " CLIMB ", by: "minutes", descending: true)
            #expect(found.rows.map(\.row.minutes) == [90, 60, 45] && found.matches == 3 && found.activities == 3 && found.sessions == 1)
            #expect(try Self.table(app, "bench").rows.map(\.row.id) == [bench.id.uuidString], "by what was done in it")
            #expect(try Self.table(app, "bench climb").matches == 0)
        }

        /// The first rows of any order are the right ones, of all there are.
        @Test func twoHundredOfThousands() throws {
            let first = Day(year: 2016, month: 1, day: 1)
            let app = try Today.setUp { app in
                try app.save(
                    try (0..<3000).map { n in
                        var climb = try History.climb(first.adding(days: n))
                        climb.log.minutes = 10 + (n * 7919) % 3001
                        return climb
                    })
            }
            let screen = try Self.table(app, by: "minutes", descending: true)
            #expect(screen.rows.count == 200 && screen.matches == 3000 && screen.more)
            let minutes = (0..<3000).map { 10 + ($0 * 7919) % 3001 }.sorted(by: >)
            #expect(screen.rows.map(\.row.minutes) == Array(minutes.prefix(200)))
            let all = try Self.table(app, by: "minutes", descending: true, limit: 3000)
            #expect(all.rows.count == 3000 && !all.more && Array(all.rows.prefix(200)) == screen.rows)
        }

        /// The rows are kept between two letters typed, and not past a change of the records or another day.
        @Test func aNewRecordIsInTheTable() throws {
            let app = try Today.setUp { try $0.save([try History.climb(Today.december(3))]) }
            #expect(try Self.table(app).rows.count == 1)
            try app.save([try History.climb(Today.december(4))])
            #expect(try Self.table(app).rows.map(\.row.day) == ["2026-12-04", "2026-12-03"])
            try app.database.delete(ActivityRecord.self, ids: try app.database.ids(ActivityRecord.self), now: Self.date(Self.now))
            app.screensAreBehind()
            #expect(try Self.table(app).rows.isEmpty)
        }

        @Test func anEmptyTable() throws {
            let none = HistoryTableScreen(sessions: 0, activities: 0, rows: [], matches: 0, more: false)
            #expect(try Self.table(try Today.setUp()) == none)
            #expect(try Self.table(try LiftApp(path: "", inMemory: true)) == none, "before onboarding too")
        }

        @Test func aRequestThatIsntOneIsRefused() throws {
            let app = try Today.setUp()
            try Self.expectInvalid(
                app,
                [
                    ("a column", { _ = try Self.table(app, by: "weight") }), ("none", { _ = try Self.table(app, limit: 0) }),
                    ("too many", { _ = try Self.table(app, limit: 5001) }),
                ])
        }

        // MARK: An activity in full

        @Test func anActivitySaysAllItHas() throws {
            let start = Self.date(try Today.decemberAt(14, 19))
            let lesson = ActivityRecord(
                log: ActivityLog(
                    type: .bjj, start: start, minutes: 75, intensity: 8, source: .health(UUID(), sourceName: "Trail Log"), averageHeartRate: 141.8,
                    distanceMeters: 5236, martialArts: MartialArtsDetails(classType: .openMat, sparringRounds: 5, roundsBeforeGassed: 4),
                    note: "Left knee fine"), updatedAt: start)
            let app = try Today.setUp { try $0.save([lesson]) }
            #expect(
                try Self.activity(app, lesson.id)
                    == ActivityDetailScreen(
                        found: true, id: lesson.id.uuidString, label: ActivityType.bjj.label, mark: "bjj",
                        startMillis: try Today.decemberAt(14, 19), minutes: 75, effort: 8, averageBpm: 141,
                        distance: DistanceView(amount: 5.24, unit: "km"), source: "health", sourceName: "Trail Log", note: "Left knee fine",
                        martial: MartialView(classType: "Open mat", rounds: 5, gassedAfter: 4)))
        }

        /// To two decimals as iOS's `Format.number` writes them, a half going to the even one: 1,005 m is 1 km and 1,015 m is 1.02.
        @Test func aDistanceIsRoundedAsOnIOS() throws {
            #expect(DistanceView(metres: 1005)?.amount == 1 && DistanceView(metres: 1015)?.amount == 1.02)
            for metres in stride(from: 0, through: 30_000, by: 2.5) {
                let said = (metres / 1000).formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(Locale(identifier: "en_US")))
                #expect(DistanceView(metres: metres)?.amount == Double(said), "\(metres) m")
            }
        }

        @Test func anActivitySaysNoMoreThanItHas() throws {
            let (climb, regular) = (try History.climb(Today.december(12)), try History.climb(Today.december(13), .declared(UUID())))
            let app = try Today.setUp { try $0.save([climb, regular]) }
            let screen = try Self.activity(app, climb.id)
            #expect(screen.found && screen.source == "manual" && screen.sourceName == nil && screen.note.isEmpty)
            #expect(screen.averageBpm == nil && screen.distance == nil && screen.martial == nil)
            #expect(try Self.activity(app, regular.id).source == "declared")
        }

        /// Any of a wide window's calls can be the process's first, and that is the one that closes a session left open for hours.
        @Test func theFirstCallClosesAnOldSession() throws {
            let table = BridgeJSON.string(HistoryTableRequest(query: "", column: "date", descending: true, limit: 200))
            let id = UUID().uuidString
            let nothing = BridgeJSON.string(RecordBatchRequest(action: "delete", items: [RecordItem(kind: "session", id: id)], batchID: id))
            try Self.expectClosesAnOldSession([
                ("the table", { _ = try $0.historyTableJSON(requestJSON: table, nowMillis: $1, zoneID: Today.oslo) }),
                ("an activity", { _ = try $0.activityDetailJSON(activityID: id, nowMillis: $1, zoneID: Today.oslo) }),
                ("several deleted", { _ = try $0.recordsJSON(requestJSON: nothing, nowMillis: $1, zoneID: Today.oslo) }),
                ("the scoreboard", { _ = try $0.boardJSON(nowMillis: $1, zoneID: Today.oslo) }),
            ])
        }

        @Test func anActivityThatsGoneIsntFound() throws {
            let app = try Today.setUp()
            let id = UUID()
            #expect(try Self.activity(app, id) == .gone(id))
            try Self.expectInvalid(
                app, [("an id", { _ = try app.activityDetailJSON(activityID: "x", nowMillis: Self.now, zoneID: Today.oslo) })])
        }

        /// From a damaged record: numbers no phone's whole number holds, and a distance nobody has gone.
        @Test func aDamagedActivityIsHeld() throws {
            var climb = try History.climb(Today.december(12))
            (climb.log.distanceMeters, climb.log.averageHeartRate) = (1e300, 1e300)
            climb.log.martialArts = MartialArtsDetails(classType: .sparring, sparringRounds: .max, roundsBeforeGassed: .min)
            let app = try Today.setUp { try $0.save([climb]) }
            let screen = try Self.activity(app, climb.id)
            #expect(
                screen.averageBpm == nil && screen.distance == nil
                    && screen.martial == MartialView(classType: "Sparring", rounds: 1000, gassedAfter: 0))
        }
    }
}
