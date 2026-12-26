import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// Progress, Your shape and each score's page through the bridge, asked as Kotlin asks. The rules are LiftEngine's and SystemCore's, with
    /// tests of their own: these are which records and range they're asked about, and what crosses. At noon on Wednesday 2026-12-16 in Oslo.
    @Suite("Progress's screens")
    struct ProgressScreenTests: SheetSuite {
        typealias Plan = LiftCoreSuites.PlanScreenTests
        typealias Exercises = LiftCoreSuites.ExerciseScreenTests

        static func progress(_ app: LiftApp, _ range: String = "month", at millis: Int64 = now) throws -> ProgressScreen {
            try decoded(app.progressJSON(range: range, nowMillis: millis, zoneID: Today.oslo))
        }

        static func strength(_ app: LiftApp, _ range: String = "month") throws -> StrengthView {
            let screen = try progress(app, range)
            return try #require(screen.strength)
        }

        static func shape(_ app: LiftApp, _ range: String = "month", at millis: Int64 = now) throws -> ShapeScreen {
            try decoded(app.shapeJSON(range: range, nowMillis: millis, zoneID: Today.oslo))
        }

        static func row(_ shape: ShapeScreen, _ stat: String) throws -> ShapeRowView {
            try #require(shape.rows.first { $0.line.stat == stat })
        }

        static func score(_ app: LiftApp, _ stat: String, at millis: Int64 = now) throws -> ScoreScreen {
            try decoded(app.scoreJSON(stat: stat, nowMillis: millis, zoneID: Today.oslo))
        }

        static func endurance(_ app: LiftApp) throws -> EnduranceView {
            let page = try score(app, "endurance")
            return try #require(page.endurance)
        }

        static func agility(_ app: LiftApp) throws -> AgilityView {
            let page = try score(app, "agility")
            return try #require(page.agility)
        }

        /// A day of scores kept earlier, as another device would have sent it.
        static func keep(_ app: LiftApp, _ back: Int, _ scores: [StatKind: Double]) throws {
            let day = Today.december(16).adding(days: -back)
            try app.save([ScoreDayRecord(day: day, scores: scores, updatedAt: date(now - Int64(back) * 86_400_000))])
        }

        /// Two rows over 2 km, the second faster.
        static func rowing() throws -> LiftApp {
            try Today.setUp { app in
                for (day, seconds) in [(1, 480.0), (10, 450)] {
                    try app.save([BenchmarkRecord(BenchmarkResult(benchmark: .row2k, day: Today.december(day), value: seconds))])
                }
            }
        }

        /// Every mobility test taken: the ankles behind, and the squat's hold hurt.
        static func tested() throws -> LiftApp {
            try Today.setUp { app in
                try app.save(
                    MobilityTest.current.map { test in
                        MobilityRecord(
                            MobilityResult(
                                test: test, day: Today.december(14), value: test == .kneeToWallFist ? 0 : test == .deepSquatHold ? 60 : 3,
                                painful: test == .deepSquatHold))
                    })
            }
        }

        // MARK: Progress

        @Test func theSampleLifterClimbs() throws {
            let app = try Plan.seeded()
            let screen = try Self.progress(app)
            let analysis = try #require(app.read?.analysis)
            #expect(screen.range == "month" && screen.block == BlockWeekView(split: "Upper / lower", week: 3, weeks: 4))
            #expect(screen.sessions == 12 && screen.activities == 6)

            let strength = try #require(screen.strength)
            let overall = try #require(analysis.strength.overall)
            #expect(strength.line.stat == "strength" && strength.line.label == "Strength" && strength.line.apps == ["liftTrack"])
            #expect(strength.line.score == Int(overall.rounded()) && strength.line.fraction == overall / 100)
            #expect(strength.level == StrengthStandards.level(for: overall) && strength.reached == StrengthStandards.reached(overall))
            // Three weeks of scores: measured from the first, and said as this month's.
            let change = try #require(strength.line.change)
            #expect(change.points > 0 && change.period == "thisMonth" && change.since == nil && !change.withYear)

            #expect(screen.others.map(\.stat) == ["endurance", "agility", "discipline"])
            #expect(screen.others.allSatisfy { $0.score != nil && $0.change != nil && $0.apps == ["liftTrack"] })
            #expect(screen.others.map(\.fraction) == screen.others.map { line in line.score.map { Double($0) / 100 } })
            let trust = analysis.trust
            #expect(screen.ratings == RatingsView(label: trust.label, tendency: trust.tendency, checks: trust.evidenceCount))
            // Today's card and this page are the same scores.
            let today = try Today.today(app, Self.now).scores
            #expect(today.map(\.score) == [strength.line.score] + screen.others.map(\.score))
            #expect(today.map(\.change) == [strength.line.change] + screen.others.map(\.change))
        }

        @Test func aNewLifterHasNoChangesAndNoStrength() throws {
            let screen = try Self.progress(try Today.setUp())
            let strength = try #require(screen.strength)
            #expect(strength.line.score == nil && strength.line.fraction == nil && strength.level == nil && strength.next == nil)
            #expect(strength.reached == nil)
            #expect(strength.line.change == nil && strength.line.trend == "notEnoughData" && strength.line.apps == ["liftTrack"])
            #expect(strength.lifts.count == 7 && strength.lifts.allSatisfy { $0.score == nil && $0.exerciseID == nil && !$0.weakest })
            #expect(screen.others.allSatisfy { $0.change == nil } && screen.sessions == 0 && screen.activities == 0)
            #expect(screen.ratings?.checks == 0 && screen.ratings?.tendency == nil && screen.ratings?.label.isEmpty == false)
            #expect(screen.block?.week == 1)
        }

        @Test func theYearAndTheMonthDiffer() throws {
            let app = try Exercises.benching()
            _ = try Self.progress(app)
            let now = try #require(app.read?.analysis?.strength.overall)
            try Self.keep(app, 370, [.strength: now - 12])
            try Self.keep(app, 33, [.strength: now - 4])
            let month = try #require(try Self.strength(app).line.change)
            #expect(month == ScoreChangeView(points: 4, period: "thisMonth", since: nil, withYear: false))
            let year = try #require(try Self.strength(app, "year").line.change)
            #expect(year == ScoreChangeView(points: 12, period: "thisYear", since: nil, withYear: false))
            #expect(try Self.progress(app, "year").range == "year")
        }

        /// A year's change with nothing kept a year ago says since when it can be said.
        @Test func aYearThatBeganInItIsSinceItsFirstMonth() throws {
            let app = try Exercises.benching()
            _ = try Self.progress(app)
            let now = try #require(app.read?.analysis?.strength.overall)
            try Self.keep(app, 60, [.strength: now - 5])
            let year = try #require(try Self.strength(app, "year").line.change)
            #expect(year == ScoreChangeView(points: 5, period: "since", since: "2026-10-01", withYear: false))
            #expect(try #require(try Self.shape(app).earlier).since == "2026-10-01")
        }

        /// Every lift there is, scored or not, strongest first.
        @Test func everyLiftIsListed() throws {
            let app = try Exercises.benching()
            let lifts = try Self.strength(app).lifts
            #expect(lifts.count == StrengthCategory.allCases.count && Set(lifts.map(\.category)) == Set(StrengthCategory.allCases.map(\.rawValue)))
            let bench = try #require(lifts.first)
            let score = try #require(app.read?.analysis?.strength.categories.first)
            #expect(bench.exerciseID == "barbell-bench-press" && bench.label == score.category.label && bench.level == score.level)
            #expect(bench.score == Int(score.score.rounded()) && bench.fraction == score.score / 100)
            #expect(bench.estimate == LoadView(kind: .external, amount: score.oneRepMaxKg, unit: "kg"))
            #expect(lifts.dropFirst().allSatisfy { $0.exerciseID == nil && $0.score == nil && $0.estimate == nil && $0.level == nil })
            #expect(lifts.allSatisfy { !$0.label.isEmpty })
        }

        @Test func anEstimateIsInTheGymsUnit() throws {
            let app = try Exercises.benching()
            var gym = try #require(app.read?.gym)
            gym.unit = .lb
            gym.updatedAt = Self.date(Self.now)
            try app.save([gym])
            let estimate = try #require(try Self.strength(app).lifts.first?.estimate)
            let kg = try #require(app.read?.analysis?.strength.categories.first).oneRepMaxKg
            #expect(estimate == LoadView(kind: .external, amount: WeightUnit.lb.fromKilograms(kg), unit: "lb"))
        }

        /// Three lifts scored, the overhead press far behind.
        @Test func theWeakestLiftIsMarkedOnce() throws {
            let app = try Today.setUp { app in
                try app.save([
                    try Exercises.session("barbell-bench-press", 8, 120), try Exercises.session("barbell-back-squat", 9, 170),
                    try Exercises.session("barbell-overhead-press", 10, 35),
                ])
            }
            let strength = try Self.strength(app)
            let analysis = try #require(app.read?.analysis)
            let weakest = try #require(analysis.strength.weakest)
            #expect(strength.lifts.filter(\.weakest).map(\.category) == [weakest.category.rawValue])
            let scores = strength.lifts.compactMap(\.score)
            #expect(scores.count == 3 && scores == scores.sorted(by: >) && strength.lifts[2].weakest)

            // The way to the next level: one reason, the engine's or the weakest lift's name.
            let facts = try #require(ProgressFacts.nextLevel(analysis))
            let next = try #require(strength.next)
            #expect(next.points == facts.step.points && next.level == facts.step.level)
            #expect(next.reason == analysis.strength.priorities.first?.reason && next.reason != nil && next.weakest == nil)
        }

        /// A lift past the top of the scale is scored as it is, and its ruler is full.
        @Test func aScoreOverAHundredFillsItsRuler() throws {
            let app = try Today.setUp { try $0.save([try Exercises.session("barbell-bench-press", 9, 260)]) }
            let strength = try Self.strength(app)
            let score = try #require(strength.line.score)
            #expect(score > 100 && strength.line.fraction == 1 && strength.lifts.first?.score == score && strength.lifts.first?.fraction == 1)
            #expect(strength.next == nil && strength.level == "Elite" && strength.reached == 4)
            #expect(try Self.row(try Self.shape(app), "strength").line.score == 100)
        }

        // MARK: Your shape

        @Test func theShapeIsInTheFiguresOrder() throws {
            let app = try Plan.seeded()
            let shape = try Self.shape(app)
            #expect(shape.rows.map(\.line.stat) == ["strength", "endurance", "agility", "vitality", "discipline", "physique"])
            #expect(shape.rows.map(\.opens) == ["strength", "score", "score", nil, "score", "body"])
            // Its changes are the range's, as Progress's are.
            let progress = try Self.progress(app)
            #expect(try Self.row(shape, "endurance").line == progress.others.first)
            #expect(try Self.row(shape, "strength").line.change == progress.strength?.line.change)
        }

        @Test func vitalityWaitsForMacro() throws {
            let shape = try Self.shape(try Plan.seeded())
            #expect(shape.waiting && shape.rows.filter(\.getMacro).map(\.line.stat) == ["vitality"])
            #expect(shape.known == shape.rows.filter { $0.line.score != nil }.count)
            let vitality = try Self.row(shape, "vitality")
            #expect(vitality.line.score == nil && vitality.opens == nil)
            // The app that would measure it, for its chip: nothing has yet.
            #expect(vitality.line.apps == ["macroTrack"])
            #expect(vitality.caption == ShapeCaptionView(kind: "measuredByMacro", text: nil, minutes: nil))
        }

        @Test func eachRowSaysWhatMovesIt() throws {
            let app = try Plan.seeded()
            let shape = try Self.shape(app)
            let state = try #require(app.read)
            let (analysis, lines) = (try #require(state.analysis), try #require(state.standings).lines)
            for row in shape.rows {
                let stat = try #require(StatKind(rawValue: row.line.stat))
                let facts = ProgressFacts.caption(stat, line: lines.first { $0.stat == stat }, analysis: analysis, macroSetUp: false)
                #expect(row.caption == ShapeCaptionView(facts))
            }
            let training = try #require(lines.first { $0.stat == .discipline }).label
            #expect(try Self.row(shape, "discipline").caption == ShapeCaptionView(kind: "nutritionJoins", text: training, minutes: nil))
            let minutes = Int(analysis.endurance.weeklyConditioningMinutes)
            #expect(try Self.row(shape, "endurance").caption == ShapeCaptionView(kind: "cardioMinutes", text: nil, minutes: minutes))
            // Someone new, whom nothing has measured yet.
            let new = try Self.shape(try Today.setUp())
            #expect(new.rows.map(\.caption.kind) == ["notMeasured", "lagging", "notMeasured", "measuredByMacro", "notMeasured", "tapeWaist"])
            #expect(new.earlier == nil)
        }

        /// The dashed outline: what was kept when the look-back began, named by its month.
        @Test func theEarlierShapeHasItsMonth() throws {
            let app = try Exercises.benching()
            _ = try Self.progress(app)
            let back = Today.december(16).days(until: Day(year: 2026, month: 9, day: 1)) - 2
            try Self.keep(app, -back, [.strength: 44.6, .agility: 61.2, .physique: 50])
            let earlier = try #require(try Self.shape(app).earlier)
            #expect(earlier.period == "since" && earlier.since == "2026-09-01" && !earlier.withYear)
            // Only what has a score now as well can be compared with one.
            #expect(earlier.scores == [EarlierScoreView(stat: "strength", score: 45)])
        }

        // MARK: A score's own page

        @Test func enduranceSaysItsCardioAndItsTest() throws {
            let app = try Plan.seeded()
            let analysis = try #require(app.read?.analysis?.endurance)
            let page = try Self.score(app, "endurance")
            #expect(page.stat == "endurance" && page.agility == nil && page.discipline == nil)
            let endurance = try #require(page.endurance)
            let score = try #require(analysis.score)
            #expect(endurance.score == Int(score.rounded()) && endurance.fraction == min(1, score / 100))
            #expect(endurance.cardioMinutes == Int(analysis.weeklyConditioningMinutes) && endurance.recoveryImproving == nil)
            #expect(endurance.benchmark == BenchmarkView(label: "10-minute StairMaster", measure: "floors", value: 52, changePercent: nil))
            #expect(endurance.advice == nil)
        }

        @Test func aSecondTestSaysHowMuchBetter() throws {
            let app = try Self.rowing()
            let benchmark = try Self.endurance(app).benchmark
            #expect(benchmark == BenchmarkView(label: "2 km row", measure: "time", value: 450, changePercent: 6))
            let bike = BenchmarkResult(benchmark: .bike12min, day: Today.december(1), value: 5_200)
            #expect(BenchmarkView(bike, change: -0.031) == BenchmarkView(label: "12-minute bike", measure: "metres", value: 5_200, changePercent: -3))
        }

        /// The advice for sessions with cardio in them to make longer, and for ones too short to have any.
        @Test func shortSessionsSaySo() throws {
            for (minutes, kind) in [(60, "longerCardio"), (30, "sessionsTooShort")] {
                let app = try Today.setUp(Self.with(Today.answers) { $0.minutesPerSession = minutes })
                let advice = try Self.endurance(app).advice
                #expect(advice == AdviceView(kind: kind, reason: "Under an hour of cardio a week"), "\(minutes)")
            }
        }

        @Test func agilityWithNoTestsHasNone() throws {
            let agility = try Self.agility(try Today.setUp())
            #expect(agility.tests.isEmpty && agility.limiter == nil && agility.seePhysio.isEmpty && agility.withinDays == 14)
        }

        @Test func agilityNamesItsLimiterAndWhatHurts() throws {
            let app = try Self.tested()
            let agility = try Self.agility(app)
            let analysis = try #require(app.read?.analysis?.agility)
            #expect(agility.tests.map(\.label) == MobilityTest.current.map(\.label))
            #expect(agility.limiter == analysis.limiter?.label && agility.limiter != nil)
            #expect(agility.tests.filter(\.limiter).map(\.label) == [MobilityTest.kneeToWallFist.label])
            #expect(agility.seePhysio == [MobilityTest.deepSquatHold.label])
            let ankles = try #require(agility.tests.first { $0.limiter })
            #expect(ankles.words == MobilityTest.kneeToWallFist.words(0) && ankles.fraction == Double(ankles.score) / 100)
        }

        @Test func disciplineSaysWhatWasPlannedAndDone() throws {
            let app = try Plan.seeded()
            let score = try #require(app.read?.analysis?.discipline)
            let page = try Self.score(app, "discipline")
            let discipline = try #require(page.discipline)
            #expect(discipline.completed == score.completed && discipline.planned == score.planned && score.planned > 0)
            #expect(discipline.exemptDays == score.exemptDays && discipline.note == score.note && discipline.fraction == score.rate)
            #expect(discipline.percent == score.rate.map { Int(($0 * 100).rounded()) })
            #expect(discipline.band == score.band?.label && discipline.below == (score.band == .below))
            #expect(discipline.zoneFrom == 80 && discipline.zoneTo == 90)
        }

        @Test func disciplineBeforeAnyPlanIsUnknown() throws {
            let page = try Self.score(try Today.setUp(), "discipline")
            #expect(
                page.discipline
                    == DisciplineView(
                        percent: nil, fraction: nil, zoneFrom: 80, zoneTo: 90, below: false, band: nil, completed: 0, planned: 0, exemptDays: 0,
                        note: "Nothing planned yet."))
        }

        /// 23 of 40 is 57.5%, which is 58 on iOS, and a hair less when it's multiplied out.
        @Test func aPercentReadsAsIOSWritesIt() {
            for planned in 1...80 {
                for done in 0...planned {
                    let share = Double(done) / Double(planned)
                    let iOS = share.formatted(.percent.precision(.fractionLength(0)).locale(Locale(identifier: "en_US")))
                    #expect("\(ScoreScreen.percent(share))%" == iOS, "\(done) of \(planned)")
                }
            }
        }

        // MARK: Asking

        @Test func beforeOnboardingThereIsNothingToShow() throws {
            let app = try LiftApp(path: "", inMemory: true)
            #expect(
                try Self.progress(app)
                    == ProgressScreen(range: "month", block: nil, strength: nil, others: [], ratings: nil, sessions: 0, activities: 0))
            #expect(try Self.shape(app, "year") == ShapeScreen(range: "year", waiting: false, known: nil, rows: [], earlier: nil))
            for (stat, label) in [("endurance", "Endurance"), ("agility", "Agility"), ("discipline", "Discipline")] {
                #expect(try Self.score(app, stat) == ScoreScreen(stat: stat, label: label, endurance: nil, agility: nil, discipline: nil))
            }
        }

        @Test func anUnknownRangeIsRefused() throws {
            let app = try Today.setUp()
            let (now, oslo) = (Self.now, Today.oslo)
            try Self.expectInvalid(
                app,
                [
                    ("a week of Progress", { _ = try app.progressJSON(range: "week", nowMillis: now, zoneID: oslo) }),
                    ("no range", { _ = try app.shapeJSON(range: "", nowMillis: now, zoneID: oslo) }),
                    ("Strength's page", { _ = try app.scoreJSON(stat: "strength", nowMillis: now, zoneID: oslo) }),
                    ("Vitality's page", { _ = try app.scoreJSON(stat: "vitality", nowMillis: now, zoneID: oslo) }),
                    ("a score there isn't", { _ = try app.scoreJSON(stat: "luck", nowMillis: now, zoneID: oslo) }),
                ])
        }

        @Test func askingSavesNothingAPersonMade() throws {
            let app = try Plan.seeded()
            let (revision, days) = (app.revision, try ScoreDaysTests.days(app))
            for range in ["month", "year"] {
                _ = try Self.progress(app, range, at: Self.now + 60_000)
                _ = try Self.shape(app, range, at: Self.now + 60_000)
            }
            for stat in ["endurance", "agility", "discipline"] { _ = try Self.score(app, stat, at: Self.now + 60_000) }
            #expect(app.revision == revision)
            let after = try ScoreDaysTests.days(app)
            #expect(after == days && after.map(\.updatedAt) == days.map(\.updatedAt))
        }
    }
}
