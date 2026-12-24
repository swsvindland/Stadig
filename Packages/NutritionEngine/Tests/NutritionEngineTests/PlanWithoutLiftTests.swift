import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// A plan from an app that can't have Stadig Lift's measurements (`PlannerInput.readsLift`): it doesn't
/// send anyone to Stadig Lift for a tape that would change nothing, and is otherwise the same plan.
@Suite("A plan without Stadig Lift")
struct PlanWithoutLiftTests {
    /// The plan as it's said without Stadig Lift, from the one said with it.
    func reworded(_ plan: PhasePlan) -> PhasePlan {
        let leftOut = [
            "A waist measurement in Stadig Lift would set the pace and show how far there is to go.",
            "A waist measurement (in Stadig Lift or here) would make this recommendation much sharper.",
        ]
        func paced(_ sentence: String) -> String {
            sentence.replacingOccurrences(of: ", until a waist measurement can set the pace.", with: ".")
                .replacingOccurrences(of: " until a waist measurement can set the pace.", with: ".")
        }
        var plan = plan
        plan.headline = paced(plan.headline)
        // A phase the person chose quotes the recommendation's headline among its reasons.
        plan.reasons = plan.reasons.filter { !leftOut.contains($0) }.map {
            paced($0).replacingOccurrences(
                of: "at the end of a deload week (every 5 weeks without Stadig Lift), so", with: "at the end of every 5 weeks, so")
        }
        plan.arc = plan.arc.replacingOccurrences(of: "; a waist measurement would show how many it takes.", with: ".")
        return plan
    }

    /// Everything a plan says.
    func words(_ plan: PhasePlan) -> [String] {
        let decided = plan.decision.map { [$0.reason, $0.title, $0.detail] } ?? []
        return [plan.headline, plan.arc, plan.confidence, plan.replanLine].compactMap { $0 } + plan.reasons + decided
    }

