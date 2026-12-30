import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

extension MacroCoreSuites {
    /// The day's doses and the marks on them.
    @Suite("Macro's doses")
    struct MacroDoseTests {
        typealias Hand = HandTrackers

        private func date(_ millis: Int64) -> Date { MacroAppTests.date(millis) }

        // MARK: What's due

        @Test func theDaysDoses() throws {
            let magnesium = Hand.supplement("Magnesium", [Dose(time: .bedtime, count: 0.5)], unit: "tablet")
            let paused = Hand.supplement("Zinc", paused: true)
            let app = try Hand.app([magnesium, Hand.fishOil, paused, Hand.gummy])
            _ = try Hand.mark(app, Hand.ids(Hand.fishOil, 0), at: HandLog.at(8, 5))
            _ = try Hand.mark(app, Hand.ids(magnesium), "skipped", at: HandLog.at(8, 6))
            let doses = try #require(try Hand.page(app).doses)
            #expect(doses.taken == 1 && doses.skipped == 1 && doses.open == 2 && !doses.allMarked && doses.count == 2)
            #expect(doses.times.map(\.time) == ["morning", "evening", "bedtime"] && doses.times.map(\.label) == ["Morning", "Evening", "Bedtime"])
            #expect(doses.times.map(\.isNow) == [true, false, false])
            #expect(doses.times.map(\.done) == [1, 0, 1] && doses.times.map(\.total) == [2, 1, 1] && doses.times.map(\.open) == [1, 1, 0])
            let morning = doses.times[0].doses
            #expect(morning.map(\.name) == ["Fish oil", "Vitamin gummies"] && morning.map(\.state) == ["taken", "open"])
            #expect(
                morning[0]
                    == MacroDueDose(
                        supplement: Hand.fishOil.id.uuidString, dose: Hand.fishOil.doses[0].id.uuidString, name: "Fish oil",
                        serving: MacroServing(count: 2, unit: "softgels"), state: "taken", takenMillis: HandLog.at(8, 5)))
            #expect(morning[1].serving == MacroServing(count: 2, unit: "gummies") && morning[1].takenMillis == nil)
            let bed = doses.times[2].doses[0]
            #expect(bed.serving == MacroServing(count: 0.5, unit: "tablet") && bed.state == "skipped" && bed.takenMillis == nil)
            #expect(doses.openNames == ["Vitamin gummies", "Fish oil"] && doses.names == ["Fish oil", "Magnesium", "Vitamin gummies"])
            #expect(doses.canTake.map(\.name) == ["Fish oil", "Magnesium", "Vitamin gummies"], "what's paused isn't taken")
            #expect(doses.canTake.map(\.form) == ["softgel", "tablet", "gummy"])

            _ = try Hand.mark(app, Hand.ids(Hand.fishOil, 1) + Hand.ids(Hand.gummy))
            let done = try #require(try Hand.page(app).doses)
            #expect(done.allMarked && done.count == 3 && done.openNames.isEmpty && done.names.count == 3)
        }

        /// Bed at half past twelve: ten to twelve is bedtime already, and the page asks again when it comes to be.
        @Test func theTimeOfDayItIs() throws {
            let doses = DoseTime.allCases.map { Dose(time: $0) }
            let app = try Hand.app([Hand.supplement("Glycine", doses)]) {
                ($0.doseTimes, $0.tracksMealTiming) = ([.bedtime: 30, .midday: 14 * 60], false)
            }
            func now(_ millis: Int64, zone: String = HandLog.newYork) throws -> [String] {
                try #require(try Hand.page(app, at: millis, zone: zone).doses).times.filter(\.isNow).map(\.time)
            }
            #expect(try now(HandLog.at(9)) == ["morning"] && now(HandLog.at(10, 50)) == ["morning"] && now(HandLog.at(11, 5)) == ["midday"])
            #expect(try now(HandLog.at(21, 40)) == ["evening"] && now(HandLog.at(23, 50)) == ["bedtime"] && now(HandLog.at(0, 20)) == ["bedtime"])
            #expect(try Hand.page(app, at: HandLog.at(21, 40)).asksAgainMillis == HandLog.at(21, 46))
            #expect(try now(HandLog.at(9), zone: "Asia/Tokyo") == ["bedtime"], "eleven at night there")
            #expect(try #require(try Hand.page(app, on: HandLog.yesterday).doses).times.allSatisfy { !$0.isNow })
        }

