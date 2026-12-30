import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore

/// A fast's calls as Kotlin makes them, for the tests.
enum HandFast {
    typealias MacroAppTests = MacroCoreSuites.MacroAppTests

    /// Somebody set up 30 days ago in New York with everything on. Long fasts are offered to them unless `long` says otherwise, or leaves it
    /// as the app has it.
    static func app(
        _ entries: [FoodEntry] = [], fasts: [Fast] = [], complete: [Int] = [], long: Bool? = true, path: String? = nil,
        change: (inout MacroSettings) -> Void = { _ in }
    ) throws -> MacroApp {
        let app = try HandTrackers.app(entries: entries, fasts: fasts, complete: complete, path: path, change)
        if let long { app.offersLongFasts = long }
        return app
    }

    /// Has the person born in another year.
    static func born(_ year: Int, _ app: MacroApp) throws {
        var profile = try #require(try app.records(at: try HandLog.moment()).profile)
        profile.birthYear = year
        profile.updatedAt = max(MacroAppTests.date(HandLog.now), profile.updatedAt.addingTimeInterval(1))
        try app.put([ProfileRecord(profile)], try HandLog.moment())
    }

    static func weighIn(_ kg: Double, at millis: Int64) -> WeighIn {
        WeighIn(date: MacroAppTests.date(millis), kg: kg, updatedAt: MacroAppTests.date(millis))
    }

    static func draft(_ goal: Int = 16, fromLastMeal: Bool = true, start: Int64? = nil, read: Bool = false) -> MacroFastDraft {
        MacroFastDraft(goalHours: goal, fromLastMeal: fromLastMeal, startMillis: start, read: read)
    }

    static func page(
        _ app: MacroApp, _ draft: MacroFastDraft? = nil, at millis: Int64 = HandLog.now, zone: String = HandLog.newYork
    ) throws -> MacroFastScreen {
        try HandLog.decode(app.fastJSON(requestJSON: BridgeJSON.string(MacroFastRequest(draft: draft)), nowMillis: millis, zoneID: zone))
    }

    static func start(
        _ app: MacroApp, _ draft: MacroFastDraft = draft(), action: String = UUID().uuidString, tapped: Int64? = nil, at millis: Int64 = HandLog.now,
        zone: String = HandLog.newYork
    ) throws -> MacroReceipt {
        let request = BridgeJSON.string(MacroFastStart(action: action, draft: draft, atMillis: tapped ?? millis))
        return try HandLog.decode(app.startFastJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }

    static func end(
        _ app: MacroApp, _ id: UUID, action: String = UUID().uuidString, tapped: Int64? = nil, at millis: Int64 = HandLog.now
    ) throws -> MacroReceipt {
        let request = BridgeJSON.string(MacroFastEnd(action: action, id: id.uuidString, atMillis: tapped ?? millis))
        return try HandLog.decode(app.endFastJSON(requestJSON: request, nowMillis: millis, zoneID: HandLog.newYork))
    }

    static func change(
        _ app: MacroApp, _ id: UUID, goal: Int? = nil, start: Int64? = nil, action: String = UUID().uuidString, at millis: Int64 = HandLog.now
    ) throws -> MacroReceipt {
        try edit(
            app, MacroFastEdit(action: action, id: id.uuidString, kind: goal == nil ? "start" : "goal", goalHours: goal, startMillis: start),
            at: millis)
    }

    static func read(_ app: MacroApp, at millis: Int64 = HandLog.now) throws -> MacroReceipt {
        try edit(app, MacroFastEdit(action: UUID().uuidString, kind: "read"), at: millis)
    }

    static func edit(_ app: MacroApp, _ edit: MacroFastEdit, at millis: Int64 = HandLog.now) throws -> MacroReceipt {
        try HandLog.decode(app.changeFastJSON(requestJSON: BridgeJSON.string(edit), nowMillis: millis, zoneID: HandLog.newYork))
    }

    static func delete(_ app: MacroApp, _ id: UUID, at millis: Int64 = HandLog.now) throws -> MacroReceipt {
        let request = BridgeJSON.string(MacroFastDelete(action: UUID().uuidString, id: id.uuidString))
        return try HandLog.decode(app.deleteFastJSON(requestJSON: request, nowMillis: millis, zoneID: HandLog.newYork))
    }

    static func stored(_ app: MacroApp) throws -> [Fast] { MacroReading.fasts(try app.database.all(Fast.self)) }
}

extension MacroCoreSuites {
    /// The fast's sheet and its taps, and what food does to a fast. The rules are NutritionEngine's (`FastingTests`, `FastEditsTests`), so
    /// these are about which records, which moment and which zone they get, and what's written.
    @Suite("Macro's fasts")
    struct MacroFastTests {
        typealias Hand = HandFast

        /// Dinner last night at eight.
        private static let dinner = HandLog.food("Dinner", 700, at: HandLog.at(20, daysAgo: 1))
        private static let atDinner = HandLog.at(20, daysAgo: 1)

        private static func fast(_ hours: Double = 16, from millis: Int64 = atDinner, end: Int64? = nil) -> Fast {
            HandTrackers.fast(from: millis, hours: hours, end: end)
        }

        /// A time on the clock in New York on any day.
        private static func time(_ day: Day, _ hour: Int, _ minute: Int = 0) throws -> Int64 {
            day.at(hour: hour, minute: minute, calendar: try HandLog.moment().calendar).wholeMilliseconds
        }

