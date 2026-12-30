import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore

/// Plan's calls as Kotlin makes them, and people with a plan made by hand.
enum HandPlan {
    typealias MacroAppTests = MacroCoreSuites.MacroAppTests

    /// `days` after Monday, December 14, 2026.
    static func day(_ days: Int) -> Day { MacroAppTests.monday.adding(days: days) }

    // MARK: The calls

    static func plan(_ app: MacroApp, at millis: Int64 = HandLog.now, zone: String = HandLog.newYork) throws -> MacroPlanScreen {
        try HandLog.decode(app.planJSON(nowMillis: millis, zoneID: zone))
    }

    static func replan(
        _ app: MacroApp, held: String? = nil, at millis: Int64 = HandLog.now, zone: String = HandLog.newYork
    ) throws -> MacroOffer? {
        let request = BridgeJSON.string(MacroReplanRequest(held: held))
        let screen: MacroReplanScreen = try HandLog.decode(app.replanJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
        return screen.offer
    }

    static func chooser(
        _ app: MacroApp, over: String, at millis: Int64 = HandLog.now, zone: String = HandLog.newYork
    ) throws -> MacroChooserScreen {
        let request = BridgeJSON.string(MacroChooserRequest(over: over))
        return try HandLog.decode(app.phaseChooserJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }

    // MARK: The people

    /// A handle over a store with the person of setup's tests (82 kg, 180 cm, leaner), set up on `answers` 40 days before the
    /// Monday, who has weighed in each morning since the 28th, the weight moving `weekly` kg a week, up to `through` days after it.
    /// `plan` is theirs, with `checkIns` made under it. It hasn't read the store yet, which is on disk with a `path`.
    static func app(
        _ plan: PhasePlan? = nil, _ checkIns: [CheckIn] = [], weekly: Double = -0.4, through: Int = 0,
        answers: MacroOnboardingAnswers = MacroAppTests.answers, path: String? = nil
    ) throws -> MacroApp {
        let app = try MacroApp(path: path ?? "", catalogPath: "", inMemory: path == nil)
        try MacroAppTests.finish(app, answers, HandLog.at(9, daysAgo: 40))
        try app.database.save(
            (-28...through).map { day in
                let morning = MacroAppTests.date(HandLog.at(7, daysAgo: -day))
                return WeighIn(date: morning, kg: 82 + weekly * Double(day + 28) / 7, updatedAt: morning)
            })
        if let plan { try app.database.save([plan]) }
        try app.database.save(checkIns)
        app.records = nil
        return app
    }

    /// A plan with these phases one after the other from `start` days after the Monday, stamped as it began.
    static func made(
        _ phases: [(kind: PhaseKind, weeks: Int)], from start: Int, managed: Bool? = nil, goals: [OutcomeGoal]? = nil, id: UUID = UUID()
    ) -> PhasePlan {
        var next = day(start)
        let planned = phases.map { kind, weeks in
            defer { next = next.adding(days: weeks * 7) }
            return PlannedPhase(id: PlannedPhase.stableID(start: next), kind: kind, weeks: weeks, start: next)
        }
        let made = MacroAppTests.date(HandLog.at(9, daysAgo: -start))
        return PhasePlan(
            id: id, phases: planned, headline: "Cut, then build", reasons: ["Your goal is a leaner look."],
            confidence: "Based on four weeks of logs.", arc: "Lean by spring.", created: made, updatedAt: made, managed: managed, goals: goals)
    }

    /// The check-in that set `phase`'s targets on the day `start` days after the Monday.
    static func checkIn(
        _ start: Int, for phase: PlannedPhase, expenditure: Double = 2_600, kcal: Double = 2_200, waist: TapeReading? = nil
    ) -> CheckIn {
        CheckIn(
            id: CheckIn.id(for: day(start)), day: day(start), expenditure: expenditure, kcal: kcal, protein: 165, carbs: 230, fat: 68,
            status: .updated, reason: "", waist: waist, madeFor: PhaseStamp(phase),
            updatedAt: MacroAppTests.date(HandLog.at(9, daysAgo: -start)))
    }

    /// The person's own numbers (a coach's 2,100 kcal), from the day `start` days after the Monday.
    static func own(_ start: Int, plan: MacroTargets?) -> CheckIn {
        var own = OwnTargets.record(MacroTargets.grams(protein: 180, carbs: 210, fat: 60), on: day(start), expenditure: 2_600, plan: plan)
        own.updatedAt = MacroAppTests.date(HandLog.at(9, daysAgo: -start))
        return own
    }

    /// A slow gain of their own begun two weeks before the Monday, after four weeks at maintenance, the weight going up faster than it
    /// asks, so the Monday's check-in finds a change to it. With `own`, on a coach's numbers since the Tuesday before.
    static func gainingFast(own: Bool, id: UUID = UUID(), through: Int = 0) throws -> MacroApp {
        let gain = made([(.maintenance, 4), (.leanBulk, 12)], from: -42, id: id)
        let numbers = MacroTargets(kcal: 2_800, protein: 165, carbs: 350, fat: 82)
        return try app(
            gain, [checkIn(-7, for: gain.phases[1], kcal: 2_800)] + (own ? [Self.own(-6, plan: numbers)] : []), weekly: 0.6, through: through)
    }

    /// A managed cut of five weeks in its last, the week it's decided in, after two check-ins that found maintenance at the resting
    /// burn: the data ends it for a slow gain. The tape at those check-ins read 89 cm.
    static func deciding(goals: [OutcomeGoal] = [.leaner], id: UUID = UUID(), through: Int = 0) throws -> MacroApp {
        let cut = made([(.cut, 10)], from: -28, managed: true, goals: goals, id: id)
        let checkIns = [-28, -21, -14, -7].map {
            checkIn($0, for: cut.phases[0], expenditure: 1_800, kcal: 1_780, waist: TapeReading(cm: 89, day: day($0)))
        }
        return try app(cut, checkIns, weekly: -0.4, through: through)
    }

    /// Plan with a tape 6 cm over the finish line. No phone has one until the Android apps share measurements
    /// (`MacroRecords.macroState`), so it's put in the analysis here.
    static func sixCentimetresToGo(_ app: MacroApp, at millis: Int64 = HandLog.now) throws -> MacroPlanScreen {
        _ = try plan(app, at: millis)
        let moment = try HandLog.moment(millis)
        let (records, analysed) = try app.analysed(at: moment)
        var analysis = try #require(analysed.analysis)
        analysis.finishLine = FinishLine(measure: .waist(cm: 83), isDefault: true, toGo: 6, stale: false)
        return MacroPlanScreen(records: records, analysis: analysis, offers: app.offers, status: app.status(moment), moment: moment)
    }
}

extension MacroCoreSuites {
    /// Plan, Replan and the list of phases through the bridge. What they say is NutritionEngine's (`PlanFactsTests`,
    /// `PlanOffersTests`, `PlanChoiceTests`), so these are about whose plan, which day, and whether what a tap would start is still
    /// what the page showed.
    @Suite("Macro's Plan")
    struct MacroPlanTests {
        static let now = HandLog.now
        static let monday = MacroAppTests.monday

        /// The sample person at eight on the Monday evening, as a debug launch asks.
        private func sample(_ change: (inout MacroDebugSeed) -> Void = { _ in }) throws -> MacroApp {
            let app = try MacroSampleTests.app()
            try MacroSampleTests.run(MacroSampleTests.seed(change), on: app)
            return app
        }

        private static let evening = MacroSampleTests.evening

        // MARK: Before a plan

        @Test func beforeSetupTheresNothingToShow() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            #expect(
                try app.planJSON(nowMillis: Self.now, zoneID: HandLog.newYork)
                    == #"{"analysis":1,"canReplan":false,"place":{"kind":"plan"},"revision":0}"#)
            #expect(try HandPlan.replan(app) == nil)
            #expect(throws: MacroCoreError.self) { try HandPlan.chooser(app, over: UUID().uuidString) }
        }

        @Test func theAssessmentShowsItsDayAndAnEarlyLook() throws {
            let app = try MacroTodayTests.setUp(at: HandLog.at(9, daysAgo: 8))
            let screen = try HandPlan.plan(app)
            #expect(screen.place == MacroPlanPlace(kind: "assessment", day: 9, of: 21))
            #expect(!screen.canReplan && screen.goals == nil && screen.decision == nil && screen.check == nil && screen.next == nil)
            #expect(screen.phase == nil && screen.targets == nil && screen.year == nil && screen.nextCheckIn == nil)

            let progress = try #require(app.analysed?.analysis?.assessment)
            let assessment = try #require(screen.assessment)
            #expect(assessment.day == 9 && assessment.of == 21 && assessment.fraction == progress.progress && !assessment.own)
            #expect(!assessment.learned.isEmpty && assessment.learned == progress.learned)
            #expect(screen.maintenance?.basis == "formula" && screen.maintenance?.days == 0)

            let plan = try #require(app.offers.plans.recommendation)
            let early = try #require(screen.recommendation)
            #expect(early.kind == "early" && early.headline == plan.headline && early.reasons == plan.reasons)
            #expect(early.arc == plan.arc && early.confidence == plan.confidence && early.goals == nil)
            #expect(early.phases.map(\.weeks) == plan.phases.map(\.weeks) && early.phases.map(\.label) == plan.phases.map(\.kind.label))
        }

        @Test func afterItTheRecommendationIsReady() throws {
            let app = try sample()
            let screen = try HandPlan.plan(app, at: Self.evening)
            #expect(screen.place == MacroPlanPlace(kind: "plan") && screen.recommendation?.kind == "recommended")
            #expect(screen.assessment?.day == 21 && screen.assessment?.fraction == 1)
            #expect(screen.recommendation?.givesWay == false && screen.targets == nil)
            let estimate = try #require(app.analysed?.analysis?.maintenance)
            let maintenance = try #require(screen.maintenance)
            #expect(maintenance.kcal == Int(estimate.kcal.rounded()) && maintenance.low < maintenance.kcal && maintenance.kcal < maintenance.high)
            #expect(maintenance.label == estimate.label && maintenance.basis == "data" && maintenance.days == estimate.days)
            #expect(maintenance.bar.low < maintenance.bar.value && maintenance.bar.value < maintenance.bar.high)
        }

        @Test func theAssessmentRunsUnderTheirOwnTargets() throws {
            let app = try sample { $0.ownTargets = true }
            let screen = try HandPlan.plan(app, at: Self.evening)
            let targets = try #require(screen.targets)
            #expect(!targets.hasPlan && targets.reasons.isEmpty && targets.confidence == nil && targets.kcal == 2_100)
            let maintenance = try #require(screen.maintenance)
            #expect(targets.own == MacroOwnLine(since: "2026-11-20", source: "maintenance", kcal: maintenance.kcal))
            #expect(screen.assessment?.own == true && screen.nextCheckIn == nil)
            #expect(screen.recommendation?.givesWay == true, "starting it changes today")

            // What they'd eat without their own is the maintenance to the nearest ten. The line says the maintenance itself.
            var analysis = try #require(app.analysed(at: HandLog.moment(Self.evening)).analysed.analysis)
            analysis.maintenance.kcal = 2_634
            #expect(MacroOwnLine(analysis.ownTargetsLine, since: nil).kcal == 2_634)
        }

        // MARK: Under a plan

        @Test func aRunningPlanHasItsPhaseTargetsAndYear() throws {
            let app = try sample { $0.plan = true }
            let screen = try HandPlan.plan(app, at: Self.evening)
            let plan = try #require(try app.database.all(PhasePlan.self).first)
            let first = try #require(plan.phases.first)
            #expect(screen.canReplan && screen.assessment == nil && screen.recommendation == nil && screen.check == nil && screen.next == nil)
            #expect(screen.place == MacroPlanPlace(kind: "phase", start: first.start.iso, end: first.end.iso))

            let phase = try #require(screen.phase)
            #expect(phase.label == first.kind.label && phase.week == 1 && phase.weeks == first.weeks && phase.next == nil)
            #expect(phase.filled == [1.0 / 7] + Array(repeating: 0, count: first.weeks - 1))
            #expect(first.weeks > 12 && phase.sparse && phase.labels == [1], "there's no room for a label a week")
            #expect(try #require(phase.percent) < 0 && phase.percent.map { ($0 * 100).rounded() / 100 } == phase.percent, "two decimals")

            let checkIn = try #require(try app.database.all(CheckIn.self).first)
            let targets = try #require(screen.targets)
            #expect(targets.hasPlan && targets.kcal == Int(checkIn.kcal.rounded()) && targets.protein == Int(checkIn.protein.rounded()))
            #expect(targets.allMacros && targets.carbs == Int(checkIn.carbs.rounded()) && targets.fat == Int(checkIn.fat.rounded()))
            #expect(targets.own == nil && targets.note == nil && targets.nextWeek == nil)
            #expect(targets.reasons == plan.reasons && targets.confidence == plan.confidence)

            let year = try #require(screen.year)
            #expect(year.arc == plan.arc && year.parts.map(\.now) == [true] + Array(repeating: false, count: plan.phases.count - 1))
            #expect(
                year.parts.map(\.start) == plan.phases.map(\.start.iso) && year.until == (plan.phases.count > 1 ? plan.phases.last?.end.iso : nil))
            #expect(screen.nextCheckIn == MacroNextCheckIn(day: "2026-12-20", when: "week", keepsYours: false))
        }

        @Test func onSundayNextWeeksNumbersAreThere() throws {
            let app = try sample { $0.plan = true }
            let sunday = HandLog.at(20, daysAgo: -6)
            let screen = try HandPlan.plan(app, at: sunday)
            let made = try #require(try app.database.all(CheckIn.self).first { $0.day == HandPlan.day(7) }, "the week's is made on Sunday")
            #expect(
                screen.targets?.nextWeek
                    == MacroNextWeek(
                        day: "2026-12-21", kcal: Int(made.kcal.rounded()), protein: Int(made.protein.rounded()),
                        carbs: Int(made.carbs.rounded()), fat: Int(made.fat.rounded())))
            #expect(screen.nextCheckIn == MacroNextCheckIn(day: "2026-12-27", when: "week", keepsYours: false))
            #expect(screen.revision == app.revision && screen.analysis == app.analyses, "with what reading it saved")
        }