        @Test func trainingDaysAreTheSchedules() throws {
            let shake = Hand.supplement("Pre-workout", [Dose(time: .afternoon, days: .trainingDays), Dose(time: .morning, days: .restDays)])
            let app = try Hand.app([shake])
            let days = try #require(try app.records(at: try HandLog.moment()).profile).schedule.trainingDays
            try #require(days.count == 4)
            for ago in 0..<7 {
                let training = days.contains(Hand.today.adding(days: -ago).weekday)
                #expect(try Hand.page(app, on: Hand.day(ago)).doses?.times.map(\.time) == [training ? "afternoon" : "morning"], "\(ago)")
            }
        }

        // MARK: Taking and skipping

        @Test func aDoseTakenShowsAtOnceAndSaysNothing() throws {
            let app = try Hand.app([Hand.fishOil])
            let first = try Hand.page(app)
            let action = UUID().uuidString
            let marked = try Hand.mark(app, Hand.ids(Hand.fishOil, 0), action: action, at: HandLog.at(9, 10))
            #expect(marked.kind == "saved" && marked.undo == nil && marked.tracker == nil && marked.name == nil)
            let log = try #require(try Hand.logs(app).first)
            #expect(log.supplementID == Hand.fishOil.id && log.doseID == Hand.fishOil.doses[0].id && log.day == Hand.today && log.taken)
            #expect(log.count == 2 && log.amounts["epa"] == 0.65 && log.date == date(HandLog.at(9, 10)) && log.updatedAt == log.date)
            let page = try Hand.page(app)
            #expect(page.doses?.taken == 1 && page.revision == marked.status.revision && page.analysis == first.analysis)
            #expect(try Hand.mark(app, Hand.ids(Hand.fishOil, 0), action: action, at: HandLog.at(9, 11)).repeated)
            #expect(try Hand.logs(app) == [log])
        }

        /// Another tap finds it taken, and leaves when it was.
        @Test func takingItTwiceTakesItOnce() throws {
            try MacroAppTests.withFolder { path in
                let app = try Hand.app([Hand.fishOil], path: path)
                let action = UUID().uuidString
                _ = try Hand.mark(app, Hand.ids(Hand.fishOil, 0), action: action)
                let logs = try Hand.logs(app)
                #expect(try Hand.mark(app, Hand.ids(Hand.fishOil, 0), at: HandLog.at(10)).kind == "nothing")
                // The same after the app was ended before its answer came.
                let next = try MacroApp(path: path, catalogPath: "", inMemory: false)
                #expect(try Hand.mark(next, Hand.ids(Hand.fishOil, 0), action: action, at: HandLog.at(10)).kind == "nothing")
                #expect(try Hand.logs(app) == logs && logs.count == 1)
            }
        }

        @Test func aSkippedOneTakenIsOneRecord() throws {
            let app = try Hand.app([Hand.fishOil])
            #expect(try Hand.mark(app, Hand.ids(Hand.fishOil, 0), "skipped").kind == "saved")
            let skip = try #require(try Hand.logs(app).first)
            #expect(!skip.taken && skip.amounts.isEmpty && skip.nutrients == nil && skip.count == 2)
            #expect(try Hand.mark(app, Hand.ids(Hand.fishOil, 0), "skipped").kind == "nothing")
            // A clock that has been set back since: the mark is newer all the same.
            #expect(try Hand.mark(app, Hand.ids(Hand.fishOil, 0), at: HandLog.now - 60_000).kind == "saved")
            let taken = try #require(try Hand.logs(app).first)
            #expect(taken.id == skip.id && taken.taken && taken.updatedAt > skip.updatedAt && taken.amounts["epa"] == 0.65)
            #expect(taken.date == date(HandLog.now - 60_000))
            #expect(try Hand.logs(app).count == 1 && app.database.deletedIDs(SupplementLog.self).isEmpty)
            // And back again.
            #expect(try Hand.mark(app, Hand.ids(Hand.fishOil, 0), "skipped", at: HandLog.now + 60_000).kind == "saved")
            #expect(try Hand.logs(app).map(\.taken) == [false] && Hand.logs(app)[0].amounts.isEmpty)
        }

