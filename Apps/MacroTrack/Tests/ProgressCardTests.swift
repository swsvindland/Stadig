import Foundation
import NutritionEngine
import SystemCore
import Testing

@testable import MacroTrack

/// The words Progress puts to NutritionEngine's facts (`ProgressFactsTests`), as the iPhone says them.
@MainActor
struct ProgressCardTests {
    /// A Wednesday, ten days into a cut of four weeks that ends on Sunday, January 3.
    let today = Day(year: 2026, month: 12, day: 16)
    let cut = PlannedPhase(kind: .cut, ratePerWeek: -0.0075, weeks: 4, start: Day(year: 2026, month: 12, day: 7))

    /// Someone's analysis with what Progress reads set by hand, the trend at 84 kg.
    func found(phase: PlannedPhase? = nil, aim: Double? = nil, pace: PhasePace.Verdict? = nil) throws -> MacroAnalysis {
        let environment = TestEnvironment()
        let model = environment.model(on: today)
        environment.seedSteadyEater(since: today.adding(days: -28), today: today, goals: [.leaner])
        model.reload()
        var analysis = try #require(model.analysis)
        var last = try #require(analysis.trend.points.last)
        last.trend = 84
        analysis.trend.points = [last]
        (analysis.weeklyChange, analysis.phase, analysis.ownAim, analysis.pace, analysis.assessment) = (-0.4, phase, aim, pace, nil)
        return analysis
    }

    /// Someone that many days into their assessment.
    func assessing(day: Int) throws -> AssessmentProgress {
        let environment = TestEnvironment()
        environment.seedSteadyEater(since: today.adding(days: 1 - day), today: today)
        return try #require(environment.model(on: today).analysis?.assessment)
    }

    @Test("The header says the phase's week, then how far the assessment is, else that the trend is yours")
    func header() throws {
        var analysis = try found(phase: cut)
        func said() -> String { ProgressTab.eyebrow(analysis, today: today) }
        #expect(said() == "Cut, week 2 of 4")
        analysis.assessment = try assessing(day: 9)
        #expect(said() == "Cut, week 2 of 4", "a phase started in the assessment")
        analysis.phase = nil
        #expect(said() == "Assessment, day 9 of 21")
        analysis.assessment?.complete = true
        #expect(said() == "Your trend")
        #expect(ProgressTab.eyebrow(nil, today: today) == "Your trend")
    }

    @Test("Under the weight, what the week's change means for the phase, or for the person's own targets")
    func sentences() throws {
        let hold = PlannedPhase(kind: .maintenance, weeks: 4, start: cut.start)
        var over = cut
        over.start = today.adding(days: -28)
        let rows: [(PlannedPhase?, aim: Double?, PhasePace.Verdict?, String?)] = [
            (cut, 0, nil, "Your own targets aim to hold steady, from maintenance so far."),
            (cut, 0, .onPace, "Holding steady, as your own targets aim to."),
            (cut, 0, .slower, "Drifting: your own targets aim to hold steady."),
            (cut, -0.4, .onPace, "On pace for your own targets: about −0.40 kg a week."),
            (cut, -0.4, .faster, "Faster than your own targets aim for, about −0.40 kg a week."),
            (cut, -0.4, .slower, "Slower than your own targets aim for, about −0.40 kg a week."),
            (cut, -0.4, .offCourse, "Going the other way from your own targets, which aim for about −0.40 kg a week."),
            (nil, 0.25, nil, "Your own targets aim for about +0.25 kg a week, from maintenance so far."),
            (nil, nil, nil, "The line is the trend; the dots are the scale's day-to-day swings, mostly water."),
            (hold, nil, .onPace, "Holding steady, as maintenance should."),
            (hold, nil, .offCourse, "Drifting: maintenance aims to hold steady."),
            (over, nil, .slower, "Drifting: maintenance aims to hold steady."),
            (cut, nil, .onPace, "On pace to reach 82.4 kg by Jan 3."),
            (cut, nil, .faster, "Ahead of the plan, which aims for 82.4 kg by Jan 3."),
            (cut, nil, .slower, "Behind the plan, which aims for 82.4 kg by Jan 3."),
            (cut, nil, .offCourse, "Going the wrong way for a cut: the plan aims for 82.4 kg by Jan 3."),
            (cut, nil, nil, nil),
        ]
        for (phase, aim, pace, words) in rows {
            #expect(said(try found(phase: phase, aim: aim, pace: pace)) == words)
        }
        #expect(said(try found(phase: cut, pace: .onPace), unit: .lb) == "On pace to reach 181.6 lb by Jan 3.")
        #expect(said(try found(phase: cut, aim: -0.4, pace: .onPace), unit: .lb) == "On pace for your own targets: about −0.88 lb a week.")
        var early = try found(phase: cut, pace: .onPace)
        early.weeklyChange = nil
        #expect(said(early) == nil)
    }

    func said(_ analysis: MacroAnalysis, unit: WeightUnit = .kg) -> String? {
        WeightFacts(analysis, range: 60, today: today).sentence.map { WeightCard.words($0, unit: unit) }
    }

    @Test("Calories say when the phase began, inside the chart")
    func began() throws {
        var analysis = try found()
        func said(_ days: Int, over chart: Int = 28) -> String {
            analysis.phase = PlannedPhase(kind: .cut, weeks: 12, start: today.adding(days: -days))
            return detail(analysis, days: chart)
        }
        #expect(said(0) == "Cut began today" && said(1) == "Cut began yesterday")
        #expect(said(2) == "Cut began Monday" && said(6) == "Cut began Thursday")
        #expect(said(7) == "Cut began Dec 9" && said(27) == "Cut began Nov 19")
        #expect(said(28) == "Last 4 weeks" && said(-1) == "Last 4 weeks")
        #expect(said(28, over: 60) == "Cut began Nov 18" && said(60, over: 60) == "Last 2 months")
        analysis.phase = nil
        #expect(
            [28, 30, 60, 182, 365].map { detail(analysis, days: $0) } == [
                "Last 4 weeks", "Last month", "Last 2 months", "Last 6 months", "Last year",
            ])
    }

    func detail(_ analysis: MacroAnalysis, days: Int) -> String { IntakeCard.detail(CalorieFacts(analysis, days: days, today: today)) }
}