        @Test func carbsAndFatOnlyWhereTheyreShown() throws {
            let app = try sample { $0.plan = true }
            var settings = try #require(try app.database.all(MacroSettings.self).first)
            settings.showAllMacros = false
            settings.updatedAt = MacroAppTests.date(Self.evening + 1_000)
            _ = try app.save([settings], try HandLog.moment(Self.evening + 1_000))
            let targets = try #require(try HandPlan.plan(app, at: HandLog.at(20, daysAgo: -6)).targets)
            #expect(!targets.allMacros && targets.protein != nil && targets.carbs == nil && targets.fat == nil)
            let next = try #require(targets.nextWeek)
            #expect(next.kcal != nil && next.protein != nil && next.carbs == nil && next.fat == nil)
        }

        @Test func ownTargetsSayWhatThePlanWouldSet() throws {
            let app = try sample {
                $0.plan = true
                $0.ownTargets = true
            }
            let screen = try HandPlan.plan(app, at: Self.evening)
            let numbers = try #require(app.analysed?.analysis?.planNumbers)
            let plans = MacroOwnLine(source: "plan", kcal: Int(numbers.kcal.rounded()), protein: Int(numbers.protein.rounded()))
            #expect(screen.targets?.own == plans, "from today")
            #expect(screen.targets?.kcal == 2_100 && screen.targets?.hasPlan == true && screen.nextCheckIn?.keepsYours == true)
            let tuesday = try HandPlan.plan(app, at: Self.evening + MacroAppTests.day)
            #expect(tuesday.targets?.own?.since == "2026-12-14")
        }