        /// Marked on two devices before they synced. The iPhone counts both; here a mark leaves one.
        @Test func twoMarksOnOneDoseComeToOne() throws {
            func mark(_ dose: Int, at millis: Int64, taken: Bool = true, ago: Int = 0) -> SupplementLog {
                SupplementLog(
                    supplement: Hand.fishOil, doseID: Hand.fishOil.doses[dose].id, date: date(millis), day: Hand.today.adding(days: -ago), count: 2,
                    taken: taken, updatedAt: date(millis))
            }
            let mine = [mark(0, at: HandLog.at(8)), mark(0, at: HandLog.at(8, 2))]
            let others = [mark(1, at: HandLog.at(8, 1)), mark(0, at: HandLog.at(8, daysAgo: 1), ago: 1)]
            for state in ["skipped", "taken", "open"] {
                let app = try Hand.app([Hand.fishOil], logs: mine + others)
                let action = UUID().uuidString
                #expect(try Hand.mark(app, Hand.ids(Hand.fishOil, 0), state, action: action).kind == "saved", "\(state)")
                let left = try Hand.logs(app)
                #expect(Set(others.map(\.id)).isSubset(of: left.map(\.id)), "another dose's and another day's stay")
                let one = left.filter { log in !others.contains { $0.id == log.id } }
                // Taken already, it stays as the newest of them had it.
                #expect(one.map(\.id) == (state == "open" ? [] : [mine[1].id]) && one.allSatisfy { $0.taken == (state == "taken") }, "\(state)")
                if state == "taken" { #expect(one.first?.date == mine[1].date) }
                #expect(try Hand.mark(app, Hand.ids(Hand.fishOil, 0), state).kind == "nothing")
            }
        }

        /// The mark is saved before the older ones go. When they can't, what was asked for is done all the same, and the next tap clears them.
        @Test func olderMarksThatCouldntGoAreLeftForTheNextTap() throws {
            let twins = [HandLog.at(8), HandLog.at(8, 2)].map { millis in
                SupplementLog(
                    supplement: Hand.fishOil, doseID: Hand.fishOil.doses[0].id, date: date(millis), day: Hand.today, count: 2, updatedAt: date(millis)
                )
            }
            let app = try Hand.app([Hand.fishOil], logs: twins)
            app.breakWrites(of: SupplementLog.self, deleting: true)
            #expect(try Hand.mark(app, Hand.ids(Hand.fishOil, 0)).kind == "nothing", "it's taken as it is, and neither went")
            #expect(try Hand.mark(app, Hand.ids(Hand.fishOil, 0), "skipped").kind == "saved")
            #expect(try Hand.page(app).doses?.skipped == 1 && Hand.logs(app).count == 2)
            app.mend()
            #expect(try Hand.mark(app, Hand.ids(Hand.fishOil, 0), "skipped").kind == "saved", "the other goes")
            #expect(try Hand.logs(app).map(\.id) == [twins[1].id] && Hand.logs(app).allSatisfy { !$0.taken })
        }

        @Test func openLeavesNoMark() throws {
            let app = try Hand.app([Hand.fishOil])
            for state in ["taken", "skipped"] {
                _ = try Hand.mark(app, Hand.ids(Hand.fishOil), state)
                let action = UUID().uuidString
                #expect(try Hand.mark(app, Hand.ids(Hand.fishOil, 0), "open", action: action).kind == "saved")
                #expect(try Hand.logs(app).map(\.doseID) == [Hand.fishOil.doses[1].id] && Hand.page(app).doses?.open == 1)
                #expect(try Hand.mark(app, Hand.ids(Hand.fishOil, 0), "open").kind == "nothing")
                #expect(try Hand.mark(app, Hand.ids(Hand.fishOil, 0), "open", action: action).repeated)
                _ = try Hand.mark(app, Hand.ids(Hand.fishOil, 1), "open")
                #expect(try Hand.logs(app).isEmpty)
            }
        }

        @Test func yesterdaysPageMarksYesterday() throws {
            let app = try Hand.app([Hand.fishOil]) { $0.doseTimes = [.evening: 20 * 60 + 15] }
            // Drawn before midnight, and tapped just after it.
            _ = try Hand.mark(app, Hand.ids(Hand.fishOil, 1), at: HandLog.at(24, 5))
            let late = try #require(try Hand.logs(app).first)
            #expect(late.day == Hand.today && late.date == date(HandLog.at(20, 15)) && late.updatedAt == date(HandLog.at(24, 5)))
            _ = try Hand.mark(app, Hand.ids(Hand.fishOil, 0), "skipped", on: Hand.day(4))
            let before = try #require(try Hand.logs(app).first)
            #expect(before.day == Hand.today.adding(days: -4) && before.date == date(HandLog.at(8, daysAgo: 4)) && !before.taken)
            #expect(try Hand.page(app, on: Hand.day(4)).doses?.skipped == 1 && Hand.page(app).doses?.taken == 1)
        }

        // MARK: Take all

        @Test func undoOfTakeAll() throws {
            let app = try Hand.app([Hand.fishOil, Hand.gummy])
            let morning = Hand.ids(Hand.fishOil, 0) + Hand.ids(Hand.gummy)
            let action = UUID().uuidString
            let taken = try Hand.mark(app, morning, time: "morning", action: action)
            #expect(taken.kind == "dosesTaken" && taken.tracker == MacroTrackerNews(doses: 2, time: "morning") && taken.undo != nil)
            #expect(try taken.status.revision == Hand.page(app).revision && taken.foods == 0)
            #expect(try Hand.page(app).doses?.taken == 2)
            #expect(try Hand.mark(app, morning, time: "morning", action: action).repeated && Hand.logs(app).count == 2)
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.undo(app, taken.undo) }
            #expect(try HandLog.undo(app, taken.undo).kind == "undone" && Hand.logs(app).isEmpty)
            #expect(try HandLog.undo(app, taken.undo).kind == "nothing")
        }

