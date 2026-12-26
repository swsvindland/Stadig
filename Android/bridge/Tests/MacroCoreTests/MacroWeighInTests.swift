import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

extension HandLog {
    /// The sheet: as it opens without a `text`, after a key with one, and after − or + with a `nudge` too.
    static func sheet(
        _ app: MacroApp, _ text: String? = nil, nudge: Int = 0, on day: String? = nil, at millis: Int64 = now, picked: Int64? = nil,
        zone: String = newYork
    ) throws -> MacroWeighInScreen {
        let request = BridgeJSON.string(MacroWeighInRequest(day: day, text: text, nudge: nudge, dateMillis: picked))
        return try decode(app.weighInJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }

    @discardableResult
    static func weighIn(
        _ app: MacroApp, _ text: String, _ unit: String? = "kg", on day: String? = nil, picked: Int64? = nil, record: String = UUID().uuidString,
        action: String = UUID().uuidString, at millis: Int64 = now, zone: String = newYork
    ) throws -> MacroReceipt {
        let save = MacroWeighInSave(action: action, kind: "save", record: record, day: day, text: text, dateMillis: picked, unit: unit)
        return try send(app, save, millis, zone)
    }

    /// Ignore, Use or Delete on a row.
    @discardableResult
    static func change(
        _ app: MacroApp, _ kind: String, _ id: String, action: String = UUID().uuidString, at millis: Int64 = now
    ) throws -> MacroReceipt {
        try send(app, MacroWeighInSave(action: action, kind: kind, id: id), millis, newYork)
    }

    private static func send(_ app: MacroApp, _ save: MacroWeighInSave, _ millis: Int64, _ zone: String) throws -> MacroReceipt {
        try decode(app.saveWeighInJSON(requestJSON: BridgeJSON.string(save), nowMillis: millis, zoneID: zone))
    }

    static func weights(_ app: MacroApp) throws -> [WeighIn] { MacroReading.weighIns(try app.database.all(WeighIn.self)) }
}

extension MacroCoreSuites {
    /// Weighing in by hand and Today's tile for it. The rules are NutritionEngine's (`WeighInFormTests`, `WeightGlanceTests`): these are
    /// about the records and the moment they're given, a weight's rounding, and what's written.
    @Suite("Weighing in on Android")
    struct MacroWeighInTests {
        /// Weighed in each morning at seven up to the Sunday, the last at 80.46 kg.
        private static func weighedDaily() throws -> MacroApp { try HandPlan.app(through: -1) }
        /// Setup's weight, and those 28 mornings'.
        private static let kept = 29

        /// The person goes over to pounds.
        private static func changeToPounds(_ app: MacroApp) throws {
            var profile = try #require(try app.database.all(ProfileRecord.self).first).profile
            profile.units.weight = .lb
            profile.updatedAt = MacroAppTests.date(HandLog.now)
            try app.database.save([ProfileRecord(profile)])
            app.records = nil
        }

        // MARK: The tile

        @Test func weighingInShowsOnTheTile() throws {
            let app = try Self.weighedDaily()
            let before = try #require(try HandLog.more(app).weight)
            #expect(before.kind == "weighIn" && before.weight == MacroWeight(text: "80.5", unit: "kg"))
            #expect(before.day == MacroRelativeDay(day: HandLog.yesterday, said: "yesterday"))
            #expect(before.weekly == nil && before.verdict == nil && before.pace == nil && before.paceShort == nil)

            let receipt = try HandLog.weighIn(app, "80,3")
            #expect(receipt.kind == "weighedIn" && receipt.weight == MacroWeight(text: "80.3", unit: "kg") && receipt.undo == nil)
            #expect(receipt.foods == 0 && receipt.status.revision == app.revision)
            let after = try #require(try HandLog.more(app).weight)
            #expect(after.kind == "weighed" && after.weight == MacroWeight(text: "80.3", unit: "kg") && after.day == nil)
            #expect(after.weekly?.text.hasPrefix("-0.") == true && after.weekly?.unit == "kg")
        }

        /// The pace is said only of a trend, and then in all three ways: for the colour, the line, and the line where there's less room.
        @Test func thePaceIsSaidBesideTheWeek() throws {
            let app = try HandPlan.cutting()
            let tile = try #require(try HandLog.more(app).weight)
            let pace = try #require(try app.analysed(at: try HandLog.moment()).analysed.analysis?.pace)
            #expect(tile.weekly != nil && tile.verdict == pace.rawValue && tile.pace == pace.asEnding && tile.paceShort == pace.asWord)
        }

