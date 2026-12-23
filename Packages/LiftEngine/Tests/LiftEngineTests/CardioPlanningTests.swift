import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What a planned session asks of its cardio: a target from what was done before, easy when the week is, and a
/// log that keeps what was asked with what was done.
@Suite("Cardio planning")
struct CardioPlanningTests {
    static let stairs = "stairmaster-zone-2"
    static let intervals = "stairmaster-intervals"
    static let start = Fixture.start.date().addingTimeInterval(17 * 3600)

    let profile = Fixture.profile()

    /// An hour's block whose days all have twenty minutes of `exerciseID`, whatever the generator gave them.
    func block(_ exerciseID: String = stairs, minutes: Int = 60, slices: [Int] = [20]) -> Mesocycle {
        var m = ProgramGenerator.generate(Fixture.input(Fixture.profile(minutes: minutes)))
        let spec = Fixture.catalog.resolve(exerciseID).conditioning!
        for d in m.days.indices {
            for b in m.days[d].blocks.indices where m.days[d].blocks[b].kind == .conditioning {
                let slice = slices[d % slices.count]
                m.days[d].blocks[b].minutes = slice
                m.days[d].blocks[b].slots[0].exerciseID = exerciseID
                m.days[d].blocks[b].slots[0].seconds = slice * 60
                m.days[d].blocks[b].slots[0].conditioning = ConditioningPlan(
                    minutes: slice, zones: spec.zones, style: spec.style, workSeconds: spec.workSeconds, restSeconds: spec.restSeconds)
            }
        }
        return m
    }

    func context(
        cardio: [ConditioningLog] = [], profile: SharedProfile? = nil, gym: Gym? = nil, avoid: Set<String> = [], life: LifeModeEffects = .init()
    ) -> PlanningContext {
        let profile = profile ?? self.profile
        var settings = LiftSettings()
        settings.avoid = avoid
        var context = PlanningContext(
            catalog: Fixture.catalog, gym: gym ?? Gym.preset(profile.equipment, unit: .kg), profile: profile, settings: settings,
            trust: TrustState(experience: profile.experience), phase: .assumedMaintenance, life: life, history: [:], bodyweightKg: 80,
            enduranceScore: 50, sessionIndexInWeek: 0)
        context.cardio = Dictionary(grouping: cardio, by: \.exerciseID)
        return context
    }

    /// A StairMaster piece: the level and the floors.
    func log(_ level: Double, _ floors: Double, _ rating: SetRating? = .orange, minutes: Int, asked: CardioNumbers? = nil) -> ConditioningLog {
        log(Self.stairs, level, floors, rating, minutes: minutes, asked: asked)
    }

    func log(
        _ id: String, _ intensity: Double, _ amount: Double, _ rating: SetRating? = .orange, minutes: Int, asked: CardioNumbers? = nil
    ) -> ConditioningLog {
        ConditioningLog(
            exerciseID: id, minutes: minutes, zone: 2, numbers: CardioNumbers(intensity: intensity, amount: amount), rating: rating,
            seconds: minutes * 60, asked: asked, counts: true)
    }

    func plan(_ m: Mesocycle, day: Int = 0, on date: Day = Fixture.start, _ context: PlanningContext) -> SessionPlan {
        SessionPlanner.plan(m.days[day], of: m, on: date, context: context)
    }

