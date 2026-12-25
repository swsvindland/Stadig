import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// An exercise's page through the bridge, asked as Kotlin asks. The rules are LiftEngine's and ExerciseLibrary's, with tests of their
    /// own: these are which records, gym and zone they're asked about, and what crosses. At noon on Wednesday 2026-12-16 in Oslo.
    @Suite("An exercise's page")
    struct ExerciseScreenTests: SheetSuite {
        typealias Plan = LiftCoreSuites.PlanScreenTests
        typealias Answers = LiftCoreSuites.PlanAnswersTests

        static func page(_ app: LiftApp, _ id: String, at millis: Int64 = now, _ zone: String = Today.oslo) throws -> ExerciseScreen {
            try decoded(app.exerciseJSON(exerciseID: id, nowMillis: millis, zoneID: zone))
        }

        /// The page's estimate, which there has to be one of.
        static func estimate(_ app: LiftApp, _ id: String = "barbell-bench-press") throws -> EstimateView {
            let page = try page(app, id)
            return try #require(page.estimate)
        }

        /// A session of one set of an exercise, done at an hour in Oslo in December.
        static func session(
            _ id: String, _ day: Int, hour: Int = 18, minute: Int = 0, _ kg: Double = 0, reps: Int = 1, seconds: Int? = nil
        ) throws -> SessionRecord {
            let start = date(try Today.decemberAt(day, hour, minute))
            let set = LoggedSet(exerciseID: id, date: start, kind: .working, loadKg: kg, reps: reps, bodyweightKg: 80, seconds: seconds)
            return SessionRecord(
                start: start, end: start.addingTimeInterval(600), title: "Extra",
                exercises: [ExerciseLog(slotID: UUID(), exerciseID: id, sets: [set])], timeZoneID: Today.oslo)
        }

        /// A bench press at 100, 105 and 110 kg for one, a week apart: a hard single's estimate is the weight on the bar.
        static func benching() throws -> LiftApp {
            try Today.setUp {
                try $0.save([
                    try session("barbell-bench-press", 2, 100), try session("barbell-bench-press", 9, 105),
                    try session("barbell-bench-press", 16, hour: 10, 110),
                ])
            }
        }

        // MARK: What it is

        @Test func aLiftIsWhatTheLibrarySays() throws {
            let app = try Today.setUp()
            let before = app.revision
            let squat = try Self.page(app, "barbell-back-squat")
            #expect(squat.exerciseID == "barbell-back-squat" && squat.name == "Barbell Back Squat")
            #expect(squat.what == "Squat" && squat.equipment == "Barbell")
            let exercise = try #require(app.catalog["barbell-back-squat"])
            #expect(squat.cue == exercise.cue && squat.steps.isEmpty)
            #expect(squat.muscles == exercise.worked.map { WorkedView(label: $0.label, primary: $0.primary) } && !squat.muscles.isEmpty)
            #expect(squat.facts.joints.first == JointLoadView(joint: "Knee", stress: "high", stressLabel: "high"))
            #expect(squat.facts.joints.map(\.joint) == exercise.jointsByStress.map(\.joint.label))
            #expect(squat.facts.failure == "Fail with setup" && squat.facts.stimulus == "Very high")
            #expect(squat.facts.wholeBody == "Very high" && squat.facts.local == "High")
            #expect(squat.facts.repsForSize == "5–8" && squat.facts.repsForStrength == "3–6" && squat.facts.eachSetSeconds == nil)
            #expect(squat.facts.aliases == ["Back Squat", "Squat"] && squat.facts.helps.isEmpty && !squat.facts.oneSide)
            #expect(try Self.page(app, "db-split-squat").facts.oneSide)
            #expect(app.revision == before, "asking saves nothing")
        }

        @Test func aDrillHasStepsAndNoCue() throws {
            let app = try Today.setUp()
            let slides = try Self.page(app, "wall-slides")
            #expect(slides.steps.map(\.drawing) == ["wall-slides-1", "wall-slides-2"])
            #expect(slides.steps.map(\.text) == ExerciseGuide.of("wall-slides")?.steps.map(\.text))
            #expect(slides.cue == nil && slides.action == nil && slides.what == "Mobility drills")
            #expect(slides.facts.helps == ["Shoulders", "Upper back"] && slides.facts.failure == nil && slides.facts.restSeconds == nil)
            #expect(try Self.page(app, "couch-stretch").facts.eachSetSeconds == 45)
        }

        @Test func heavyRestIsSaidOnlyWhenItDiffers() throws {
            let app = try Today.setUp()
            let squat = try Self.page(app, "barbell-back-squat").facts
            #expect(squat.restSeconds == 120 && squat.heavyRestSeconds == nil)
            let plank = try Self.page(app, "plank").facts
            #expect(plank.restSeconds == 60 && plank.heavyRestSeconds == 75)
        }

        @Test func substitutesAreEightAtMost() throws {
            let app = try Today.setUp()
            let bench = try Self.page(app, "barbell-bench-press")
            #expect(bench.substitutes.count == 8 && !bench.substitutes.contains { $0.exerciseID == bench.exerciseID })
            let first = try #require(bench.substitutes.first)
            let exercise = app.catalog.resolve(first.exerciseID)
            #expect(first.name == exercise.name && first.kindLine == exercise.kindLine)
            // The gym's: with the body alone, nothing on the list needs anything else.
            var bare = Today.answers
            bare.equipment = "bodyweightOnly"
            let home = try Self.page(try Today.setUp(bare), "push-up").substitutes
            #expect(!home.isEmpty && home.allSatisfy { app.catalog.resolve($0.exerciseID).equipment == .bodyweight })
        }

        /// An id the library doesn't have, from a newer app's session: a name made of it, and buttons that work.
        @Test func anUnknownExerciseStillHasAPage() throws {
            let app = try Today.setUp()
            let lift = try Self.page(app, "no-such-lift")
            #expect(lift.exerciseID == "no-such-lift" && lift.name == "No Such Lift" && !lift.done)
            #expect(lift.cue == nil && lift.muscles.isEmpty && lift.facts.joints.isEmpty)
            #expect(lift.action == "setAside")
            _ = try Answers.answer(app, "setAside") { $0.exerciseID = "no-such-lift" }
            #expect(try Self.page(app, "no-such-lift").action == "allowBack")
            _ = try Answers.answer(app, "allowBack") { $0.exerciseID = "no-such-lift" }
            #expect(try Self.page(app, "no-such-lift").action == "setAside" && app.read?.settings.avoid.isEmpty == true)
        }

        /// Nothing says which joints it loads, so an injury has it only by hand, and it can be allowed again.
        @Test func anUnknownExerciseCanBeRuledOutAndAllowed() throws {
            let knee = Today.lifeMode(.injury(Injury(parts: [InjuredPart(.knee)], severity: .severe)), 10, nil)
            let app = try Today.setUp { try $0.save([knee]) }
            func answer(_ action: String) throws -> InjurySayView? {
                _ = try Answers.answer(app, action) { ($0.exerciseID, $0.periodID) = ("no-such-lift", knee.id.uuidString) }
                return try Self.page(app, "no-such-lift").standing?.injuries.first
            }
            #expect(try answer("allow") == nil, "it isn't ruled out")
            #expect(try answer("ruleOut")?.out == true)
            #expect(try answer("allow")?.out != true)
        }

        /// A session's mobility test is an exercise too, one the library doesn't list: an injury has its say about it, and can be overruled.
        @Test func aMobilityTestHasAPageToo() throws {
            let knee = Today.lifeMode(.injury(Injury(parts: [InjuredPart(.knee)], severity: .severe)), 10, nil)
            let app = try Today.setUp { try $0.save([knee]) }
            let id = MobilityTest.deepSquatHold.exerciseID
            let page = try Self.page(app, id)
            #expect(page.name == MobilityTest.deepSquatHold.label && page.cue == MobilityTest.deepSquatHold.instructions && page.action == nil)
            #expect(page.standing?.injuries.map(\.out) == [true] && page.standingFirst)
            _ = try Answers.answer(app, "allow") { ($0.exerciseID, $0.periodID) = (id, knee.id.uuidString) }
            #expect(try Self.page(app, id).standing?.injuries.map(\.out) == [false])
        }

        @Test func thereIsAPageBeforeSettingUp() throws {
            let bench = try Self.page(try LiftApp(path: "", inMemory: true), "barbell-bench-press")
            #expect(bench.name == "Barbell Bench Press" && !bench.done && bench.standing == nil && !bench.substitutes.isEmpty)
        }

        // MARK: The record

        @Test func aNewLiftIsNotDoneYet() throws {
            let press = try Self.page(try Today.setUp(), "leg-press")
            #expect(!press.done && press.estimate == nil && press.best == nil && press.action == "setAside")
        }

        @Test func aLiftWithHistoryHasItsNumbers() throws {
            let app = try Self.benching()
            let bench = try Self.page(app, "barbell-bench-press")
            #expect(bench.done)
            let estimate = try #require(bench.estimate)
            #expect(abs(estimate.amount - 110) < 0.0001 && estimate.unit == "kg")
            #expect(estimate.sentence == "Up 10 kg in 2 weeks" && estimate.tone == "good" && estimate.beside)
            #expect(estimate.scale == ["2026-12-02", "2026-12-09", "2026-12-16"] && estimate.endsToday)
            let strength = try #require(app.read?.analysis?.strength)
            #expect(abs((estimate.ratio ?? 0) - 110 / strength.bodyweightKg) < 0.0001)
            let score = StrengthStandards.score(.horizontalPress, oneRepMaxKg: 110, bodyweightKg: strength.bodyweightKg, sex: strength.sex)
            let said = try #require(estimate.score)
            #expect(said.score == Int(score.rounded()) && abs(said.fraction - score / 100) < 0.0001)
            let step = try #require(LevelStep(after: score))
            #expect(said.level == StrengthStandards.level(for: score) && said.points == step.points && said.nextLevel == step.level)

            let best = try #require(bench.best)
            #expect(best.sessions == 3 && best.last == "2026-12-16")
            #expect(best.sets.map(\.day) == ["2026-12-16", "2026-12-09", "2026-12-02"])
            #expect(
                best.sets.first?.line
                    == SetLineView(
                        kind: "load", seconds: nil, reps: 1, load: LoadView(kind: .external, amount: 110, unit: "kg"), parts: [], plus: false))
        }

        /// Kotlin's whole numbers are 32 bits, and a damaged backup's bench press can score more than they hold.
        @Test(arguments: [(82.4, 82), (82.5, 83), (3_000_000_000, 2_147_483_647)]) func aScoreIsAWholeNumber(score: Double, said: Int) {
            #expect(EstimateScoreView(score).score == said)
        }

        /// Over the sample lifter too, whose weights are their own: a line that has moved, in its box.
        @Test func theLineRunsZeroToOne() throws {
            let line = try Self.estimate(try Self.benching()).line
            #expect(line.map(\.x) == [0, 0.5, 1])
            // 100, 105 and 110 over a range of 98.5 to 111.5 (`ExercisePage.domain`).
            #expect(zip(line.map(\.y), [1.5 / 13, 0.5, 11.5 / 13]).allSatisfy { abs($0 - $1) < 0.0001 } && line.count == 3)

            // Along the days, not the sessions: two days and then twelve.
            let uneven = try Today.setUp {
                try $0.save([
                    try Self.session("barbell-bench-press", 2, 100), try Self.session("barbell-bench-press", 4, 100),
                    try Self.session("barbell-bench-press", 16, hour: 10, 100),
                ])
            }
            let level = try Self.estimate(uneven).line
            #expect(zip(level.map(\.x), [0, 2.0 / 14, 1]).allSatisfy { abs($0 - $1) < 0.0001 } && level.map(\.y) == [0.5, 0.5, 0.5])

            let app = try Plan.seeded()
            _ = try Plan.plan(app)
            let slots = try Plan.block(app).days.flatMap(\.strengthSlots)
            let main = try #require(slots.first { $0.role == .main })
            let seeded = try Self.estimate(app, main.exerciseID).line
            #expect(seeded.count > 2 && seeded.first?.x == 0 && seeded.last?.x == 1)
            #expect(zip(seeded, seeded.dropFirst()).allSatisfy { $0.x < $1.x } && seeded.allSatisfy { $0.y > 0 && $0.y < 1 })
        }

        @Test func oneSessionIsNoLine() throws {
            let app = try Today.setUp { try $0.save([try Self.session("barbell-bench-press", 14, 100)]) }
            let estimate = try Self.estimate(app)
            #expect(estimate.line.isEmpty && estimate.scale.isEmpty && !estimate.endsToday)
            #expect(!estimate.beside && estimate.tone == "quiet" && estimate.sentence != nil)
        }

        /// An estimate says the gym's unit, as every weight on the page does.
        @Test func theNumbersAreInTheGymsUnit() throws {
            let app = try Self.benching()
            var gym = try #require(app.read).gym
            gym.unit = .lb
            gym.updatedAt = Self.date(Self.now)
            try app.save([gym])
            let bench = try Self.page(app, "barbell-bench-press")
            let estimate = try #require(bench.estimate)
            #expect(estimate.unit == "lb" && abs(estimate.amount - WeightUnit.lb.fromKilograms(110)) < 0.0001)
            #expect(bench.best?.sets.first?.line.load?.unit == "lb" && estimate.sentence?.contains("lb") == true)
        }

        @Test func timedWorkHasBestSetsAndNoEstimate() throws {
            let app = try Today.setUp { try $0.save([try Self.session("plank", 14, seconds: 60)]) }
            let plank = try Self.page(app, "plank")
            #expect(plank.done && plank.estimate == nil)
            #expect(plank.best?.sessions == 1 && plank.best?.last == "2026-12-14")
            #expect(plank.best?.sets.map(\.line.kind) == ["duration"] && plank.best?.sets.first?.line.seconds == 60)
        }

        /// Drawn as the session's rows draw a set, which say no bursts or drops for timed work.
        @Test func aBestSetIsDrawnAsASetRowIs() throws {
            var plank = try Self.session("plank", 14, reps: 12)
            plank.exercises[0].sets[0].style = .restPause
            plank.exercises[0].sets[0].parts = [SetPart(loadKg: 0, reps: 4)]
            let app = try Today.setUp { try $0.save([plank]) }
            #expect(
                try Self.page(app, "plank").best?.sets.map(\.line)
                    == [SetLineView(kind: "reps", seconds: nil, reps: 12, load: nil, parts: [], plus: false)])
        }

        /// Half past midnight in Oslo is still the evening before in London, whatever zone the process is in.
        @Test func theDaysAreTheCallsZone() throws {
            let app = try Today.setUp {
                try $0.save([
                    try Self.session("barbell-bench-press", 9, hour: 0, minute: 30, 100),
                    try Self.session("barbell-bench-press", 16, hour: 0, minute: 30, 110),
                ])
            }
            let oslo = try Self.page(app, "barbell-bench-press")
            #expect(oslo.best?.last == "2026-12-16" && oslo.best?.sets.map(\.day) == ["2026-12-16", "2026-12-09"])
            #expect(oslo.estimate?.scale.last == "2026-12-16" && oslo.estimate?.endsToday == true)
            let london = try Self.page(app, "barbell-bench-press", at: Self.now, "Europe/London")
            #expect(london.best?.last == "2026-12-15" && london.best?.sets.map(\.day) == ["2026-12-15", "2026-12-08"])
            #expect(london.estimate?.scale.last == "2026-12-15" && london.estimate?.endsToday == false)
        }

        // MARK: Where it stands

        @Test func inTheBlockIsSaidAfterTheNumbers() throws {
            let app = try Plan.seeded()
            _ = try Plan.plan(app)
            let block = try Plan.block(app)
            let slots = block.days.flatMap(\.strengthSlots)
            let main = try #require(slots.first { $0.role == .main }).exerciseID
            let page = try Self.page(app, main)
            #expect(page.role == "main" && !page.standingFirst && page.action == "setAside")
            let days = block.days.filter { $0.strengthSlots.contains { $0.exerciseID == main } }.map(\.name)
            #expect(page.standing == StandingView(days: days, aside: false, injuries: []) && !days.isEmpty)
            let mains = Set(slots.filter { $0.role == .main }.map(\.exerciseID))
            let accessory = try #require(slots.first { $0.role == .accessory && !mains.contains($0.exerciseID) }).exerciseID
            #expect(try Self.page(app, accessory).role == "accessory")
            // Nothing to say of one that's nowhere.
            let away = try #require(app.catalog.of(kind: .strength).first { lift in !slots.contains { $0.exerciseID == lift.id } })
            let nowhere = try Self.page(app, away.id)
            #expect(nowhere.role == nil && nowhere.standing == nil && !nowhere.standingFirst)
        }

        @Test func setAsideShowsFirstAndCanBeAllowedBack() throws {
            let app = try Today.setUp()
            let id = "leg-press"
            let days = try Self.page(app, id).standing?.days ?? []
            _ = try Answers.answer(app, "setAside") { $0.exerciseID = id }
            let aside = try Self.page(app, id)
            #expect(aside.standing == StandingView(days: days, aside: true, injuries: []))
            #expect(aside.standingFirst && aside.action == "allowBack")
            _ = try Answers.answer(app, "allowBack") { $0.exerciseID = id }
            let back = try Self.page(app, id)
            #expect(back.standing?.aside != true && !back.standingFirst && back.action == "setAside")
        }

        @Test func anInjurySaysRuledOutThenAllowed() throws {
            let knee = Today.lifeMode(.injury(Injury(parts: [InjuredPart(.knee)], severity: .severe)), 10, nil)
            let app = try Today.setUp { try $0.save([knee]) }
            let id = "barbell-back-squat"
            func say(out: Bool) -> InjurySayView { InjurySayView(periodID: knee.id.uuidString, summary: "Knee, severe", out: out) }
            let ruledOut = try Self.page(app, id)
            #expect(ruledOut.standing?.injuries == [say(out: true)] && ruledOut.standingFirst && ruledOut.action == "setAside")
            _ = try Answers.answer(app, "allow") { ($0.exerciseID, $0.periodID) = (id, ruledOut.standing?.injuries.first?.periodID) }
            let allowed = try Self.page(app, id)
            #expect(allowed.standing?.injuries == [say(out: false)] && allowed.standingFirst)
            _ = try Answers.answer(app, "ruleOut") { ($0.exerciseID, $0.periodID) = (id, knee.id.uuidString) }
            #expect(try Self.page(app, id).standing?.injuries == [say(out: true)])
            #expect(try Self.page(app, "barbell-bench-press").standing?.injuries.isEmpty != false, "it doesn't load the knee")
        }

        /// Each says its own, and allowing it despite one leaves the other's say alone.
        @Test func twoInjuriesEachHaveTheirSay() throws {
            let knee = Today.lifeMode(.injury(Injury(parts: [InjuredPart(.knee)], severity: .severe)), 10, nil)
            let back = Today.lifeMode(.injury(Injury(parts: [InjuredPart(.lowerBack)], severity: .severe)), 12, nil)
            let app = try Today.setUp { try $0.save([knee, back]) }
            let id = "barbell-back-squat"
            func says() throws -> [String: Bool] {
                let injuries = try #require(try Self.page(app, id).standing).injuries
                return Dictionary(uniqueKeysWithValues: injuries.map { ($0.summary, $0.out) })
            }
            #expect(try says() == ["Knee, severe": true, "Lower back, severe": true])
            _ = try Answers.answer(app, "allow") { ($0.exerciseID, $0.periodID) = (id, knee.id.uuidString) }
            #expect(try says() == ["Knee, severe": false, "Lower back, severe": true])
            _ = try Answers.answer(app, "allow") { ($0.exerciseID, $0.periodID) = (id, back.id.uuidString) }
            _ = try Answers.answer(app, "ruleOut") { ($0.exerciseID, $0.periodID) = (id, knee.id.uuidString) }
            #expect(try says() == ["Knee, severe": true, "Lower back, severe": false])
        }
    }
}