        // MARK: One to start

        @Test func aNewOneIsSixteenHoursFromTheLastMeal() throws {
            let page = try Hand.page(try Hand.app([Self.dinner]))
            let new = try #require(page.new)
            #expect(page.running == nil && page.today == HandLog.today && page.past.isEmpty && page.block == nil && page.safety == nil)
            #expect(new.draft == Hand.draft(start: HandLog.now) && new.goal == MacroGoal(hours: 16) && new.less == 15 && new.more == 17)
            #expect(new.chips.map(\.days) == [nil, nil, nil, nil, nil, 2, 3])
            #expect(new.hasMeal && new.start == MacroMoment(millis: Self.atDinner, onToday: false) && new.earliestMillis == Self.atDinner)
            #expect(new.notes.isEmpty && new.salt == nil && new.canStart)
            #expect(page.phases.map(\.title) == ["Digesting", "Insulin low", "Fat burning", "Ketosis", "Deep ketosis"])
            #expect(page.phases.map(\.phase) == [0, 1, 2, 3, 4] && page.phases.allSatisfy { $0.state == "ahead" })
            #expect(page.phases[3].hours == "1–3 days" && page.phases[3].detail == FastPhase.ketosis.detail && page.caveat == FastPhase.caveat)
        }

        @Test func theStepperStopsAtANightAndGoesByHalfDaysFromTwo() throws {
            let app = try Hand.app([Self.dinner]) { $0.fastingScreenSeen = MacroAppTests.date(HandLog.now) }
            func steps(_ goal: Int) throws -> [Int?] {
                let new = try #require(try Hand.page(app, Hand.draft(goal)).new)
                return [new.less, new.draft.goalHours, new.more]
            }
            #expect(try steps(12) == [nil, 12, 13])
            #expect(try steps(3) == [nil, 12, 13], "nothing under a night is set")
            #expect(try steps(47) == [46, 47, 48])
            #expect(try steps(48) == [36, 48, 60])
        }

        /// The time it opens at stands while the sheet is up.
        @Test func withNoMealItBeginsWhenTheSheetOpened() throws {
            let app = try Hand.app([HandLog.food("Dinner", 700, at: HandLog.at(8, daysAgo: 1))])
            let new = try #require(try Hand.page(app).new)
            #expect(!new.hasMeal && new.start == MacroMoment(millis: HandLog.now, onToday: true))
            #expect(new.earliestMillis == HandLog.at(8, daysAgo: 1))
            let later = try #require(try Hand.page(app, new.draft, at: HandLog.at(9, 7)).new)
            #expect(later.start.millis == HandLog.now && later.draft == new.draft)
            _ = try Hand.start(app, later.draft, at: HandLog.at(9, 7))
            #expect(try Hand.stored(app).map(\.start) == [MacroAppTests.date(HandLog.now)])
        }

        @Test func aPickedStartStandsWithTheMealOff() throws {
            let app = try Hand.app([Self.dinner])
            let picked = HandLog.at(23, 15, daysAgo: 1)
            let new = try #require(try Hand.page(app, Hand.draft(fromLastMeal: false, start: picked)).new)
            #expect(new.hasMeal && !new.draft.fromLastMeal && new.start == MacroMoment(millis: picked, onToday: false))
            #expect(try Hand.page(app, Hand.draft(start: picked)).new?.start.millis == Self.atDinner, "and is put by while it's on")
            _ = try Hand.start(app, new.draft)
            #expect(try Hand.stored(app).map(\.start) == [MacroAppTests.date(picked)])
        }

        @Test func aMealThatJustEndedIsntOneToStartFrom() throws {
            let app = try Hand.app([HandLog.food("Eggs", 210, at: HandLog.now)])
            for after in [0, 60_000] as [Int64] {
                let page = try Hand.page(app, at: HandLog.now + after)
                #expect(page.new?.hasMeal == false && page.new?.start.millis == HandLog.now + after)
            }
            let page = try Hand.page(app, at: HandLog.now + 60_001)
            #expect(page.new?.hasMeal == true && page.new?.start.millis == HandLog.now)
        }

        // MARK: The one that runs

        @Test func theOneThatRuns() throws {
            let fast = Self.fast()
            let app = try Hand.app([Self.dinner], fasts: [fast])
            let page = try Hand.page(app, at: HandLog.at(9, 5) + 30_000)
            #expect(page.new == nil && page.block == nil)
            let running = try #require(page.running)
            #expect(running.id == fast.id.uuidString && running.goal == MacroGoal(hours: 16) && running.less == 15 && running.more == 17)
            #expect(running.start == MacroMoment(millis: Self.atDinner, onToday: false) && running.earliestMillis == Self.atDinner)
            #expect(
                running.lasted == MacroDuration(hours: 13, minutes: 5) && running.toGo == MacroDuration(hours: 2, minutes: 55), "sixteen between them"
            )
            #expect(abs(running.fraction - (13 + 5 / 60.0) / 16) < 1e-9 && running.breaking == nil && running.salt == nil)
            #expect(page.phases.map(\.state) == ["passed", "passed", "now", "ahead", "ahead"])

            let reached = try #require(try Hand.page(app, at: HandLog.at(12)).running)
            #expect(reached.toGo == nil && reached.fraction == 1 && reached.lasted == MacroDuration(hours: 16))
            #expect(try Hand.page(app, at: HandLog.at(12) - 1).running?.toGo == MacroDuration(minutes: 1))
        }

