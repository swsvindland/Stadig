import ExerciseLibrary
import Foundation
import SystemCore

/// What Stadig Lift knows at one moment, and the decisions every platform makes from it: building
/// a block, today's gym, and today's session. The iOS app model and the Android bridge both hold
/// one, rebuilt whenever the records or the analysis change.
public struct LiftSnapshot: Sendable {
    public var profile: SharedProfile
    public var settings: LiftSettings
    public var gym: Gym
    public var catalog: ExerciseCatalog
    public var mesocycles: [Mesocycle]
    public var nutrition: NutritionSummary?
    public var analysis: LiftAnalysis?
    /// `LiftState.effectiveBodyweight`: as last measured, else a guess.
    public var bodyweightKg: Double?
    public var today: Day
    /// Whether a session's mobility has its test: off where the session screens can't take one yet (Android).
    public var offersMobilityTests = true

    public init(
        profile: SharedProfile, settings: LiftSettings, gym: Gym, catalog: ExerciseCatalog, mesocycles: [Mesocycle],
        nutrition: NutritionSummary?, analysis: LiftAnalysis?, bodyweightKg: Double?, today: Day
    ) {
        self.profile = profile
        self.settings = settings
        self.gym = gym
        self.catalog = catalog
        self.mesocycles = mesocycles
        self.nutrition = nutrition
        self.analysis = analysis
        self.bodyweightKg = bodyweightKg
        self.today = today
    }

    // MARK: Blocks

    /// Builds a mesocycle from everything known right now. Not saved until accepted. Where Stadig
    /// Macro has a plan, the block follows it: it ends with the phase it runs in and is planned for
    /// that phase (`BlockScheduler.fit`). Only without one does the phase set the length. A replan of
    /// the block running now keeps its turn of size and strength; the block after a deload takes the
    /// next turn, as any next block does.
    public func generate(kind: BlockKind, start: Day, phase: NutritionPhase? = nil, replanning target: ReplanTarget? = nil) -> Mesocycle {
        let fit = kind == .assessment ? nil : BlockScheduler.fit(start: start, phases: nutrition?.plan ?? [], experience: profile.experience)
        let phase = fit?.phase ?? phase ?? analysis?.phase ?? .assumedMaintenance
        let weeks =
            kind == .assessment
            ? (profile.experience.assessmentWeeks)
            : fit?.loadingWeeks ?? BlockScheduler.loadingWeeks(phase: phase.effects, experience: profile.experience)
        var input = generatorInput(profile: profile, gym: gym, kind: kind, start: start, loadingWeeks: weeks, phase: phase)
        input.fit = fit
        if let target, !target.waiting, target.deload == nil { input.keepFocus = target.mesocycle.focus }
        return ProgramGenerator.generate(input)
    }

    /// Everything the generator weighs, from what's known now: a new block and a day refitted to
    /// other minutes see the same fatigue and priorities.
    public func generatorInput(
        profile: SharedProfile, gym: Gym, kind: BlockKind, start: Day, loadingWeeks: Int,
        phase: NutritionPhase
    ) -> GeneratorInput {
        GeneratorInput(
            profile: profile, settings: settings, gym: gym, catalog: catalog, kind: kind, start: start, loadingWeeks: loadingWeeks, phase: phase,
            strength: analysis?.strength, physique: analysis?.physique, agility: analysis?.agility, endurance: analysis?.endurance,
            fatigue: analysis?.fatigue, injuries: analysis?.life.injuries ?? [],
            // The block running now, not one already accepted to follow it.
            previous: analysis?.mesocycle ?? mesocycles.last,
            stalled: Set(analysis?.stalls.filter { $0.reading == .programming }.map(\.exerciseID) ?? []),
            trust: analysis?.trust ?? TrustState(experience: profile.experience))
    }

    // MARK: Sessions

    /// What a set is logged against: the analysis's, nil before there is one. The phone's app model,
    /// the Android bridge and (for now) copies in the sample lifter's days (`SampleLifter.life`) and the
    /// Watch's context build the same. Both copies stay until M4.
    public func environment() -> SessionEnvironment? {
        guard let analysis else { return nil }
        var environment = SessionEnvironment(
            catalog: catalog, gym: gymForToday, trust: analysis.trust, phase: analysis.phase.effects,
            bodyweightKg: bodyweightKg, history: analysis.history,
            enduranceScore: analysis.endurance.score, heartRateGuidedRest: settings.heartRateGuidedRest)
        environment.heat = analysis.heat
        environment.cardio = analysis.cardio
        return environment
    }

    // MARK: Today