        @Test func withNothingWeighedTheTileAsksAllTheSame() throws {
            var answers = MacroAppTests.answers
            answers.weightText = ""
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try MacroAppTests.finish(app, answers)
            #expect(try HandLog.more(app).weight == MacroWeightTile(kind: "weighIn"))
            let sheet = try HandLog.sheet(app)
            #expect(sheet.text == "" && !sheet.canSave && !sheet.later && !sheet.refused && sheet.recent.isEmpty)
        }

        @Test func theTileIsntThereWhileAway() throws {
            let app = try Self.weighedDaily()
            let away = LifeModePeriod(kind: .vacation, start: HandPlan.day(-1), createdBy: .macroTrack, updatedAt: MacroAppTests.date(HandLog.now))
            try app.database.save([LifeModeRecord(away)])
            app.records = nil
            #expect(try HandLog.more(app).weight == nil)
            try HandLog.weighIn(app, "80.3")
            #expect(try HandLog.more(app).weight?.kind == "weighed", "with today's reading it says so")
        }

        @Test func ignoringTheLastReadingShowsTheOneBefore() throws {
            let app = try Self.weighedDaily()
            try HandLog.weighIn(app, "90")
            let row = try #require(try HandLog.sheet(app).recent.first)
            #expect(row.weight.text == "90" && row.day == HandLog.today && !row.ignored && row.canDelete && !row.health)
            let ignored = try HandLog.change(app, "ignore", row.id)
            #expect(ignored.kind == "saved" && ignored.undo == nil)
            #expect(try HandLog.more(app).weight?.weight?.text == "80.5" && HandLog.more(app).weight?.kind == "weighIn")
            let sheet = try HandLog.sheet(app)
            #expect(sheet.recent.first?.ignored == true && sheet.text == "80.5", "one ignored is no place to start from")

            #expect(try HandLog.change(app, "ignore", row.id).kind == "nothing")
            #expect(try HandLog.change(app, "use", row.id).kind == "saved")
            #expect(try HandLog.more(app).weight?.weight?.text == "90")
            #expect(try HandLog.change(app, "delete", row.id).kind == "saved")
            #expect(try HandLog.more(app).weight?.kind == "weighIn" && HandLog.weights(app).count == Self.kept)
            #expect(try HandLog.change(app, "delete", row.id).kind == "nothing")
            #expect(try HandLog.change(app, "ignore", row.id).kind == "tooLate")
            #expect(try HandLog.change(app, "use", row.id).kind == "tooLate")
        }

        // MARK: The sheet

        @Test func itOpensAtTheLastWeightAndNow() throws {
            let app = try Self.weighedDaily()
            let sheet = try HandLog.sheet(app)
            #expect(sheet.text == "80.5" && sheet.unit == "kg" && sheet.dateMillis == HandLog.now && sheet.canSave && !sheet.later)
            #expect(!sheet.refused)
            #expect(sheet.recent.count == 10 && sheet.recent.map(\.day) == (1...10).map { HandPlan.day(-$0).iso })
        }