        @Test func aWeekDecidedSaysSoAndWhatMondayStarts() throws {
            let app = try HandPlan.deciding(goals: [.leaner, .stronger])
            let screen = try HandPlan.plan(app)
            let decided = try #require(try app.database.all(PhasePlan.self).first?.decision, "the reading saved it")
            let id = try #require(app.records?.plan?.id.uuidString)
            #expect(
                screen.decision
                    == MacroPlanDecision(plan: id, title: decided.title, detail: decided.detail, keepCutting: decided.offersKeepCutting))
            #expect(screen.goals == app.analysed?.analysis?.goalsChange?.text && screen.goals != nil)
            #expect(screen.phase?.progress == nil, "a check-in's tape says there's a finish line, and not how far it is")
            // On Sunday next week's check-in is for the phase that starts with it.
            let sunday = try HandPlan.plan(app, at: HandLog.at(9, daysAgo: -6))
            #expect(sunday.phase?.next == MacroNextPhase(label: "Lean bulk", day: "2026-12-21"))
            #expect(sunday.phase?.week == 5 && sunday.decision != nil)
            #expect(try HandPlan.plan(app, at: HandLog.at(9, daysAgo: -7)).decision == nil, "the week is over")
        }

        @Test func theDayAfterTheLastPhaseSomethingComesNext() throws {
            let app = try HandPlan.app(HandPlan.made([(.maintenance, 4)], from: -28))
            #expect(try HandPlan.plan(app, at: HandLog.at(9, daysAgo: 1)).next == nil, "its last day")
            let screen = try HandPlan.plan(app)
            let next = try #require(screen.next)
            #expect(next.kind == "finished" && next.headline == app.offers.plans.nextPlan?.headline && next.arc != nil)
            #expect(screen.recommendation == nil && screen.check == nil && screen.canReplan)
            #expect(screen.place == MacroPlanPlace(kind: "phase", start: "2026-11-16", end: "2026-12-13"))
            #expect(screen.year?.parts.isEmpty == true && screen.year?.until == nil)
        }

        @Test func aCheckThatWaitsForMondayKeepsYourTargets() throws {
            for (own, at) in [(false, Self.now), (true, Self.now), (true, HandLog.at(9, daysAgo: -2))] {
                let app = try HandPlan.gainingFast(own: own)
                let screen = try HandPlan.plan(app, at: at)
                let change = try #require(app.analysed?.analysis?.planCheck)
                let check = try #require(screen.check)
                #expect(check.kind == "check" && check.headline == change.headline && check.arc == nil && check.goals == nil)
                #expect(check.phases.map(\.label) == ["Lean bulk"], "maintenance is over")
                #expect(check.reasons == change.reasons && change.phases.count == 2)
                #expect(check.id != change.id.uuidString && change.id == app.records?.plan?.id, "the offer's own id, not the plan's")
                #expect(!check.givesWay && (screen.targets?.own != nil) == own)
                #expect(screen.next == nil && screen.recommendation == nil)
            }
        }

        @Test func theTrendSaysWhereItsHeaded() throws {
            // The plan's rate has a verdict; a coach's numbers against the formula alone have none, only what they aim for.
            let plans = try #require(try HandPlan.plan(try HandPlan.gainingFast(own: false)).targets?.trend)
            #expect(plans.kind == "change" && plans.verdict == "faster" && plans.words == PhasePace.Verdict.faster.label && plans.aim == nil)
            let change = try #require(plans.change)
            #expect(change.unit == "kg" && change.text.wholeMatch(of: /\+0\.\d\d/) != nil)
            let own = try #require(try HandPlan.plan(try HandPlan.gainingFast(own: true)).targets?.trend)
            #expect(own.kind == "aims" && own.verdict == nil && own.words == nil && own.change == plans.change)
            #expect(own.aim?.text.hasPrefix("-") == true, "2,100 kcal is under what the formula has them burn")
            // Nobody has weighed in.
            var answers = MacroAppTests.answers
            answers.weightText = ""
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try MacroAppTests.finish(app, answers, HandLog.at(9, daysAgo: 8))
            _ = try app.save([HandPlan.made([(.cut, 8)], from: 0)], try HandLog.moment())
            #expect(try HandPlan.plan(app).targets?.trend == MacroTrend(kind: "none"))
        }

        @Test(arguments: [(0.004, "0.00"), (-0.004, "0.00"), (0.0, "0.00"), (-0.4, "-0.40"), (0.256, "+0.26"), (-1.094, "-1.09")])
        func aWeeksChangeHasItsSignAndTwoDecimals(kg: Double, text: String) {
            #expect(MacroWeight(weekly: kg, in: .kg) == MacroWeight(text: text, unit: "kg"))
        }

        /// To two decimals; a loss that rounds to nothing would leave -0, which crosses as "-0" and is said with a minus.
        @Test func aPaceIsRoundedAsIOSDoes() {
            let start = HandPlan.day(0)
            func chip(_ rate: Double) -> String {
                BridgeJSON.string(MacroPhaseChip(PlannedPhase(kind: .cut, ratePerWeek: rate, weeks: 4, start: start)))
            }
            #expect(chip(-0.000_04) == #"{"energy":"deficit","label":"Cut","percent":0,"weeks":4}"#)
            // A plan check takes a gain down by 0.7, and the tie that leaves goes to the even digit, as the iPhone's does.
            #expect(chip(0.002_5 * 0.7) == #"{"energy":"deficit","label":"Cut","percent":0.18,"weeks":4}"#)
            #expect(chip(-0.001_25) == #"{"energy":"deficit","label":"Cut","percent":-0.12,"weeks":4}"#)
            #expect(chip(-0.007_46) == #"{"energy":"deficit","label":"Cut","percent":-0.75,"weeks":4}"#)
            #expect(chip(0) == #"{"energy":"deficit","label":"Cut","weeks":4}"#, "none to say")
        }

        @Test func poundsAndInchesFollowTheProfile() throws {
            var answers = MacroAppTests.answers
            answers.weightUnit = "lb"
            answers.heightText = "71"
            answers.weightText = "181"
            let cut = HandPlan.made([(.cut, 10)], from: -28, managed: true, goals: [.leaner])
            let metric = try HandPlan.app(cut)
            let imperial = try HandPlan.app(cut, answers: answers)
            let kilograms = try #require(try HandPlan.plan(metric).targets?.trend.change)
            let pounds = try #require(try HandPlan.plan(imperial).targets?.trend.change)
            #expect(pounds.unit == "lb" && kilograms.unit == "kg")
            let change = try #require(imperial.analysed?.analysis?.weeklyChange)
            #expect(pounds == MacroWeight(text: String(format: "%.2f", change * 2.20462262), unit: "lb") && change < -0.1)
            #expect(try HandPlan.sixCentimetresToGo(metric).phase?.progress == "6 cm to your finish line")
            #expect(try HandPlan.sixCentimetresToGo(imperial).phase?.progress == "2.5 in to your finish line")
        }

        /// Without it there's no tape to ask for and no training to plan round, so nothing on these pages may send anyone there, or
        /// speak of what only it has: the waist and body fat it measures, and how strength is going. The finish line is a waist, so only
        /// someone whose check-ins have a tape has one to set.
        @Test func nothingOnThePageNamesStadigLift() throws {
            let onlyLifts = ["stadig", "lift", "deload", "waist", "tape", "measure", "body fat", "strength"]
            let finished = try HandPlan.app(HandPlan.made([(.maintenance, 4)], from: -28))
            let untaped = try HandPlan.app(HandPlan.made([(.cut, 10)], from: -28, managed: true, goals: [.leaner]))
            #expect(try HandPlan.plan(untaped).phase?.progress == nil, "nobody is asked for a tape")
            let taped = try HandPlan.deciding()
            let people = [
                try MacroTodayTests.setUp(at: HandLog.at(9, daysAgo: 8)), try HandPlan.app(), finished, untaped, taped,
                try HandPlan.gainingFast(own: true),
            ]
            for app in people {
                let request = BridgeJSON.string(MacroReplanRequest(held: nil))
                var plan = try HandPlan.plan(app)
                #expect((plan.finishLine != nil) == (app === taped))
                plan.finishLine = nil
                var pages = BridgeJSON.string(plan)
                pages += try app.replanJSON(requestJSON: request, nowMillis: Self.now, zoneID: HandLog.newYork)
                // An early look has no list of phases.
                if app.offers.recommendation?.kind != .early { pages += BridgeJSON.string(try HandPlan.chooser(app, over: "")) }
                #expect(onlyLifts.filter(pages.lowercased().contains).isEmpty, "\(pages)")
            }
        }
    }
}