        @Test func pastFastsAreTheLastTenNewestFirst() throws {
            let short = Self.fast(from: HandLog.at(20, daysAgo: 1), end: HandLog.at(7))
            let old = (2...12).map { Self.fast(13, from: HandLog.at(19, daysAgo: $0), end: HandLog.at(8, daysAgo: $0 - 1)) }
            let page = try Hand.page(try Hand.app(fasts: [short] + old))
            #expect(page.past.count == 10 && page.new != nil)
            #expect(page.past.map(\.day) == (1...10).map { HandTrackers.day($0) })
            #expect(
                page.past[0]
                    == MacroPastFast(
                        id: short.id.uuidString, lasted: MacroDuration(hours: 11), goal: MacroGoal(hours: 16),
                        start: MacroMoment(millis: HandLog.at(20, daysAgo: 1), onToday: false), day: HandTrackers.day(1), reached: false))
            #expect(page.past.dropFirst().allSatisfy { $0.reached && $0.lasted == MacroDuration(hours: 13) })
            // The one that runs isn't one of them.
            let running = Self.fast(from: HandLog.at(8))
            #expect(try Hand.page(try Hand.app(fasts: [short, running])).past.map(\.id) == [short.id.uuidString])
        }

        // MARK: Start

        @Test func aStartIsSaidAndItsUndoTakesItOut() throws {
            let app = try Hand.app([Self.dinner])
            let action = UUID()
            let receipt = try Hand.start(app, action: action.uuidString)
            #expect(receipt.kind == "fastStarted" && receipt.canRetry == nil)
            #expect(receipt.tracker == MacroTrackerNews(from: MacroMoment(millis: Self.atDinner, onToday: false), goal: MacroGoal(hours: 16)))
            let stored = try #require(try Hand.stored(app).first)
            #expect(stored.id == action && stored.end == nil && stored.goalHours == 16 && stored.updatedAt == MacroAppTests.date(HandLog.now))
            #expect(try HandLog.undo(app, receipt.undo).kind == "undone")
            #expect(try Hand.stored(app).isEmpty)
            #expect(try Hand.page(app).new != nil)
            #expect(try HandLog.undo(app, receipt.undo).kind == "nothing")
        }

