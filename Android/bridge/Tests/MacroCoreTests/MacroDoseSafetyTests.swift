import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

extension MacroCoreSuites {
    /// What must hold of a dose whatever is tapped: what counts, on which day, and that too much of something is said first.
    @Suite("What's safe about Macro's doses")
    struct MacroDoseSafetyTests {
        typealias Hand = HandTrackers

        private static let caffeine = Hand.supplement("Caffeine", [Dose(time: .morning)], unit: "tablet", [("Caffeine", 200, "mg")])

        /// Not marked is unknown and skipped is nothing: neither puts anything in the day.
        @Test func onlyWhatsTakenCounts() throws {
            let app = try Hand.app([Self.caffeine, Hand.gummy], entries: [HandLog.food("Eggs", 210, at: HandLog.at(8))])
            func counted() throws -> [Double] {
                let page = try Hand.page(app)
                return [
                    Double(try #require(page.drinks?.caffeine).total), Double(try HandLog.day(app).summary.kcal), Double(page.doses?.taken ?? -1),
                ]
            }
            #expect(try counted() == [0, 210, 0])
            _ = try Hand.mark(app, Hand.ids(Self.caffeine) + Hand.ids(Hand.gummy), "skipped")
            #expect(try counted() == [0, 210, 0] && Hand.logs(app).allSatisfy { $0.amounts.isEmpty && $0.nutrients == nil })
            _ = try Hand.mark(app, Hand.ids(Self.caffeine) + Hand.ids(Hand.gummy))
            #expect(try counted() == [200, 240, 2])
            _ = try Hand.mark(app, Hand.ids(Self.caffeine), "open")
            #expect(try counted() == [0, 240, 1])
            _ = try Hand.mark(app, Hand.ids(Hand.gummy), "skipped")
            #expect(try counted() == [0, 210, 0])
        }

        /// A gummy's calories are the day's as soon as it's taken, before anything has settled.
        @Test func aGummysCaloriesAreOnToday() throws {
            let app = try Hand.app([Hand.gummy], entries: [HandLog.food("Eggs", 210, at: HandLog.at(8))])
            #expect(try HandData.today(app).hero.eaten == 210)
            let before = try Hand.page(app).analysis
            _ = try Hand.mark(app, Hand.ids(Hand.gummy))
            #expect(try HandData.today(app).hero.eaten == 240 && HandLog.day(app).summary.kcal == 240)
            #expect(try Hand.page(app).analysis == before)
        }

        /// Skipping included: a day ahead has no doses to say anything of.
        @Test func nothingIsMarkedAhead() throws {
            let app = try Hand.app([Hand.fishOil])
            let tomorrow = Hand.day(-1)
            for state in ["taken", "skipped", "open"] {
                #expect(throws: MacroCoreError.self, "\(state)") { try Hand.mark(app, Hand.ids(Hand.fishOil), state, on: tomorrow) }
            }
            #expect(throws: MacroCoreError.self) { try Hand.mark(app, Hand.ids(Hand.fishOil), time: "morning", on: tomorrow) }
            #expect(throws: MacroCoreError.self) { try Hand.extra(app, Hand.fishOil, on: tomorrow) }
            #expect(try Hand.logs(app).isEmpty && Hand.page(app, on: tomorrow).doses == nil)
            // It's the caller's own day: tomorrow in Tokyo while it's Monday evening in New York.
            let evening = HandLog.at(20)
            #expect(throws: MacroCoreError.self) { try Hand.mark(app, Hand.ids(Hand.fishOil, 0), on: tomorrow, at: evening) }
            #expect(try Hand.mark(app, Hand.ids(Hand.fishOil, 0), on: tomorrow, at: evening, zone: "Asia/Tokyo").kind == "saved")
        }

        /// Over doses marked with taps, on days that are known. One that's skipped, or not marked, puts nobody over.
        @Test func overALimitIsFirstInUpNext() throws {
            let zinc = Hand.supplement("Zinc 50", [Dose(time: .morning)], [("Zinc", 50, "mg")])
            func app(_ state: String) throws -> MacroApp {
                let app = try HandWeek.app { [HandWeek.bowl($0)] }
                try app.put([zinc], try HandLog.moment())
                for ago in 1...5 {
                    _ = try Hand.mark(app, Hand.ids(zinc), "taken", on: Hand.day(ago))
                    if state != "taken" { _ = try Hand.mark(app, Hand.ids(zinc), state, on: Hand.day(ago)) }
                }
                _ = try HandLog.settle(app)
                return app
            }
            let row = try #require(try HandLog.more(app("taken")).upNext.first)
            #expect(row.kind == "overLimit" && row.overLimit?.key == "zinc" && row.overLimit?.source == "Zinc 50")
            #expect(row.overLimit?.upper == MacroQuantity(value: 40, unit: "mg"))
            for state in ["skipped", "open"] {
                #expect(try !HandLog.more(app(state)).upNext.contains { $0.kind == "overLimit" }, "\(state)")
            }
        }

        /// A label misread, or a backup that's damaged: a serving can't hold it, so it isn't in the day.
        @Test func anImpossibleAmountIsntCounted() throws {
            let misread = Hand.supplement(
                "Energy", [Dose(time: .morning)], [("Caffeine", 1_501, "mg"), ("Calories", 2_001, "kcal"), ("Zinc", 10, "mg")])
            let most = Hand.supplement("Most", [Dose(time: .morning)], [("Caffeine", 1_500, "mg")])
            let app = try Hand.app([misread, most], entries: [HandLog.food("Eggs", 210, at: HandLog.at(8))])
            _ = try Hand.mark(app, Hand.ids(misread))
            #expect(try Hand.page(app).drinks?.caffeine?.total == 0 && HandLog.day(app).summary.kcal == 210)
            #expect(try Hand.logs(app).first?.amounts == ["zinc": 10])
            _ = try Hand.mark(app, Hand.ids(most))
            #expect(try Hand.page(app).drinks?.caffeine?.total == 1_500)
        }

        /// Its plan stays, and what was taken of it stays too: it's only not due.
        @Test func pausedHasNothingDue() throws {
            let app = try Hand.app([Hand.fishOil])
            let moment = try HandLog.moment()
            _ = try Hand.mark(app, Hand.ids(Hand.fishOil, 0))
            var paused = Hand.fishOil
            (paused.paused, paused.updatedAt) = (true, moment.now)
            try app.put([paused], moment)
            let doses = try #require(try Hand.page(app).doses)
            #expect(doses.open == 0 && doses.canTake.isEmpty && doses.taken == 1 && doses.openNames.isEmpty)
            #expect(try Hand.page(app, on: HandLog.yesterday).doses?.times.isEmpty == true)
            #expect(try Hand.mark(app, Hand.ids(Hand.fishOil, 1)).kind == "tooLate")
            #expect(try Hand.mark(app, Hand.ids(Hand.fishOil, 1), time: "evening").kind == "nothing")
            #expect(try Hand.extra(app, Hand.fishOil).kind == "tooLate" && Hand.logs(app).count == 1)
        }

        /// The same dose through every way there is to take it, one after another: it's one dose.
        @Test func noWayOfTakingItTakesItTwice() throws {
            let app = try Hand.app([Self.caffeine, Hand.fishOil])
            let morning = Hand.ids(Self.caffeine) + Hand.ids(Hand.fishOil, 0)
            _ = try Hand.mark(app, Hand.ids(Self.caffeine))
            _ = try Hand.mark(app, morning, time: "morning")
            _ = try Hand.mark(app, morning)
            _ = try Hand.mark(app, morning, time: "morning", at: HandLog.at(10))
            #expect(try Hand.logs(app).count == 2 && Hand.page(app).drinks?.caffeine?.total == 200)
        }
    }
}