    /// The gym as today's life modes leave it (a trip, a home week).
    public var gymForToday: Gym {
        guard let analysis else { return gym }
        let context = PlanningContext(
            catalog: catalog, gym: gym, profile: profile, settings: settings, trust: analysis.trust,
            phase: analysis.phase, life: analysis.life, history: [:], bodyweightKg: nil, enduranceScore: nil,
            sessionIndexInWeek: 0)
        return context.todaysGym
    }

    /// Today's session from the program, fitted to the minutes available if they differ.
    public func plan(minutes: Int? = nil) -> SessionPlan? {
        guard let next = analysis?.next else { return nil }
        return plan(next.day, of: next, minutes: minutes, sessionIndexInWeek: next.doneThisWeek)
    }

    /// The session after today's in the program, planned as things stand: the Watch goes on to it
    /// once it has done today's, when it hasn't heard from here since (the phone left at home).
    public func followingPlan() -> SessionPlan? {
        guard let next = analysis?.next else { return nil }
        return plan(next.followingDay, of: next, minutes: nil, sessionIndexInWeek: next.doneThisWeek + 1)
    }

    /// A stored day as a session of `minutes` planned now would run it, for every screen that shows one
    /// (`PlannedDay.inSessionOrder(minutes:context:)`).
    public func inSessionOrder(_ day: PlannedDay, minutes: Int) -> PlannedDay {
        guard let analysis else { return day.inSessionOrder(minutes: minutes, settings: settings, goals: profile.goals) }
        return day.inSessionOrder(minutes: minutes, context: context(analysis, sessionIndexInWeek: 0))
    }

    private func context(_ analysis: LiftAnalysis, sessionIndexInWeek: Int) -> PlanningContext {
        var context = PlanningContext(
            catalog: catalog, gym: gym, profile: profile, settings: settings, trust: analysis.trust,
            phase: analysis.phase, life: analysis.life, history: analysis.history,
            bodyweightKg: bodyweightKg, enduranceScore: analysis.endurance.score,
            sessionIndexInWeek: sessionIndexInWeek)
        context.adopt(analysis)
        context.mobility?.offersTest = offersMobilityTests
        return context
    }

    private func plan(_ planned: PlannedDay, of next: NextSession, minutes: Int?, sessionIndexInWeek: Int) -> SessionPlan? {
        guard let analysis else { return nil }
        var day = planned
        var minutesAvailable = minutes
        if let cap = analysis.life.maxMinutes { minutesAvailable = min(minutesAvailable ?? cap, cap) }
        if let minutesAvailable, minutesAvailable != next.mesocycle.minutesPerSession {
            var input = generatorInput(
                profile: profile, gym: gymForToday, kind: next.mesocycle.block.kind, start: next.mesocycle.block.start,
                loadingWeeks: next.mesocycle.block.loadingWeeks, phase: analysis.phase)
            input.profile.schedule.minutesPerSession = minutesAvailable
            // The minimum dose does its lifts one after the other, so a longer day cut down to it keeps its
            // two main lifts instead of giving the second's place to a partner for the first.
            if analysis.life.minimumEffectiveDose, !planned.strengthSlots.contains(where: { $0.supersetGroup != nil }) {
                input.settings.pairsSupersets = false
            }
            day = ProgramGenerator.refit(planned, minutes: minutesAvailable, input: input)
        }
        let context = context(analysis, sessionIndexInWeek: sessionIndexInWeek)
        // The day's minutes, as asked or as the program sets them, so mobility is offered against the time set aside.
        return SessionPlanner.plan(
            day, of: next.mesocycle, on: today, context: context, budgetMinutes: minutesAvailable ?? next.mesocycle.minutesPerSession)
    }

    // MARK: A stored day

    /// A stored day as the session will run it, and as everything showing one shows it: lifts, cardio,
    /// then mobility while it's offered, for `minutes`, the block's length or the one it's fitted to:
    /// the mobility is what a session now would have. No lift is paired while supersets are off, as
    /// the session runs them then. Slot ids are kept.
    public func shown(_ day: PlannedDay, minutes: Int) -> PlannedDay {
        inSessionOrder(day, minutes: minutes).showingSupersets(settings.pairsSupersets)
    }