    /// A hundred and twenty people drawn from a seed, and every plan the engine makes them: with measurements in some,
    /// though an app without Stadig Lift has none, since the words are all it may change whatever it's given.
    @Test func theSamePhasesComeOutEitherWay() throws {
        var made = 0
        var changed = 0
        var outcomes: Set<PlanDecision.Outcome> = []
        var causes: Set<PlanDecision.Cause> = []
        var sources: Set<String> = []
        for seed in 1...120 as ClosedRange<UInt64> {
            let with = DrawnPerson(seed: seed, measured: true, readsLift: true).plans()
            let without = DrawnPerson(seed: seed, measured: true, readsLift: false).plans()
            try #require(with.map(\.from) == without.map(\.from), "\(seed)")
            for (lift, alone) in zip(with, without) {
                #expect(reworded(lift.plan).saysTheSame(as: alone.plan), "\(seed) \(lift.from)")
                // A managed plan's phases have ids that come from their dates.
                if lift.plan.isManaged { #expect(lift.plan.phases.map(\.id) == alone.plan.phases.map(\.id), "\(seed) \(lift.from)") }
                made += 1
                if !lift.plan.saysTheSame(as: alone.plan) { changed += 1 }
                sources.insert("\(lift.from) \(lift.plan.isManaged ? "managed" : lift.plan.goals?.isEmpty == true ? "no goals" : "theirs")")
                if let decision = lift.plan.decision {
                    outcomes.insert(decision.outcome)
                    causes.insert(decision.cause)
                }
            }
        }
        // The draw reaches every kind of plan and every decision, or the above says less than it seems to.
        #expect(outcomes == [.carryOn, .slowGain, .cutAgain, .finish])
        #expect(causes == [.none, .keepGoing, .hunger, .tiredness, .strength, .calories, .logging, .length, .finishLine])
        for source in [
            "recommended managed", "recommended no goals", "recommended theirs", "planner theirs", "replanned managed", "replanned no goals",
            "replanned theirs", "chosen no goals", "chosen theirs", "reviewed theirs", "decided managed", "kept cutting managed",
        ] {
            #expect(sources.contains(source), "\(source)")
        }
        #expect(changed > 100 && made - changed > 100, "\(changed) of \(made)")
    }

    @Test func nothingSaidNamesStadigLift() throws {
        var outcomes: Set<PlanDecision.Outcome> = []
        for seed in 1...120 as ClosedRange<UInt64> {
            for made in DrawnPerson(seed: seed, measured: false, readsLift: false).plans() {
                for said in words(made.plan) {
                    #expect(!said.contains("Stadig Lift") && !said.contains("waist") && !said.contains("deload"), "\(seed) \(made.from): \(said)")
                }
                if let decision = made.plan.decision { outcomes.insert(decision.outcome) }
            }
        }
        // With no measurements a tape on the check-ins can still end one at the finish line, so all four are read.
        #expect(outcomes == [.carryOn, .slowGain, .cutAgain, .finish])
    }

    /// The sample person, analysed as the app does.
    func analysis(goals: [OutcomeGoal], readsLift: Bool, plan: PhasePlan? = nil, checkIns: [CheckIn] = []) -> MacroAnalysis {
        let sample = SampleEaterTests.sample(food: SampleEaterTests.anyFood)
        var profile = sample.profile
        profile.goals = goals
        return MacroAnalyst.analyse(
            MacroState(
                profile: profile, settings: sample.settings, entries: sample.entries, weighIns: sample.weighIns, dayStatus: sample.statuses,
                plan: plan, checkIns: checkIns, today: SampleEaterTests.today, now: SampleEaterTests.now, readsLift: readsLift),
            calendar: SampleEaterTests.calendar)
    }

    @Test func theSamplePersonIsNotSentToStadigLift() throws {
        for goals in [[OutcomeGoal.leaner], [.stronger], []] {
            let first = try #require(PlanOffers(analysis(goals: goals, readsLift: false), plan: nil, today: SampleEaterTests.today).recommendation)
            let running = analysis(goals: goals, readsLift: false, plan: first)
            let again = try #require(PlanOffers.replan(first, analysis: running, goals: goals))
            for said in words(first) + words(again) {
                #expect(!said.contains("Stadig Lift") && !said.contains("waist"), "\(goals): \(said)")
            }
            let lift = analysis(goals: goals, readsLift: true)
            #expect(reworded(lift.recommendedPlan()).saysTheSame(as: first), "\(goals)")
        }
        // In a cut, Plan's card asks for the tape, or without Stadig Lift says nothing.
        let cut = analysis(goals: [.leaner], readsLift: true).recommendedPlan()
        #expect(cut.phases.first?.kind == .cut)
        #expect(
            analysis(goals: [.leaner], readsLift: true, plan: cut).finishLineProgress(in: .cm)
                == "Measure your waist in Stadig Lift to see how far your finish line is.")
        var alone = analysis(goals: [.leaner], readsLift: false, plan: cut)
        #expect(alone.finishLineProgress(in: .cm) == nil)
        // Read from what the plan's made of, which every analysis has.
        alone.managedInput = nil
        #expect(alone.finishLineProgress(in: .cm) == nil)
    }

    @Test func aTapeToGoByIsSaidEitherWay() {
        let cut = analysis(goals: [.leaner], readsLift: false).recommendedPlan()
        for readsLift in [true, false] {
            var analysis = analysis(goals: [.leaner], readsLift: readsLift, plan: cut)
            analysis.finishLine = FinishLine(measure: .waist(cm: 83), isDefault: true, toGo: 6, stale: false)
            #expect(analysis.finishLineProgress(in: .cm) == "6 cm to your finish line", "\(readsLift)")
            // Too old to go by, it asks for another, where there's one to be had.
            analysis.finishLine?.stale = true
            #expect((analysis.finishLineProgress(in: .cm) != nil) == readsLift, "\(readsLift)")
        }
    }