extension MacroCoreSuites {
    /// The offers' ids: what stays on offer, what makes another, and when one is worked out.
    @Suite("Macro's offers")
    struct MacroOffersTests {
        static let now = HandLog.now
        static let evening = MacroSampleTests.evening

        private func sample(_ change: (inout MacroDebugSeed) -> Void = { _ in }) throws -> MacroApp {
            let app = try MacroSampleTests.app()
            try MacroSampleTests.run(MacroSampleTests.seed(change), on: app)
            return app
        }

        // MARK: What keeps an offer

        @Test func loggingAFoodKeepsTheOffer() throws {
            let app = try sample()
            let offer = try #require(try HandPlan.plan(app, at: Self.evening).recommendation)
            let analyses = app.analyses
            _ = try app.save([HandLog.food("Soup", 400, at: Self.evening)], try HandLog.moment(Self.evening))
            _ = try HandLog.settle(app, at: Self.evening)
            #expect(app.analyses == analyses + 1)
            #expect(try HandPlan.plan(app, at: Self.evening).recommendation == offer)
            #expect(app.offers.offer(offer.id)?.plan.id == app.offers.recommendation?.plan.id)
        }

        /// Food that moves maintenance moves the plan too, so the card has other numbers and what it starts has another id. Today's
        /// never does: a day counts once it's over.
        @Test func foodThatMovesThePlanMakesAnother() throws {
            let app = try sample()
            let offer = try #require(try HandPlan.plan(app, at: Self.evening).recommendation)
            _ = try app.save([HandLog.food("Feast", 6_000, at: HandLog.at(18, daysAgo: 1))], try HandLog.moment(Self.evening))
            _ = try HandLog.settle(app, at: Self.evening)
            let after = try #require(try HandPlan.plan(app, at: Self.evening).recommendation)
            #expect(after.id != offer.id && after.kind == offer.kind)
            #expect(app.offers.offer(offer.id) == nil, "the one it was is gone")
        }

