import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

extension HandLog {
    static func more(
        _ app: MacroApp, away: [MacroPutAway] = [], at millis: Int64 = now, zone: String = newYork
    ) throws -> MacroTodayMore {
        let request = BridgeJSON.string(MacroTodayMoreRequest(hidden: away))
        return try decode(app.todayMoreJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }

    static func fits(
        _ app: MacroApp, _ id: String, action: String = UUID().uuidString, at millis: Int64 = now, zone: String = newYork
    ) throws -> MacroReceipt {
        let request = BridgeJSON.string(MacroFitsRequest(action: action, id: id))
        return try decode(app.logFitsJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }

    @discardableResult
    static func mark(
        _ app: MacroApp, _ state: String?, on day: String = yesterday, at millis: Int64 = now, zone: String = newYork
    ) throws -> MacroReceipt {
        let request = BridgeJSON.string(MacroDayStateRequest(day: day, state: state))
        return try decode(app.markDayJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }
}

extension MacroTodayMore {
    var fits: MacroUpNextItem? { upNext.first { $0.kind == "whatFits" } }
}

extension MacroCoreSuites {
    /// What's waiting on Today and the day's mark. What waits, what fits and which days are asked are NutritionEngine's (`UpNextTests`,
    /// `WhatFitsTests`, `DayStateEditTests`): these are about which records and which moment they're given, and what's written.
    @Suite("What's next on Macro's Today")
    struct MacroTodayMoreTests {
        /// Someone on a coach's 2,100 kcal and 180 g of protein who had chicken with rice three evenings before the Monday, nothing on the
        /// Sunday, and a lunch at noon that Monday which leaves 600 kcal. The week's check-in is put away: while a cut asks how the week
        /// felt it has the last place, which is What fits' here.
        private static func hungry(rice: String = "Rice", lunch: Double = 1_500) throws -> MacroApp {
            let app = try HandPlan.cutting(own: true)
            #expect(try HandPlan.change(app, "gotIt", of: HandPlan.checkInID()).result == "saved")
            try app.database.save(
                [
                    HandLog.food("Chicken", 290, at: HandLog.at(19, daysAgo: 3)), HandLog.food(rice, 275, at: HandLog.at(19, 1, daysAgo: 3)),
                    HandLog.food("Lunch", lunch, at: HandLog.at(12)),
                ])
            app.records = nil
            return app
        }

        // MARK: Past a safe limit

        /// Zinc counts from food and capsules together, and 50 mg a day of it from a capsule is past the 40 that are safe.
        @Test func theSafeLimitComesFirstInUpNext() throws {
            let app = try HandWeek.app { [HandWeek.bowl($0)] }
            #expect(try !HandLog.more(app).upNext.contains { $0.kind == "overLimit" })
            let salty = try HandWeek.app { [HandWeek.bowl($0, sodium: 3_000)] }
            #expect(try !HandLog.more(salty).upNext.contains { $0.kind == "overLimit" }, "past a limit to stay under isn't past a safe one")
            try HandWeek.take("Zinc 50", "Zinc", mg: 50, app)
            let next = try HandLog.more(app).upNext
            let row = try #require(next.first)
            #expect(row.kind == "overLimit" && row.actions == ["putAway"] && row.title == nil && row.detail == nil && row.of == nil)
            #expect(
                row.overLimit
                    == MacroOverLimit(key: "zinc", label: "Zinc", source: "Zinc 50", upper: MacroQuantity(value: 40, unit: "mg")))
            #expect(next.dropFirst().allSatisfy { $0.overLimit == nil } && next.count <= 2)
        }

        /// The list is the phone's, and what's in it is judged at each call's own moment.
        @Test func aLimitPutAwayIsBackInThreeDays() throws {
            let app = try HandWeek.app { [HandWeek.bowl($0)] }
            try HandWeek.take("Zinc 50", "Zinc", mg: 50, app)
            func isUp(_ away: [MacroPutAway], at millis: Int64 = HandLog.now) throws -> Bool {
                try HandLog.more(app, away: away, at: millis).upNext.contains { $0.overLimit?.key == "zinc" }
            }
            let away = try HandWeek.putAway(app, "zinc")
            #expect(try isUp([]) && !isUp(away))
            #expect(try isUp([MacroPutAway(key: "magnesium", untilMillis: HandLog.now + 60_000)]), "another nutrient's")
            let until = try #require(away.first).untilMillis
            #expect(until == HandLog.now + 3 * 86_400_000)
            #expect(
                try !isUp([MacroPutAway(key: "zinc", untilMillis: HandLog.now + 1)]) && isUp([MacroPutAway(key: "zinc", untilMillis: HandLog.now)]))
        }

        /// One at a time, as on iOS: the next is up once the first has been put away.
        @Test func theNextLimitTakesItsPlace() throws {
            let app = try HandWeek.app { [HandWeek.bowl($0)] }
            try HandWeek.take("Zinc 50", "Zinc", mg: 50, app)
            try HandWeek.take("Iron 65", "Iron", mg: 65, app)
            func limits(_ away: [MacroPutAway] = []) throws -> [String] {
                try HandLog.more(app, away: away).upNext.compactMap { $0.overLimit?.key }
            }
            let first = try #require(try limits().first)
            #expect(try limits().count == 1)
            let second = try limits(try HandWeek.putAway(app, first))
            #expect(Set([first] + second) == ["zinc", "iron"] && second.count == 1)
        }

        // MARK: Your shape

        /// The same row as Progress has.
        @Test func theShapeIsProgresss() throws {
            let app = try HandWeek.app { [HandWeek.bowl($0)] }
            let shape = try HandLog.more(app).shape
            #expect(try shape == HandProgress.progress(app).shape && shape.axes.count == 6 && !shape.known.isEmpty)
            let nobody = try HandLog.more(try MacroApp(path: "", catalogPath: "", inMemory: true)).shape
            #expect(nobody.axes.count == 6 && nobody.known.isEmpty)
        }

        // MARK: What's next

        @Test func upNextSaysWhatsWaiting() throws {
            let app = try Self.hungry()
            let evening = HandLog.at(18)
            let next = try HandLog.more(app, at: evening).upNext
            #expect(next.map(\.kind) == ["catchUp", "whatFits"])
            let empty = try #require(next.first)
            #expect(empty.title == "Yesterday is empty" && empty.detail?.isEmpty == false && empty.day == HandLog.yesterday)
            #expect(empty.foods.isEmpty && empty.kcal == nil && empty.leaves == nil && !empty.onTarget)
        }

        /// Lunch is logged at noon and Today is opened in the afternoon: the hour alone brings it.
        @Test func proteinComesAtThreeWithNothingWritten() throws {
            let app = try Self.hungry()
            let noon = try HandLog.settle(app, at: HandLog.at(12, 1))
            #expect(try HandLog.more(app, at: HandLog.at(12, 1)).upNext.map(\.kind) == ["catchUp"])
            #expect(try HandLog.settle(app, at: HandLog.at(14, 59)).analysis == noon.analysis)

            let three = try HandLog.settle(app, at: HandLog.at(15))
            #expect(three.analysis == noon.analysis + 1 && three.revision == noon.revision)
            let next = try HandLog.more(app, at: HandLog.at(15)).upNext
            #expect(next.map(\.kind) == ["catchUp", "protein"])
            let protein = try #require(next.last)
            #expect(protein.title == "120 g protein to go" && protein.detail?.isEmpty == false && protein.actions == ["log"])
            #expect(protein.foods.isEmpty && protein.day == nil && protein.of == nil)

            #expect(try HandLog.settle(app, at: HandLog.at(18)).analysis == three.analysis, "once is enough")
            #expect(try HandLog.more(app, at: HandLog.at(18)).upNext.map(\.kind) == ["catchUp", "whatFits"], "two at most")
        }

        /// Three in the afternoon in New York is ten in the morning in Honolulu.
        @Test func proteinGoesByTheZonesOwnHour() throws {
            let app = try Self.hungry()
            let honolulu = "Pacific/Honolulu"
            let morning = try HandLog.settle(app, at: HandLog.at(12, 1), zone: honolulu)
            #expect(try HandLog.settle(app, at: HandLog.at(15), zone: honolulu).analysis == morning.analysis)
            #expect(try HandLog.settle(app, at: HandLog.at(20), zone: honolulu).analysis == morning.analysis + 1)
            #expect(try HandLog.more(app, at: HandLog.at(20), zone: honolulu).upNext.contains { $0.kind == "protein" })
        }

        @Test func whatFitsComesAtFiveWithNothingWritten() throws {
            let app = try Self.hungry()
            #expect(try HandLog.more(app, at: HandLog.at(8)).fits == nil)
            #expect(try HandLog.more(app, at: HandLog.at(16, 59)).fits == nil)
            let before = app.revision
            let fits = try #require(try HandLog.more(app, at: HandLog.at(17)).fits)
            #expect(app.revision == before, "it came with the clock")
            #expect(fits.foods.map(\.title) == ["Chicken", "Rice"] && fits.foods.map(\.short) == ["Chicken", "Rice"])
            #expect(fits.kcal == 565 && fits.leaves == 35 && fits.onTarget && fits.title == nil && fits.day == nil)

            // Something small at six is a meal under way until 45 minutes after it, and off what's left.
            try app.put([HandLog.food("Soup", 200, at: HandLog.at(18))], try HandLog.moment(HandLog.at(18)))
            #expect(try HandLog.more(app, at: HandLog.at(18, 44)).fits == nil)
            let late = try #require(try HandLog.more(app, at: HandLog.at(18, 45)).fits)
            #expect(late.foods.map(\.title) == ["Chicken"] && late.leaves == 110 && !late.onTarget)
            #expect(try HandLog.more(app, at: HandLog.at(23, 59)).fits != nil)
            #expect(try HandLog.more(app, at: HandLog.at(24, 1)).fits == nil, "Tuesday has only begun")
        }

        /// Six in the evening in New York is noon in Honolulu and nearly midnight in London.
        @Test func theEveningIsTheZonesOwn() throws {
            let app = try Self.hungry()
            #expect(try HandLog.more(app, at: HandLog.at(18), zone: "Pacific/Honolulu").fits == nil)
            #expect(try HandLog.more(app, at: HandLog.at(18), zone: "Europe/London").fits != nil)
        }

        /// One taken is eaten, as a soup of as much would be.
        @Test func aSupplementsCaloriesAreOffWhatsLeft() throws {
            let app = try Self.hungry()
            let three = MacroAppTests.date(HandLog.at(15))
            let whey = Supplement(
                facts: SupplementFacts(id: "whey", name: "Whey", servingCount: 1, unit: "scoop", ingredients: [], source: .dsld), updatedAt: three)
            var shake = SupplementLog(supplement: whey, doseID: nil, date: three, day: HandPlan.day(0), count: 1, updatedAt: three)
            shake.nutrients = Nutrients(kcal: 200, protein: 40, carbs: 5, fat: 2)
            try app.database.save([shake])
            app.records = nil
            let fits = try #require(try HandLog.more(app, at: HandLog.at(18)).fits)
            #expect(fits.foods.map(\.title) == ["Chicken"] && fits.leaves == 110)
        }

        /// The row has room for a short one, and what couldn't be saved is said by the name it has in the log.
        @Test func aFoodThatFitsHasItsNameInFullToo() throws {
            let fits = try #require(try HandLog.more(try Self.hungry(rice: "Rice, white, long-grain, cooked"), at: HandLog.at(18)).fits)
            #expect(fits.foods.map(\.fullName) == ["Chicken", "Rice, white, long-grain, cooked"])
            #expect(fits.foods.last?.title != fits.foods.last?.fullName && fits.foods.last?.short != fits.foods.last?.fullName)
        }

        @Test func withNoCaloriesToFillNothingFits() throws {
            let eaten = [HandLog.food("Chicken", 290, at: HandLog.at(19, daysAgo: 3)), HandLog.food("Lunch", 1_500, at: HandLog.at(12))]
            #expect(try HandLog.more(try HandLog.app(eaten), at: HandLog.at(20)).fits == nil, "the assessment has no target")
            #expect(try HandLog.more(try Self.hungry(lunch: 2_100), at: HandLog.at(20)).fits == nil)
        }

        @Test func whatFitsLogsItsFoodsInOneGo() throws {
            let app = try Self.hungry()
            let evening = HandLog.at(18)
            let fits = try #require(try HandLog.more(app, at: evening).fits)
            let action = UUID().uuidString
            let receipt = try HandLog.fits(app, fits.id, action: action, at: evening)
            #expect(receipt.kind == "logged" && receipt.foods == 2 && receipt.kcal == 565 && receipt.name == nil)
            let logged = try HandLog.stored(app).suffix(2)
            #expect(logged.map(\.name) == ["Chicken", "Rice"])
            // A second apart, so they keep their order, and none of them later food.
            #expect(logged.map(\.date.wholeMilliseconds) == [evening - 1_000, evening])
            #expect(try HandLog.more(app, at: evening + 5_000).fits == nil)

            #expect(try HandLog.fits(app, fits.id, action: action, at: evening + 6_000).repeated)
            #expect(try HandLog.stored(app).count == 5)
            #expect(try HandLog.undo(app, receipt.undo, at: evening + 7_000).kind == "undone")
            #expect(try HandLog.stored(app).count == 3)

            // Offered again it's the same row, and another dinner: by the old action there's nothing more to log.
            #expect(try HandLog.more(app, at: evening + 8_000).fits?.id == fits.id)
            let late = try HandLog.fits(app, fits.id, action: action, at: evening + 9_000)
            #expect(try late.repeated && HandLog.stored(app).count == 3)
            let again = try HandLog.fits(app, fits.id, at: evening + 10_000)
            #expect(try again.kind == "logged" && !again.repeated && HandLog.stored(app).count == 5)
        }

        /// What fits is worked out from the log as it is, so by the tap it can be something else than the row said.
        @Test func anOptionOfferedBeforeIsTheOneLogged() throws {
            let app = try Self.hungry()
            let evening = HandLog.at(18)
            let fits = try #require(try HandLog.more(app, at: evening).fits)
            // Rice again, twice as much of it, from this same evening.
            try app.put([HandLog.food("Rice", 550, at: HandLog.at(17, 1), foodID: "test:Rice")], try HandLog.moment(evening))
            #expect(try HandLog.more(app, at: evening).fits?.id != fits.id)
            let receipt = try HandLog.fits(app, fits.id, at: evening)
            #expect(receipt.kind == "logged" && receipt.kcal == 565)
            #expect(try HandLog.stored(app).suffix(2).map(\.nutrients.kcal) == [290, 275])

            let before = try HandLog.stored(app)
            #expect(try HandLog.fits(app, "never offered", at: evening).kind == "tooLate")
            #expect(try HandLog.fits(try Self.hungry(), fits.id, at: evening).kind == "tooLate", "another process hasn't offered it")
            #expect(try HandLog.stored(app) == before)
        }

        @Test func whatFitsThatFailedLogsTheSameWhenItsTriedAgain() throws {
            let app = try Self.hungry()
            let fits = try #require(try HandLog.more(app, at: HandLog.at(18)).fits)
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.fits(app, fits.id, action: action, at: HandLog.at(18)) }
            #expect(try HandLog.stored(app).count == 3)
            #expect(try HandLog.fits(app, fits.id, action: action, at: HandLog.at(18, 5)).kcal == 565)
            #expect(try HandLog.stored(app).count == 5)
        }

        // MARK: Marking a day

        @Test func markingYesterdayPartialAndClearingItLeavesNothing() throws {
            let app = try HandLog.app([HandLog.food("Soup", 300, at: HandLog.at(12, daysAgo: 1))])
            let choices = [MacroChoice(id: "complete", label: "Complete"), MacroChoice(id: "partial", label: "Partly logged")]
            func asked() throws -> MacroDayState? { try HandLog.day(app, HandLog.yesterday).dayState }
            #expect(try asked() == MacroDayState(day: HandLog.yesterday, chosen: nil, choices: choices))
            let marked = try HandLog.mark(app, "partial")
            #expect(marked.kind == "saved" && marked.undo == nil && marked.status.revision == app.revision)
            #expect(try asked()?.chosen == "partial")
            #expect(try app.database.all(DayStatus.self).map(\.state) == [.partial])

            let before = app.revision
            #expect(try HandLog.mark(app, "partial").kind == "nothing" && app.revision == before, "the same asked twice comes to the same")
            #expect(try HandLog.mark(app, nil).kind == "saved")
            #expect(try asked()?.chosen == nil)
            #expect(try app.database.all(DayStatus.self).isEmpty)
            #expect(try HandLog.mark(app, nil).kind == "nothing")
        }

        @Test func aDayIsAskedOnceItsOverOrHasFoodInIt() throws {
            let app = try HandLog.app()
            #expect(try HandLog.more(app).dayState == nil, "an empty today isn't asked yet")
            let empty = try #require(try HandLog.day(app, HandLog.yesterday).dayState)
            #expect(empty.choices.map(\.id) == ["fasting", "partial"])

            let tomorrows = HandLog.food("Soup", 300, at: HandLog.at(12, daysAgo: -1))
            try app.put([HandLog.food("Eggs", 210, at: HandLog.at(8)), tomorrows], try HandLog.moment())
            #expect(try HandLog.more(app).dayState?.day == HandLog.today)
            #expect(try HandLog.more(app).dayState?.choices.map(\.id) == ["complete", "partial"])
            #expect(try HandLog.day(app).dayState == nil, "today's is on Today")
            #expect(try HandLog.day(app, "2026-12-15").dayState == nil, "food for a day to come doesn't have it asked")

            // Marked as fasted, and then something was logged on it.
            try HandLog.mark(app, "fasting")
            try app.put([HandLog.food("Soup", 300, at: HandLog.at(12, daysAgo: 1))], try HandLog.moment())
            let eaten = try #require(try HandLog.day(app, HandLog.yesterday).dayState)
            #expect(eaten.chosen == "fasting" && eaten.choices.map(\.id) == ["complete", "partial"])
        }

        @Test func aCompleteDayHasNothingToCatchUp() throws {
            let app = try HandLog.app(MacroLogTests.usualWeek())
            #expect(try !HandLog.offered(app).isEmpty)
            #expect(try HandLog.more(app).upNext.map(\.kind) == ["catchUp", "plan"])
            try HandLog.mark(app, "fasting")
            #expect(try HandLog.offered(app).isEmpty)
            #expect(try HandLog.settle(app).analysis == app.analyses)
            #expect(try HandLog.more(app).upNext.map(\.kind) == ["plan"])
        }

        @Test func markingIsOneRecordWhateverTwoDevicesMade() throws {
            let app = try HandLog.app([HandLog.food("Soup", 300, at: HandLog.at(12, daysAgo: 1))])
            let yesterday = HandPlan.day(-1)
            // One of them from a clock an hour ahead of this one.
            let theirs = [-60_000, HandLog.hour].map { DayStatus(day: yesterday, state: .partial, updatedAt: MacroAppTests.date(HandLog.now + $0)) }
            let other = DayStatus(day: HandPlan.day(-2), state: .complete, updatedAt: MacroAppTests.date(HandLog.now))
            try app.database.save(theirs + [other])
            app.records = nil
            #expect(try HandLog.mark(app, "complete").kind == "saved")
            #expect(try HandLog.day(app, HandLog.yesterday).dayState?.chosen == "complete")
            let stored = try app.database.all(DayStatus.self)
            #expect(stored.filter { $0.day == yesterday }.map(\.state) == [.complete] && stored.contains(other) && stored.count == 2)
        }

        @Test func aMarkThatFailedIsSaid() throws {
            let app = try HandLog.app([HandLog.food("Soup", 300, at: HandLog.at(12, daysAgo: 1))])
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.mark(app, "complete") }
            #expect(try app.database.all(DayStatus.self).isEmpty)
            #expect(try HandLog.mark(app, "complete").kind == "saved")

            // The mark goes in and the other device's can't be taken out: asked again, that's all there is left to do.
            let mark = try #require(try app.database.all(DayStatus.self).first)
            let theirs = DayStatus(day: mark.day, state: .complete, updatedAt: mark.updatedAt.addingTimeInterval(-60))
            try app.put([theirs], try HandLog.moment())
            app.breakWrites(of: DayStatus.self, deleting: true)
            #expect(throws: MacroCoreError.self) { try HandLog.mark(app, "partial") }
            let halfWay = try app.database.all(DayStatus.self)
            #expect(halfWay.count == 2 && halfWay.max { $0.updatedAt < $1.updatedAt }?.state == .partial, "the new one is in first, and it counts")
            app.mend()
            #expect(try HandLog.mark(app, "partial").kind == "saved")
            #expect(try app.database.all(DayStatus.self).map(\.state) == [.partial])
        }