    /// The iPhone says nothing of `readsLift`, and these are its words.
    @Test func withLiftEverySentenceIsAsItWas() {
        let tests = ManagedPlanTests()
        #expect(tests.input().planner.readsLift && MacroState(profile: profile(), settings: MacroSettings()).readsLift)
        let unmeasured = ManagedPlan.recommend(tests.input(waist: nil))
        #expect(unmeasured.headline == "A cut at about 0.5% a week until a waist measurement can set the pace.")
        #expect(
            unmeasured.reasons.prefix(2) == [
                "A waist measurement in Stadig Lift would set the pace and show how far there is to go.",
                "Each cut runs for three training blocks at most, and changes land at the end of a deload week (every 5 weeks without Stadig Lift), so a block is never cut short. The forecast is redrawn each time.",
            ])
        #expect(unmeasured.arc == "Cuts with a slow gain between them; a waist measurement would show how many it takes.")
        // 100 kg on 2,800 kcal with a resting burn of 2,450: the floor allows 350 of the 550 a day that 0.5% takes.
        #expect(
            ManagedPlan.recommend(tests.input(waist: nil, restingKcal: 2_450)).headline
                == "A cut at about 0.3% a week, as fast as your resting burn allows, until a waist measurement can set the pace.")
        let planner = PhasePlanner.recommend(tests.input(waist: nil, goals: [.stronger]).planner)
        #expect(planner.reasons.first == "A waist measurement (in Stadig Lift or here) would make this recommendation much sharper.")

        let line = FinishLine(measure: .waist(cm: 83), isDefault: true, toGo: nil, stale: false)
        #expect(line.progress(in: .cm) == "Measure your waist in Stadig Lift to see how far your finish line is.")
        let old = FinishLine(measure: .waist(cm: 83), isDefault: true, toGo: 6, stale: true)
        #expect(old.progress(in: .cm) == "Your last waist measurement is over 8 weeks old. Take a new one in Stadig Lift.")
    }

    @Test func withoutLiftTheyEndSooner() {
        func input(goals: [OutcomeGoal] = [.leaner], restingKcal: Double = 1955) -> ManagedInput {
            var input = ManagedPlanTests().input(waist: nil, goals: goals, restingKcal: restingKcal)
            input.planner.readsLift = false
            return input
        }
        let plan = ManagedPlan.recommend(input())
        #expect(plan.headline == "A cut at about 0.5% a week.")
        #expect(
            plan.reasons.first
                == "Each cut runs for three training blocks at most, and changes land at the end of every 5 weeks, so a block is never cut short. The forecast is redrawn each time."
        )
        #expect(plan.arc == "Cuts with a slow gain between them.")
        #expect(ManagedPlan.recommend(input(restingKcal: 2_450)).headline == "A cut at about 0.3% a week, as fast as your resting burn allows.")
        #expect(PhasePlanner.recommend(input(goals: [.stronger]).planner).reasons.first?.hasPrefix("Maintenance is about") == true)
    }

    @Test func aTapeOnACheckInShowsTheLine() {
        let tests = ManagedDecisionTests()
        func input(tape: Bool, readsLift: Bool) -> ManagedInput {
            var input = tests.input(checkIns: tests.weekly(through: 28, waists: tape ? [14: 90] : [:]), waist: nil)
            input.planner.readsLift = readsLift
            return input
        }
        #expect(!FinishLine.canBeSeen(input(tape: false, readsLift: false)), "nothing to see it by, and no way to")
        #expect(FinishLine.canBeSeen(input(tape: true, readsLift: false)))
        #expect(FinishLine.canBeSeen(input(tape: false, readsLift: true)) && FinishLine.canBeSeen(input(tape: true, readsLift: true)))
    }

    /// A tape that came with a check-in (made on an iPhone, say) shows there's a line to set, but how far off it is
    /// goes by Stadig Lift's latest one alone, so the phase card, with no asking for one, says nothing.
    @Test func aCheckInsTapeShowsTheLineAndNoDistance() throws {
        let cut = analysis(goals: [.leaner], readsLift: false).recommendedPlan()
        let today = SampleEaterTests.today
        func checkIn(tape: Bool) -> CheckIn {
            CheckIn(
                id: CheckIn.id(for: today), day: today, expenditure: 2_600, kcal: 2_100, protein: 170, carbs: 200, fat: 65, status: .updated,
                reason: "", waist: tape ? TapeReading(cm: 90, day: today.adding(days: -1)) : nil, updatedAt: SampleEaterTests.now)
        }
        for tape in [true, false] {
            let analysis = analysis(goals: [.leaner], readsLift: false, plan: cut, checkIns: [checkIn(tape: tape)])
            #expect(FinishLine.canBeSeen(try #require(analysis.managedInput)) == tape)
            #expect(analysis.phase?.kind == .cut && analysis.finishLine != nil && analysis.finishLineProgress(in: .cm) == nil, "\(tape)")
        }
    }
}