        @Test func aSettleDoesntWorkOutAForecast() throws {
            let app = try sample()
            _ = try HandLog.settle(app, at: Self.evening)
            _ = try MacroTodayTests.today(app, Self.evening)
            _ = try HandLog.day(app, at: Self.evening)
            #expect(app.offers.workedOut == 0)
            _ = try HandPlan.plan(app, at: Self.evening)
            _ = try HandPlan.plan(app, at: Self.evening + 60_000)
            #expect(app.offers.workedOut == 1, "once for an analysis")
            _ = try app.save([HandLog.food("Soup", 400, at: Self.evening)], try HandLog.moment(Self.evening))
            _ = try HandLog.settle(app, at: Self.evening)
            #expect(app.offers.workedOut == 1)
            _ = try HandPlan.plan(app, at: Self.evening)
            #expect(app.offers.workedOut == 2)
        }

        @Test func overnightTheOfferHasChanged() throws {
            let app = try sample()
            let offer = try #require(try HandPlan.plan(app, at: Self.evening).recommendation)
            let tomorrow = try #require(try HandPlan.plan(app, at: Self.evening + 5 * HandLog.hour).recommendation)
            #expect(tomorrow.id != offer.id && app.offers.offer(offer.id) == nil)
            #expect(app.offers.recommendation?.day == HandPlan.day(1))
        }

