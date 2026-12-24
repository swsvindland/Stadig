import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// The mobility tests and the conditioning benchmark (`SheetSuite`).
    @Suite("Today's check-in")
    struct CheckInSheetTests: SheetSuite {
        static func request(
            save: Bool = false, _ changed: String? = nil, test: String? = nil, benchmark: String? = nil, text: String? = nil, record: Bool? = nil,
            draft: CheckInDraftView? = nil
        ) -> CheckInRequest {
            CheckInRequest(save: save, changed: changed, test: test, benchmark: benchmark, text: text, record: record, draft: draft)
        }

        @discardableResult
        static func checkIn(_ app: LiftApp, _ request: CheckInRequest = request(), at millis: Int64 = now) throws -> CheckInScreen {
            try decoded(app.checkInJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: Today.oslo))
        }

        /// The check-in on another benchmark than the one it opened on.
        static func on(_ benchmark: EnduranceBenchmark, _ app: LiftApp) throws -> CheckInDraftView {
            try checkIn(app, request("benchmark", benchmark: benchmark.rawValue, draft: checkIn(app).draft)).draft
        }

        static func typed(_ app: LiftApp, _ text: String, _ draft: CheckInDraftView, at millis: Int64 = now) throws -> CheckInScreen {
            try checkIn(app, request("value", text: text, draft: draft), at: millis)
        }

        static func saved(_ app: LiftApp, _ draft: CheckInDraftView, at millis: Int64 = now) throws -> CheckInScreen {
            try checkIn(app, request(save: true, draft: draft), at: millis)
        }

        /// The draft with a test's entry changed.
        static func entry(_ test: MobilityTest, _ draft: CheckInDraftView, _ change: (inout MobilityEntryView) -> Void) throws -> CheckInDraftView {
            let index = try #require(draft.tests.firstIndex { $0.test == test.rawValue })
            return with(draft) { change(&$0.tests[index]) }
        }

        static func view(_ test: MobilityTest, _ screen: CheckInScreen) throws -> MobilityTestView {
            try #require(screen.tests.first { $0.test == test.rawValue })
        }

        static func results(_ app: LiftApp) throws -> [MobilityResult] { try app.database.all(MobilityRecord.self).map(\.result) }
        static func benchmarks(_ app: LiftApp) throws -> [BenchmarkResult] { try app.database.all(BenchmarkRecord.self).map(\.result) }

        @Test func theCheckInOpensOnItsTestsAndTheLastBenchmark() throws {
            let app = try Today.setUp { app in
                var settings = try #require(app.read).settings
                settings.benchmark = .row2k
                settings.updatedAt = Self.date(Self.now + 1)
                try app.save([settings])
            }
            let sheet = try Self.checkIn(app)
            let six = MobilityTest.current.map(\.rawValue)
            #expect(sheet.tests.map(\.test) == six && sheet.draft.tests.map(\.test) == six)
            #expect(sheet.tests == MobilityTest.current.map { MobilityTestView(MobilityTestDraft($0)) })
            #expect(sheet.draft.benchmark == "row2k" && sheet.benchmarkMeasure == "timeSeconds")
            #expect(sheet.draft.minutes == 8 && sheet.draft.seconds == 0 && sheet.draft.benchmarkValue == nil)
            #expect(sheet.benchmarks == EnduranceBenchmark.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: $0.instructions) })
            #expect(sheet.minutes == Bounds(lower: 3, upper: 29, step: 1) && sheet.seconds == Bounds(lower: 0, upper: 59, step: 1))
            #expect(!sheet.canSave && !sheet.recorded && !sheet.benchmarkRefused && sheet.refusedNews == 0 && sheet.done == nil)
        }

        /// Every answer has an id for each test, the same ones each time, and a request that leaves one out is refused: a fresh id would be
        /// a second row at the second save.
        @Test func everyTestsIDIsCarried() throws {
            let app = try Today.setUp()
            let opened = try Self.checkIn(app).draft
            #expect(Set(opened.ids.keys) == Set(MobilityTest.current.map(\.rawValue)) && Set(opened.ids.values).count == 6)
            #expect(opened.ids.values.allSatisfy { UUID(uuidString: $0) != nil })
            let rated = try Self.checkIn(app, Self.request(draft: try Self.entry(.toeTouch, opened) { $0.rating = 2 }))
            #expect(rated.draft.ids == opened.ids && rated.draft.benchmarkID == opened.benchmarkID)
            var calls: [(String, () throws -> Void)] = []
            for test in MobilityTest.current {
                for save in [false, true] {
                    calls.append(
                        (
                            test.rawValue,
                            { try Self.checkIn(app, Self.request(save: save, draft: Self.with(rated.draft) { $0.ids[test.rawValue] = nil })) }
                        ))
                }
            }
            try Self.expectInvalid(app, calls)
            #expect(try Self.results(app).isEmpty)
        }

        /// Metres on the 12-minute bike, as Norwegian and Arabic keyboards type them.
        @Test(arguments: ["5400,5", "٥٤٠٠٫٥", "5400.5", " 5400,5 "]) func aCommaValueReadsInEveryScript(_ text: String) throws {
            let app = try Today.setUp()
            let screen = try Self.typed(app, text, try Self.on(.bike12min, app))
            #expect(screen.draft.benchmarkValue == 5400.5 && !screen.benchmarkRefused && screen.recorded && screen.canSave)
            #expect(screen.benchmarkMeasure == "distanceMeters")
            // Cleared, there's nothing to save again.
            let cleared = try Self.typed(app, "", screen.draft)
            #expect(cleared.draft.benchmarkValue == nil && !cleared.recorded && !cleared.canSave && !cleared.benchmarkRefused)
        }

        @Test func aRefusedValueKeepsTheDraft() throws {
            let app = try Today.setUp()
            let nine = try Self.typed(app, "9", try Self.on(.bike12min, app))
            let refused = try Self.typed(app, "12,5,0", nine.draft)
            #expect(refused.benchmarkRefused && refused.draft.benchmarkValue == 9 && refused.refusedNews == nine.refusedNews + 1)
            // Something else changed since, it's still to be put right; typed again, it is.
            let rated = try Self.checkIn(app, Self.request(draft: try Self.entry(.toeTouch, refused.draft) { $0.rating = 1 }))
            #expect(rated.benchmarkRefused && rated.refusedNews == refused.refusedNews)
            let put = try Self.typed(app, "12,5", rated.draft)
            #expect(!put.benchmarkRefused && put.draft.benchmarkValue == 12.5 && put.draft.tests == rated.draft.tests)
        }

        /// The session's rule (`LiftApp.Refusals`): the first Save over a refused number saves nothing and says why, and so does the second
        /// tap of a double one. The next, half a second or more later, saves what shows.
        @Test func aSaveOverARefusedNumberWaitsOnce() throws {
            let app = try Today.setUp()
            let nine = try Self.typed(app, "9", try Self.on(.bike12min, app))
            let refused = try Self.typed(app, "12,5,0", nine.draft)
            let before = app.revision
            // Save came with the number, in the queue behind it: it has just been said.
            var held = try Self.saved(app, refused.draft, at: Self.now + 20)
            #expect(held.done == nil && held.benchmarkRefused && held.refusedNews == refused.refusedNews)
            held = try Self.saved(app, refused.draft, at: Self.now + 300)
            #expect(try held.done == nil && app.revision == before && Self.benchmarks(app).isEmpty)
            let done = try Self.saved(app, refused.draft, at: Self.now + 700)
            #expect(try done.done != nil && !done.benchmarkRefused && Self.benchmarks(app).map(\.value) == [9])

            // Long after it was refused, the first Save is held too, and says it again.
            let other = try Self.typed(app, "x", try Self.typed(app, "8", try Self.on(.bike12min, app)).draft)
            let late = try Self.saved(app, other.draft, at: Self.now + 60_000)
            #expect(late.done == nil && late.refusedNews == other.refusedNews + 1)
        }

        /// What was refused belongs to the check-in it was typed in, and to the benchmark.
        @Test func aRefusalGoesWithItsNumber() throws {
            let app = try Today.setUp()
            let refused = try Self.typed(app, "x", try Self.on(.bike12min, app))
            #expect(refused.benchmarkRefused)
            #expect(try !Self.checkIn(app).benchmarkRefused, "another check-in")
            let again = try Self.typed(app, "x", try Self.on(.bike12min, app))
            let same = try Self.checkIn(app, Self.request("benchmark", benchmark: "bike12min", draft: again.draft))
            #expect(same.benchmarkRefused, "the one it was, picked again")
            let stairs = try Self.checkIn(app, Self.request("benchmark", benchmark: "stairs10min", draft: same.draft))
            #expect(!stairs.benchmarkRefused)
            let floors = try Self.typed(app, "x", stairs.draft)
            #expect(try !Self.checkIn(app, Self.request("record", record: false, draft: floors.draft)).benchmarkRefused, "said not to record it")
        }

        @Test func painWithoutAResultCantSave() throws {
            let app = try Today.setUp()
            let draft = try Self.entry(.hip9090, try Self.checkIn(app).draft) { $0.painful = true }
            let hurt = try Self.checkIn(app, Self.request(draft: draft))
            #expect(try !hurt.canSave && Self.view(.hip9090, hurt).needsResult)
            #expect(try Self.saved(app, draft).done == nil && Self.results(app).isEmpty)
            // The lowest rating is a result.
            let rated = try Self.saved(app, try Self.entry(.hip9090, draft) { $0.rating = 0 })
            #expect(rated.done != nil)
            let result = try #require(try Self.results(app).first)
            #expect(result.test == .hip9090 && result.value == 0 && result.painful && result.day == Today.december(16))
        }

        @Test func aHoldIsTimedBySwiftsClock() throws {
            let app = try Today.setUp()
            let squat = MobilityTest.deepSquatHold
            var screen = try Self.checkIn(app, Self.request("holdStart", test: squat.rawValue, draft: try Self.checkIn(app).draft))
            var view = try Self.view(squat, screen)
            #expect(view.holdStartedMillis == Self.now && view.holdEndsAtMillis == Self.now + 60_000 && !view.hasResult && !screen.canSave)
            // A second tap on Start doesn't set it back, and while it runs nothing saves, a rating beside it included.
            screen = try Self.checkIn(app, Self.request("holdStart", test: squat.rawValue, draft: screen.draft), at: Self.now + 5_000)
            #expect(try Self.view(squat, screen).holdStartedMillis == Self.now)
            let rated = try Self.entry(.toeTouch, screen.draft) { $0.rating = 1 }
            #expect(try Self.saved(app, rated, at: Self.now + 6_000).done == nil)
            // Stopped late, with the phone locked, it's the longest hold that counts.
            screen = try Self.checkIn(app, Self.request("holdStop", test: squat.rawValue, draft: rated), at: Self.now + 90_000)
            view = try Self.view(squat, screen)
            #expect(view.heldSeconds == 60 && view.holdEndsAtMillis == nil && screen.canSave)
            // Again takes it afresh.
            screen = try Self.checkIn(app, Self.request("holdStart", test: squat.rawValue, draft: screen.draft), at: Self.now + 100_000)
            #expect(try Self.view(squat, screen).heldSeconds == nil && !screen.canSave)
            screen = try Self.checkIn(app, Self.request("holdStop", test: squat.rawValue, draft: screen.draft), at: Self.now + 141_900)
            #expect(try Self.saved(app, screen.draft, at: Self.now + 150_000).done != nil)
            #expect(try Self.results(app).first { $0.test == squat }?.value == 41 && Self.results(app).count == 2)
        }

        @Test func aTimeIsMinutesAndSeconds() throws {
            let app = try Today.setUp()
            let draft = Self.with(try Self.on(.row2k, app)) {
                $0.minutes = 7
                $0.seconds = 32
            }
            // A time always reads something, so it's only kept when it's said to be.
            #expect(try !Self.checkIn(app, Self.request(draft: draft)).canSave)
            let recorded = try Self.checkIn(app, Self.request("record", record: true, draft: draft))
            #expect(recorded.recorded && recorded.canSave)
            #expect(try Self.saved(app, recorded.draft).done != nil)
            #expect(try Self.benchmarks(app).map(\.value) == [452] && Self.benchmarks(app).first?.benchmark == .row2k)
            // Out of range, it's kept in it.
            let wild = try Self.checkIn(
                app,
                Self.request(
                    draft: Self.with(draft) {
                        $0.minutes = 90
                        $0.seconds = -1
                    }))
            #expect(wild.draft.minutes == 29 && wild.draft.seconds == 0)
        }

        @Test func changingTheBenchmarkClearsItsValue() throws {
            let app = try Today.setUp()
            let floors = try Self.typed(app, "80", try Self.on(.stairs10min, app))
            // The one it was, picked again, keeps it.
            #expect(try Self.checkIn(app, Self.request("benchmark", benchmark: "stairs10min", draft: floors.draft)).draft == floors.draft)
            let bike = try Self.checkIn(app, Self.request("benchmark", benchmark: "bike12min", draft: floors.draft))
            #expect(bike.draft.benchmark == "bike12min" && bike.draft.benchmarkValue == nil && !bike.canSave)
            let rowed = try Self.checkIn(app, Self.request("record", record: true, draft: try Self.on(.row2k, app)))
            #expect(try !Self.checkIn(app, Self.request("benchmark", benchmark: "run2_4k", draft: rowed.draft)).recorded)
        }

        @Test func recordItOffClearsTheValue() throws {
            let app = try Today.setUp()
            let floors = try Self.typed(app, "80", try Self.on(.stairs10min, app))
            let off = try Self.checkIn(app, Self.request("record", record: false, draft: floors.draft))
            #expect(off.draft.benchmarkValue == nil && !off.recorded)
            // On, with nothing typed, there's still nothing to record, and the switch says so.
            #expect(try !Self.checkIn(app, Self.request("record", record: true, draft: off.draft)).recorded)
        }

        @Test func aCheckInSavedTwiceWritesTheSameRows() throws {
            let app = try Today.setUp()
            var draft = try Self.typed(app, "80", try Self.on(.stairs10min, app)).draft
            draft = try Self.entry(.toeTouch, draft) { $0.rating = 3 }
            draft = try Self.entry(.openBook, draft) { $0.rating = 1 }
            for millis in [0, 300] as [Int64] { #expect(try Self.saved(app, draft, at: Self.now + millis).done != nil) }
            let results = try Self.results(app)
            #expect(results.count == 2)
            for result in results { #expect(result.id.uuidString == draft.ids[result.test.rawValue], "\(result.test)") }
            #expect(try Self.benchmarks(app).map(\.id.uuidString) == [draft.benchmarkID])
            #expect(try app.database.all(MobilityRecord.self).allSatisfy { $0.updatedAt == Self.date(Self.now + 300) })
        }

        /// The tests are kept and the benchmark isn't. Saved again, the tests are the rows they were.
        @Test func aCheckInThatFailsPartWayCanBeSavedAgain() throws {
            let app = try Today.setUp()
            let draft = try Self.entry(.toeTouch, try Self.typed(app, "80", try Self.on(.stairs10min, app)).draft) { $0.rating = 3 }
            app.beforeSave = { type in
                if type == BenchmarkRecord.self { app.database.nextCommitFailure = .database(code: 13, message: "disk full") }
            }
            #expect(throws: LiftCoreError.self) { try Self.saved(app, draft) }
            app.beforeSave = nil
            #expect(try Self.results(app).count == 1 && Self.benchmarks(app).isEmpty)
            #expect(try Self.saved(app, draft, at: Self.now + 5_000).done != nil)
            #expect(try Self.results(app).count == 1 && Self.benchmarks(app).map(\.value) == [80])
        }

        @Test func aNewBenchmarkIsRemembered() throws {
            let app = try Today.setUp()
            #expect(try Self.checkIn(app).draft.benchmark == "stairs10min")
            let draft = try Self.typed(app, "5400", try Self.on(.bike12min, app)).draft
            #expect(try Self.checkIn(app).draft.benchmark == "stairs10min", "only looked at")
            #expect(try Self.saved(app, draft, at: Self.now + 1_000).done != nil)
            let settings = try #require(try app.database.all(LiftSettings.self).first)
            #expect(settings.benchmark == .bike12min && settings.updatedAt == Self.date(Self.now + 1_000) && settings.onboardedAt != nil)
            #expect(try Self.checkIn(app).draft.benchmark == "bike12min")
        }

        @Test func aCheckInRequestThatSaysTooLittleIsRefused() throws {
            let app = try Today.setUp()
            let draft = try Self.checkIn(app).draft
            let squat = MobilityTest.deepSquatHold.rawValue
            let requests: [(String, CheckInRequest)] = [
                ("nothing to save", Self.request(save: true)), ("nothing to change", Self.request("record", record: true)),
                ("an unknown change", Self.request("tape", draft: draft)), ("no benchmark", Self.request("benchmark", draft: draft)),
                ("an unknown benchmark", Self.request("benchmark", benchmark: "swim", draft: draft)),
                ("no text", Self.request("value", draft: draft)),
                ("on or off", Self.request("record", draft: draft)), ("no test", Self.request("holdStart", draft: draft)),
                ("a rated test isn't held", Self.request("holdStop", test: "toeTouch", draft: draft)),
                ("a retired test", Self.request("holdStart", test: "kneeToWall", draft: draft)),
                ("a test missing", Self.request(draft: Self.with(draft) { $0.tests.removeLast() })),
                ("a rating there isn't", Self.request(draft: try Self.entry(.toeTouch, draft) { $0.rating = 5 })),
                ("a benchmark's id", Self.request(draft: Self.with(draft) { $0.benchmarkID = "one" })),
                ("a test's id", Self.request(draft: Self.with(draft) { $0.ids[squat] = "one" })),
                ("a draft's benchmark", Self.request(draft: Self.with(draft) { $0.benchmark = "swim" })),
            ]
            try Self.expectInvalid(app, requests.map { what, request in (what, { try Self.checkIn(app, request) }) })
        }
    }
}
