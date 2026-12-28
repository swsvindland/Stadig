import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore

extension MacroCoreSuites {
    /// Your shape through the bridge: the scores are SystemCore's board, and what's said of them `ShapeFacts` (`StatsBoardTests`,
    /// `ShapeFactsTests`), so these are about what Stadig Macro alone can say, and since when.
    @Suite("Macro's Your shape")
    struct MacroShapeTests {
        /// A day of scores, kept on it at nine in the evening.
        private static func kept(_ day: Day, vitality: Double, discipline: Double = 100) -> ScoreDayRecord {
            ScoreDayRecord(
                day: day, scores: [.vitality: vitality, .discipline: discipline], updatedAt: day.at(hour: 21, minute: 0, timeZone: .gmt))
        }

        /// Someone whose vitality is 50 and discipline 100 today, with these days of scores before it.
        private static func app(_ days: [ScoreDayRecord] = []) throws -> MacroApp {
            let app = try MacroScoreDaysTests.app()
            try app.database.save(days)
            return app
        }

        @Test func withoutLiftFourScoresAreNobodysYet() throws {
            let screen = try HandProgress.shape(try Self.app())
            #expect(screen.today == HandLog.today && screen.known == 2 && screen.earlier == nil)
            #expect(screen.rows.map(\.stat) == ["vitality", "discipline", "strength", "physique", "endurance", "agility"], "those measured first")
            #expect(screen.rows.map(\.score) == [50, 100, nil, nil, nil, nil])
            #expect(screen.rows.map(\.app) == ["macro", "macro", "lift", "lift", "lift", "lift"])
            #expect(screen.rows.map(\.lifts) == [false, false, true, true, true, true])
            #expect(screen.rows[0].says == "Logged 50% of days", "\(screen.rows[0].says)")
        }

        /// A figure whose corners changed places with what's measured would be another shape every week.
        @Test func theFigureHasItsOwnOrder() throws {
            let app = try Self.app()
            let screen = try HandProgress.shape(app)
            #expect(screen.axes.map(\.stat) == ShapeFacts.corners.map(\.rawValue))
            #expect(screen.axes.map(\.score) == [nil, nil, nil, 50, 100, nil] && screen.axes.map(\.label)[3] == "Vitality")
            let small = try HandProgress.progress(app).shape
            #expect(small.axes == screen.axes)
            #expect(small.known == [MacroShapeScore(label: "Vitality", score: 50), MacroShapeScore(label: "Discipline", score: 100)])
        }

        @Test func nobodyHasNoScores() throws {
            let screen = try HandProgress.shape(try MacroApp(path: "", catalogPath: "", inMemory: true))
            #expect(screen.known == 0 && screen.axes.count == 6 && screen.rows.count == 6 && screen.rows.allSatisfy { $0.score == nil })
            #expect(screen.rows.first { $0.stat == "vitality" }?.lifts == false, "it's the food's, when there is some")
            #expect(try HandProgress.shape(try MacroTodayTests.setUp()).known == 0, "none, and not left out, which is all six")
        }

        /// Six days of scores say nothing of a month yet, and seven do.
        @Test func aWeekOfDaysGivesAChange() throws {
            let young = try HandProgress.shape(try Self.app([Self.kept(HandPlan.day(-6), vitality: 40)]))
            #expect(young.rows.allSatisfy { $0.change == nil })
            let screen = try HandProgress.shape(try Self.app([Self.kept(HandPlan.day(-7), vitality: 40)]))
            #expect(screen.rows[0].change == MacroScoreChange(points: 10, period: "thisMonth"))
            #expect(screen.rows[1].change == MacroScoreChange(points: 0, period: "thisMonth"), "steady")
            #expect(screen.rows[2].change == nil && screen.earlier == nil, "an outline from last week wouldn't say much")
        }

        @Test func sinceNamesTheMonth() throws {
            let app = try Self.app([Self.kept(Day(year: 2026, month: 10, day: 20), vitality: 71.6, discipline: 90)])
            let screen = try HandProgress.shape(app)
            #expect(screen.earlier == MacroSince(month: "2026-10-01", withYear: false))
            #expect(screen.axes.map(\.earlier) == [nil, nil, nil, 72, 90, nil])
            #expect(screen.rows[0].change?.period == "thisMonth" && screen.rows[0].change?.points == -22)
            #expect(try HandProgress.progress(app).shape.axes.allSatisfy { $0.earlier == nil }, "the small figure has no outline")
        }