    /// The slot a row of a shown day stands for, by its id, and the stored day it's in. Looked up in the days as they're shown: a lift
    /// keeps its id there, but mobility is worked out for today, so the program's own drill in the same place is another exercise. The
    /// day is the stored one, which is what's fitted to another length and what a swap is saved to. With `dayID` it's looked for in that
    /// day alone: a damaged block can have one id on two.
    public func slot(_ id: UUID, in mesocycle: Mesocycle, day dayID: UUID? = nil) -> (day: PlannedDay, slot: SlotPlan)? {
        let days = mesocycle.days.filter { dayID == nil || $0.id == dayID }
        // A lift is shown as it's stored but for its pair. So its day's mobility, which is picked out of the whole catalog, isn't worked
        // out to find one, and a screen can ask as it draws. Where a drill of the first day with this id has it too, the days say whose it is.
        if let day = days.first(where: { $0.slots.contains { $0.id == id } }),
            let block = day.showingSupersets(settings.pairsSupersets).blocks.first(where: { $0.slots.contains { $0.id == id } }),
            block.kind == .main || block.kind == .accessory, let lift = block.slots.first(where: { $0.id == id })
        {
            return (day, lift)
        }
        for day in days {
            if let slot = shown(day, minutes: mesocycle.minutesPerSession).slots.first(where: { $0.id == id }) { return (day, slot) }
        }
        return nil
    }

    /// The weeks each of a day's lifts ends in a rest-pause or drop set, by slot and then loading
    /// week, as the session planner will style them (`SetStyles.byWeek`). It's the day's few slots
    /// over the block's weeks, with each lift's history a lookup in what the analysis already
    /// gathered rather than a pass over the sessions, so a screen can ask once per day as it draws.
    public func slotStyles(for day: PlannedDay, of mesocycle: Mesocycle) -> [UUID: [Int: SetStyle]] {
        guard let analysis else { return [:] }
        return SetStyles.byWeek(
            day, of: mesocycle, catalog: catalog, experience: profile.experience, settings: settings, history: analysis.history)
    }

    /// "Weeks 3–4: 2 × 12, then a drop set" for each of a day's lifts that's styled in some week, by
    /// slot.
    public func styleLines(for day: PlannedDay, of mesocycle: Mesocycle) -> [UUID: String] {
        let styles = slotStyles(for: day, of: mesocycle)
        var lines: [UUID: String] = [:]
        for slot in day.strengthSlots {
            guard let weeks = styles[slot.id] else { continue }
            lines[slot.id] = ProgramLayout.styleLine(
                ProgramLayout.setsByWeek(slot, block: mesocycle.block, styles: weeks), reps: slot.repRange.label)
        }
        return lines
    }

    /// What Plan's day cards and pages say under a lift, by slot: the weeks it's styled, or "Then 2 fast
    /// sets of 3" for the lift a strength block's day ends fast (a main lift, which is never styled).
    public func setLines(for day: PlannedDay, of mesocycle: Mesocycle) -> [UUID: String] {
        var lines = styleLines(for: day, of: mesocycle)
        for slot in day.strengthSlots where lines[slot.id] == nil { lines[slot.id] = FastSets.line(slot) }
        return lines
    }

    /// The next block as Plan's sheet would build it now, to look at beside this one. Nil while none is offered, as when one
    /// is waiting already, and when the phase has to be asked first.
    public func offeredNextBlock(sessions: [SessionRecord]) -> Mesocycle? {
        guard let analysis, analysis.nextBlockOffered(today: today) else { return nil }
        let decision = Assessment.nextBlock(nutrition: nutrition, selfReported: settings.selfReportedPhase)
        guard !decision.askPhase else { return nil }
        return generate(kind: decision.kind, start: analysis.nextBlockStart(sessions: sessions, today: today), phase: decision.phase)
    }

    /// A day of a block fitted to other minutes, for a look at it before the day comes: the same
    /// fatigue and priorities a new block weighs, in the person's usual gym.
    /// Nothing is saved; Today's "Short on time?" is what refits a session.
    public func refitted(_ day: PlannedDay, of mesocycle: Mesocycle, minutes: Int) -> PlannedDay? {
        guard let analysis else { return nil }
        var input = generatorInput(
            profile: profile, gym: gym, kind: mesocycle.block.kind, start: mesocycle.block.start, loadingWeeks: mesocycle.block.loadingWeeks,
            phase: analysis.phase)
        input.profile.schedule.minutesPerSession = minutes
        return ProgramGenerator.refit(day, minutes: minutes, input: input)
    }

    /// Replacements for a slot's exercise for the rest of the block: the same movement first,
    /// filtered by the gym, any injury and the exercises set aside.
    public func swapCandidates(for exerciseID: String, limit: Int = 20) -> [Exercise] {
        Substitutions.candidates(
            for: catalog.resolve(exerciseID), in: catalog.all, availability: gym.availability,
            injuries: analysis?.life.injuries ?? [], avoid: settings.avoid, limit: limit)
    }
}