        /// Taken out before the new one is in, it would be gone with nothing in its place.
        @Test func aMarkThatCantBeSavedLeavesTheOneThere() throws {
            let app = try HandLog.app([HandLog.food("Soup", 300, at: HandLog.at(12, daysAgo: 1))])
            try HandLog.mark(app, "complete")
            app.breakWrites(of: DayStatus.self)
            #expect(throws: MacroCoreError.self) { try HandLog.mark(app, "partial") }
            app.mend()
            #expect(try app.database.all(DayStatus.self).map(\.state) == [.complete])
            #expect(try HandLog.day(app, HandLog.yesterday).dayState?.chosen == "complete")
        }

        @Test func aMarkANewerVersionHoldsIsntSaved() throws {
            let app = try HandLog.app([HandLog.food("Soup", 300, at: HandLog.at(12, daysAgo: 1))])
            let mark = DayStatus(day: HandPlan.day(-1), state: .partial, updatedAt: MacroAppTests.date(HandLog.now))
            try app.put([mark], try HandLog.moment())
            // The day has been shown with it.
            #expect(try HandLog.day(app, HandLog.yesterday).dayState?.chosen == "partial")
            try app.putNewer(mark, DayStatus.kind)
            let refused = try HandLog.mark(app, "complete")
            #expect(refused.kind == "notSaved" && refused.canRetry == false && refused.foods == 0 && refused.name == nil)
        }

        @Test func aDayToComeCantBeMarkedNorAsAnythingElse() throws {
            let app = try HandLog.app()
            #expect(throws: MacroCoreError.self) { try HandLog.mark(app, "complete", on: "2026-12-15") }
            #expect(throws: MacroCoreError.self) { try HandLog.mark(app, "finished") }
            #expect(throws: MacroCoreError.self) { try HandLog.mark(app, "complete", on: "yesterday") }
            #expect(try app.database.all(DayStatus.self).isEmpty)
        }

        @Test func markingADayLeavesTheUndoOnScreen() throws {
            let app = try HandLog.app([HandLog.food("Soup", 300, at: HandLog.at(12, daysAgo: 1))])
            let soup = try #require(try HandLog.stored(app).first)
            let logged = try HandLog.again(app, "food", [soup.id.uuidString])
            try HandLog.mark(app, "complete")
            #expect(try HandLog.undo(app, logged.undo).kind == "undone")
        }
    }
}