        @Test func startedTwiceIsOneFast() throws {
            try MacroAppTests.withFolder { path in
                let app = try Hand.app([Self.dinner], path: path)
                let action = UUID().uuidString
                let first = try Hand.start(app, action: action)
                let again = try Hand.start(app, action: action, tapped: HandLog.now, at: HandLog.at(9, 2))
                #expect(again.repeated && again.undo == first.undo && again.tracker == first.tracker)
                #expect(try Hand.stored(app).count == 1)

                // The app was ended before the answer came.
                let next = try MacroApp(path: path, catalogPath: "", inMemory: false)
                #expect(try Hand.start(next, action: action, tapped: HandLog.now, at: HandLog.at(9, 5)).kind == "nothing")
                #expect(try Hand.stored(next).count == 1)
                // Nor does it bring back one that has been ended since, or taken out.
                _ = try Hand.end(next, try #require(UUID(uuidString: action)), at: HandLog.at(9, 6))
                #expect(try Hand.start(next, action: action, tapped: HandLog.now, at: HandLog.at(9, 7)).kind == "nothing")
                _ = try Hand.delete(next, try #require(UUID(uuidString: action)), at: HandLog.at(9, 8))
                #expect(try Hand.start(next, action: action, tapped: HandLog.now, at: HandLog.at(9, 9)).kind == "nothing")
                #expect(try Hand.stored(next).isEmpty)
            }
        }

        @Test func stoppedAfterTheNotesItGoesOn() throws {
            let app = try Hand.app([Self.dinner])
            app.breakWrites(of: Fast.self)
            let action = UUID().uuidString
            #expect(throws: MacroCoreError.self) { _ = try Hand.start(app, Hand.draft(36, read: true), action: action) }
            #expect(try HandSettings.stored(app).fastingScreenSeen == MacroAppTests.date(HandLog.now), "they have been read")
            #expect(try Hand.stored(app).isEmpty)
            #expect(try Hand.page(app, Hand.draft(36)).safety == nil)
            app.mend()
            let receipt = try Hand.start(app, Hand.draft(36, read: true), action: action, tapped: HandLog.now, at: HandLog.at(9, 10))
            #expect(receipt.kind == "fastStarted" && receipt.tracker?.goal == MacroGoal(hours: 36))
            #expect(try HandSettings.stored(app).fastingScreenSeen == MacroAppTests.date(HandLog.now), "once")
        }

        @Test func stoppedAtTheNotesNothingStarts() throws {
            let app = try Hand.app([Self.dinner])
            app.breakWrites(of: MacroSettings.self)
            #expect(throws: MacroCoreError.self) { _ = try Hand.start(app, Hand.draft(36, read: true)) }
            #expect(try Hand.stored(app).isEmpty)
            #expect(try HandSettings.stored(app).fastingScreenSeen == nil)
        }

        @Test func tryAgainStartsItWhenItWasTapped() throws {
            let app = try Hand.app()
            app.breakWrites(of: Fast.self)
            let action = UUID().uuidString
            #expect(throws: MacroCoreError.self) { _ = try Hand.start(app, action: action) }
            app.mend()
            let receipt = try Hand.start(app, action: action, tapped: HandLog.now, at: HandLog.at(9, 10))
            #expect(receipt.tracker?.from == MacroMoment(millis: HandLog.now, onToday: true))
            #expect(try Hand.stored(app).map(\.start) == [MacroAppTests.date(HandLog.now)])

            // With a meal since, it's from that: it would be over at once.
            let fed = try Hand.app([Self.dinner, HandLog.food("Eggs", 210, at: HandLog.at(9, 5))])
            #expect(try Hand.start(fed, tapped: HandLog.now, at: HandLog.at(9, 10)).tracker?.from?.millis == HandLog.at(9, 5))
            #expect(try Hand.page(fed, at: HandLog.at(9, 10)).running != nil)
            // And from a clock that was ahead, it's now.
            let ahead = try Hand.app()
            #expect(try Hand.start(ahead, tapped: HandLog.at(11)).tracker?.from?.millis == HandLog.now)
        }

        // MARK: End

        @Test func tryAgainEndsItWhenItWasTapped() throws {
            let fast = Self.fast()
            let app = try Hand.app([Self.dinner], fasts: [fast])
            app.breakWrites(of: Fast.self)
            let action = UUID().uuidString
            #expect(throws: MacroCoreError.self) { _ = try Hand.end(app, fast.id, action: action) }
            app.mend()
            #expect(try Hand.page(app).running != nil)
            let receipt = try Hand.end(app, fast.id, action: action, tapped: HandLog.now, at: HandLog.at(9, 10))
            #expect(receipt.kind == "fastEnded" && receipt.tracker == MacroTrackerNews(lasted: MacroDuration(hours: 13)))
            #expect(try Hand.stored(app).map(\.end) == [MacroAppTests.date(HandLog.now)])
            let page = try Hand.page(app, at: HandLog.at(9, 10))
            #expect(page.running == nil && page.new != nil && page.past.map(\.lasted) == [MacroDuration(hours: 13)])
        }

        @Test func anEndIsBetweenTheStartAndNow() throws {
            let app = try Hand.app(fasts: [Self.fast()])
            let id = try #require(try Hand.stored(app).first).id
            _ = try Hand.end(app, id, tapped: HandLog.at(15))
            #expect(try Hand.stored(app).map(\.end) == [MacroAppTests.date(HandLog.now)], "one ahead of now wouldn't be over")
            #expect(try Hand.page(app).running == nil)
            let other = try Hand.app(fasts: [Self.fast()])
            let receipt = try Hand.end(other, try #require(try Hand.stored(other).first).id, tapped: HandLog.at(12, daysAgo: 1))
            #expect(receipt.tracker?.lasted == MacroDuration(minutes: 0))
            #expect(try Hand.stored(other).map(\.end) == [MacroAppTests.date(Self.atDinner)])
        }

        @Test func endingLeavesTheStoredStart() throws {
            let fast = Self.fast()
            let dessert = HandLog.food("Ice cream", 200, at: HandLog.at(20, 30, daysAgo: 1))
            let app = try Hand.app([Self.dinner, dessert], fasts: [fast])
            #expect(try Hand.page(app).running?.start.millis == HandLog.at(20, 30, daysAgo: 1))
            let receipt = try Hand.end(app, fast.id)
            #expect(receipt.tracker?.lasted == MacroDuration(hours: 12, minutes: 30), "as the page had it")
            #expect(try Hand.stored(app).map(\.start) == [fast.start])
            // So that without the dessert it's from dinner again.
            _ = try HandLog.delete(app, [dessert.id.uuidString])
            #expect(try Hand.page(app).past.map(\.lasted) == [MacroDuration(hours: 13)])
        }

        @Test func undoOfAnEndRunsAgain() throws {
            let fast = Self.fast()
            let app = try Hand.app([Self.dinner], fasts: [fast])
            let receipt = try Hand.end(app, fast.id)
            #expect(try HandLog.undo(app, receipt.undo, at: HandLog.at(9, 4)).kind == "undone")
            let stored = try #require(try Hand.stored(app).first)
            #expect(stored.end == nil && stored.start == fast.start && stored.goalHours == 16)
            #expect(try Hand.page(app, at: HandLog.at(9, 4)).running?.lasted == MacroDuration(hours: 13, minutes: 4))
            #expect(try HandLog.undo(app, receipt.undo).kind == "nothing")
        }

        @Test func anEndIsntTakenBackUnderAnotherFast() throws {
            let fast = Self.fast()
            let app = try Hand.app([Self.dinner], fasts: [fast])
            let receipt = try Hand.end(app, fast.id)
            _ = try Hand.start(app, at: HandLog.at(9, 1))
            #expect(try HandLog.undo(app, receipt.undo, at: HandLog.at(9, 2)).kind == "tooLate", "one at a time")
            #expect(try Hand.stored(app).count { $0.end == nil } == 1)
        }

        @Test func anEndIsntTakenBackOnceTheFastIsGone() throws {
            let fast = Self.fast()
            let app = try Hand.app(fasts: [fast])
            let receipt = try Hand.end(app, fast.id)
            #expect(try Hand.delete(app, fast.id).kind == "saved")
            #expect(try HandLog.undo(app, receipt.undo).kind == "tooLate")
            #expect(try Hand.stored(app).isEmpty)
        }

        /// From a phone whose clock is ahead, or before this one was set back.
        @Test func aStampAheadIsPassed() throws {
            var fast = Self.fast()
            fast.updatedAt = MacroAppTests.date(HandLog.at(15))
            let app = try Hand.app(fasts: [fast])
            #expect(try Hand.change(app, fast.id, goal: 18).kind == "saved")
            #expect(try Hand.page(app).running?.goal.hours == 18)
            let receipt = try Hand.end(app, fast.id)
            #expect(receipt.kind == "fastEnded")
            #expect(try Hand.stored(app).map(\.end) == [MacroAppTests.date(HandLog.now)])
            #expect(try HandLog.undo(app, receipt.undo).kind == "undone")
            #expect(try Hand.page(app).running != nil)
            #expect(try #require(try Hand.stored(app).first).updatedAt > MacroAppTests.date(HandLog.at(15)))
        }

        // MARK: Change and delete

        @Test func onlyWhatsAskedForChanges() throws {
            let fast = Self.fast()
            let dessert = HandLog.food("Ice cream", 200, at: HandLog.at(20, 30, daysAgo: 1))
            let app = try Hand.app([Self.dinner, dessert], fasts: [fast])
            let receipt = try Hand.change(app, fast.id, goal: 18)
            #expect(receipt.kind == "saved" && receipt.undo == nil)
            #expect(try Hand.stored(app).map(\.start) == [fast.start], "the dessert moved it, and may be deleted yet")
            #expect(try Hand.stored(app).map(\.goalHours) == [18])
            #expect(try Hand.change(app, fast.id, goal: 18).kind == "nothing")
            #expect(try Hand.change(app, fast.id, start: HandLog.at(22, daysAgo: 1)).kind == "saved")
            #expect(try Hand.stored(app).map(\.goalHours) == [18])
            #expect(try Hand.change(app, fast.id, start: HandLog.at(22, daysAgo: 1)).kind == "nothing")
            #expect(try Hand.change(app, fast.id, goal: 5).kind == "saved")
            #expect(try Hand.stored(app).map(\.goalHours) == [12], "a night at the least")
        }

        @Test func oneThatsOverOrGoneIsntChanged() throws {
            let over = Self.fast(end: HandLog.at(8))
            let app = try Hand.app(fasts: [over])
            #expect(try Hand.end(app, over.id).kind == "nothing", "it has ended")
            #expect(try Hand.change(app, over.id, goal: 18).kind == "tooLate")
            #expect(try Hand.change(app, over.id, start: HandLog.at(8, 30)).kind == "tooLate")
            #expect(try Hand.end(app, UUID()).kind == "tooLate")
            #expect(try Hand.change(app, UUID(), goal: 18).kind == "tooLate")
            #expect(try Hand.stored(app) == [over])
            // Nor one that a meal ended, which has no end written on it.
            let fed = try Hand.app([Self.dinner, HandLog.food("Eggs", 210, at: HandLog.at(8))], fasts: [Self.fast()])
            let id = try #require(try Hand.stored(fed).first).id
            #expect(try Hand.end(fed, id).kind == "nothing")
            #expect(try Hand.change(fed, id, goal: 18).kind == "tooLate")
            #expect(try Hand.stored(fed).map(\.end) == [nil])
        }

        @Test func aPastFastIsDeletedAndSaysNothing() throws {
            let (over, runs) = (Self.fast(from: HandLog.at(20, daysAgo: 3), end: HandLog.at(8, daysAgo: 2)), Self.fast())
            let app = try Hand.app(fasts: [over, runs])
            let receipt = try Hand.delete(app, over.id)
            #expect(receipt.kind == "saved" && receipt.undo == nil)
            #expect(try Hand.stored(app) == [runs])
            #expect(try Hand.delete(app, over.id).kind == "nothing")
            #expect(try Hand.delete(app, runs.id).kind == "tooLate", "it runs again, and no list has it")
            #expect(try Hand.stored(app) == [runs])
        }

        @Test func whatNoPageSendsIsRefused() throws {
            let fast = Self.fast()
            let app = try Hand.app(fasts: [fast])
            let id = fast.id.uuidString
            for edit in [
                MacroFastEdit(action: UUID().uuidString, id: id, kind: "goal"), MacroFastEdit(action: UUID().uuidString, id: id, kind: "start"),
                MacroFastEdit(action: UUID().uuidString, kind: "goal", goalHours: 18),
                MacroFastEdit(action: UUID().uuidString, id: id, kind: "end", goalHours: 18),
                MacroFastEdit(action: UUID().uuidString, id: "fast", kind: "goal", goalHours: 18), MacroFastEdit(action: "one", kind: "read"),
            ] {
                #expect(throws: MacroCoreError.self, "\(edit)") { _ = try Hand.edit(app, edit) }
            }
            #expect(throws: MacroCoreError.self) { _ = try Hand.start(app, action: "one") }
            #expect(throws: MacroCoreError.self) {
                _ = try app.endFastJSON(requestJSON: "{}", nowMillis: HandLog.now, zoneID: HandLog.newYork)
            }
            #expect(try Hand.stored(app) == [fast])
        }

        // MARK: What food does to it

        @Test func aMealEndsItAndSaysSo() throws {
            let oats = HandLog.food("Oatmeal", 320, at: HandLog.at(8, daysAgo: 2))
            let app = try Hand.app([oats, Self.dinner], fasts: [Self.fast()])
            let receipt = try HandLog.again(app, "food", [oats.id.uuidString])
            #expect(receipt.kind == "logged" && receipt.fast == MacroFastChange(kind: "ended", lasted: MacroDuration(hours: 13)))
            let page = try Hand.page(app)
            #expect(page.running == nil && page.past.map(\.lasted) == [MacroDuration(hours: 13)])
            #expect(try Hand.stored(app).map(\.end) == [nil], "nothing is written on it")
            // The next one has nothing to say of it.
            #expect(try HandLog.again(app, "food", [oats.id.uuidString], at: HandLog.at(9, 1)).fast == nil)
        }

        @Test func itsUndoBringsItBack() throws {
            let oats = HandLog.food("Oatmeal", 320, at: HandLog.at(8, daysAgo: 2))
            let app = try Hand.app([oats, Self.dinner], fasts: [Self.fast()])
            let receipt = try HandLog.again(app, "food", [oats.id.uuidString])
            let undone = try HandLog.undo(app, receipt.undo)
            #expect(undone.kind == "undone" && undone.fast == nil)
            #expect(try Hand.page(app).running?.lasted == MacroDuration(hours: 13))
        }

        /// At its time on a day that's being caught up, a meal ends the fast there.
        @Test func aMealLoggedForEarlierEndsItThen() throws {
            let oats = HandLog.food("Oatmeal", 320, at: HandLog.at(8, daysAgo: 3))
            let app = try Hand.app([oats], fasts: [Self.fast()])
            let receipt = try HandLog.again(app, "food", [oats.id.uuidString], on: HandLog.yesterday, to: HandLog.at(23, 30, daysAgo: 1))
            #expect(receipt.fast == MacroFastChange(kind: "ended", lasted: MacroDuration(hours: 3, minutes: 30)))
        }

        @Test func aMealForLaterDoesntEndItYet() throws {
            let oats = HandLog.food("Oatmeal", 320, at: HandLog.at(8, daysAgo: 3))
            let app = try Hand.app([oats, Self.dinner], fasts: [Self.fast()])
            #expect(try HandLog.again(app, "food", [oats.id.uuidString], to: HandLog.at(11)).fast == nil)
            #expect(try Hand.page(app).running != nil)
            #expect(try Hand.page(app, at: HandLog.at(11)).running == nil, "and does at its time")
        }

        @Test func movingAMealEndsItOrSetsItRunning() throws {
            let eggs = HandLog.food("Eggs", 210, at: HandLog.at(8))
            let app = try Hand.app([Self.dinner, eggs], fasts: [Self.fast()])
            func move(_ intent: String = "move", to millis: Int64) throws -> MacroReceipt {
                let request = MacroPlaceRequest(
                    action: UUID().uuidString, ids: [eggs.id.uuidString], intent: intent, now: false, toMillis: millis, days: [])
                return try HandLog.decode(
                    app.placeFoodsJSON(requestJSON: BridgeJSON.string(request), nowMillis: HandLog.now, zoneID: HandLog.newYork))
            }
            let away = try move(to: HandLog.at(18, daysAgo: 1))
            #expect(away.kind == "moved" && away.fast == MacroFastChange(kind: "running"))
            #expect(try Hand.page(app).running != nil)
            #expect(try move(to: HandLog.at(17, daysAgo: 1)).fast == nil, "it ran before too")
            let back = try move(to: HandLog.at(8, 30))
            #expect(back.fast == MacroFastChange(kind: "ended", lasted: MacroDuration(hours: 12, minutes: 30)))
            // A copy that ends it is said as a food that's logged.
            _ = try move(to: HandLog.at(18, daysAgo: 1))
            let copy = try move("copy", to: HandLog.at(7))
            #expect(copy.kind == "copied" && copy.fast == MacroFastChange(kind: "ended", lasted: MacroDuration(hours: 11)))
        }

        @Test func deletingAMealSaysNothingOfIt() throws {
            let eggs = HandLog.food("Eggs", 210, at: HandLog.at(8))
            let app = try Hand.app([Self.dinner, eggs], fasts: [Self.fast()])
            #expect(try Hand.page(app).running == nil)
            #expect(try HandLog.delete(app, [eggs.id.uuidString]).fast == nil)
            #expect(try Hand.page(app).running != nil)
        }

        @Test func dessertMovesTheStart() throws {
            let ice = HandLog.food("Ice cream", 200, at: HandLog.at(20, daysAgo: 4))
            let app = try Hand.app([ice, Self.dinner], fasts: [Self.fast()])
            let at = HandLog.at(20, 40, daysAgo: 1)
            // Logged for half past eight at ten past: it's on the way.
            let receipt = try HandLog.again(app, "food", [ice.id.uuidString], to: HandLog.at(20, 30, daysAgo: 1), at: HandLog.at(20, 10, daysAgo: 1))
            #expect(receipt.fast == nil)
            #expect(try Hand.page(app, at: HandLog.at(20, 29, daysAgo: 1)).running?.start.millis == Self.atDinner)
            let running = try #require(try Hand.page(app, at: at).running)
            #expect(running.start.millis == HandLog.at(20, 30, daysAgo: 1) && running.lasted == MacroDuration(minutes: 10))
            #expect(running.earliestMillis == HandLog.at(20, 30, daysAgo: 1))
            // A start before it comes to the one that's shown.
            #expect(try Hand.change(app, Hand.stored(app)[0].id, start: Self.atDinner, at: at).kind == "nothing")
            #expect(try Hand.stored(app).map(\.start) == [MacroAppTests.date(Self.atDinner)])
        }

        @Test func coffeeInTheGoalsLastHour() throws {
            // 45 kcal, with milk.
            let coffee = HandLog.food("Latte, small", 45, at: HandLog.at(7, daysAgo: 4))
            let app = try Hand.app([coffee, Self.dinner], fasts: [Self.fast()])
            #expect(try HandLog.again(app, "food", [coffee.id.uuidString], at: HandLog.at(11, 20)).fast == nil)
            #expect(try Hand.page(app, at: HandLog.at(11, 59)).running?.toGo == MacroDuration(minutes: 1))
            #expect(try #require(try Hand.page(app, at: HandLog.at(12)).running).toGo == nil, "it gets there")
            // Another within the hour makes a meal of the two, which began with the first.
            let second = try HandLog.again(app, "food", [coffee.id.uuidString], at: HandLog.at(11, 50))
            #expect(second.fast == MacroFastChange(kind: "ended", lasted: MacroDuration(hours: 15, minutes: 20)))
            #expect(try Hand.page(app, at: HandLog.at(12)).past.map(\.reached) == [false])
        }

        // MARK: Clocks

        @Test func theFastOverMidnight() throws {
            let app = try Hand.app([Self.dinner], fasts: [Self.fast()])
            let midnight = HandLog.at(0)
            let before = try Hand.page(app, at: midnight - 1)
            #expect(before.running?.start.onToday == true && before.today == HandLog.yesterday && before.asksAgainMillis == midnight + 999)
            let after = try Hand.page(app, at: midnight)
            #expect(after.running?.start.onToday == false && after.running?.lasted == MacroDuration(hours: 4) && after.today == HandLog.today)
        }

        /// The hours are real ones, whatever the clocks say.
        @Test func overTheClocksChange() throws {
            for (day, hours) in [(Day(year: 2027, month: 3, day: 14), 9), (Day(year: 2027, month: 11, day: 7), 11)] {
                let (bed, morning) = (try Self.time(day.adding(days: -1), 22), try Self.time(day, 8))
                let app = try Hand.app(fasts: [Self.fast(13, from: bed)])
                let running = try #require(try Hand.page(app, at: morning).running)
                #expect(running.lasted == MacroDuration(hours: hours) && running.toGo == MacroDuration(hours: 13 - hours), "\(day)")
                let id = try #require(try Hand.stored(app).first).id
                #expect(try Hand.end(app, id, at: morning).tracker?.lasted == MacroDuration(hours: hours))
            }
        }

        @Test func inAnotherZone() throws {
            let app = try Hand.app([Self.dinner], fasts: [Self.fast()])
            // 23:00 on the same Monday, and dinner was at ten that morning.
            let page = try Hand.page(app, at: HandLog.now, zone: "Asia/Tokyo")
            #expect(page.running?.start == MacroMoment(millis: Self.atDinner, onToday: true) && page.today == HandLog.today)
            #expect(page.running?.lasted == MacroDuration(hours: 13))
            _ = try Hand.end(app, try #require(try Hand.stored(app).first).id)
            #expect(try Hand.page(app, zone: "Asia/Tokyo").past.map(\.day) == [HandLog.today])
            #expect(try Hand.page(app).past.map(\.day) == [HandLog.yesterday])
        }

        @Test func theClockSetBack() throws {
            // Begun at half past nine, on a clock that then went back to nine.
            let app = try Hand.app(fasts: [Self.fast(from: HandLog.at(9, 30))])
            let page = try Hand.page(app)
            let running = try #require(page.running)
            #expect(running.lasted == MacroDuration(minutes: 0) && running.fraction == 0 && running.toGo == MacroDuration(hours: 16))
            #expect(page.phases[0].state == "now" && page.asksAgainMillis == HandLog.at(9, 31))
            // It ends no earlier than it began, which this clock hasn't come to.
            let id = try #require(try Hand.stored(app).first).id
            #expect(try Hand.end(app, id).tracker?.lasted == MacroDuration(minutes: 0))
            #expect(try Hand.stored(app).map(\.end) == [MacroAppTests.date(HandLog.at(9, 30))])
            let ended = try Hand.page(app)
            #expect(ended.running != nil && ended.asksAgainMillis == HandLog.at(9, 30))
            #expect(try Hand.page(app, at: HandLog.at(9, 30)).running == nil)
        }

        // MARK: When to ask again

        @Test func whenToAskAgain() throws {
            let app = try Hand.app([Self.dinner], fasts: [Self.fast()])
            func asks(_ app: MacroApp, at millis: Int64, _ draft: MacroFastDraft? = nil) throws -> Int64? {
                try Hand.page(app, draft, at: millis).asksAgainMillis
            }
            #expect(try asks(app, at: HandLog.now) == HandLog.at(9, 1))
            #expect(try asks(app, at: HandLog.now + 30_000) == HandLog.at(9, 1))
            #expect(try asks(app, at: HandLog.at(9, 1) - 200) == HandLog.at(9, 1) + 800, "never sooner than a second")
            // Lunch for later ends it at its time.
            try app.put([HandLog.food("Lunch", 600, at: HandLog.now + 45_000)], try HandLog.moment())
            #expect(try asks(app, at: HandLog.now) == HandLog.now + 45_000)
            #expect(try Hand.page(app, at: HandLog.now + 45_000).running == nil)

            // Past a day too: what's left is said to the minute.
            let long = try Hand.app(fasts: [Self.fast(48, from: HandLog.at(8, daysAgo: 1))])
            #expect(try asks(long, at: HandLog.now) == HandLog.at(9, 1))
            #expect(try Hand.page(long).running?.toGo == MacroDuration(hours: 23))

            // At twelve hours past its goal it still runs, and a moment later it doesn't.
            let forgotten = try Hand.app(fasts: [Self.fast(13)])
            #expect(try Hand.page(forgotten, at: HandLog.at(21)).running != nil)
            let next = try #require(try asks(forgotten, at: HandLog.at(21)))
            #expect(next == HandLog.at(21) + 1_000)
            #expect(try Hand.page(forgotten, at: next).running == nil)
        }

        @Test func whenToAskAgainBeforeItStarts() throws {
            func asks(_ app: MacroApp, at millis: Int64) throws -> Int64? { try Hand.page(app, at: millis).asksAgainMillis }
            let app = try Hand.app([Self.dinner])
            #expect(try asks(app, at: HandLog.now) == HandLog.at(20) + 1, "a day after dinner it isn't one to start from")
            #expect(try Hand.page(app, at: HandLog.at(20)).new?.hasMeal == true)
            #expect(try Hand.page(app, at: HandLog.at(20) + 1).new?.hasMeal == false)
            #expect(try asks(app, at: HandLog.at(20) + 1) == HandLog.at(24), "the next day")

            let eggs = try Hand.app([HandLog.food("Eggs", 210, at: HandLog.now)])
            #expect(try asks(eggs, at: HandLog.now) == HandLog.at(9, 1) + 1)
            #expect(try Hand.page(eggs, at: HandLog.at(9, 1) + 1).new?.hasMeal == true)

            // The meal's first food leaves the day before its last does, and what's left may be no meal.
            let slow = try Hand.app([
                HandLog.food("Soup", 400, at: HandLog.at(12, daysAgo: 1)), HandLog.food("Tea with milk", 20, at: HandLog.at(12, 30, daysAgo: 1)),
            ])
            #expect(try Hand.page(slow, at: HandLog.at(12)).new?.start.millis == HandLog.at(12, 30, daysAgo: 1))
            #expect(try asks(slow, at: HandLog.at(11)) == HandLog.at(12) + 1)
            #expect(try Hand.page(slow, at: HandLog.at(12) + 1).new?.hasMeal == false)

            try app.put([HandLog.food("Lunch", 600, at: HandLog.at(9, 20))], try HandLog.moment())
            #expect(try asks(app, at: HandLog.now) == HandLog.at(9, 20))
        }

        // MARK: The gaps on the Log tab

        /// Each card's food and the gap before it.
        private func gaps(_ app: MacroApp, on day: String? = nil, at millis: Int64 = HandLog.now) throws -> [String: MacroGap] {
            var gaps: [String: MacroGap] = [:]
            for card in try HandLog.day(app, day, at: millis).items.compactMap(\.meal) { gaps[card.foods[0].name] = card.gap }
            return gaps
        }

        private static func meals(daysAgo: Int) -> [FoodEntry] {
            [
                HandLog.food("Oatmeal", 320, at: HandLog.at(8, daysAgo: daysAgo)),
                HandLog.food("Banana", 105, at: HandLog.at(9, 20, daysAgo: daysAgo)),
                HandLog.food("Tea", 2, at: HandLog.at(10, 30, daysAgo: daysAgo)), HandLog.food("Soup", 410, at: HandLog.at(12, 40, daysAgo: daysAgo)),
                HandLog.food("Pasta", 700, at: HandLog.at(19, 15, daysAgo: daysAgo)),
            ]
        }

        @Test func gapsOnlyOnDaysThatCount() throws {
            let there = [
                "Banana": MacroGap(lasted: MacroDuration(hours: 1, minutes: 20), band: "close", label: "Under 2 h"),
                "Soup": MacroGap(lasted: MacroDuration(hours: 3, minutes: 20), band: "spaced", label: "3–5 h"),
                "Pasta": MacroGap(lasted: MacroDuration(hours: 6, minutes: 35), band: "long", label: "Over 5 h"),
            ]
            let app = try Hand.app(Self.meals(daysAgo: 1) + Self.meals(daysAgo: 2), complete: [1])
            #expect(try gaps(app, on: HandTrackers.day(1)) == there, "none on the day's first, nor on what isn't a meal")
            #expect(try gaps(app, on: HandTrackers.day(2)).isEmpty, "it isn't known to be all of the day")
            #expect(try gaps(app, on: HandTrackers.day(-1)).isEmpty)

            // Today counts as far as it's got.
            let today = try Hand.app(Self.meals(daysAgo: 0))
            #expect(try gaps(today, at: HandLog.at(13)) == there.filter { $0.key != "Pasta" }, "dinner is for later")
            #expect(try gaps(today, at: HandLog.at(20)) == there)
        }

        @Test func noGapsWhileItsOff() throws {
            let app = try Hand.app(Self.meals(daysAgo: 1), complete: [1]) { $0.tracksMealTiming = false }
            #expect(try gaps(app, on: HandTrackers.day(1)).isEmpty)
        }
    }
}
