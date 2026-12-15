import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// What the session's menus and sheets do, through the bridge, over `LiveSessionTests`' lifter (4 days, 60 minutes, Monday
    /// 2026-10-19, Oslo): the parts of a rest-pause or drop set, a correction, a swap, the order, the timed and the sauna's controls.
    /// Its plan, Upper A, runs bench press, row and overhead press (each two warm-ups and three sets to find the weight on, the last
    /// two with one fewer) and then conditioning.
    @Suite("The session's tools")
    struct LiveSessionToolsTests {
        typealias Session = LiveSessionTests

        /// 60 minutes with a sauna: the plan has a mobility block and the sauna after the lifts.
        static var withSauna: OnboardingAnswers {
            var answers = TodayScreenTests.answers
            answers.rooms = ["sauna"]
            answers.minutesPerSession = 60
            return answers
        }

        @discardableResult
        static func debug(
            _ app: LiftApp, start: Bool = true, at point: String? = nil, sauna: Bool = false, millis: Int64 = Session.monday,
            zone: String = Session.oslo
        ) throws -> AppStatus {
            let arguments = DebugSession(startSession: start, sessionAt: point, gymSauna: sauna)
            return try JSONDecoder().decode(
                AppStatus.self,
                from: Data(app.debugSession(argumentsJSON: BridgeJSON.string(arguments), nowMillis: millis, zoneID: zone).utf8))
        }

        static func swapOptions(_ app: LiftApp, item: String, query: String = "") throws -> SwapScreen {
            let request = SwapRequest(itemID: item, query: query)
            return try JSONDecoder().decode(
                SwapScreen.self,
                from: Data(app.swapJSON(requestJSON: BridgeJSON.string(request), nowMillis: Session.monday, zoneID: Session.oslo).utf8))
        }

        static func session(_ app: LiftApp) throws -> LiveSession { try #require(app.live) }

        static func increments(_ app: LiftApp, _ id: String) throws -> GymIncrements {
            let snapshot = try #require(app.read?.snapshot)
            return snapshot.gymForToday.increments(for: app.catalog.resolve(id))
        }

        /// Logs the rated set in front orange and returns the screen after, with the ids the set had.
        static func logRated(_ app: LiftApp, from screen: LiveSessionScreen, clock: inout Int) throws -> (
            screen: LiveSessionScreen, item: String, set: String
        ) {
            let rated = try Session.toRatedSet(app, from: screen, clock: &clock)
            let logger = try Session.logger(rated)
            clock += 1
            let after = try Session.send(app, Session.request("log", set: logger.setID, rating: "orange"), at: Session.at(clock))
            return (after, logger.itemID, logger.setID)
        }

        // MARK: Styled sets

        @Test func aDropsLoadIsReadAsTheExercisesBasisWordsIt() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            try Self.debug(app, at: "drop-set")
            var logger = try Session.logger(try Session.send(app, Session.request("show")))
            let unit = try #require(logger.load?.unit)
            // A plain weight: each drop reads as the same kind of load as the first set's, in the gym's unit.
            var drops = try #require(logger.parts).parts
            #expect(!drops.isEmpty && drops.allSatisfy { $0.amount != nil && $0.load == LoadView(kind: .external, amount: $0.amount, unit: unit) })
            // The same drops on an assisted exercise and on a bodyweight-plus one: what the basis says, from the same weight.
            for (basis, kind) in [(LoadBasis.assisted, LoadView.Kind.assisted), (.bodyweightPlus, .added), (.perHand, .perHand)] {
                let exercise = try #require(app.catalog.all.first { $0.loadBasis == basis })
                let position = try #require(app.live?.current?.item)
                app.live?.items[position].exerciseID = exercise.id
                logger = try Session.logger(try Session.send(app, Session.request("show")))
                drops = try #require(logger.parts).parts
                #expect(!drops.isEmpty, "\(exercise.id)")
                for drop in drops {
                    let amount = try #require(drop.amount)
                    #expect(drop.load == LoadView(kind: kind, amount: amount, unit: unit), "\(exercise.id)")
                }
            }
            // A burst has no weight to read.
            try Self.debug(app, at: "rest-pause")
            logger = try Session.logger(try Session.send(app, Session.request("show")))
            let bursts = try #require(logger.parts).parts
            #expect(!bursts.isEmpty && bursts.allSatisfy { $0.amount == nil && $0.load == nil })
        }

        @Test func aDropSetsDropsFollowItsWeight() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            try Self.debug(app, at: "drop-set")
            var screen = try Session.send(app, Session.request("show"))
            var logger = try Session.logger(screen)
            let first = try #require(logger.parts)
            #expect(first.style == "dropSet" && first.parts.count == 2 && first.parts.allSatisfy(\.guess))
            let curl = try Self.increments(app, "seated-leg-curl")
            // One drop's reps changed by hand: it is no longer a guess, and a new weight leaves it be.
            screen = try Session.send(app, Session.request("partReps", set: logger.setID, step: 1, part: 0))
            logger = try Session.logger(screen)
            let touched = try #require(logger.parts?.parts[0])
            #expect(touched.reps == first.parts[0].reps + 1 && !touched.guess && logger.parts?.parts[1].guess == true)
            // Two steps up: the weight and the drops under it.
            let start = try #require(logger.load?.amount)
            for _ in 0..<2 {
                screen = try Session.send(app, Session.request("load", set: logger.setID, step: 1))
                logger = try Session.logger(screen)
            }
            let expected = curl.step(curl.step(start, direction: 1), direction: 1)
            let kg = try #require(logger.load?.amount)
            #expect(kg == expected && kg > start)
            let parts = try #require(logger.parts)
            #expect(parts.parts.map(\.amount) == SetStyles.dropLoads(from: kg, increments: curl))
            #expect(parts.parts.allSatisfy { ($0.amount ?? .infinity) < kg })
            #expect(parts.parts[0].reps == touched.reps && !parts.parts[0].guess)
            #expect(parts.parts[1].guess)
            // A drop's weight steps through the gym's steps by itself, and a typed one is read whole.
            let second = try #require(parts.parts[1].amount)
            screen = try Session.send(app, Session.request("partLoad", set: logger.setID, step: -1, part: 1))
            #expect(try Session.logger(screen).parts?.parts[1].amount == curl.step(second, direction: -1))
            screen = try Session.send(app, Session.request("typePartLoad", set: logger.setID, text: "12,5", part: 1))
            #expect(try Session.logger(screen).parts?.parts[1].amount == 12.5)
            screen = try Session.send(app, Session.request("typePartLoad", set: logger.setID, text: "1e2", part: 1))
            #expect(screen.typedInvalid)
            #expect(try Session.logger(screen).parts?.parts[1].amount == 12.5)
            screen = try Session.send(app, Session.request("typePartReps", set: logger.setID, text: "11", part: 1))
            #expect(try Session.logger(screen).parts?.parts[1].reps == 11)
            // A part that isn't there changes nothing; one that isn't named is a request that can't be read.
            let revision = screen.status.revision
            let partsBefore = try Session.logger(screen).parts
            screen = try Session.send(app, Session.request("partReps", set: logger.setID, step: 1, part: 2))
            #expect(try Session.logger(screen).parts == partsBefore && screen.status.revision == revision)
            #expect(throws: LiftCoreError.invalidRequest("A part action names its part")) {
                try Session.send(app, Session.request("partReps", set: logger.setID, step: 1))
            }
        }

        @Test func aBurstCanBeAddedUpToTheLimit() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            try Self.debug(app, at: "rest-pause")
            var screen = try Session.send(app, Session.request("show"))
            var logger = try Session.logger(screen)
            func parts() throws -> PartsView { try #require(try Session.logger(screen).parts) }
            #expect(try parts().style == "restPause" && parts().parts.count == SetStyles.plannedBursts)
            #expect(try parts().canAddBurst && parts().canRemoveBurst)
            let planned = try parts().parts
            for count in (SetStyles.plannedBursts + 1)...SetStyles.maxBursts {
                screen = try Session.send(app, Session.request("addBurst", set: logger.setID))
                #expect(try parts().parts.count == count)
            }
            // At the limit: nothing more, and the answer says so.
            #expect(try parts().canAddBurst == false)
            let atLimit = try parts()
            screen = try Session.send(app, Session.request("addBurst", set: logger.setID))
            #expect(try parts() == atLimit)
            // The burst added is at the set's weight and the last one's reps.
            #expect(atLimit.parts.last?.reps == planned.last?.reps && atLimit.parts.last?.amount == nil)
            screen = try Session.send(app, Session.request("removeBurst", set: logger.setID))
            #expect(try parts().parts.count == SetStyles.maxBursts - 1 && parts().canAddBurst)
            for _ in 0..<(SetStyles.maxBursts - 1) { screen = try Session.send(app, Session.request("removeBurst", set: logger.setID)) }
            #expect(try parts().parts.isEmpty && parts().canRemoveBurst == false && parts().empty == "noBursts")
            // Nothing to take off.
            let none = try parts()
            screen = try Session.send(app, Session.request("removeBurst", set: logger.setID))
            #expect(try parts() == none)
            // A drop set has no bursts to add.
            let other = try TodayScreenTests.seeded(in: try TodayScreenTests.makeFolder())
            try Self.debug(other, at: "drop-set")
            logger = try Session.logger(try Session.send(other, Session.request("show")))
            let before = try #require(logger.parts)
            screen = try Session.send(other, Session.request("addBurst", set: logger.setID))
            #expect(try parts() == before && before.canAddBurst == false)
        }

        // MARK: Correcting a logged set

        @Test func theCorrectionKeepsItsNumbersUntilSaved() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            var clock = 0
            let (rest, item, set) = try Self.logRated(app, from: start, clock: &clock)
            let logged = try #require(try Self.session(app).items.flatMap(\.sets).first { $0.id.uuidString == set }?.logged)
            let bench = try Self.increments(app, logged.exerciseID)
            let revision = rest.status.revision
            let file = try Data(contentsOf: Session.liveFile(folder))

            var screen = try Session.send(app, Session.request("editOpen", set: set, item: item), at: Session.at(clock + 1))
            var edit = try #require(screen.edit)
            #expect(edit.itemID == item && edit.setID == set && edit.kind == "rated" && edit.rating == "orange")
            #expect(edit.name == app.catalog.resolve(logged.exerciseID).name && edit.loadTitle == "weight" && edit.parts == nil)
            #expect(edit.reps == logged.reps && edit.load?.amount == logged.loadKg)
            for _ in 0..<2 { screen = try Session.send(app, Session.request("reps", set: set, step: -1, draft: "edit")) }
            screen = try Session.send(app, Session.request("load", set: set, step: 1, draft: "edit"))
            screen = try Session.send(app, Session.request("editRating", set: set, rating: "red"))
            #expect(throws: LiftCoreError.unknownRating("purple")) {
                try Session.send(app, Session.request("editRating", set: set, rating: "purple"))
            }
            // Swift holds the numbers: a screen made again finds them as they were, and nothing is saved yet.
            screen = try Session.send(app, Session.request("show"), at: Session.at(clock + 2))
            edit = try #require(screen.edit)
            #expect(edit.reps == logged.reps - 2 && edit.rating == "red")
            #expect(edit.load?.amount == bench.step(logged.loadKg, direction: 1))
            #expect(screen.status.revision == revision)
            #expect(try Data(contentsOf: Session.liveFile(folder)) == file)
            #expect(try Self.session(app).items.flatMap(\.sets).first { $0.id.uuidString == set }?.logged == logged)
            // A second tap on the same set keeps the numbers already changed.
            screen = try Session.send(app, Session.request("editOpen", set: set, item: item), at: Session.at(clock + 3))
            #expect(screen.edit?.reps == logged.reps - 2)

            // Typed numbers read whole, and a slip leaves the numbers as they were.
            screen = try Session.send(app, Session.request("typeReps", set: set, text: "9", draft: "edit"))
            #expect(screen.edit?.reps == 9 && screen.typedInvalid == false)
            screen = try Session.send(app, Session.request("typeLoad", set: set, text: "82,5,0", draft: "edit"))
            #expect(screen.typedInvalid && screen.edit?.load?.amount == bench.step(logged.loadKg, direction: 1))
            screen = try Session.send(app, Session.request("typeLoad", set: set, text: "47,5", draft: "edit"))
            #expect(screen.edit?.load?.amount == 47.5)

            // Save: what the engine does with those numbers, written before the answer, the correction closed.
            let before = try Self.session(app)
            let snapshot = try #require(app.read?.snapshot)
            let at = Session.at(clock + 4)
            screen = try Session.send(app, Session.request("editSave", set: set, item: item), at: at)
            var expected = before
            let index = try #require(before.items.firstIndex { $0.id.uuidString == item })
            let setIndex = try #require(before.items[index].sets.firstIndex { $0.id.uuidString == set })
            expected.edit(
                item: index, set: setIndex, reps: 9, loadKg: 47.5, rating: .red, parts: nil,
                environment: try #require(snapshot.environment()), now: Date(timeIntervalSince1970: Double(at) / 1000))
            #expect(screen.edit == nil)
            #expect(try Self.session(app) == expected)
            let saved = try #require(try Self.session(app).items[index].sets[setIndex].logged)
            #expect(saved.reps == 9 && saved.loadKg == 47.5 && saved.rating == .red)
            #expect(screen.status.revision == revision + 1)
            guard case .open(let onDisk) = LiveSessionFile.read(Session.liveFile(folder), now: Date(timeIntervalSince1970: Double(at) / 1000)) else {
                Issue.record("The live file didn't hold the session")
                return
            }
            #expect(onDisk.items[index].sets[setIndex].logged == saved)
            // A second Save, from a double tap, is no correction.
            let again = try Session.send(app, Session.request("editSave", set: set, item: item), at: Session.at(clock + 5))
            #expect(again.status.revision == screen.status.revision)
        }

        @Test func editCancelChangesNothing() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            var clock = 0
            let (rest, item, set) = try Self.logRated(app, from: start, clock: &clock)
            let before = try Self.session(app)
            let file = try Data(contentsOf: Session.liveFile(folder))
            var screen = try Session.send(app, Session.request("editOpen", set: set, item: item), at: Session.at(clock + 1))
            let original = try #require(screen.edit?.reps)
            screen = try Session.send(app, Session.request("reps", set: set, step: 1, draft: "edit"))
            screen = try Session.send(app, Session.request("editRating", set: set, rating: "green"))
            #expect(screen.edit?.reps == original + 1)
            screen = try Session.send(app, Session.request("editCancel", set: set, item: item), at: Session.at(clock + 2))
            #expect(screen.edit == nil && screen.status.revision == rest.status.revision)
            #expect(try Self.session(app) == before && Data(contentsOf: Session.liveFile(folder)) == file)
            // Opened again, it starts from what was logged, not from what was cancelled.
            screen = try Session.send(app, Session.request("editOpen", set: set, item: item), at: Session.at(clock + 3))
            #expect(screen.edit?.reps == original && screen.edit?.rating == "orange")
            // Undo takes the set back: a correction of a set that isn't logged any more goes with it.
            screen = try Session.send(app, Session.request("undo", set: set), at: Session.at(clock + 4))
            #expect(screen.edit == nil)
        }

        @Test func theCorrectionTitlesItsLoadAsWeightWhateverTheBasis() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            var clock = 0
            let (_, item, set) = try Self.logRated(app, from: start, clock: &clock)
            // The set as done on each kind of load, as a swap since would leave it.
            let basis = app.catalog.all.first { $0.loadBasis == .bodyweightPlus }
            let perHand = app.catalog.all.first { $0.loadBasis == .perHand }
            let assisted = app.catalog.all.first { $0.loadBasis == .assisted }
            let none = app.catalog.all.first { $0.loadBasis == .none && !$0.timed }
            let cases: [(Exercise?, Bool, String?)] = [
                (basis, true, "added"), (perHand, true, "perHand"), (assisted, true, "assisted"), (none, false, nil),
            ]
            for (exercise, hasLoad, kind) in cases {
                let exercise = try #require(exercise)
                let position = try #require(app.live?.items.firstIndex { $0.id.uuidString == item })
                let index = try #require(app.live?.items[position].sets.firstIndex { $0.id.uuidString == set })
                app.live?.items[position].sets[index].logged?.exerciseID = exercise.id
                var screen = try Session.send(app, Session.request("editOpen", set: set, item: item), at: Session.at(clock + 1))
                #expect(screen.edit?.name == exercise.name, "\(exercise.id)")
                #expect(screen.edit?.loadTitle == (hasLoad ? "weight" : nil), "\(exercise.id)")
                #expect((screen.edit?.load != nil) == hasLoad, "\(exercise.id)")
                #expect(screen.edit?.load?.kind.rawValue == kind, "\(exercise.id)")
                screen = try Session.send(app, Session.request("editCancel", set: set, item: item), at: Session.at(clock + 2))
                #expect(screen.edit == nil)
            }
        }

        @Test func aCorrectionNamingAnotherSetChangesNothing() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            var clock = 0
            let (afterA, itemA, setA) = try Self.logRated(app, from: start, clock: &clock)
            // A second logged set, the next one of the same exercise.
            var screen = try Session.send(app, Session.request("restSkip"), at: Session.at(clock + 1))
            let second = try Session.logger(screen)
            #expect(second.setID != setA)
            screen = try Session.send(app, Session.request("log", set: second.setID, rating: "green"), at: Session.at(clock + 2))
            let setB = second.setID
            #expect(try Self.session(app).items.flatMap(\.sets).first { $0.id.uuidString == setB }?.logged != nil)
            _ = afterA

            // A correction open on set A, with its numbers changed.
            screen = try Session.send(app, Session.request("editOpen", set: setA, item: itemA), at: Session.at(clock + 3))
            screen = try Session.send(app, Session.request("reps", set: setA, step: 1, draft: "edit"))
            screen = try Session.send(app, Session.request("load", set: setA, step: 1, draft: "edit"))
            screen = try Session.send(app, Session.request("editRating", set: setA, rating: "red"))
            let open = try #require(screen.edit)
            let before = try Self.session(app)
            let file = try Data(contentsOf: Session.liveFile(folder))
            let revision = screen.status.revision

            // Every correction action, naming set B (and then A's item with B, and B with another item): none touches A's correction.
            let stranger = UUID().uuidString
            let others = [
                Session.request("editSave", set: setB, item: itemA), Session.request("editSave", set: setB),
                Session.request("editRating", set: setB, rating: "green"), Session.request("editCancel", set: setB, item: itemA),
                Session.request("editCancel", set: setB), Session.request("reps", set: setB, step: 1, draft: "edit"),
                Session.request("load", set: setB, step: -1, draft: "edit"), Session.request("typeReps", set: setB, text: "3", draft: "edit"),
                Session.request("typeLoad", set: setB, text: "100", draft: "edit"),
                Session.request("partReps", set: setB, step: 1, draft: "edit", part: 0),
                Session.request("partLoad", set: setB, step: 1, draft: "edit", part: 0),
                Session.request("typePartReps", set: setB, text: "4", draft: "edit", part: 0),
                Session.request("typePartLoad", set: setB, text: "9", draft: "edit", part: 0),
                Session.request("addBurst", set: setB, draft: "edit"), Session.request("removeBurst", set: setB, draft: "edit"),
                Session.request("editSave", set: setA, item: stranger), Session.request("editCancel", set: setA, item: stranger),
            ]
            for request in others {
                let answer = try Session.send(app, request, at: Session.at(clock + 4))
                #expect(answer.edit == open, "\(request.action)")
                #expect(answer.status.revision == revision, "\(request.action)")
                #expect(try Self.session(app) == before && Data(contentsOf: Session.liveFile(folder)) == file, "\(request.action)")
            }
            // And A's own still works afterwards.
            let saved = try Session.send(app, Session.request("editSave", set: setA, item: itemA), at: Session.at(clock + 5))
            #expect(saved.edit == nil && saved.status.revision == revision + 1)
            let logged = try #require(try Self.session(app).items.flatMap(\.sets).first { $0.id.uuidString == setA }?.logged)
            #expect(logged.reps == open.reps && logged.rating == .red)
        }

        @Test func aWarmupHasNoRatingToCorrect() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            let logger = try Session.logger(start)
            #expect(logger.kind == "warmup")
            var screen = try Session.send(app, Session.request("log", set: logger.setID), at: Session.at(1))
            screen = try Session.send(app, Session.request("editOpen", set: logger.setID, item: logger.itemID), at: Session.at(2))
            #expect(screen.edit?.kind == "warmup" && screen.edit?.rating == nil)
            screen = try Session.send(app, Session.request("editRating", set: logger.setID, rating: "red"), at: Session.at(3))
            #expect(screen.edit?.rating == nil)
        }

        // MARK: Swaps

        @Test func swapBeforeAnyWorkWarmsTheNewExerciseUp() throws {
            // A lifter with history: the day's session done, so the lifts have weights to warm up to.
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            try Self.debug(app, at: "summary")
            var screen = try Session.send(app, Session.request("start"), at: Session.at(1))
            let before = try Self.session(app)
            let squat = before.items[0].exerciseID
            #expect(squat != "barbell-bench-press")
            let item = try #require(screen.live?.focus?.itemID)
            screen = try Session.send(app, Session.request("swap", item: item, exercise: "barbell-bench-press"), at: Session.at(2))
            var swapped = try Self.session(app).items[0]
            #expect(swapped.exerciseID == "barbell-bench-press" && swapped.plan.substitutedFor == squat)
            // The bar, a lighter weight, and the work weight itself, the work sets all at it.
            #expect(swapped.sets.map(\.prescription.kind) == [.warmup, .warmup, .warmup, .working, .working, .working])
            #expect(swapped.sets.map(\.prescription.loadKg) == [20, 45, 70, 70, 70, 70])
            #expect(swapped.sets.allSatisfy { $0.logged == nil })
            #expect(screen.live?.focus?.name == app.catalog.resolve("barbell-bench-press").name)
            #expect(screen.live?.focus?.insteadOf == app.catalog.resolve(squat).name)
            // With a set already logged, the swap warms nothing up again.
            let first = try Session.logger(screen)
            screen = try Session.send(app, Session.request("log", set: first.setID), at: Session.at(3))
            screen = try Session.send(app, Session.request("restSkip"), at: Session.at(4))
            screen = try Session.send(app, Session.request("swap", item: item, exercise: "db-bench-press"), at: Session.at(5))
            swapped = try Self.session(app).items[0]
            #expect(swapped.exerciseID == "db-bench-press" && swapped.plan.substitutedFor == squat)
            #expect(swapped.sets.filter { $0.prescription.kind == .warmup }.count == 1 && swapped.sets.first?.logged != nil)
            // An exercise nobody has done finds its weight.
            #expect(swapped.sets.dropFirst().allSatisfy { $0.prescription.kind != .warmup })
        }

        @Test func swapNamesAnExerciseThatIsThere() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let start = try Session.send(app, Session.request("start"))
            let item = try #require(start.live?.focus?.itemID)
            #expect(throws: LiftCoreError.invalidRequest("Unknown exercise 'nothing-like-it'")) {
                try Session.send(app, Session.request("swap", item: item, exercise: "nothing-like-it"))
            }
            #expect(throws: LiftCoreError.invalidRequest("A swap names the exercise to swap to")) {
                try Session.send(app, Session.request("swap", item: item))
            }
            #expect(throws: LiftCoreError.invalidRequest("An action on an exercise names it")) {
                try Session.send(app, Session.request("swap", exercise: "barbell-row"))
            }
            // The exercise it already is, and an exercise whose menu doesn't offer a swap (conditioning), change nothing.
            let before = try Self.session(app)
            _ = try Session.send(app, Session.request("swap", item: item, exercise: before.items[0].exerciseID))
            let conditioning = before.items[3]
            #expect(conditioning.plan.isStrength == false)
            _ = try Session.send(app, Session.request("swap", item: conditioning.id.uuidString, exercise: "barbell-row"))
            #expect(try Self.session(app) == before)
        }

        @Test func theSwapListOffersTheGymsExercises() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            let item = try #require(start.live?.focus?.itemID)
            let screen = try Self.swapOptions(app, item: item)
            let snapshot = try #require(app.read?.snapshot)
            let current = app.catalog.resolve(try Self.session(app).items[0].exerciseID)
            let injuries = try #require(app.read?.analysis).life.injuries
            // The package's own list for this exercise, in its order, each with why it fits.
            let expected = Substitutions.candidates(
                for: current, in: app.catalog.all, availability: snapshot.gymForToday.availability, injuries: injuries,
                avoid: snapshot.settings.avoid, limit: 20)
            #expect(!screen.options.isEmpty && screen.options.count <= 20)
            #expect(screen.options.map(\.exerciseID) == expected.map(\.id))
            for option in screen.options {
                let exercise = app.catalog.resolve(option.exerciseID)
                #expect(option.name == exercise.name && option.exerciseID != current.id)
                #expect(option.reason == SwapReason.line(for: exercise, replacing: current, injuries: injuries))
                #expect(option.reason?.isEmpty == false)
                #expect(snapshot.gymForToday.availability.allows(exercise))
            }
            // An exercise that isn't in the session has no swaps.
            #expect(try Self.swapOptions(app, item: UUID().uuidString).options.isEmpty)
        }

        @Test func aSearchFindsByName() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            let item = try #require(start.live?.focus?.itemID)
            let row = app.catalog.resolve("barbell-row")
            let found = try Self.swapOptions(app, item: item, query: row.name)
            #expect(found.options.first?.exerciseID == row.id && found.options.first?.name == row.name)
            // Searching looks through the strength exercises, not only the best fits, so it finds what the list leaves out.
            let best = try Self.swapOptions(app, item: item).options.map(\.exerciseID)
            #expect(!best.contains(row.id))
            #expect(found.options.count <= 30)
            #expect(try Self.swapOptions(app, item: item, query: "qzxwv").options.isEmpty)
        }

        // MARK: Order

        @Test func doNowMovesTheExerciseAndItsPartner() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, _) = try Session.started(in: folder)
            // The row and the overhead press are a pair.
            app.live?.items[1].plan.supersetGroup = 7
            app.live?.items[2].plan.supersetGroup = 7
            let ids = try Self.session(app).items.map(\.id)
            var screen = try Session.send(app, Session.request("show"))
            let rows = try #require(screen.live?.others)
            #expect(rows.map(\.options.doNow) == [false, true, true])
            // The one in front is already being done.
            let revision = screen.status.revision
            screen = try Session.send(app, Session.request("doNow", item: ids[0].uuidString))
            #expect(screen.status.revision == revision)
            #expect(try Self.session(app).items.map(\.id) == ids)
            screen = try Session.send(app, Session.request("doNow", item: ids[2].uuidString))
            #expect(try Self.session(app).items.map(\.id) == [ids[1], ids[2], ids[0]])
            #expect(screen.live?.focus?.itemID == ids[1].uuidString && screen.status.revision == revision + 1)
        }

        @Test func splitAndStraightenAreOfferedOnlyWhenTheyApply() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            #expect(start.live?.others.map(\.options.split) == [false, false, false])
            #expect(start.live?.others.map(\.options.straighten) == [false, false, false])
            let ids = try Self.session(app).items.map(\.id.uuidString)
            app.live?.items[0].plan.supersetGroup = 3
            app.live?.items[1].plan.supersetGroup = 3
            var screen = try Session.send(app, Session.request("show"))
            #expect(screen.live?.others.map(\.options.split) == [true, true, false])
            #expect(screen.live?.options?.split == true)
            // An exercise with no partner has nothing to split from.
            let revision = screen.status.revision
            screen = try Session.send(app, Session.request("split", item: ids[2]))
            #expect(screen.status.revision == revision)
            screen = try Session.send(app, Session.request("split", item: ids[1]))
            #expect(try Self.session(app).items.allSatisfy { $0.plan.supersetGroup == nil })
            #expect(screen.live?.others.map(\.options.split) == [false, false, false] && screen.status.revision == revision + 1)
            screen = try Session.send(app, Session.request("split", item: ids[1]))
            #expect(screen.status.revision == revision + 1)

            // Straight sets instead: only where a rest-pause or drop set is still to do.
            let other = try TodayScreenTests.seeded(in: try TodayScreenTests.makeFolder())
            try Self.debug(other, at: "drop-set")
            screen = try Session.send(other, Session.request("show"))
            let item = try #require(screen.live?.focus?.itemID)
            #expect(screen.live?.options?.straighten == true && screen.live?.focus?.style == "dropSet")
            let sets = try #require(try Self.session(other).items.first { $0.id.uuidString == item }?.sets)
            screen = try Session.send(other, Session.request("straighten", item: item))
            let straight = try #require(try Self.session(other).items.first { $0.id.uuidString == item }?.sets)
            #expect(straight.count == sets.count + 1 && straight.allSatisfy { $0.prescription.style == nil })
            #expect(screen.live?.options?.straighten == false && screen.live?.focus?.style == nil)
            #expect(try Session.logger(screen).parts == nil)
            let after = screen.status.revision
            screen = try Session.send(other, Session.request("straighten", item: item))
            #expect(screen.status.revision == after)
        }

        @Test func skipAndAddASetAreOfferedWhereTheyApply() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            let ids = try Self.session(app).items.map(\.id.uuidString)
            let setsBefore = try Self.session(app).items[1].sets.count
            var screen = try Session.send(app, Session.request("addSet", item: ids[1]))
            #expect(try Self.session(app).items[1].sets.count == setsBefore + 1)
            screen = try Session.send(app, Session.request("skipItem", item: ids[1]))
            #expect(screen.live?.others[1].skipped == true && screen.live?.others[1].options.skip == false)
            // A skipped exercise is done: Skip isn't offered again, and does nothing.
            let revision = screen.status.revision
            screen = try Session.send(app, Session.request("skipItem", item: ids[1]))
            #expect(screen.status.revision == revision)
            #expect(start.live?.others[1].options.skip == true)
        }

        // MARK: Timed work

        @Test func aTimedHoldLogsItsClock() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder, answers: Self.withSauna)
            try Self.debug(app, at: "mobility")
            var screen = try Session.send(app, Session.request("mobilityDo"), at: Session.at(1))
            // The drill in front held for 30 seconds, as a plank or a hang would be.
            let held = try Session.logger(screen).itemID
            let position = try #require(app.live?.items.firstIndex { $0.id.uuidString == held })
            for index in try Self.session(app).items[position].sets.indices { app.live?.items[position].sets[index].prescription.seconds = 30 }
            screen = try Session.send(app, Session.request("show"), at: Session.at(1))
            var logger = try Session.logger(screen)
            let hold = try #require(logger.seconds)
            #expect(hold == 30)
            #expect(logger.controls == "timed" && logger.timerStartedMillis == nil)
            // Started once: a second start doesn't set the clock back.
            let started = Session.at(10)
            screen = try Session.send(app, Session.request("startTimer", set: logger.setID), at: started)
            #expect(try Session.logger(screen).timerStartedMillis == started)
            screen = try Session.send(app, Session.request("startTimer", set: logger.setID), at: started + 20_000)
            #expect(try Session.logger(screen).timerStartedMillis == started)
            // Done logs the seconds that went by, not the hold asked for and not the seconds since the second start.
            screen = try Session.send(app, Session.request("logTimed", set: logger.setID), at: started + 47_000)
            let loggedSet = try #require(try Self.session(app).items.flatMap(\.sets).first { $0.id.uuidString == logger.setID }?.logged)
            #expect(loggedSet.seconds == 47 && loggedSet.seconds != hold)
            // The next hold's clock starts from nothing, and a hold done without it logs what was asked.
            logger = try Session.logger(screen)
            #expect(logger.timerStartedMillis == nil)
            let wanted = try #require(logger.seconds)
            screen = try Session.send(app, Session.request("logTimed", set: logger.setID), at: started + 50_000)
            let second = try #require(try Self.session(app).items.flatMap(\.sets).first { $0.id.uuidString == logger.setID }?.logged)
            #expect(second.seconds == wanted)
        }

        @Test func conditioningDoneLogsTheMinutes() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            var screen = try Session.send(app, Session.request("start"), at: Session.at(0))
            let ids = try Self.session(app).items.map(\.id.uuidString)
            for id in ids.prefix(3) { screen = try Session.send(app, Session.request("skipItem", item: id), at: Session.at(1)) }
            let plan = try #require(try Self.session(app).items[3].plan.conditioning)
            var logger = try Session.logger(screen)
            #expect(logger.controls == "conditioning" && logger.itemID == ids[3])
            #expect(logger.conditioning == ConditioningView(summary: plan.summary, minutes: plan.minutes))
            #expect(logger.reps >= 0 && screen.live?.focus?.conditioning == plan.summary && screen.live?.focus?.sets.isEmpty == true)
            #expect(screen.live?.focus?.conditioningDone == nil)
            // Its clock runs from the first start, and the minutes are the whole minutes it ran.
            let started = Session.at(100)
            screen = try Session.send(app, Session.request("conditioningStart", set: logger.setID), at: started)
            screen = try Session.send(app, Session.request("conditioningStart", set: logger.setID), at: started + 30_000)
            logger = try Session.logger(screen)
            #expect(logger.timerStartedMillis == started)
            // Done on a strength logger's set is no such thing: this one is conditioning, and another set's Done is nobody's.
            let other = try Session.send(app, Session.request("conditioningDone", set: UUID().uuidString), at: started + 450_000)
            #expect(other.live?.dock.kind == "logger")
            screen = try Session.send(app, Session.request("conditioningDone", set: logger.setID), at: started + 450_000)
            let log = try #require(try Self.session(app).items[3].conditioning)
            #expect(log.minutes == 7 && log.averageHeartRate == nil && log.zoneMinutes.isEmpty)
            #expect(try Self.session(app).items[3].sets.allSatisfy { $0.logged?.seconds == 7 * 60 })
            #expect(screen.live?.focus?.conditioningDone == ConditioningDoneView(minutes: 7, averageHeartRate: nil))
            #expect(screen.live?.dock.kind == "done")

            // Without the clock, the plan's minutes.
            let plain = try TodayScreenTests.seeded(in: try TodayScreenTests.makeFolder())
            screen = try Session.send(plain, Session.request("start"), at: Session.at(0))
            for id in try Self.session(plain).items.prefix(3).map(\.id.uuidString) {
                screen = try Session.send(plain, Session.request("skipItem", item: id), at: Session.at(1))
            }
            logger = try Session.logger(screen)
            screen = try Session.send(plain, Session.request("conditioningDone", set: logger.setID), at: Session.at(2))
            #expect(try Self.session(plain).items[3].conditioning?.minutes == plan.minutes)
            #expect(screen.live?.focus?.conditioningDone?.minutes == plan.minutes)
        }

        @Test func aMinuteOfConditioningIsAtLeastOne() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            var screen = try Session.send(app, Session.request("start"), at: Session.at(0))
            for id in try Self.session(app).items.prefix(3).map(\.id.uuidString) {
                screen = try Session.send(app, Session.request("skipItem", item: id), at: Session.at(1))
            }
            let logger = try Session.logger(screen)
            screen = try Session.send(app, Session.request("conditioningStart", set: logger.setID), at: Session.at(10))
            screen = try Session.send(app, Session.request("conditioningDone", set: logger.setID), at: Session.at(10) + 59_000)
            #expect(try Self.session(app).items[3].conditioning?.minutes == 1)
        }

        // MARK: The sauna

        @Test func theSaunaLogsWhatTheThermometerShows() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder, answers: Self.withSauna)
            try Self.debug(app, at: "heat")
            var screen = try Session.send(app, Session.request("show"), at: Session.at(1))
            var logger = try Session.logger(screen)
            var heat = try #require(logger.heat)
            #expect(logger.controls == "heat" && logger.conditioning == nil)
            // First time in the room: ten minutes at the usual 80 °C, on a Celsius thermometer.
            let plan = HeatDose.plan([], room: "sauna")
            #expect(
                heat.fahrenheit == false && heat.shown == 80 && heat.minutes == 10 && heat.finished == false && heat.startedMillis == nil
                    && heat.endsAtMillis == nil)
            #expect(heat.explanation == HeatExplanationView(first: true, minutes: 10, shown: 80, change: nil, today: nil))
            // Hotter twice: 84 °C, and fewer minutes for it.
            for _ in 0..<2 { screen = try Session.send(app, Session.request("heatHotter", set: logger.setID), at: Session.at(2)) }
            heat = try #require(try Session.logger(screen).heat)
            #expect(heat.shown == 84 && heat.minutes == plan.minutes(at: 84, room: "sauna") && heat.minutes < 10)
            // A reading typed in the thermometer's own unit, and a slip refused.
            screen = try Session.send(app, Session.request("heatType", set: logger.setID, text: "90"), at: Session.at(3))
            #expect(try Session.logger(screen).heat?.shown == 90)
            screen = try Session.send(app, Session.request("heatType", set: logger.setID, text: "9o"), at: Session.at(3))
            #expect(screen.typedInvalid)
            #expect(try Session.logger(screen).heat?.shown == 90)
            screen = try Session.send(app, Session.request("heatType", set: logger.setID, text: "200"), at: Session.at(3))
            #expect(try Session.logger(screen).heat?.shown == 120)
            screen = try Session.send(app, Session.request("heatType", set: logger.setID, text: "84"), at: Session.at(3))
            screen = try Session.send(app, Session.request("heatCooler", set: logger.setID), at: Session.at(3))
            #expect(try Session.logger(screen).heat?.shown == 82)
            screen = try Session.send(app, Session.request("heatHotter", set: logger.setID), at: Session.at(3))
            #expect(try Session.logger(screen).heat?.shown == 84)

            // Started once; Done 9 minutes 40 seconds later; the reading is then fixed.
            let started = Session.at(60)
            screen = try Session.send(app, Session.request("heatDone", set: logger.setID), at: started - 1000)
            #expect(try Session.logger(screen).heat?.finished == false)
            screen = try Session.send(app, Session.request("heatStart", set: logger.setID), at: started)
            screen = try Session.send(app, Session.request("heatStart", set: logger.setID), at: started + 5000)
            #expect(try Session.logger(screen).heat?.startedMillis == started)
            // The countdown ends at the start plus the minutes aimed for at the reading shown (84 °C): not at a figure Kotlin adds.
            let aimed = plan.minutes(at: 84, room: "sauna")
            #expect(try Session.logger(screen).heat?.endsAtMillis == started + Int64(aimed) * 60_000)
            // A reading changed while it runs moves the end with its minutes, as iOS's countdown does.
            screen = try Session.send(app, Session.request("heatHotter", set: logger.setID), at: started + 6000)
            let hotter = plan.minutes(at: 86, room: "sauna")
            #expect(hotter != aimed)
            #expect(try Session.logger(screen).heat?.endsAtMillis == started + Int64(hotter) * 60_000)
            screen = try Session.send(app, Session.request("heatCooler", set: logger.setID), at: started + 7000)
            #expect(try Session.logger(screen).heat?.endsAtMillis == started + Int64(aimed) * 60_000)
            let done = started + 580_000
            screen = try Session.send(app, Session.request("heatDone", set: logger.setID), at: done)
            heat = try #require(try Session.logger(screen).heat)
            // Done stops the countdown: its end goes with it, so what is shown is the one fact, not a clock Kotlin reads past the end.
            #expect(heat.finished && heat.shown == 84 && heat.startedMillis == started && heat.endsAtMillis == nil)
            screen = try Session.send(app, Session.request("heatHotter", set: logger.setID), at: done + 1000)
            #expect(try Session.logger(screen).heat?.shown == 84)
            let revision = screen.status.revision

            // How it felt, a while after: logged as of when Done was tapped, to the half minute, at the reading shown.
            logger = try Session.logger(screen)
            screen = try Session.send(app, Session.request("heatRate", set: logger.setID, rating: "green"), at: done + 90_000)
            let item = try #require(try Self.session(app).items.first { $0.plan.role == .recovery })
            let log = try #require(item.heat)
            #expect(log.minutes == 9.5 && log.temperatureC == 84 && log.rating == .green && log.exerciseID == "sauna")
            #expect(log.date == Date(timeIntervalSince1970: Double(done) / 1000))
            #expect(item.sets.allSatisfy { $0.logged?.seconds == 570 })
            #expect(screen.status.revision == revision + 1 && screen.live?.dock.kind == "done")
            // Rated again from a double tap: no second log.
            let again = try Session.send(app, Session.request("heatRate", set: logger.setID, rating: "red"), at: done + 91_000)
            #expect(again.status.revision == screen.status.revision)
            #expect(try Self.session(app).items.first { $0.plan.role == .recovery }?.heat == log)
        }

        @Test func theSaunaWithoutItsTimerLogsTheMinutesAimedFor() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder, answers: Self.withSauna)
            try Self.debug(app, at: "heat")
            var screen = try Session.send(app, Session.request("show"), at: Session.at(1))
            let logger = try Session.logger(screen)
            screen = try Session.send(app, Session.request("heatRate", set: logger.setID, rating: "orange"), at: Session.at(2))
            let log = try #require(try Self.session(app).items.first { $0.plan.role == .recovery }?.heat)
            // Nothing read, nothing timed: the usual 80 °C and the ten minutes aimed for.
            #expect(log.minutes == 10 && log.temperatureC == HeatDose.plan([], room: "sauna").temperatureC && log.rating == .orange)
            #expect(log.date == Date(timeIntervalSince1970: Double(Session.at(2)) / 1000))
        }

        @Test func theSaunaFollowsThePersonsUnit() throws {
            var pounds = Self.withSauna
            pounds.weightUnit = "lb"
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder, answers: pounds)
            try Self.debug(app, at: "heat")
            var screen = try Session.send(app, Session.request("show"), at: Session.at(1))
            let logger = try Session.logger(screen)
            // 175 °F, the usual reading for a Fahrenheit thermometer, and 5 °F a step.
            #expect(logger.heat?.fahrenheit == true && logger.heat?.shown == 175)
            #expect(logger.heat?.explanation.shown == 175)
            screen = try Session.send(app, Session.request("heatHotter", set: logger.setID), at: Session.at(2))
            #expect(try Session.logger(screen).heat?.shown == 180)
            screen = try Session.send(app, Session.request("heatType", set: logger.setID, text: "195"), at: Session.at(3))
            #expect(try Session.logger(screen).heat?.shown == 195)
        }

        @Test func lastTimesRatingSaysWhereTheMinutesComeFrom() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder, answers: Self.withSauna) { first in
                // A last time: 12 minutes at 80 °C that felt easy.
                let log = HeatLog(
                    exerciseID: "sauna", date: Date(timeIntervalSince1970: 1_790_000_000), minutes: 12, temperatureC: 80, rating: .green)
                let record = SessionRecord(
                    id: UUID(), start: log.date.addingTimeInterval(-3600), end: log.date, title: "Earlier", mesocycleID: nil, dayID: nil,
                    planned: true, deload: false, exercises: [], conditioning: [], mobility: [], feedback: nil, device: "Android",
                    averageHeartRate: nil, heat: [log], timeZoneID: "Europe/Oslo", updatedAt: log.date)
                try first.database.save([record])
            }
            try Self.debug(app, at: "heat")
            var screen = try Session.send(app, Session.request("show"), at: Session.at(1))
            let logger = try Session.logger(screen)
            #expect(try #require(logger.heat).explanation == HeatExplanationView(first: false, minutes: 12, shown: 80, change: "more", today: nil))
            // 2 °C or more hotter than last time, and the line says so; 1 °C is the same heat.
            screen = try Session.send(app, Session.request("heatHotter", set: logger.setID), at: Session.at(2))
            #expect(try Session.logger(screen).heat?.explanation.today == "hotter")
            screen = try Session.send(app, Session.request("heatCooler", set: logger.setID), at: Session.at(2))
            #expect(try Session.logger(screen).heat?.explanation.today == nil)
            for _ in 0..<2 { screen = try Session.send(app, Session.request("heatCooler", set: logger.setID), at: Session.at(2)) }
            #expect(try Session.logger(screen).heat?.explanation.today == "cooler")
        }

        // MARK: Requests for what isn't there

        @Test func aRequestForAnotherSetChangesNothing() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            let logger = try Session.logger(start)
            let stranger = UUID().uuidString
            // Another set in the same exercise: open, but not the one in front.
            let item = try #require(try Self.session(app).items.first { $0.id.uuidString == logger.itemID })
            let behind = try #require(item.sets.last { $0.id.uuidString != logger.setID }).id.uuidString
            let before = try Session.send(app, Session.request("show"))
            let file = try Data(contentsOf: Session.liveFile(folder))
            let session = try Self.session(app)
            let requests: [SessionRequest] = [
                Session.request("skipItem", item: stranger), Session.request("doNow", item: stranger),
                Session.request("addSet", item: stranger), Session.request("split", item: stranger),
                Session.request("straighten", item: stranger), Session.request("swap", item: stranger, exercise: "barbell-row"),
                Session.request("editOpen", set: behind, item: logger.itemID), Session.request("editOpen", set: stranger, item: logger.itemID),
                Session.request("editSave", set: behind, item: logger.itemID), Session.request("editSave", set: stranger),
                Session.request("editCancel", set: stranger), Session.request("editRating", set: behind, rating: "red"),
                Session.request("reps", set: behind, step: 1, draft: "edit"), Session.request("load", set: stranger, step: 1, draft: "edit"),
                Session.request("partReps", set: behind, step: 1, part: 0), Session.request("addBurst", set: behind),
                Session.request("removeBurst", set: stranger), Session.request("conditioningStart", set: logger.setID),
                Session.request("conditioningDone", set: logger.setID), Session.request("conditioningDone", set: stranger),
                Session.request("heatStart", set: logger.setID), Session.request("heatRate", set: logger.setID, rating: "green"),
                Session.request("heatCooler", set: stranger), Session.request("startTimer", set: stranger),
                Session.request("logTimed", set: logger.setID),
            ]
            for request in requests {
                let screen = try Session.send(app, request)
                #expect(screen.live == before.live && screen.edit == nil && screen.typedInvalid == false, "\(request.action)")
                #expect(screen.status.revision == before.status.revision, "\(request.action)")
                #expect(try Self.session(app) == session && Data(contentsOf: Session.liveFile(folder)) == file, "\(request.action)")
            }
        }

        @Test func aDraftNamedWrongIsARequestThatCantBeRead() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            let logger = try Session.logger(start)
            #expect(throws: LiftCoreError.invalidRequest("Unknown draft 'sheet'")) {
                try Session.send(app, Session.request("load", set: logger.setID, step: 1, draft: "sheet"))
            }
            // "dock" is the default, spelled out; "edit" with no correction open is nothing.
            let up = try Session.send(app, Session.request("reps", set: logger.setID, step: 1, draft: "dock"))
            #expect(try Session.logger(up).reps == logger.reps + 1)
            let none = try Session.send(app, Session.request("reps", set: logger.setID, step: 1, draft: "edit"))
            #expect(try Session.logger(none).reps == logger.reps + 1 && none.edit == nil)
        }

        @Test func aWriteThatFailsLeavesTheToolsAsTheyWere() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            let ids = try Self.session(app).items.map(\.id.uuidString)
            let before = try Self.session(app)
            let file = try Data(contentsOf: Session.liveFile(folder))
            // The file's place taken by a folder: the write fails, and what the handle holds is as it was.
            try FileManager.default.removeItem(at: Session.liveFile(folder))
            try FileManager.default.createDirectory(at: Session.liveFile(folder), withIntermediateDirectories: false)
            #expect(Session.isStorageProblem { _ = try Session.send(app, Session.request("skipItem", item: ids[1])) })
            #expect(Session.isStorageProblem { _ = try Session.send(app, Session.request("addSet", item: ids[1])) })
            #expect(try Self.session(app) == before)
            try FileManager.default.removeItem(at: Session.liveFile(folder))
            try file.write(to: Session.liveFile(folder))
            let screen = try Session.send(app, Session.request("skipItem", item: ids[1]))
            #expect(screen.live?.others[1].skipped == true && screen.status.revision == start.status.revision + 1)
        }
    }

    /// The debug entry: `-gymSauna`, `-startSession` and `-sessionAt`, as iOS's debug launch reaches them.
    @Suite("The debug session")
    struct LiftAppDebugTests {
        typealias Tools = LiveSessionToolsTests
        typealias Session = LiveSessionTests

        static let points = SampleLifter.Point.allCases

        @Test func everyPointIsReached() throws {
            for point in Self.points {
                let folder = try TodayScreenTests.makeFolder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let app = try TodayScreenTests.seeded(in: folder, answers: Tools.withSauna)
                let status = try Tools.debug(app, at: point.rawValue)
                let screen = try Session.send(app, Session.request("show"), at: Session.at(1))
                #expect((app.live == nil) == (point == .summary), "\(point)")
                switch point {
                case .lift:
                    // The first main lift, from its first warm-up.
                    let logger = try Session.logger(screen)
                    #expect(logger.controls == "strength" && logger.header.label == "warmup")
                    #expect(logger.itemID == (try Tools.session(app)).items[0].id.uuidString)
                case .set, .fast:
                    // Past its warm-ups, to the first set, which finds its weight. An assessment has no fast sets to go on to.
                    let logger = try Session.logger(screen)
                    #expect(logger.header.label == "pickWeight")
                    #expect(logger.itemID == (try Tools.session(app)).items[0].id.uuidString)
                    #expect(try Tools.session(app).items[0].sets.filter { $0.prescription.kind == .warmup }.allSatisfy { $0.logged != nil })
                case .rest:
                    #expect(screen.live?.dock.kind == "rest" && screen.live?.dock.rest?.logged != nil)
                case .mobility:
                    #expect(screen.live?.dock.kind == "mobility" && screen.live?.dock.mobility?.hasPrefix("You're at 0:55.") == true)
                case .mobilityTest, .mobilityHold:
                    // No session here has a test to move to yet, so it stays at its first lift.
                    let logger = try Session.logger(screen)
                    #expect(logger.controls == "strength")
                    #expect(logger.itemID == (try Tools.session(app)).items[0].id.uuidString)
                case .cardio, .cardioBaseline:
                    let logger = try Session.logger(screen)
                    #expect(logger.controls == "conditioning")
                case .heat:
                    let logger = try Session.logger(screen)
                    #expect(logger.controls == "heat" && logger.heat?.shown == 80)
                    #expect(try Tools.session(app).items.filter { !$0.isDone }.map(\.plan.role) == [.recovery])
                case .summary:
                    #expect(screen.live == nil && app.live == nil)
                    let summary = try #require(status.summary)
                    #expect(try Session.records(app).map(\.id.uuidString) == [summary] && screen.status.summary == summary)
                case .restPause, .dropSet:
                    let parts = try #require(try Session.logger(screen).parts)
                    #expect(parts.style == (point == .restPause ? "restPause" : "dropSet") && !parts.parts.isEmpty)
                }
                if point != .summary { #expect(status.summary == nil, "\(point)") }
            }
        }

        @Test func summaryFinishesIt() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let status = try Tools.debug(app, at: "summary")
            let id = try #require(status.summary)
            // Finished, with its summary the status's, its record kept and its file gone.
            #expect(app.live == nil && !FileManager.default.fileExists(atPath: Session.liveFile(folder).path))
            let record = try #require(try Session.records(app).first)
            #expect(record.id.uuidString == id)
            #expect(try Session.records(app).count == 1)
            #expect(record.feedback == SampleLifter.todaysFeedback)
            #expect(record.end == Date(timeIntervalSince1970: Double(Session.monday) / 1000))
            let summary = try JSONDecoder().decode(
                SummaryScreen.self,
                from: Data(app.summaryJSON(sessionID: id, nowMillis: Session.monday, zoneID: Session.oslo).utf8))
            #expect(summary.id == id && summary.sets > 0 && summary.day == "2026-10-19")
            // Opened, its summary is no longer waiting.
            let after = try Tools.debug(app, start: false)
            #expect(after.summary == nil)
        }

        @Test func theSummaryIsOnTheDayOfTheZoneGiven() throws {
            // Two hours past Monday 10:00 UTC the session began at 01:00 Tuesday in Kiritimati (UTC+14) and 04:00 Monday in Los Angeles:
            // the record's day is the zone's.
            let millis = Session.at(7200)
            for (zone, day) in [("Pacific/Kiritimati", "2026-10-20"), ("America/Los_Angeles", "2026-10-19")] {
                let folder = try TodayScreenTests.makeFolder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let app = try TodayScreenTests.seeded(in: folder)
                let status = try Tools.debug(app, at: "summary", millis: millis, zone: zone)
                let id = try #require(status.summary, "\(zone)")
                let summary = try JSONDecoder().decode(
                    SummaryScreen.self,
                    from: Data(app.summaryJSON(sessionID: id, nowMillis: millis, zoneID: zone).utf8))
                #expect(summary.day == day, "\(zone)")
                #expect(try Session.records(app).first?.timeZoneID == zone)
            }
        }

        @Test func theSaunaPointNeedsTheSauna() throws {
            // 75 minutes, so the plan has a sauna to offer where the gym has one, and no room set up.
            var answers = TodayScreenTests.answers
            answers.minutesPerSession = 75
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let without = try TodayScreenTests.seeded(in: folder, answers: answers)
            try Tools.debug(without, at: "heat")
            // As iOS does it: everything up to the sauna skipped, and with no sauna that is everything.
            var screen = try Session.send(without, Session.request("show"), at: Session.at(1))
            #expect(screen.live?.dock.kind == "done" && screen.live?.others.allSatisfy { $0.skipped } == true)
            #expect(
                try Tools.session(without).items.allSatisfy(\.skipped) && !(try Tools.session(without)).items.contains { $0.plan.role == .recovery })

            let other = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: other) }
            let with = try TodayScreenTests.seeded(in: other, answers: answers)
            let revision = try Session.send(with, Session.request("show")).status.revision
            try Tools.debug(with, at: "heat", sauna: true)
            screen = try Session.send(with, Session.request("show"), at: Session.at(1))
            #expect(try Session.logger(screen).controls == "heat" && screen.status.revision > revision)
            let state = try #require(with.read)
            #expect(state.gym.apparatus.contains(.sauna))
            // Asked for again, the gym is as it was, and no second gym is made.
            let gyms = try with.database.all(Gym.self).count
            try Tools.debug(with, start: false, sauna: true)
            #expect(try with.database.all(Gym.self).count == gyms)
        }

        @Test func anUnknownPointIsTheSet() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            try Tools.debug(app, at: "no-such-point")
            let screen = try Session.send(app, Session.request("show"), at: Session.at(1))
            #expect(try Session.logger(screen).header.label == "pickWeight")
            #expect(try Tools.session(app).items[0].sets.filter { $0.prescription.kind == .warmup }.allSatisfy { $0.logged != nil })
        }

        @Test func startingTwiceKeepsTheSessionAndAPointNeedsOne() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            // A point with no session to move does nothing.
            try Tools.debug(app, start: false, at: "rest")
            #expect(app.live == nil)
            try Tools.debug(app)
            let id = try Tools.session(app).id
            try Tools.debug(app)
            #expect(try Tools.session(app).id == id)
            // The session is in the file, so a handle opened again resumes it.
            let reopened = try Session.openApp(folder)
            let screen = try Session.send(reopened, Session.request("show"), at: Session.at(1))
            #expect(screen.live?.id == id.uuidString)
        }
    }
}