        @Test func takeAllLeavesWhatWasMarkedSince() throws {
            let more = Hand.supplement("Magnesium")
            let app = try Hand.app([Hand.fishOil, Hand.gummy, more])
            let morning = Hand.ids(Hand.fishOil, 0) + Hand.ids(Hand.gummy) + Hand.ids(more)
            _ = try Hand.mark(app, Hand.ids(Hand.gummy), "skipped", at: HandLog.at(8, 50))
            let taken = try Hand.mark(app, morning, time: "morning")
            #expect(taken.tracker?.doses == 2)
            #expect(try Hand.logs(app).filter { $0.supplementID == Hand.gummy.id }.map(\.taken) == [false], "it was skipped on purpose")
            #expect(try Hand.page(app).doses?.times.first?.done == 3)
            #expect(try Hand.mark(app, morning, time: "morning").kind == "nothing")
            // With one left it's as a tap on that one.
            _ = try Hand.mark(app, Hand.ids(more), "open")
            let one = try Hand.mark(app, morning, time: "morning")
            #expect(one.kind == "saved" && one.undo == nil && one.tracker == nil)
        }

        /// What was marked again after it stays as it was marked last.
        @Test func undoOfTakeAllLeavesWhatWasMarkedAfterIt() throws {
            let app = try Hand.app([Hand.fishOil, Hand.gummy])
            let morning = Hand.ids(Hand.fishOil, 0) + Hand.ids(Hand.gummy)
            let taken = try Hand.mark(app, morning, time: "morning")
            _ = try Hand.mark(app, Hand.ids(Hand.gummy), "skipped", at: HandLog.now + 5_000)
            #expect(try HandLog.undo(app, taken.undo, at: HandLog.now + 6_000).kind == "undone")
            #expect(try Hand.logs(app).map(\.supplementID) == [Hand.gummy.id] && Hand.logs(app)[0].taken == false)

            let again = try Hand.app([Hand.fishOil, Hand.gummy])
            let both = try Hand.mark(again, morning, time: "morning")
            for id in morning { _ = try Hand.mark(again, [id], "skipped", at: HandLog.now + 5_000) }
            #expect(try HandLog.undo(again, both.undo, at: HandLog.now + 6_000).kind == "tooLate" && Hand.logs(again).count == 2)
            for id in morning { _ = try Hand.mark(again, [id], "open", at: HandLog.now + 7_000) }
            #expect(try HandLog.undo(again, both.undo, at: HandLog.now + 8_000).kind == "nothing")
        }