        /// The same day by both clocks, and the same words: a plan starts on the day it was made for, by the clock it was made by.
        @Test func anotherZoneMakesAnotherOffer() throws {
            let app = try HandPlan.app()
            var offer = try #require(try HandPlan.plan(app).recommendation)
            var chicago = try #require(try HandPlan.plan(app, zone: "America/Chicago").recommendation)
            #expect(chicago.id != offer.id && app.offers.recommendation?.zone.identifier == "America/Chicago")
            offer.id = ""
            chicago.id = ""
            #expect(chicago == offer)
        }

        // MARK: Replan

        @Test func aRotationKeepsReplansPlan() throws {
            let app = try sample { $0.plan = true }
            let offer = try #require(try HandPlan.replan(app, at: Self.evening))
            #expect(offer.kind == "replan" && offer.goals == app.offers.replan?.plan.replanLine && offer.arc != nil)
            let worked = app.offers.workedOut
            #expect(try HandPlan.replan(app, held: offer.id, at: Self.evening + 60_000) == offer)
            #expect(app.offers.workedOut == worked, "nothing was planned again")
            // Food logged from another page meanwhile, and the sheet turned once more.
            _ = try app.save([HandLog.food("Soup", 400, at: Self.evening)], try HandLog.moment(Self.evening))
            _ = try HandLog.settle(app, at: Self.evening)
            #expect(try HandPlan.replan(app, held: offer.id, at: Self.evening) == offer)
        }

