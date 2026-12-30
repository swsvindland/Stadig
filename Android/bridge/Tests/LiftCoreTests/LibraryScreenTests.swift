import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// The library's list, asked as Kotlin asks. What passes a filter, and in what order, is ExerciseLibrary's `ExerciseFilter`, with tests of
    /// its own: these are that each filter is the one asked for, with the gym and the injuries there are, and what a row says. At noon on
    /// Wednesday 2026-12-16 in Oslo, over the sample lifter, unless a test says otherwise.
    @Suite("The library")
    struct LibraryScreenTests: SheetSuite {
        typealias Plan = PlanScreenTests
        typealias Program = ProgramScreenTests

        static let anything = LibraryRequest(
            query: "", kind: nil, pattern: nil, equipment: nil, muscle: nil, easyOn: nil, inMyGym: false, safe: false, selected: nil)

        static func ask(_ app: LiftApp, at millis: Int64 = now, _ fill: (inout LibraryRequest) -> Void = { _ in }) throws -> LibraryScreen {
            let request = BridgeJSON.string(with(anything, fill))
            return try decoded(app.libraryJSON(requestJSON: request, nowMillis: millis, zoneID: Today.oslo))
        }

        static let knee = Injury(parts: [InjuredPart(.knee, side: .left)], severity: .moderate)

        /// The sample lifter in a gym with little in it, with a bad knee.
        static func limited() throws -> LiftApp {
            let app = try Plan.seeded()
            _ = try ask(app)
            var gym = try #require(app.read).gym
            (gym.equipment, gym.apparatus) = ([.dumbbell, .bodyweight, .cable], [.bench])
            gym.updatedAt = date(now)
            try app.save([gym])
            try app.save([Today.lifeMode(.injury(knee), 10, nil)])
            _ = try ask(app)
            return app
        }

        // MARK: The filters

        @Test func eachFilterAsIOS() throws {
            let app = try Self.limited()
            let all = app.catalog.all
            let gym = try #require(app.read).gym.availability
            func check(_ what: String, _ filter: ExerciseFilter, query: String = "", _ fill: (inout LibraryRequest) -> Void) throws {
                let screen = try Self.ask(app) {
                    $0.query = query
                    fill(&$0)
                }
                let expected = filter.apply(to: all, query: query).map(\.id)
                #expect(screen.rows.map(\.id) == expected && screen.shown == expected.count && screen.total == all.count, "\(what)")
            }
            try check("nothing picked", ExerciseFilter()) { _ in }
            #expect(try Self.ask(app).rows.count == all.count)
            for kind in ExerciseKind.allCases { try check("\(kind)", ExerciseFilter(kind: kind)) { $0.kind = kind.rawValue } }
            for pattern in MovementPattern.allCases { try check("\(pattern)", ExerciseFilter(pattern: pattern)) { $0.pattern = pattern.rawValue } }
            for one in Equipment.allCases { try check("\(one)", ExerciseFilter(equipment: one)) { $0.equipment = one.rawValue } }
            for muscle in Muscle.allCases { try check("\(muscle)", ExerciseFilter(muscle: muscle)) { $0.muscle = muscle.rawValue } }
            for joint in Joint.allCases { try check("\(joint)", ExerciseFilter(easyOn: joint)) { $0.easyOn = joint.rawValue } }
            try check("in my gym", ExerciseFilter(availability: gym)) { $0.inMyGym = true }
            try check("safe", ExerciseFilter(injuries: [Self.knee])) { $0.safe = true }
            #expect(try Self.ask(app) { $0.inMyGym = true }.shown < all.count && Self.ask(app) { $0.safe = true }.shown < all.count)
            try check("typed", ExerciseFilter(), query: "row") { _ in }
            try check("typed and picked", ExerciseFilter(kind: .strength, equipment: .cable, muscle: .lats, availability: gym), query: "pull") {
                ($0.kind, $0.equipment, $0.muscle, $0.inMyGym) = ("strength", "cable", "lats", true)
            }
            try check("everything", ExerciseFilter(kind: .strength, easyOn: .knee, availability: gym, injuries: [Self.knee]), query: "press") {
                ($0.kind, $0.easyOn, $0.inMyGym, $0.safe) = ("strength", "knee", true, true)
            }
        }

        /// The movements and the equipment go by the kind picked, so no menu has one with nothing behind it.
        @Test func theMenusFollowTheKind() throws {
            let app = try Plan.seeded()
            let any = try Self.ask(app)
            #expect(any.kinds.map(\.id) == ExerciseKind.allCases.map(\.rawValue) && any.kinds.map(\.label) == ExerciseKind.allCases.map(\.label))
            #expect(any.muscles.map(\.id) == Muscle.allCases.map(\.rawValue) && any.joints.map(\.id) == Joint.allCases.map(\.rawValue))
            #expect(any.joints.first { $0.id == "knee" } == ChoiceOption(id: "knee", label: "Knee", detail: "knee"))
            for kind in ExerciseKind.allCases {
                let screen = try Self.ask(app) { $0.kind = kind.rawValue }
                let of = app.catalog.all.filter { $0.kind == kind }
                #expect(Set(screen.patterns.map(\.id)) == Set(of.map(\.pattern.rawValue)), "\(kind)")
                #expect(Set(screen.equipment.map(\.id)) == Set(of.map(\.equipment.rawValue)), "\(kind)")
                #expect(screen.kinds == any.kinds && screen.muscles == any.muscles && screen.joints == any.joints, "\(kind)")
            }
            // What else is picked doesn't narrow them, as on iOS.
            #expect(try Self.ask(app) { ($0.pattern, $0.query) = ("squat", "zzz") }.patterns == any.patterns)
        }

        // MARK: The one beside the list

        @Test func aPickedOneFilteredOutStaysPicked() throws {
            let app = try Plan.seeded()
            let squat = "barbell-back-squat"
            #expect(try Self.ask(app) { $0.selected = squat }.selectedIsShown)
            let without = try Self.ask(app) { ($0.selected, $0.kind) = (squat, "conditioning") }
            #expect(!without.selectedIsShown && !without.rows.isEmpty && !without.rows.contains { $0.id == squat })
            #expect(try ExerciseScreenTests.page(app, squat).exerciseID == squat, "its page is there whatever the list has")
            #expect(try !Self.ask(app).selectedIsShown && !Self.ask(app) { $0.selected = "nothing-of-the-kind" }.selectedIsShown)
        }

        // MARK: A row

        @Test func aRowSaysWhereItsExerciseStands() throws {
            let app = try Plan.seeded()
            let block = try #require(try Program.desk(app).days.first?.rows.first).exerciseID
            let aside = "front-squat"
            try app.save([Today.lifeMode(.injury(Self.knee), 10, nil)])
            try PlanAnswersTests.answer(app, "setAside") { $0.exerciseID = aside }
            let rows = Dictionary(uniqueKeysWithValues: try Self.ask(app).rows.map { ($0.id, $0) })
            #expect(rows.values.filter(\.inBlock).count == (try Plan.block(app).exerciseIDs.count) && rows[block]?.inBlock == true)
            #expect(rows.values.filter(\.aside).map(\.id) == [aside])
            for exercise in app.catalog.all {
                let row = try #require(rows[exercise.id])
                #expect(row.name == exercise.name && row.kindLine == exercise.kindLine)
                #expect(row.ruledOut == Self.knee.excludes(exercise), "\(exercise.id)")
                let page = ExerciseStanding(
                    exercise, block: try Plan.block(app), settings: try #require(app.read).settings, lifeModes: try #require(app.read).lifeModes,
                    today: Today.december(16))
                #expect(row.action == page.action?.rawValue, "\(exercise.id)")
            }
            #expect(rows[aside]?.action == "allowBack" && rows[block]?.action == "setAside" && Set(rows.values.map(\.action)).contains(nil))
            #expect(rows.values.contains { $0.ruledOut })
        }

        /// With nobody set up it's the library alone, in the gym somebody would begin with.
        @Test func beforeSetupItsTheLibraryAlone() throws {
            let app = try LiftApp(path: "", inMemory: true)
            let screen = try Self.ask(app)
            #expect(screen.shown == app.catalog.all.count && !screen.rows.contains { $0.inBlock || $0.aside || $0.ruledOut })
            #expect(try Self.ask(app) { $0.safe = true }.shown == screen.shown)
        }

        // MARK: The call

        @Test func aFilterThereIsntIsRefused() throws {
            let app = try Plan.seeded()
            func wrong(_ fill: @escaping (inout LibraryRequest) -> Void) -> () throws -> Void { { _ = try Self.ask(app, fill) } }
            try Self.expectInvalid(
                app,
                [
                    ("no such kind", wrong { $0.kind = "lifting" }), ("no such movement", wrong { $0.pattern = "" }),
                    ("no such equipment", wrong { $0.equipment = "Cable" }), ("no such muscle", wrong { $0.muscle = "biceps brachii" }),
                    ("no such joint", wrong { $0.easyOn = "knees" }),
                    ("not a request", { _ = try app.libraryJSON(requestJSON: "{}", nowMillis: Self.now, zoneID: Today.oslo) }),
                ])
        }

        @Test func theFirstCallClosesAnOldSession() throws {
            try Self.expectClosesAnOldSession([("the library", { _ = try Self.ask($0, at: $1) })])
        }
    }
}
