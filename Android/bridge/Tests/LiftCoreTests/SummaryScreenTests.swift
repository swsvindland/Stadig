import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// The summary a finished session leaves, over `LiveSessionTests`' session (Upper A, without its conditioning).
    @Suite("The summary")
    struct SummaryScreenTests {
        static func summary(_ app: LiftApp, _ id: String, at millis: Int64) throws -> SummaryScreen {
            try JSONDecoder().decode(
                SummaryScreen.self,
                from: Data(app.summaryJSON(sessionID: id, nowMillis: millis, zoneID: LiveSessionTests.oslo).utf8))
        }

        /// A session done the whole way through and finished 50 minutes in, on the handle that ran it.
        static func finished(in folder: URL, answers: OnboardingAnswers = TodayScreenTests.answers) throws -> (
            app: LiftApp, id: String, planMinutes: Int
        ) {
            let app = try TodayScreenTests.seeded(in: folder, answers: answers)
            _ = try LiveSessionTests.send(app, LiveSessionTests.request("start"), at: LiveSessionTests.at(0))
            app.live?.items.remove(at: 3)
            let shown = try LiveSessionTests.send(app, LiveSessionTests.request("show"), at: LiveSessionTests.at(0))
            var clock = 0
            let done = try LiveSessionTests.logEverything(app, from: shown, clock: &clock)
            let id = try #require(done.live?.id)
            let planMinutes = try #require(app.live?.plan.estimatedMinutes)
            _ = try LiveSessionTests.finish(app, id, at: LiveSessionTests.at(3000))
            return (app, id, planMinutes)
        }

        @Test func theSummaryMeasuresAgainstThePlan() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, id, planMinutes) = try Self.finished(in: folder)
            let summary = try Self.summary(app, id, at: LiveSessionTests.at(3001))
            #expect(summary.id == id && summary.title == "Upper A" && summary.day == "2026-10-19" && summary.unit == "kg")
            // Fifty minutes against the plan's estimate: under it by the difference, which is negative when it ran over.
            #expect(summary.minutes == 50)
            #expect(summary.underPlan == planMinutes - 50)
            #expect(summary.plannedSets == 8 && summary.sets == 8)
            // Weights were lifted, so it says how much and not how it kept to its plan.
            let lifted = try #require(summary.lifted)
            #expect(lifted.unit == "t" && lifted.digits == 1 && lifted.amount > 1 && lifted.amount < 2)
            #expect(summary.disciplineRate == nil)
            // The first of each lift's sets found its weight: a lesson each, in the order lifted.
            #expect(
                summary.lessons.filter { $0.kind == "found" }.map(\.title) == [
                    "Bench press: working weight found", "Row: working weight found", "Overhead press: working weight found",
                ])
            #expect(summary.lessons.allSatisfy { !($0.detail?.isEmpty ?? false) })
            #expect(summary.nextName == "Lower A" && summary.nextDay == "2026-10-20")
        }

        @Test func afterANewHandleTheSummaryIsTheRecords() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, id, _) = try Self.finished(in: folder)
            let first = try Self.summary(app, id, at: LiveSessionTests.at(3001))
            let reopened = try LiveSessionTests.openApp(folder)
            let again = try Self.summary(reopened, id, at: LiveSessionTests.at(3002))
            // What the record alone says: the same session, with no plan to be measured against and no Strength before it.
            #expect(again.id == first.id && again.title == first.title && again.day == first.day)
            #expect(again.minutes == first.minutes && again.sets == first.sets && again.lifted == first.lifted)
            #expect(again.plannedSets == nil && again.underPlan == nil && again.strength == nil)
            #expect(first.plannedSets != nil && first.underPlan != nil)
        }

        @Test func aSummaryIsReadForTheSessionsThatAreKept() throws {
            let app = try LiftApp(path: "", inMemory: true)
            _ = try LiftAppTests.finish(app, TodayScreenTests.answers, nowMillis: LiveSessionTests.monday)
            #expect(throws: LiftCoreError.invalidRequest("Not an id: 'abc'")) { try Self.summary(app, "abc", at: LiveSessionTests.monday) }
            let missing = "00000000-0000-0000-0000-000000000001"
            #expect(throws: LiftCoreError.invalidRequest("No finished session \(missing)")) {
                try Self.summary(app, missing, at: LiveSessionTests.monday)
            }
        }

        @Test func liftedReadsInTheGymsUnit() throws {
            var answers = TodayScreenTests.answers
            answers.weightUnit = "lb"
            answers.lengthUnit = "inch"
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, id, _) = try Self.finished(in: folder, answers: answers)
            let summary = try Self.summary(app, id, at: LiveSessionTests.at(3001))
            let record = try #require(try app.database.all(SessionRecord.self).first)
            let kg = SessionTally(record, plannedMinutes: nil, plannedSets: nil, earlier: []).liftedKg
            let expected = try #require(SummaryFacts.lifted(kg, unit: .lb))
            #expect(summary.unit == "lb")
            #expect(summary.lifted == LiftedView(amount: expected.amount, unit: expected.unit.rawValue, digits: expected.digits))
            // Pounds, not kilograms and not tonnes: about 2.2 times the kilograms.
            #expect(summary.lifted?.unit != "t" && summary.lifted?.unit != "kg")
            #expect(abs(expected.amount * (expected.unit.rawValue == "lb" ? 1 : 1000) / 2.20462 - kg) < 1)
            // Weights moved are in pounds too.
            for moved in summary.moved { #expect(moved.before > 0 && moved.after > 0) }
        }

        @Test func nothingLiftedSaysHowTheWeekWentInstead() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let first = try LiveSessionTests.send(app, LiveSessionTests.request("start"), at: LiveSessionTests.at(0))
            let id = try #require(first.live?.id)
            // A warm-up only: nothing counts as lifted.
            _ = try LiveSessionTests.send(
                app, LiveSessionTests.request("log", set: try LiveSessionTests.logger(first).setID), at: LiveSessionTests.at(10))
            _ = try LiveSessionTests.finish(app, id, at: LiveSessionTests.at(20))
            let summary = try Self.summary(app, id, at: LiveSessionTests.at(21))
            #expect(summary.lifted == nil && summary.liftedChange == nil)
            #expect(summary.disciplineRate != nil)
            #expect(summary.sets == 0)
        }

        @Test func strengthGainIsTheDifferenceOfTheWholeNumbers() throws {
            // 40.4 reads 40 and 43.6 reads 44: the gain is the four points shown, not the 3.2 between the decimals.
            let move = try #require(SummaryFacts.strengthMove(before: 40.4, now: 43.6))
            let view = StrengthMoveView(move)
            #expect(view.before == 40 && view.after == 44 && view.gain == 4)
            #expect(view.level == move.level && view.points == move.points && view.nextLevel == move.nextLevel)
            #expect(view.fromFraction == move.fromFraction && view.toFraction == move.toFraction)
            // 40.4 to 40.6 crosses a whole number, so it is a point; staying inside one is no move.
            #expect(StrengthMoveView(try #require(SummaryFacts.strengthMove(before: 40.4, now: 40.6))).gain == 1)
            #expect(SummaryFacts.strengthMove(before: 40.4, now: 40.2) == nil)
        }

        @Test func aLessonWithNoDetailSendsNone() throws {
            let lesson = SessionLesson(kind: .rest, tone: .accent, title: "Rest ran short", detail: "")
            #expect(LessonView(lesson) == LessonView(kind: "rest", tone: "accent", title: "Rest ran short", detail: nil))
            let detailed = SessionLesson(kind: .rest, tone: .good, title: "Found", detail: "45 kg for 2")
            #expect(LessonView(detailed).detail == "45 kg for 2" && LessonView(detailed).tone == "good")
        }
    }
}