/// Somebody drawn from a seed, the same for each `readsLift`, and what the engine plans them: from a
/// Monday, then a managed plan followed for forty weeks.
struct DrawnPerson {
    static let monday = Day(year: 2026, month: 3, day: 2)

    /// Where a plan came from, for the messages and to see that every way was taken.
    struct Made {
        var from: String
        var plan: PhasePlan
    }

    private let readsLift: Bool
    private let profile: SharedProfile
    private let history: DietHistory
    private let maintenance: MaintenanceEstimate
    private let weeklyChange: Double?
    private let restingKcal: Double
    private let waist: Double?
    /// How old the tape is, in days, and whether the check-ins carry it.
    private let waistAge: Int
    private let tapesCheckIns: Bool
    private let bodyFat: Double?
    private let strength: Double?
    private let trend: Trajectory?
    private let physique: PhysiqueDirection?
    private let deloads: [DayRange]
    /// The days logged whole: all of them, or none from two weeks before a decision.
    private let logged: Set<Day>
    private let answers: [WeekAnswers]

    /// `measured` gives most people something of Stadig Lift's: a tape, body fat, strength, proportions, a
    /// training calendar. Without it nobody has any, and only a check-in can carry a tape.
    init(seed: UInt64, measured: Bool, readsLift: Bool) {
        var rng = SplitMix(seed: seed)
        func pick<T>(_ options: [T]) -> T { options[Int(rng.next() % UInt64(options.count))] }
        self.readsLift = readsLift
        profile = SharedProfile(
            goals: pick([[], [.leaner], [.leaner], [.leaner], [.leaner, .stronger], [.biggerAndStronger], [.healthier]]),
            experience: pick([.novice, .intermediate]), sex: pick([.male, .female]), birthYear: 1991, heightCm: 180,
            units: UnitPreference(weight: .kg, length: pick([.cm, .inch])), createdBy: .macroTrack)
        history = pick(DietHistory.allCases)
        let kcal = pick([2_400.0, 2_800, 2_800])
        let spread = pick([150.0, 150, 400])
        maintenance = MaintenanceEstimate(kcal: kcal, low: kcal - spread, high: kcal + spread, basis: .data, days: 28, formula: 2_800)
        weeklyChange = pick([nil, -0.6, 0.05, 0.4])
        restingKcal = pick([1_700.0, 1_955, 1_955, 2_450, 2_900])
        let waist = pick([nil, nil, 78.0, 85, 88, 92, 97, 105] as [Double?])
        self.waist = measured ? waist : nil
        waistAge = pick([0, 0, 0, 70])
        tapesCheckIns = pick([true, false])
        let bodyFat = pick([nil, nil, 13.0, 21, 27, 36] as [Double?])
        self.bodyFat = measured ? bodyFat : nil
        let strength = pick([nil, 30.0, 60] as [Double?])
        self.strength = measured ? strength : nil
        let trend = pick([nil, .onPace, .onPace, .regressing] as [Trajectory?])
        self.trend = measured ? trend : nil
        let physique = pick(
            [
                nil, nil, nil, PhysiqueDirectionTests().direction(fatLoss: 0.5), PhysiqueDirectionTests().direction(build: 0.5, room: .nearCeiling),
                PhysiqueDirectionTests().direction(floor: true),
            ] as [PhysiqueDirection?])
        self.physique = measured ? physique : nil
        let trains = pick([true, true, false])
        deloads = !measured || !trains ? [] : stride(from: 4, to: 60, by: 5).map { DayRange(Self.week($0), Self.week($0).adding(days: 6)) }
        logged = Set(DayRange(Self.week(-6), Self.week(pick([60, 60, 2, 7])).adding(days: -1)).days)
        let hungry = pick([Hunger.some, .some, .allTheTime])
        let tired = pick([Tiredness.fine, .fine, .wipedOut])
        let stops = pick([60, 60, 3, 6])
        answers = (0..<60).map { WeekAnswers(hunger: hungry, tiredness: tired, keepGoing: $0 == stops ? .no : .yes) }
    }