    func cardio(_ plan: SessionPlan) throws -> PlannedItem { try #require(plan.items.first { $0.role == .conditioning }) }

    func deload(_ m: Mesocycle) -> Day { m.block.effectiveDeloadStart }

    // MARK: The target

    @Test func aBlockAlreadyRunningAsksForABaseline() throws {
        // Marked done on the version before, which asked for no numbers.
        let before = ConditioningLog(exerciseID: Self.stairs, minutes: 20, zoneMinutes: [2: 18], zone: 2)
        let piece = try cardio(plan(block(), context(cardio: [before]))).conditioning
        #expect(piece?.target?.kind == .baseline)
        #expect(piece?.summary == "20 minutes at a level you can hold")
    }

    @Test func theNextSessionAsksForMore() throws {
        let m = block()
        func snapshot(after sessions: [SessionRecord], on day: Day) -> LiftSnapshot {
            let gym = Gym.preset(profile.equipment, unit: .kg)
            let state = LiftState(
                profile: profile, settings: LiftSettings(), gym: gym, catalog: Fixture.catalog, sessions: sessions, mesocycles: [m],
                bodyweightKg: 80, today: day)
            return LiftSnapshot(
                profile: profile, settings: LiftSettings(), gym: gym, catalog: Fixture.catalog, mesocycles: [m], nutrition: nil,
                analysis: Analyst.analyse(state), bodyweightKg: 80, today: day)
        }
        let first = snapshot(after: [], on: Fixture.start)
        var live = try LiveSession(plan: #require(first.plan()), device: "Test", now: Self.start)
        let index = try #require(live.items.firstIndex { $0.plan.role == .conditioning })
        #expect(live.items[index].plan.conditioning?.target?.kind == .baseline)
        live.logConditioning(
            item: index, minutes: 20, averageHeartRate: 131, zoneMinutes: [2: 20],
            result: CardioResult(numbers: CardioNumbers(intensity: 8, amount: 94), rating: .orange, seconds: 1200), now: Self.start)
        let record = live.record(feedback: nil, now: Self.start.addingTimeInterval(3600), timeZone: .current)

        let next = snapshot(after: [record], on: Fixture.start.adding(days: 1))
        #expect(next.analysis?.cardio[Self.stairs] == record.conditioning)
        #expect(next.environment()?.cardio == next.analysis?.cardio)
        let today = try #require(next.plan())
        let target = try #require(cardio(today).conditioning?.target)
        #expect(target.kind == .progress && target.counts)
        let numbers = try #require(target.numbers)
        // Another ten floors would take over twenty minutes, so it's the next level.
        #expect(numbers.intensity == 9 && numbers.amount < 94, "\(numbers)")
    }

    @Test func theLogsComeOldestFirstWhateverOrderTheSessionsAreIn() {
        let sessions = [3, 1, 2].map { day in
            SessionRecord(
                start: Self.start.addingTimeInterval(Double(day) * 86_400), end: Self.start.addingTimeInterval(Double(day) * 86_400 + 3600),
                title: "", conditioning: [log(8, Double(day) * 10, minutes: 10), log("bike-zone-2", 8, 5000, minutes: 15)])
        }
        let state = LiftState(
            profile: profile, settings: LiftSettings(), gym: Gym.preset(.fullGym, unit: .kg), catalog: Fixture.catalog, sessions: sessions,
            mesocycles: [block()], bodyweightKg: 80, today: Fixture.start.adding(days: 4))
        let cardio = Analyst.analyse(state).cardio
        #expect(cardio[Self.stairs]?.compactMap(\.numbers?.amount) == [10, 20, 30])
        #expect(cardio["bike-zone-2"]?.count == 3 && cardio.count == 2)
    }

    @Test func theTargetIsInThePersonsDistance() throws {
        let m = block("bike-zone-2")
        let logs = [log("bike-zone-2", 8, 5000, minutes: 15)]
        #expect(try cardio(plan(m, context(cardio: logs))).conditioning?.target?.distance == .km)
        var miles = profile
        miles.units = UnitPreference(weight: .kg, length: .inch)
        #expect(try cardio(plan(m, context(cardio: logs, profile: miles))).conditioning?.target?.distance == .mile)
    }

    // MARK: An easy week

    @Test func aDeloadsIntervalsBecomeTheMachinesSteadyPiece() throws {
        let m = block(Self.intervals)
        let slot = try #require(m.days[0].blocks.first { $0.kind == .conditioning }?.slots.first)
        let loading = try cardio(plan(m, context()))
        #expect(loading.exerciseID == Self.intervals && loading.conditioning?.style == .intervals)

        for (logs, kind) in [([], CardioTarget.Kind.baseline), ([log(8, 120, minutes: 15)], .easy)] {
            let item = try cardio(plan(m, on: deload(m), context(cardio: logs)))
            #expect(item.exerciseID == Self.stairs && item.slotID == slot.id)
            #expect(item.conditioning?.target?.kind == kind)
            #expect(item.conditioning?.style == .steady && item.conditioning?.workSeconds == nil && item.conditioning?.restSeconds == nil)
            #expect(item.conditioning?.minutes == 10)
        }
    }

    @Test func intervalsWithNoSteadyPieceToTakeTheirPlaceAreDoneSteady() throws {
        let m = block(Self.intervals)
        // Set aside by hand, or by an injury that leaves the intervals in.
        var hurt = LifeModeEffects()
        hurt.injuries = [Injury(parts: [InjuredPart(.knee)], severity: .severe, allowed: [Self.intervals])]
        for context in [context(avoid: [Self.stairs]), context(life: hurt)] {
            let item = try cardio(plan(m, on: deload(m), context))
            #expect(item.exerciseID == Self.intervals)
            #expect(item.conditioning == ConditioningPlan(minutes: 10, zones: 2...2, style: .steady))
        }
    }

    @Test func theFirstWeekBackIsEasy() throws {
        var life = LifeModeEffects()
        life.reentry = true
        let m = block()
        let logs = [log(8, 120, minutes: 15)]
        let back = try #require(cardio(plan(m, context(cardio: logs, life: life))).conditioning)
        #expect(back.target?.kind == .easy && back.target?.counts == false)
        let usual = try #require(cardio(plan(m, context(cardio: logs))).conditioning)
        #expect(usual.target?.kind == .progress && usual.minutes > back.minutes)
    }

    // MARK: A stand-in

    @Test func aStandInUsesItsOwnPlan() throws {
        let m = block()
        // The machine's own intervals are the nearest swap there is, and nobody who avoids the steady piece asked for those.
        let nearest = Substitutions.candidates(for: Fixture.catalog.resolve(Self.stairs), in: Fixture.catalog.all, availability: nil)
        #expect(nearest.first?.id == Self.intervals)

        let logs = [log(12, 200, minutes: 18), log("rower-zone-2", 150, 3000, minutes: 15)]
        let item = try cardio(plan(m, context(cardio: logs, avoid: [Self.stairs])))
        #expect(item.exerciseID == "rower-zone-2")
        let piece = try #require(item.conditioning)
        #expect(piece.style == .steady && piece.target?.spec == Fixture.catalog.resolve("rower-zone-2").conditioning?.progression)
        #expect(piece.target?.numbers == CardioNumbers(intensity: 150, amount: 3250))
    }

    @Test func intervalsStandInForASteadyPieceOnlyWhenNothingSteadyIsLeft() throws {
        let m = block()
        let steady = Fixture.catalog.all.filter { $0.conditioning?.style == .steady }.map(\.id)
        let item = try cardio(plan(m, context(avoid: Set(steady))))
        #expect(item.exerciseID == Self.intervals)
        #expect(item.conditioning?.style == .intervals && item.conditioning?.workSeconds == 60)
        #expect(item.conditioning?.target?.spec.amount.unit == .rounds)
    }

    // MARK: The session's time

    /// A held or an easy piece takes less than its slice, and the session says so: its length and how far along it is
    /// both go by the piece's own minutes.
    @Test func theSessionsLengthIsThePiecesOwnMinutes() throws {
        // The other days' twenty minutes keep the window's top there.
        let m = block(slices: [14, 20])
        func lifts(_ plan: SessionPlan) -> Int {
            SessionPlan.minutes(of: plan.items.filter { !$0.block.isOptionalExtra && $0.role != .conditioning })
        }
        var life = LifeModeEffects()
        life.reentry = true
        let asked = CardioNumbers(intensity: 8, amount: 80)
        for (context, kind, minutes) in [
            (context(), CardioTarget.Kind.baseline, 14), (context(cardio: [log(8, 80, .red, minutes: 10, asked: asked)]), .progress, 10),
            (context(cardio: [log(8, 120, minutes: 15)]), .held, 14), (context(cardio: [log(8, 120, minutes: 15)], life: life), .easy, 10),
        ] {
            let plan = plan(m, context)
            let item = try cardio(plan)
            #expect(item.conditioning?.target?.kind == kind && item.conditioning?.minutes == minutes, "\(item.conditioning?.summary ?? "")")
            #expect(item.seconds == minutes * 60 && item.sets.map(\.seconds) == [minutes * 60])
            #expect(abs(plan.estimatedMinutes - lifts(plan) - minutes) <= 1, "\(plan.estimatedMinutes), \(lifts(plan)) of lifts")
        }
    }

    /// A 45-minute session loses sets to fit its minutes, and never for a target: the target fits the slice the day gave cardio.
    @Test(arguments: TrainingExperience.allCases)
    func aTargetNeverCostsTheLiftsASet(experience: TrainingExperience) throws {
        let short = Fixture.profile(days: 3, minutes: 45, experience: experience)
        let m = ProgramGenerator.generate(Fixture.input(short))
        func sets(_ plan: SessionPlan) -> Int { plan.items.filter(\.isStrength).map(\.sets.count).reduce(0, +) }
        var back = LifeModeEffects()
        back.reentry = true
        for day in m.days.indices {
            let slice = Fixture.conditioning(m.days[day])
            guard slice > 0 else { continue }
            for (date, life) in [(Fixture.start, LifeModeEffects()), (Fixture.start, back), (deload(m), .init())] {
                // Nothing to go on, so the piece takes its slice.
                let without = plan(m, day: day, on: date, context(profile: short, life: life))
                // Slow climbers too: a step of ten floors is five minutes of theirs.
                for floors in stride(from: 20.0, through: 120, by: 10) {
                    let with = plan(m, day: day, on: date, context(cardio: [log(8, floors, minutes: 10)], profile: short, life: life))
                    #expect(sets(with) >= sets(without), "\(m.days[day].name), \(floors) floors in 10 minutes")
                    let piece = try cardio(with).conditioning
                    #expect(piece.map { $0.minutes <= slice } == true, "\(piece?.summary ?? "")")
                }
            }
        }
    }

    /// The note says the lifting is what the week's recovery allows, so it mustn't come and go with a target on its way up.
    @Test func theShortSessionNoteGoesByCardiosSlice() throws {
        let m = block()
        let asked = CardioNumbers(intensity: 8, amount: 60)
        var kept = 0
        for day in m.days.indices {
            func note(_ plan: SessionPlan) -> String? { plan.notes.first { $0.contains("minutes today") } }
            let baseline = plan(m, day: day, context())
            let climbing = plan(m, day: day, context(cardio: [log(8, 120, .red, minutes: 20, asked: asked)]))
            #expect(try cardio(baseline).conditioning?.minutes == 20 && cardio(climbing).conditioning?.minutes == 10)
            #expect((note(baseline) == nil) == (note(climbing) == nil), "\(m.days[day].name)")
            if note(climbing) == nil, climbing.estimatedMinutes + climbing.mobilityMinutes <= 50 { kept += 1 }
        }
        #expect(kept > 0, "no day came up ten minutes short because of its target")
    }

    // MARK: Logging

    @Test func whatWasAskedIsKeptWithWhatWasDone() throws {
        func logged(_ plan: SessionPlan, _ result: CardioResult?) throws -> ConditioningLog {
            var live = LiveSession(plan: plan, device: "Test", now: Self.start)
            let index = try #require(live.items.firstIndex { $0.plan.role == .conditioning })
            live.logConditioning(item: index, minutes: 15, averageHeartRate: nil, zoneMinutes: [:], result: result, now: Self.start)
            let log = try #require(live.record(feedback: nil, now: Self.start, timeZone: .current).conditioning.first)
            // It's all there after the app is quit halfway through the session.
            let kept = try JSONDecoder().decode(LiveSession.self, from: JSONEncoder().encode(live))
            #expect(kept.items[index].conditioning == log)
            return log
        }
        let m = block(slices: [20, 11])
        let before = context(cardio: [log(8, 120, minutes: 15)])
        let done = CardioResult(numbers: CardioNumbers(intensity: 8, amount: 110), setting: 4, rating: .red, seconds: 871)

        let progress = try logged(plan(m, before), done)
        #expect(progress.asked == CardioNumbers(intensity: 8, amount: 130) && progress.counts == true)
        #expect(progress.numbers == done.numbers && progress.setting == 4 && progress.rating == .red && progress.seconds == 871)
        #expect(progress.minutes == 15 && progress.zone == 2)

        // 130 floors don't fit eleven minutes, so that day holds the level for the time it has.
        let held = try logged(plan(m, day: 1, before), done)
        #expect(held.counts == false && held.asked == nil)

        let baseline = try logged(plan(m, context()), done)
        #expect(baseline.counts == true && baseline.asked == nil)

        let unsaid = try logged(plan(m, before), nil)
        #expect(unsaid.numbers == nil && unsaid.rating == nil && unsaid.seconds == nil)
    }

    @Test func theWatchGetsEachPiecesLogs() throws {
        var context = PhoneContext(
            plan: nil, upNext: nil, gym: Gym.preset(.fullGym, unit: .kg), trust: TrustState(experience: .intermediate),
            phase: NutritionPhase.assumedMaintenance.effects, bodyweightKg: 80, history: [:], enduranceScore: nil, heartRateGuidedRest: true,
            zones: HeartRateZones.estimated(age: 35, resting: 60), units: .regional)
        // A phone that doesn't send them.
        let older = try JSONDecoder().decode(PhoneContext.self, from: JSONEncoder().encode(context))
        #expect(older.cardio == nil && older.environment(catalog: Fixture.catalog).cardio.isEmpty)

        let climbs = (1...30).map { log(8, Double($0) * 10, minutes: 15) }
        context.cardio = PhoneContext.recentCardio([Self.stairs: climbs, "bike-zone-2": [log("bike-zone-2", 8, 5000, minutes: 15)]])
        let there = try JSONDecoder().decode(PhoneContext.self, from: JSONEncoder().encode(context)).environment(catalog: Fixture.catalog)
        // The last 24, oldest first: the way down a level looks back for what was finished there.
        #expect(there.cardio[Self.stairs]?.compactMap(\.numbers?.amount) == (7...30).map { Double($0) * 10 })
        #expect(there.cardio["bike-zone-2"]?.count == 1)
    }

    // MARK: Words

    @Test func nothingShowsTheZoneAsTheAim() throws {
        let logs = [log(8, 120, minutes: 15), log("bike-zone-2", 8, 5000, minutes: 15)]
        let stalled = block(Self.intervals)
        let standard = ProgramGenerator.generate(Fixture.input(Fixture.profile(goals: [.fitter])))
        let assessment = ProgramGenerator.generate(Fixture.input(profile, kind: .assessment))
        var said: [String] = []
        for m in [standard, stalled, assessment] {
            said += m.rationale.reasons + m.days.flatMap(\.overflow).map(\.title)
            for date in [Fixture.start, deload(m)] {
                for day in m.days.indices {
                    for context in [context(), context(cardio: logs), context(cardio: logs, avoid: [Self.stairs, Self.intervals])] {
                        let plan = plan(m, day: day, on: date, context)
                        said += plan.notes + plan.quests.flatMap { [$0.title, $0.detail] }
                        said += plan.items.flatMap { [$0.reason, $0.note, $0.conditioning?.summary].compactMap(\.self) }
                    }
                }
            }
        }
        var settings = LiftSettings()
        settings.includeConditioning = false
        let state = LiftState(
            profile: profile, settings: settings, gym: Gym.preset(.fullGym, unit: .kg), catalog: Fixture.catalog, mesocycles: [standard],
            bodyweightKg: 80, today: Fixture.start)
        let engine = try #require(Analyst.analyse(state).actions.first { $0.kind == .conditioning })
        #expect(engine.action == "Add 20 minutes of easy cardio on a free evening this week.")
        said += [engine.title, engine.detail]
        #expect(said.contains("20 minutes at a level you can hold") && said.contains { $0.hasSuffix("easy cardio stay.") })
        for line in said { #expect(!line.localizedCaseInsensitiveContains("zone"), "\(line)") }
    }

    /// A block built before this version keeps its quest until it ends.
    @Test func aQuestStoredWithTheZoneReadsWithoutIt() throws {
        func read(_ title: String) throws -> OverflowItem {
            let json = #"{"kind":"conditioning","title":"\#(title)","minutes":20,"stat":"endurance"}"#
            return try JSONDecoder().decode(OverflowItem.self, from: Data(json.utf8))
        }
        let stored = try read("20 min Zone 2")
        #expect(stored == OverflowItem(kind: .conditioning, title: "20 min easy cardio", minutes: 20, stat: .endurance))
        #expect(try JSONDecoder().decode(OverflowItem.self, from: JSONEncoder().encode(stored)) == stored)
        #expect(try read("15 min intervals").title == "15 min intervals")
    }
}