        /// The board leaves out a summary a month old, by its own stamp and the day it's asked for. A stamp by the machine's clock, or a day
        /// of the machine's zone, would have it out four years on, or at the last minute of the day.
        @Test(arguments: ["Pacific/Auckland", "Pacific/Honolulu"]) func todaysSummaryIsNeverStale(zone: String) throws {
            let app = try HandLog.app()
            let clock = try #require(TimeZone(identifier: zone))
            let late = Day(year: 2030, month: 6, day: 30).at(hour: 23, minute: 59, timeZone: clock)
            let screen = try HandProgress.shape(app, at: late.wholeMilliseconds, zone: zone)
            #expect(screen.today == "2030-06-30" && screen.rows.contains { $0.stat == "vitality" && $0.score != nil })
        }

        /// The change is measured from the days as they're kept, and today's is among them once it's read.
        @Test func theShapeKeepsTheDayToo() throws {
            let app = try Self.app()
            let revision = app.revision
            _ = try HandProgress.shape(app)
            #expect(try MacroScoreDaysTests.theDay(app).scores == [.vitality: 50, .discipline: 100] && app.revision == revision)
        }
    }

    /// The studies behind each page's numbers. What each has is NutritionEngine's (`MacroSourcesTests` there).
    @Suite("Macro's sources")
    struct MacroSourcesPageTests {
        private func sources(_ screen: String, _ app: MacroApp) throws -> SourcesView {
            try HandLog.decode(app.sourcesJSON(screen: screen, nowMillis: HandLog.now, zoneID: HandLog.newYork))
        }

        /// A page's own topics and the others are the whole list, each once, and none but Today's needs the store for it.
        @Test func everyPageAnswers() throws {
            let app = try HandLog.app()
            app.beforeRead = { .storage("read for its sources") }
            for page in MacroSources.Page.allCases where page != .today {
                let shown = try sources(page.rawValue, app)
                #expect(shown.topics.map(\.title) == page.topics().map(\.title) && !shown.topics.isEmpty, "\(page)")
                #expect(shown.topics.count + shown.others.count == MacroSources.all.count, "\(page)")
                #expect(Set((shown.topics + shown.others).map(\.title)) == Set(MacroSources.all.map(\.title)), "\(page)")
            }
            let settings = try sources("settings", app)
            #expect(settings == SourcesView(topics: MacroSources.all.map(SourceTopicView.init), others: []))
        }

        /// What else is tracked has its studies on Today, and only then.
        @Test(arguments: [(false, false), (true, false), (false, true), (true, true)]) func todaysFollowTheSettings(
            drinks: Bool, mealTiming: Bool
        ) throws {
            let app = try HandLog.app()
            var settings = try #require(try app.database.all(MacroSettings.self).first)
            settings.tracksDrinks = drinks
            settings.tracksMealTiming = mealTiming
            settings.updatedAt = MacroAppTests.date(HandLog.now)
            try app.database.save([settings])
            let shown = try sources("today", app)
            #expect(shown.topics.map(\.title) == MacroSources.Page.today.topics(drinks: drinks, mealTiming: mealTiming).map(\.title))
            #expect(shown.topics.count + shown.others.count == MacroSources.all.count)
        }

        @Test func aCitationSaysWhereAndWhen() throws {
            let topic = try #require(try sources("finishLine", try HandLog.app()).topics.first)
            let citation = try #require(MacroSources.Page.finishLine.topics().first?.citations.first)
            #expect(
                topic.citations.first
                    == CitationView(
                        title: citation.title, authors: citation.authors, published: citation.published, url: citation.url.absoluteString))
        }

        /// Refused, not answered with an empty sheet.
        @Test(arguments: ["heat", "", "Today", "log"]) func aPageWithNoneIsRefused(screen: String) throws {
            let app = try HandLog.app()
            #expect(throws: MacroCoreError.self) { try sources(screen, app) }
        }
    }
}