        /// Twelve steps down from 82.4 in Swift's own arithmetic are 81.20000000000007.
        @Test func aStepIsOfWhatsShown() throws {
            let app = try Self.weighedDaily()
            var text = "82.4"
            for _ in 1...12 { text = try #require(try HandLog.sheet(app, text, nudge: -1).text) }
            #expect(text == "81.2")
            #expect(try HandLog.sheet(app, "82,36", nudge: 1).text == "82.5")
            #expect(try HandLog.sheet(app, "82", nudge: 3).text == "82.3")
            #expect(try HandLog.sheet(app, "82.9", nudge: 1).text == "83")
            #expect(try HandLog.sheet(app, "0", nudge: -1).text == "0")
            #expect(try HandLog.sheet(app, "20.2", nudge: -1).refused == false && HandLog.sheet(app, "20.1", nudge: -2).refused)
        }

        @Test(arguments: ["82,5", "82.5", " 82.5 ", "82½", "٨٢٫٥", "82."]) func whatsTypedStaysAsItWasTyped(text: String) throws {
            let app = try Self.weighedDaily()
            let sheet = try HandLog.sheet(app, text)
            #expect(sheet.text == nil && sheet.canSave && !sheet.refused)
            try HandLog.weighIn(app, text)
            #expect(try HandLog.weights(app).last?.kg == (text == "82." ? 82 : 82.5))
        }

        @Test(arguments: ["", " ", "82.5.1", "82 kg", "-82", "8", "900", "1e2"]) func aWeightNobodyHasCantBeSaved(text: String) throws {
            let app = try Self.weighedDaily()
            let sheet = try HandLog.sheet(app, text)
            #expect(sheet.text == nil && !sheet.canSave && !sheet.later)
            #expect(sheet.refused == !["", " "].contains(text), "an empty field says nothing yet")
            let refused = try HandLog.weighIn(app, text)
            #expect(refused.kind == "notSaved" && refused.weight == nil && refused.canRetry == false)
            #expect(try HandLog.weights(app).count == Self.kept)
        }

        @Test func poundsAreKeptAsKilograms() throws {
            let app = try Self.weighedDaily()
            try Self.changeToPounds(app)
            #expect(try HandLog.more(app).weight?.weight == MacroWeight(text: "177.4", unit: "lb"))
            let sheet = try HandLog.sheet(app)
            #expect(sheet.text == "177.4" && sheet.unit == "lb")
            #expect(try HandLog.sheet(app, "181.4", nudge: 1).text == "181.6")
            let receipt = try HandLog.weighIn(app, "181.6", "lb")
            #expect(receipt.weight == MacroWeight(text: "181.6", unit: "lb"))
            let tile = try #require(try HandLog.more(app).weight)
            #expect(tile.weight == MacroWeight(text: "181.6", unit: "lb") && tile.weekly?.unit == "lb")
            #expect(abs(try #require(try HandLog.weights(app).last).kg - 82.3724) < 0.001)
            #expect(try HandLog.sheet(app).recent.first?.weight == MacroWeight(text: "181.6", unit: "lb"))
        }

        /// The unit is the person's in Stadig Lift too, and can change there while the sheet is open here.
        @Test func aWeightIsInTheUnitItWasTypedIn() throws {
            let app = try Self.weighedDaily()
            let sheet = try HandLog.sheet(app, "80.4")
            try Self.changeToPounds(app)
            let receipt = try HandLog.weighIn(app, "80.4", sheet.unit)
            #expect(receipt.kind == "weighedIn" && receipt.weight == MacroWeight(text: "80.4", unit: "kg"))
            #expect(try HandLog.weights(app).last?.kg == 80.4)
            #expect(try HandLog.sheet(app).recent.first?.weight == MacroWeight(text: "177.3", unit: "lb"))
            for unit in [nil, "st"] { #expect(throws: MacroCoreError.self) { try HandLog.weighIn(app, "80.4", unit) } }
        }

        @Test func yesterdaysWeighInIsAtSeven() throws {
            let app = try HandPlan.app(through: -2)
            let sheet = try HandLog.sheet(app, on: HandLog.yesterday)
            #expect(sheet.dateMillis == HandLog.at(7, daysAgo: 1) && sheet.canSave)
            try HandLog.weighIn(app, "80.4", on: HandLog.yesterday)
            #expect(try HandLog.weights(app).last?.date == MacroAppTests.date(HandLog.at(7, daysAgo: 1)))
            #expect(try HandLog.more(app).weight?.day?.said == "yesterday")

            // One picked is that one, whichever day the sheet is for.
            let picked = HandLog.at(6, 30, daysAgo: 2)
            #expect(try HandLog.sheet(app, "80.4", on: HandLog.yesterday, picked: picked).dateMillis == picked)
            try HandLog.weighIn(app, "80.6", on: HandLog.yesterday, picked: picked)
            #expect(try HandLog.weights(app).contains { $0.date == MacroAppTests.date(picked) })
        }

        /// Untouched, it's when Save is pressed and not when the sheet opened.
        @Test func todaysIsNowAndNeverLater() throws {
            let app = try Self.weighedDaily()
            try HandLog.weighIn(app, "80.4", at: HandLog.at(9, 12))
            #expect(try HandLog.weights(app).last?.date == MacroAppTests.date(HandLog.at(9, 12)))

            let ahead = try HandLog.sheet(app, "80.4", picked: HandLog.now + 60_000)
            #expect(ahead.later && !ahead.canSave && !ahead.refused && ahead.dateMillis == HandLog.now + 60_000)
            #expect(try HandLog.sheet(app, on: "2026-12-15").later)
            // Two reasons, and each is said.
            let both = try HandLog.sheet(app, "8", picked: HandLog.now + 60_000)
            #expect(both.later && both.refused)
            #expect(try HandLog.weighIn(app, "80.4", picked: HandLog.now + 60_000).kind == "notSaved")
            #expect(try HandLog.weighIn(app, "80.4", on: "2026-12-15").kind == "notSaved")
            #expect(try HandLog.weights(app).count == Self.kept + 1)
        }

        // MARK: Sent again

        @Test func aDoubleTapOnSaveWeighsInOnce() throws {
            let app = try Self.weighedDaily()
            let action = UUID().uuidString
            let record = UUID().uuidString
            #expect(try !HandLog.weighIn(app, "80.4", record: record, action: action).repeated)
            #expect(try HandLog.weighIn(app, "80.4", record: record, action: action).repeated)
            #expect(try HandLog.weights(app).count == Self.kept + 1)
        }

        /// Its answer was lost, and Save was pressed again with another weight, or in another process.
        @Test func aWeighInSentTwiceIsOne() throws {
            let app = try Self.weighedDaily()
            let record = UUID().uuidString
            try HandLog.weighIn(app, "80.4", record: record)
            try HandLog.weighIn(app, "80.2", record: record)
            let stored = try HandLog.weights(app)
            #expect(stored.count == Self.kept + 1 && stored.last?.kg == 80.2 && stored.last?.id.uuidString == record)
        }

        /// By the clock the second is the older of the two, and the store would pass over it.
        @Test func oneSavedAgainAfterTheClockWasSetBackIsIn() throws {
            let app = try Self.weighedDaily()
            let record = UUID().uuidString
            try HandLog.weighIn(app, "80.4", record: record)
            #expect(try HandLog.weighIn(app, "80.2", record: record, at: HandLog.at(8)).kind == "weighedIn")
            let stored = try HandLog.weights(app)
            #expect(stored.count == Self.kept + 1 && stored.last?.kg == 80.2)
        }

        @Test func aWeighInThatFailedGoesInWhenItsTriedAgain() throws {
            let app = try Self.weighedDaily()
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.weighIn(app, "80.4", action: action) }
            #expect(try HandLog.weighIn(app, "80.4", action: action).kind == "weighedIn")
            #expect(try HandLog.weights(app).count == Self.kept + 1)
        }

        @Test func ignoringBeatsAStampAheadOfTheClock() throws {
            let app = try Self.weighedDaily()
            var last = try #require(try HandLog.weights(app).last)
            last.updatedAt = MacroAppTests.date(HandLog.now + HandLog.hour)
            try app.put([last], try HandLog.moment())
            #expect(try HandLog.change(app, "ignore", last.id.uuidString).kind == "saved")
            #expect(try HandLog.weights(app).last?.excluded == true)
            #expect(try HandLog.sheet(app).recent.first?.ignored == true)
        }

        /// From the phone's health data it would only come back.
        @Test func deletingOneFromTheHealthDataIgnoresIt() throws {
            let app = try Self.weighedDaily()
            let theirs = WeighIn(
                date: MacroAppTests.date(HandLog.now - 60_000), kg: 80.3, source: .health(UUID()), updatedAt: MacroAppTests.date(HandLog.now))
            try app.put([theirs], try HandLog.moment())
            let row = try #require(try HandLog.sheet(app).recent.first)
            #expect(row.health && !row.canDelete)
            #expect(try HandLog.change(app, "delete", row.id).kind == "saved")
            #expect(try HandLog.weights(app).last?.excluded == true)
        }

        @Test func whatIsntAWeighInIsRefused() throws {
            let app = try Self.weighedDaily()
            #expect(throws: MacroCoreError.self) { try HandLog.change(app, "undo", UUID().uuidString) }
            #expect(throws: MacroCoreError.self) { try HandLog.change(app, "ignore", "the last one") }
            #expect(throws: MacroCoreError.self) { try HandLog.weighIn(app, "80.4", record: "mine") }
        }

        @Test func seeingToAReadingLeavesTheUndoOnScreen() throws {
            let app = try HandLog.app([HandLog.food("Soup", 300, at: HandLog.at(8))])
            let soup = try #require(try HandLog.stored(app).first)
            let logged = try HandLog.again(app, "food", [soup.id.uuidString])
            let row = try #require(try HandLog.sheet(app).recent.first)
            try HandLog.change(app, "ignore", row.id)
            #expect(try HandLog.undo(app, logged.undo).kind == "undone")
        }
    }
}