        // MARK: What's gone

        @Test func aDoseThatsGoneIsTooLate() throws {
            let app = try Hand.app([Hand.fishOil, Hand.gummy])
            let moment = try HandLog.moment()
            let evening = Hand.ids(Hand.fishOil, 1)
            var plan = Hand.fishOil
            (plan.doses, plan.updatedAt) = ([Hand.fishOil.doses[0]], moment.now)
            try app.put([plan], moment)
            #expect(try Hand.mark(app, evening).kind == "tooLate" && Hand.mark(app, evening, "skipped").kind == "tooLate")
            try app.delete(Supplement.self, ids: [Hand.gummy.id], moment)
            #expect(try Hand.mark(app, Hand.ids(Hand.gummy)).canRetry == false && Hand.extra(app, Hand.gummy).kind == "tooLate")
            #expect(try Hand.mark(app, evening + Hand.ids(Hand.gummy), time: "evening").kind == "nothing")
            #expect(try Hand.logs(app).isEmpty)
        }

        /// Taken, and then taken off the plan: it's on the day it was marked still, and can be put right there.
        @Test func aMarkOffThePlanCanBeTakenOff() throws {
            let app = try Hand.app([Hand.fishOil])
            _ = try Hand.mark(app, Hand.ids(Hand.fishOil, 1), at: HandLog.at(19, 5, daysAgo: 0))
            var plan = Hand.fishOil
            (plan.doses, plan.updatedAt) = ([Hand.fishOil.doses[0]], MacroAppTests.date(HandLog.now))
            try app.put([plan], try HandLog.moment())
            let off = try #require(try Hand.page(app).doses?.times.last?.doses.first)
            #expect(off.dose == Hand.fishOil.doses[1].id.uuidString && off.state == "taken" && off.takenMillis == HandLog.at(19, 5))
            #expect(try Hand.mark(app, [MacroDoseID(supplement: off.supplement, dose: off.dose)], "open").kind == "saved")
            #expect(try Hand.page(app).doses?.times.map(\.time) == ["morning"])
        }

