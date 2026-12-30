import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore

/// Progress's and Your shape's calls as Kotlin makes them.
enum HandProgress {
    static func progress(
        _ app: MacroApp, range: Int = 60, at millis: Int64 = HandLog.now, zone: String = HandLog.newYork
    ) throws -> MacroProgressScreen {
        let request = BridgeJSON.string(MacroProgressRequest(range: range))
        return try HandLog.decode(app.progressJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }

    static func shape(_ app: MacroApp, at millis: Int64 = HandLog.now, zone: String = HandLog.newYork) throws -> MacroShapeScreen {
        try HandLog.decode(app.shapeJSON(nowMillis: millis, zoneID: zone))
    }

    /// In the third week of a cut of eight, its targets set as it began.
    static func cutting(answers: MacroOnboardingAnswers = MacroCoreSuites.MacroAppTests.answers) throws -> MacroApp {
        let cut = HandPlan.made([(.cut, 8)], from: -14)
        return try HandPlan.app(cut, [HandPlan.checkIn(-14, for: cut.phases[0])], answers: answers)
    }

    /// Holds at 82 kg, and weighs a kilo over it one morning and a kilo under it the next: no reading is on the trend.
    static func swinging() throws -> MacroApp {
        let app = try HandPlan.app(weekly: 0, through: -28)
        try app.database.save(
            (-27...0).map { day in
                let morning = MacroCoreSuites.MacroAppTests.date(HandLog.at(7, daysAgo: -day))
                return WeighIn(date: morning, kg: day.isMultiple(of: 2) ? 83 : 81, updatedAt: morning)
            })
        return app
    }

    /// In the third week of a cut, on their own targets since the Tuesday before: 180 g of protein, 60 g of fat and these carbs.
    static func ownTargets(carbs: Double) throws -> MacroApp {
        let cut = HandPlan.made([(.cut, 8)], from: -14)
        var own = OwnTargets.record(
            MacroTargets.grams(protein: 180, carbs: carbs, fat: 60), on: HandPlan.day(-6), expenditure: 2_600, plan: nil)
        own.updatedAt = MacroCoreSuites.MacroAppTests.date(HandLog.at(9, daysAgo: 6))
        return try HandPlan.app(cut, [HandPlan.checkIn(-14, for: cut.phases[0]), own])
    }
}

extension MacroCoreSuites {
    /// The Progress tab through the bridge: what it says is NutritionEngine's (`ProgressFactsTests`), so these are about whose records and
    /// which day, and about where the points and the bars stand on their charts, which is worked out here.
    @Suite("Macro's Progress")
    struct MacroProgressTests {
        // MARK: The place

        @Test func beforeSetupTheresOnlyThePlace() throws {
            let screen = try HandProgress.progress(try MacroApp(path: "", catalogPath: "", inMemory: true))
            #expect(screen.today == HandLog.today && screen.range == 60 && screen.place == MacroProgressPlace(kind: "trend"))
            #expect(screen.weight == nil && screen.calories == nil && screen.discipline == nil)
            #expect(screen.shape.axes.count == 6 && screen.shape.axes.allSatisfy { $0.score == nil } && screen.shape.known.isEmpty)
        }

        @Test func thePlaceIsThePlans() throws {
            #expect(try HandProgress.progress(try MacroTodayTests.setUp()).place == MacroProgressPlace(kind: "assessment", n: 1, of: 21))
            #expect(try HandProgress.progress(try HandProgress.cutting()).place == MacroProgressPlace(kind: "phase", label: "Cut", n: 3, of: 8))
            #expect(try HandProgress.progress(try HandLog.app()).place == MacroProgressPlace(kind: "trend"), "the assessment is over")
        }

        // MARK: The weight

        @Test func theFirstDayHasItsNotesAlone() throws {
            let screen = try HandProgress.progress(try MacroTodayTests.setUp())
            #expect(screen.weight == MacroWeightCard(latest: MacroWeight(text: "82", unit: "kg"), misreads: 0))
            let calories = try #require(screen.calories)
            #expect(calories.days == Array(repeating: MacroCalorieDay(full: false), count: 28) && calories.full == 0 && calories.partial == 0)
            #expect(calories.maintenanceY == 1 && calories.target == nil && calories.targetY == nil && calories.began == nil)
            let discipline = try #require(screen.discipline)
            #expect(discipline.percent == nil && discipline.band == nil && discipline.share == 0 && !discipline.note.isEmpty)
        }

