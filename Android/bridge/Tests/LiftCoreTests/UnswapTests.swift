import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// The Undo of a swap for the rest of the block: the slot as it was, with what it said, unless somebody has changed it since. At noon on
    /// Wednesday 2026-12-16 in Oslo, over the sample lifter.
    @Suite("A swap put back")
    struct UnswapTests: SheetSuite {
        typealias Plan = PlanScreenTests

        /// The block, and a slot of its with what it can be swapped for.
        struct Place {
            var block: Mesocycle
            var day: UUID
            var slot: SlotPlan
            var options: [String]
        }

        static func places(_ app: LiftApp) throws -> [Place] {
            _ = try Plan.plan(app)
            let block = try Plan.block(app)
            return try block.days.flatMap { day in
                try day.strengthSlots.map { slot in
                    let options = try Plan.swap(app, block.id.uuidString, day.id.uuidString, slot.id.uuidString).options.map(\.exerciseID)
                    return Place(block: block, day: day.id, slot: slot, options: options)
                }
            }
        }

        static func first(_ app: LiftApp) throws -> Place { try #require(places(app).first { $0.options.count > 2 }) }

        @discardableResult
        static func say(_ app: LiftApp, _ action: String, _ place: Place, _ exercise: String) throws -> Int {
            try PlanAnswersTests.answer(app, action) {
                ($0.mesocycleID, $0.dayID, $0.slotID) = (place.block.id.uuidString, place.day.uuidString, place.slot.id.uuidString)
                $0.exerciseID = exercise
            }.revision
        }

        /// The slot as it's stored now.
        static func stored(_ app: LiftApp, _ place: Place) throws -> SlotPlan {
            let block = try app.database.all(Mesocycle.self).first { $0.id == place.block.id }
            return try #require(block?.days.first { $0.id == place.day }?.slots.first { $0.id == place.slot.id })
        }

        // MARK: Lost answers

        /// The swap's answer never came, so it's sent again, and then its Undo's doesn't either.
        @Test func aLostAnswer() throws {
            let app = try Plan.seeded()
            let place = try Self.first(app)
            let (to, before) = (place.options[0], app.revision)
            #expect(try Self.say(app, "swap", place, to) == before + 1)
            #expect(try Self.say(app, "swap", place, to) == before + 1)
            #expect(try Self.stored(app, place).exerciseID == to && Self.stored(app, place).reason != place.slot.reason)

            #expect(try Self.say(app, "unswap", place, to) == before + 2)
            #expect(try Self.stored(app, place) == place.slot, "with what it said before, and not that it was swapped in for the other")
            #expect(try Self.say(app, "unswap", place, to) == before + 2)
            let block = try #require(try app.database.all(Mesocycle.self).first { $0.id == place.block.id })
            #expect(Self.with(block) { $0.updatedAt = place.block.updatedAt } == place.block, "and nothing else of the block")
            #expect(block.updatedAt >= Self.date(Self.now))
        }

        /// A trip only changes how the block is shown: a swap during it, and its Undo, are saved to the block as it was planned.
        @Test func aSwapDuringATripLeavesTheBlocksDates() throws {
            let app = try Plan.seeded()
            try app.save([Today.lifeMode(.vacation, 17, 23)])
            let place = try Self.first(app)
            let shown = try #require(app.read?.analysis?.next?.mesocycle.block)
            #expect(shown != place.block.block, "the trip moves the block")
            let to = place.options[0]
            for (action, exercise) in [("swap", to), ("unswap", place.slot.exerciseID)] {
                try Self.say(app, action, place, to)
                let block = try #require(try app.database.all(Mesocycle.self).first { $0.id == place.block.id })
                #expect(try block.block == place.block.block && Self.stored(app, place).exerciseID == exercise)
                #expect(try ProgramScreenTests.desk(app).end == shown.end.iso)
            }
        }

        @Test func oneThatFailsCanBeAskedForAgain() throws {
            let app = try Plan.seeded()
            let place = try Self.first(app)
            let to = place.options[0]
            app.database.nextCommitFailure = .database(code: 13, message: "disk full")
            #expect(throws: LiftCoreError.self) { try Self.say(app, "swap", place, to) }
            #expect(app.lastSwapped.held.isEmpty, "a swap that wasn't saved has nothing to put back")

            try Self.say(app, "swap", place, to)
            app.database.nextCommitFailure = .database(code: 13, message: "disk full")
            #expect(throws: LiftCoreError.self) { try Self.say(app, "unswap", place, to) }
            #expect(try Self.stored(app, place).exerciseID == to)
            try Self.say(app, "unswap", place, to)
            #expect(try Self.stored(app, place) == place.slot)
        }

        // MARK: Once

        @Test func twiceIsOnce() throws {
            let app = try Plan.seeded()
            let place = try Self.first(app)
            let to = place.options[0]
            try Self.say(app, "swap", place, to)
            let undone = try Self.say(app, "unswap", place, to)
            #expect(try Self.say(app, "unswap", place, to) == undone && app.lastSwapped.held.isEmpty)
            // Swapped in again elsewhere, it's no longer this Undo's to take out.
            try Plan.edit(app) { $0 = try #require($0.swapping(slot: place.slot.id, day: place.day, to: to, catalog: app.catalog)) }
            let after = app.revision
            #expect(try Self.say(app, "unswap", place, to) == after && Self.stored(app, place).exerciseID == to)
        }

        /// The slot holds something else by now: that's somebody's later say. Each Undo takes out its own.
        @Test func aLaterSwapStays() throws {
            let app = try Plan.seeded()
            let place = try Self.first(app)
            let (one, two) = (place.options[0], place.options[1])
            try Self.say(app, "swap", place, one)
            let first = try Self.stored(app, place)
            let before = try Self.say(app, "swap", place, two)
            #expect(try Self.say(app, "unswap", place, one) == before && Self.stored(app, place).exerciseID == two)
            #expect(try Self.say(app, "unswap", place, two) == before + 1 && Self.stored(app, place) == first)
            #expect(try Self.say(app, "unswap", place, one) == before + 2 && Self.stored(app, place) == place.slot)
        }

        /// Back by hand and in again: what the slot said the second time is what comes back.
        @Test func theSameSwapTwiceKeepsTheLast() throws {
            let app = try Plan.seeded()
            let place = try Self.first(app)
            let to = place.options[0]
            try Self.say(app, "swap", place, to)
            try Self.say(app, "swap", place, place.slot.exerciseID)
            let byHand = try Self.stored(app, place)
            #expect(byHand.exerciseID == place.slot.exerciseID && byHand.reason != place.slot.reason)
            try Self.say(app, "swap", place, to)
            #expect(app.lastSwapped.held.count == 2)
            try Self.say(app, "unswap", place, to)
            #expect(try Self.stored(app, place) == byHand)
        }

        @Test func theLastEightAreHeld() throws {
            let app = try Plan.seeded()
            let places = try Array(Self.places(app).filter { !$0.options.isEmpty }.prefix(9))
            try #require(places.count == 9)
            for place in places { try Self.say(app, "swap", place, place.options[0]) }
            #expect(app.lastSwapped.held.count == 8)
            for place in places { try Self.say(app, "unswap", place, place.options[0]) }
            #expect(try places.map { try Self.stored(app, $0).exerciseID == $0.slot.exerciseID } == [false] + Array(repeating: true, count: 8))
        }

        // MARK: What has gone

        /// The backup has the swap in it, and the Undo on screen is from before.
        @Test func afterARestoreNothing() throws {
            try DataTests.inAFolder { folder in
                let app = try Plan.seeded()
                let place = try Self.first(app)
                let to = place.options[0]
                try Self.say(app, "swap", place, to)
                let made = try DataTests.backup(app, in: folder)
                #expect(try DataTests.restore(app, URL(fileURLWithPath: made.path), at: Self.now).refused == nil)
                #expect(app.lastSwapped.held.isEmpty)
                let after = try DataTests.status(app, at: Self.now).revision
                #expect(try Self.say(app, "unswap", place, to) == after && Self.stored(app, place).exerciseID == to)
            }
        }

        /// The handle was closed, or the block is another by now: nothing's put back, and nothing's wrong.
        @Test func whatIsntHeldIsLeft() throws {
            let app = try Plan.seeded()
            let place = try Self.first(app)
            let to = place.options[0]
            #expect(try Self.say(app, "unswap", place, to) == app.revision && Self.stored(app, place) == place.slot, "it was never swapped")
            try Self.say(app, "swap", place, to)
            try Plan.edit(app) { $0.days.removeAll { $0.id == place.day } }
            let before = app.revision
            #expect(try Self.say(app, "unswap", place, to) == before)
            try app.delete(Mesocycle.self, ids: [place.block.id], now: Self.date(Self.now))
            let after = app.revision
            #expect(try Self.say(app, "unswap", place, to) == after)
        }

        @Test func anAnswerThatSaysTooLittleIsRefused() throws {
            let app = try Plan.seeded()
            let place = try Self.first(app)
            let (block, day, slot) = (place.block.id.uuidString, place.day.uuidString, place.slot.id.uuidString)
            func unswap(_ block: String?, _ day: String?, _ slot: String?, _ exercise: String?) -> () throws -> Void {
                {
                    try PlanAnswersTests.answer(app, "unswap") {
                        ($0.mesocycleID, $0.dayID, $0.slotID, $0.exerciseID) = (block, day, slot, exercise)
                    }
                }
            }
            try Self.expectInvalid(
                app,
                [
                    ("no block", unswap(nil, day, slot, place.options[0])), ("a day that isn't one", unswap(block, "1", slot, place.options[0])),
                    ("no slot", unswap(block, day, nil, place.options[0])), ("no exercise", unswap(block, day, slot, nil)),
                ])
        }
    }
}