        @Test func aStoreThatWontHaveItSaysSo() throws {
            let app = try Hand.app([Hand.fishOil, Hand.gummy])
            _ = try Hand.page(app)
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try Hand.mark(app, Hand.ids(Hand.fishOil, 0), action: action) }
            #expect(try Hand.mark(app, Hand.ids(Hand.fishOil, 0), action: action).kind == "saved")
            // A copy that only a newer version of the app can read has its id.
            let mark = try #require(try Hand.logs(app).first)
            try app.putNewer(mark, SupplementLog.kind)
            let refused = try Hand.mark(app, Hand.ids(Hand.fishOil, 0), "skipped", at: HandLog.now + 120_000)
            #expect(refused.kind == "notSaved" && refused.name == "Fish oil" && refused.foods == 1 && refused.canRetry == false)
            // Two aren't counted: the receipt counts foods.
            let two = try Hand.app([Hand.fishOil])
            _ = try Hand.mark(two, Hand.ids(Hand.fishOil))
            for mark in try Hand.logs(two) { try two.putNewer(mark, SupplementLog.kind) }
            let both = try Hand.mark(two, Hand.ids(Hand.fishOil), "skipped", at: HandLog.now + 120_000)
            #expect(both.kind == "notSaved" && both.name == nil && both.foods == 0)
        }

        // MARK: Outside the plan

        @Test func anExtraDose() throws {
            let app = try Hand.app([Hand.fishOil])
            let action = UUID()
            let taken = try Hand.extra(app, Hand.fishOil, action: action.uuidString)
            #expect(taken.kind == "extraTaken" && taken.name == "Fish oil" && taken.undo != nil)
            #expect(taken.tracker == MacroTrackerNews(serving: MacroServing(count: 2, unit: "softgels")), "the first dose's count")
            let log = try #require(try Hand.logs(app).first)
            #expect(log.id == action && log.doseID == nil && log.count == 2 && log.date == date(HandLog.now) && log.day == Hand.today)
            let doses = try #require(try Hand.page(app).doses)
            #expect(doses.taken == 0 && doses.open == 2, "it isn't one of the plan's")
            #expect(
                doses.extras == [
                    MacroExtraDose(
                        id: log.id.uuidString, name: "Fish oil", serving: MacroServing(count: 2, unit: "softgels"), takenMillis: HandLog.now)
                ])
            #expect(try Hand.extra(app, Hand.fishOil, action: action.uuidString).repeated && Hand.logs(app).count == 1)
            #expect(try HandLog.undo(app, taken.undo).kind == "undone" && Hand.logs(app).isEmpty)

            let before = try Hand.extra(app, Hand.fishOil, on: Hand.day(2))
            #expect(try before.kind == "extraTaken" && Hand.logs(app).map(\.date) == [date(HandLog.at(8, daysAgo: 2))])
        }

        @Test func anExtraDoseWhoseAnswerWasLostWithTheAppIsOne() throws {
            try MacroAppTests.withFolder { path in
                let action = UUID().uuidString
                _ = try Hand.extra(try Hand.app([Hand.fishOil], path: path), Hand.fishOil, action: action)
                let next = try MacroApp(path: path, catalogPath: "", inMemory: false)
                #expect(try Hand.extra(next, Hand.fishOil, action: action, at: HandLog.now + 60_000).kind == "nothing")
                #expect(try Hand.logs(next).count == 1)
            }
        }

        @Test func anExtraDoseIsDeletedAlone() throws {
            let app = try Hand.app([Hand.fishOil])
            _ = try Hand.mark(app, Hand.ids(Hand.fishOil, 0))
            let marked = try #require(try Hand.logs(app).first).id.uuidString
            _ = try Hand.extra(app, Hand.fishOil)
            _ = try Hand.extra(app, Hand.fishOil, at: HandLog.now + 1_000)
            let extras = try #require(try Hand.page(app).doses).extras
            #expect(extras.count == 2)
            let gone = try Hand.delete(app, [extras[0].id])
            #expect(gone.kind == "saved" && gone.undo == nil)
            #expect(try Hand.page(app).doses?.extras.map(\.id) == [extras[1].id])
            #expect(try Hand.delete(app, [extras[0].id]).kind == "nothing")
            #expect(try Hand.delete(app, [marked]).kind == "nothing" && Hand.page(app).doses?.taken == 1, "a dose of the plan isn't one")
            #expect(throws: MacroCoreError.self) { try Hand.delete(app, ["all"]) }
        }

        @Test func whatIsntAMarkIsRefused() throws {
            let app = try Hand.app([Hand.fishOil])
            let dose = Hand.ids(Hand.fishOil, 0)
            #expect(throws: MacroCoreError.self) { try Hand.mark(app, dose, "perhaps") }
            #expect(throws: MacroCoreError.self) { try Hand.mark(app, dose, time: "noon") }
            #expect(throws: MacroCoreError.self) { try Hand.mark(app, dose, "skipped", time: "morning") }
            #expect(throws: MacroCoreError.self) { try Hand.mark(app, [MacroDoseID(supplement: "fish oil", dose: dose[0].dose)]) }
            #expect(throws: MacroCoreError.self) { try Hand.mark(app, dose, on: "today") }
            #expect(throws: MacroCoreError.self) { try Hand.mark(app, dose, action: "1") }
            #expect(try Hand.logs(app).isEmpty)
        }
    }
}