        @Test func aPhaseSaysWhereItTakesTheTrend() throws {
            let app = try HandProgress.cutting()
            let weight = try #require(try HandProgress.progress(app).weight)
            let analysis = try #require(app.analysed?.analysis)
            let sentence = try #require(weight.sentence)
            #expect(weight.verdict == analysis.pace?.rawValue && sentence.kind == analysis.pace?.rawValue)
            #expect(sentence.day == HandPlan.day(41).iso, "the cut's last day")
            #expect(sentence.target?.unit == "kg" && sentence.rate == nil && weight.weekly?.text.hasPrefix("-0.") == true)
            #expect(weight.latest == analysis.trend.latest.map { MacroWeight($0.trend, in: .kg) })
        }

        /// The one sentence that names the phase has it in lower case, as it's in the middle of it.
        @Test func aCutThatGainsIsNamed() throws {
            let cut = HandPlan.made([(.cut, 8)], from: -14)
            let app = try HandPlan.app(cut, [HandPlan.checkIn(-14, for: cut.phases[0])], weekly: 0.5)
            let sentence = try #require(try HandProgress.progress(app).weight?.sentence)
            #expect(sentence.kind == "offCourse" && sentence.phase == "cut")
        }

        /// What 2,100 and 3,100 kcal a day aim for from a maintenance of 2,650: the gap over a week, at 7,700 kcal a kilo.
        @Test(arguments: [(210.0, "-0.50"), (460.0, "+0.41")]) func ownTargetsSayTheirRate(carbs: Double, rate: String) throws {
            let app = try HandProgress.ownTargets(carbs: carbs)
            let sentence = try #require(try HandProgress.progress(app).weight?.sentence)
            #expect(sentence.kind.hasPrefix("own") && sentence.target == nil && sentence.day == nil)
            #expect(sentence.rate == MacroWeight(text: rate, unit: "kg"), "from \(app.analysed?.analysis?.maintenance.kcal ?? 0) kcal")
        }

        @Test func poundsAreDrawnInPounds() throws {
            var answers = MacroAppTests.answers
            answers.weightUnit = "lb"
            answers.heightText = "71"
            answers.weightText = "181"
            let kilograms = try #require(try HandProgress.progress(try HandProgress.cutting()).weight?.chart)
            let weight = try #require(try HandProgress.progress(try HandProgress.cutting(answers: answers)).weight)
            let pounds = try #require(weight.chart)
            #expect([weight.latest, weight.weekly, weight.sentence?.target, pounds.from, pounds.to].allSatisfy { $0?.unit == "lb" })
            #expect(kilograms.marks.allSatisfy { (75...85).contains(Double($0.text) ?? 0) }, "\(kilograms.marks)")
            #expect(pounds.marks.allSatisfy { (170...185).contains(Double($0.text) ?? 0) }, "\(pounds.marks)")
        }