        @Test func aNewDayPlansAgain() throws {
            let app = try sample { $0.plan = true }
            let offer = try #require(try HandPlan.replan(app, at: Self.evening))
            let tomorrow = try #require(try HandPlan.replan(app, held: offer.id, at: Self.evening + 5 * HandLog.hour))
            #expect(tomorrow.id != offer.id && app.offers.offer(offer.id) == nil && app.offers.replan?.day == HandPlan.day(1))
        }

        @Test func otherGoalsPlanAgain() throws {
            let app = try HandPlan.app(HandPlan.made([(.cut, 8)], from: 0, managed: true, goals: [.leaner]))
            let offer = try #require(try HandPlan.replan(app))
            #expect(offer.goals == "For Leaner, from today.")
            var profile = try #require(app.records?.profile)
            profile.goals = [.stronger]
            profile.updatedAt = MacroAppTests.date(Self.now)
            _ = try app.save([ProfileRecord(profile)], try HandLog.moment())
            let after = try #require(try HandPlan.replan(app, held: offer.id))
            #expect(after.id != offer.id && after.goals == "For Stronger, from today.")
        }

        @Test func aPlanStartedSinceLetsReplansGo() throws {
            let app = try HandPlan.app(HandPlan.made([(.cut, 8)], from: 0, managed: true, goals: [.leaner]))
            let offer = try #require(try HandPlan.replan(app))
            var other = HandPlan.made([(.maintenance, 4)], from: 0, goals: [.leaner])
            other.updatedAt = MacroAppTests.date(Self.now + 1)
            _ = try app.save([other], try HandLog.moment(Self.now + 2))
            _ = try HandPlan.plan(app, at: Self.now + 2)
            #expect(app.records?.plan?.id == other.id && app.offers.offer(offer.id) == nil)
        }