    static func week(_ week: Int) -> Day { monday.adding(days: week * 7) }

    /// What the plan reads on `day`, the waist and body fat falling with each week of a cut so far.
    private func input(on day: Day, checkIns: [CheckIn] = []) -> ManagedInput {
        let cut = Double(checkIns.filter { $0.kcal < $0.expenditure * 0.95 }.count)
        let planner = PlannerInput(
            profile: profile, history: history, today: day, weightKg: 100, weeklyChange: weeklyChange, maintenance: maintenance,
            waistCm: waist.map { $0 - cut * 0.4 }, bodyFatPercent: bodyFat.map { $0 - cut * 0.3 }, strengthScore: strength, strengthTrend: trend,
            physique: physique, readsLift: readsLift)
        return ManagedInput(
            planner: planner, checkIns: checkIns, deloads: deloads, waistDay: waist == nil ? nil : day.adding(days: -waistAge),
            restingKcal: restingKcal, completeDays: logged)
    }

    /// The week's check-in at the plan's calories, with the week's answers in a cut.
    private func checkIn(_ week: Int, plan: PhasePlan, cutSoFar: Int) -> CheckIn {
        let day = Self.week(week)
        let cuts = plan.phase(on: day)?.kind.energy == .deficit
        let tape = tapesCheckIns && week % 2 == 0 ? TapeReading(cm: (waist ?? 88) - Double(cutSoFar) * 0.4, day: day.adding(days: -1)) : nil
        return CheckIn(
            id: CheckIn.id(for: day), day: day, expenditure: maintenance.kcal, kcal: maintenance.kcal * (cuts ? 0.8 : 1.05), protein: 180,
            carbs: 200, fat: 70, status: .updated, reason: "", answers: cuts ? answers[week] : nil, waist: tape,
            updatedAt: Date(timeIntervalSince1970: Double(week)))
    }

    func plans() -> [Made] {
        let today = Self.monday
        let first = input(on: today)
        var made = [
            Made(from: "planner", plan: PhasePlanner.recommend(first.planner)), Made(from: "recommended", plan: ManagedPlan.recommend(first)),
        ]
        for kind in PhaseKind.allCases {
            made.append(Made(from: "chosen", plan: .chosen(kind, over: made[1].plan, goals: profile.goals, today: today)))
            for (weeks, ago) in [(8, 2), (6, 5), (16, 0)] {
                var phase = PlannedPhase(kind: kind, weeks: weeks, start: Self.week(-ago))
                // The same id in both, as a review keeps the phases it had.
                phase.id = PlannedPhase.stableID(start: phase.start)
                let running = PhasePlan(phases: [phase], headline: "", reasons: [], confidence: nil, arc: "")
                made.append(Made(from: "replanned", plan: ManagedPlan.replan(running, input: first)))
                if let reviewed = PhasePlanner.review(running, input: first.planner) { made.append(Made(from: "reviewed", plan: reviewed)) }
            }
        }
        var plan = ManagedPlan.recommend(first)
        var checkIns: [CheckIn] = []
        for week in 0..<40 {
            checkIns.append(checkIn(week, plan: plan, cutSoFar: checkIns.filter { $0.kcal < $0.expenditure * 0.95 }.count))
            let input = input(on: Self.week(week), checkIns: checkIns)
            guard let decided = ManagedPlan.update(plan, input: input) else { continue }
            plan = decided
            made.append(Made(from: "decided", plan: plan))
            if plan.decision?.offersKeepCutting == true, let kept = ManagedPlan.keepCutting(plan, input: input) {
                plan = kept
                made.append(Made(from: "kept cutting", plan: plan))
            }
        }
        return made
    }
}