        /// The chart's foot and top are as far past the lowest and the highest of what's drawn as the iPhone's are (`WeightFacts.domain`):
        /// 0.08 of what's between them, or more where that's little. Its marks stand where they fall between the two.
        @Test(arguments: ProgressRange.allCases) func everyPointIsInsideTheChart(range: ProgressRange) throws {
            for app in [try Self.sample(), try HandProgress.cutting(), try HandProgress.swinging()] {
                let chart = try #require(try HandProgress.progress(app, range: range.days, at: MacroSampleTests.evening).weight?.chart)
                let drawn = chart.points.flatMap { [$0.trend, $0.scale].compactMap(\.self) }
                let (lowest, highest) = (try #require(drawn.min()), try #require(drawn.max()))
                #expect(abs(lowest + highest - 1) < 1e-9 && (0.08 / 1.16 - 1e-9..<0.5).contains(lowest), "\(lowest) to \(highest)")
                #expect((2...5).contains(chart.marks.count) && chart.marks.allSatisfy { (0...1).contains($0.y) }, "\(chart.marks)")
                #expect(chart.points.first?.x == 0 && chart.points.count > 1)
                #expect(zip(chart.points, chart.points.dropFirst()).allSatisfy { $0.x < $1.x })
                for point in chart.points {
                    #expect((0...1).contains(point.x) && (0...1).contains(point.trend))
                    #expect(point.scale.map { (0...1).contains($0) } ?? true)
                }
                #expect(chart.points.contains { $0.scale != nil })
            }
        }

        /// The trend's first and last weights, as the card says them, are where the marks' numbers have them.
        @Test func theMarksAndTheLineAreOnOneScale() throws {
            for app in [try Self.sample(), try HandProgress.cutting(), try HandProgress.swinging()] {
                let chart = try #require(try HandProgress.progress(app, at: MacroSampleTests.evening).weight?.chart)
                let marks = try chart.marks.map { (y: $0.y, value: try #require(Double($0.text))) }
                let (low, high) = (try #require(marks.first), try #require(marks.last))
                func value(_ y: Double) -> Double { low.value + (y - low.y) * (high.value - low.value) / (high.y - low.y) }
                #expect(marks.allSatisfy { abs(value($0.y) - $0.value) < 1e-6 }, "\(chart.marks)")
                for (said, point) in [(chart.from, chart.points.first), (chart.to, chart.points.last)] {
                    let (trend, text) = (try #require(point).trend, try #require(Double(said.text)))
                    #expect(abs(value(trend) - text) < 0.0501, "\(said)")
                }
            }
        }

        /// A summer's cut, a year held within a kilo, months as flat as they come (whose lines are 100 g apart), and a cut in pounds.
        @Test(arguments: [
            ([81.42, 85.12], ["82", "83", "84", "85"]), ([83.515, 84.66], ["83.5", "84", "84.5"]),
            ([82], ["81.8", "81.9", "82", "82.1", "82.2"]), ([82.1], ["81.9", "82", "82.1", "82.2", "82.3"]),
            ([82.03], ["81.9", "82", "82.1", "82.2"]),
            ([170.3, 185.2], ["170", "175", "180", "185"]),
        ])
        func theMarksAreTheRoundNumbersInside(weights: [Double], marks: [String]) {
            #expect(MacroWeightChart.marks(inside: WeightFacts.domain(weights)).map { rounded($0, decimals: 0...1) } == marks)
        }

        @Test func aScaleAlwaysHasTwoMarksOrMore() {
            for low in stride(from: 40, through: 400, by: 7.13) {
                for span in stride(from: 0, through: 60, by: 0.037) {
                    let scale = WeightFacts.domain([low, low + span])
                    let marks = MacroWeightChart.marks(inside: scale)
                    #expect((2...5).contains(marks.count), "\(scale): \(marks)")
                    #expect(marks.allSatisfy { (scale.lowerBound - 1e-6...scale.upperBound + 1e-6).contains($0) }, "\(scale): \(marks)")
                }
            }
            #expect(MacroWeightChart.marks(inside: -Double.infinity...82).isEmpty && MacroWeightChart.marks(inside: 82...Double.infinity).isEmpty)
        }

        /// The chart is as high as the scale's readings go, which can be well past where the line does. The thirty are setup's, one 28 days
        /// ago and one each morning since.
        @Test func aSwingingScaleMakesTheChartHigher() throws {
            let weight = try #require(try HandProgress.progress(try HandProgress.swinging()).weight)
            let points = try #require(weight.chart).points
            let (line, scale) = (points.map(\.trend), points.compactMap(\.scale))
            #expect(weight.misreads == 0 && scale.count == 30 && scale.allSatisfy((0...1).contains))
            #expect(try #require(scale.max()) > #require(line.max()) + 0.2 && #require(scale.min()) < #require(line.min()) - 0.2)
        }

        /// The first weigh-in is setup's, forty days ago, and the last was four days ago: the line goes on to today all the same.
        @Test func theChartEndsToday() throws {
            let app = try HandPlan.app(through: -4)
            let chart = try #require(try HandProgress.progress(app).weight?.chart)
            #expect(chart.first == HandPlan.day(-40).iso && chart.middle == HandPlan.day(-20).iso)
            #expect(chart.points.map(\.x) == (0...40).map { Double($0) / 40 })
            #expect(chart.points.suffix(5).map { $0.scale == nil } == [false, true, true, true, true])
        }

        @Test func aRangeLeavesOutWhatsBefore() throws {
            let app = try HandPlan.app()
            // Setup's weigh-in was forty-five days before.
            for (range, first, count) in [(30, -25, 31), (60, -40, 46)] {
                let screen = try HandProgress.progress(app, range: range, at: HandLog.at(9, daysAgo: -5))
                let chart = try #require(screen.weight?.chart)
                #expect(screen.range == range && chart.first == HandPlan.day(first).iso && chart.points.count == count)
            }
        }

        // MARK: The calories

        /// 2,600 a day but a day of 5,200, which is the tallest and has only been logged in part.
        @Test func theTallestBarReachesTheTop() throws {
            let app = try MacroScoreDaysTests.app(full: 3)
            try app.database.save([HandLog.food("Feast", 5_200, at: HandLog.at(19, daysAgo: 4))])
            let calories = try #require(try HandProgress.progress(app).calories)
            #expect(calories.days.count == 28 && calories.days.prefix(23).allSatisfy { $0.share == nil })
            #expect(calories.days.suffix(5) == [1, 0.5, 0.5, 0.5].map { MacroCalorieDay(share: $0, full: $0 < 1) } + [MacroCalorieDay(full: false)])
            #expect(calories.full == 3 && calories.partial == 1)
            let analysis = try #require(app.analysed?.analysis)
            #expect(calories.maintenance == Int(whole: analysis.maintenance.kcal) && calories.maintenanceY == analysis.maintenance.kcal / 5_200)
        }

        /// A day marked as one of fasting counts as logged, and there's no bar to count.
        @Test func aDayOfFastingIsNoBar() throws {
            let app = try MacroScoreDaysTests.app(full: 3)
            try app.database.save([DayStatus(day: HandPlan.day(-5), state: .fasting, updatedAt: MacroAppTests.date(HandLog.at(20, daysAgo: 5)))])
            let calories = try #require(try HandProgress.progress(app).calories)
            #expect(calories.full == 3 && calories.partial == 0)
            #expect(calories.days[22] == MacroCalorieDay(full: true))
        }

        @Test func aLineOverTheBarsIsTheTop() throws {
            let app = try HandProgress.cutting()
            let calories = try #require(try HandProgress.progress(app).calories)
            let analysis = try #require(app.analysed?.analysis)
            let target = try #require(analysis.targets.kcal)
            #expect(calories.target == Int(whole: target) && target < analysis.maintenance.kcal)
            #expect(calories.maintenanceY == 1 && calories.targetY == target / analysis.maintenance.kcal)
            #expect(calories.began == MacroPhaseBegan(phase: "Cut", kind: "date", day: HandPlan.day(-14).iso))
        }

        // MARK: Discipline

        @Test func disciplineIsInPercent() throws {
            let app = try MacroScoreDaysTests.app(full: 14)
            let card = try #require(try HandProgress.progress(app).discipline)
            #expect(card.percent == 100 && card.share == 1 && !card.below && card.band != nil && card.logged == 50)
            #expect(card.mark == Discipline.band.lowerBound)
        }

        /// Five of eight days are 62.5%, which the iPhone has as 62: a half goes to the even percent.
        @Test(arguments: [(0.625, 62), (0.125, 12), (0.375, 38), (0.575, 58)])
        func halfAPercentOfTheDaysGoesToTheEvenOne(logged: Double, said: Int) throws {
            let app = try MacroScoreDaysTests.app()
            _ = try HandProgress.progress(app)
            let score = try #require(app.analysed?.analysis).discipline
            #expect(MacroDisciplineCard(score, logged: logged).logged == said)
        }

        // MARK: The asking

        @Test func progressAnswersWithinOneAnalysis() throws {
            let app = try Self.sample()
            let (analyses, revision) = (app.analyses, app.revision)
            app.beforeRead = { .storage("read again") }
            app.beforeSave = { Issue.record("\($0) was saved") }
            for range in ProgressRange.allCases {
                #expect(try HandProgress.progress(app, range: range.days, at: MacroSampleTests.evening).range == range.days)
            }
            #expect(app.analyses == analyses && app.revision == revision)
        }

        @Test func progressSaysWhichAnalysisItsOf() throws {
            let app = try HandLog.app()
            let first = try HandProgress.progress(app)
            let status = try app.status(HandLog.moment())
            #expect(first.revision == status.revision && first.analysis == status.analysis && first.today == status.today)
            try MacroScoreDaysTests.logInFull(app, daysAgo: 1...2)
            #expect(try HandProgress.progress(app).analysis == first.analysis + 1)
        }

        @Test(arguments: ["{\"range\":31}", "{\"range\":0}", "{}", ""]) func anUnknownRangeIsRefused(request: String) throws {
            let app = try HandLog.app()
            let analyses = app.analyses
            #expect(throws: MacroCoreError.self) {
                try app.progressJSON(requestJSON: request, nowMillis: HandLog.now, zoneID: HandLog.newYork)
            }
            #expect(app.analyses == analyses, "nothing is analysed for it")
        }

        /// The sample person on the Monday evening, read once.
        private static func sample() throws -> MacroApp {
            let app = try MacroSampleTests.app()
            try MacroSampleTests.run(MacroSampleTests.seed(), on: app)
            _ = try HandProgress.progress(app, at: MacroSampleTests.evening)
            return app
        }
    }
}