        @Test func anIdReplanDoesntHavePlansAgain() throws {
            let app = try sample { $0.plan = true }
            let offer = try #require(try HandPlan.replan(app, held: UUID().uuidString, at: Self.evening))
            #expect(offer.id == app.offers.replan?.id.uuidString)
            // Another card's offer isn't Replan's.
            let finished = try HandPlan.app(HandPlan.made([(.maintenance, 4)], from: -28))
            let next = try #require(try HandPlan.plan(finished).next)
            let replan = try #require(try HandPlan.replan(finished, held: next.id))
            #expect(replan.kind == "replan")
            // And the phases are for the one they're asked over, of the two there are.
            #expect(try HandPlan.chooser(finished, over: replan.id).over == replan.id)
            #expect(try HandPlan.chooser(finished, over: next.id).over == next.id)
        }

        /// A damaged backup can hold a check-in of no calories there could be, and Kotlin's whole numbers are 32 bits.
        @Test(arguments: [(2_200.4, 2_200), (2_199.5, 2_200), (1e300, 2_147_483_647), (-1e300, -2_147_483_648), (.nan, 0)])
        func aCheckInsCaloriesAreAWholeNumber(kcal: Double, said: Int) throws {
            let phase = try #require(HandPlan.made([(.cut, 4)], from: 0).phases.first)
            #expect(MacroCheckInRow(HandPlan.checkIn(0, for: phase, kcal: kcal), isAnswerable: false).kcal == said)
        }

        // MARK: The list of phases

        @Test func thePhasesAreChosenOverAnOffer() throws {
            let app = try HandPlan.app()
            let offer = try #require(try HandPlan.plan(app).recommendation)
            let screen = try HandPlan.chooser(app, over: offer.id)
            #expect(screen.over == offer.id && !screen.own)
            #expect(screen.kinds.map(\.id) == ["cut", "miniCut", "maintenance", "reverseDiet", "recomp", "leanBulk"], "no diet break")
            #expect(screen.kinds.filter(\.recommended).map(\.label) == [try #require(offer.phases.first).label])
            #expect(screen.lengths.map(\.id) == (2...6).map { "weeks.\($0)" } && screen.lengths.filter(\.chosen).map(\.id) == ["weeks.4"])
            #expect(screen.lengths.first == MacroCutLength(id: "weeks.2", label: "2 weeks", end: "2026-12-27", trip: false, chosen: false))
        }

        @Test func aTripThreeWeeksOutIsOfferedFirst() throws {
            let app = try HandPlan.app()
            let moment = MacroAppTests.date(Self.now)
            let trip = LifeModePeriod(kind: .vacation, start: HandPlan.day(21), end: HandPlan.day(28), createdBy: .macroTrack, updatedAt: moment)
            try app.database.save([LifeModeRecord(trip)])
            app.records = nil
            let offer = try #require(try HandPlan.plan(app).recommendation)
            let screen = try HandPlan.chooser(app, over: offer.id)
            let first = try #require(screen.lengths.first)
            #expect(first.id == "trip" && first.trip && first.chosen && first.end == "2027-01-03")
            #expect(screen.lengths.count == 6 && screen.lengths.filter(\.chosen).count == 1)
        }

        /// Yesterday's sheet, or one Android restored after its process died: the phases are for what's on offer now, and it says which.
        @Test func anOfferThatsGoneIsAnsweredWithTodays() throws {
            let app = try HandPlan.app()
            let gone = UUID().uuidString
            let screen = try HandPlan.chooser(app, over: gone)
            #expect(screen.over == app.offers.recommendation?.id.uuidString && screen.over != gone)
            // Under a plan there's only Replan's to choose over, worked out when there's none.
            let running = try sample { $0.plan = true }
            let over = try HandPlan.chooser(running, over: gone, at: Self.evening).over
            #expect(running.offers.offer(over)?.kind == .replan)
            #expect(try HandPlan.replan(running, held: over, at: Self.evening)?.id == over)
        }

        @Test func theListSaysWhenYourOwnGiveWay() throws {
            let app = try sample { $0.ownTargets = true }
            let offer = try #require(try HandPlan.plan(app, at: Self.evening).recommendation)
            #expect(try HandPlan.chooser(app, over: offer.id, at: Self.evening).own)
        }

        @Test func aRequestThatIsntOneIsRefused() throws {
            let app = try HandPlan.app()
            #expect(throws: MacroCoreError.self) {
                try app.phaseChooserJSON(requestJSON: "{}", nowMillis: Self.now, zoneID: HandLog.newYork)
            }
            #expect(throws: MacroCoreError.self) { try app.replanJSON(requestJSON: "[]", nowMillis: Self.now, zoneID: HandLog.newYork) }
            #expect(throws: MacroCoreError.unknownTimeZone("Mars/Olympus")) { try HandPlan.plan(app, zone: "Mars/Olympus") }
        }
    }
}
