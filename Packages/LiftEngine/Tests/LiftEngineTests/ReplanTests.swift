import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// Rebuilding a block already planned: which block, from when, what's said to no longer fit, and
/// what's saved.
@Suite("Replan")
struct ReplanTests {
    let gym = Gym.preset(.fullGym, unit: .kg)
    /// A Monday.
    let monday = Fixture.start

    private func macro(_ kind: PhaseKind, weeks: Int, from start: Day) -> NutritionPhase {
        NutritionPhase(kind: kind, plannedWeeks: weeks, start: start, source: .macroTrack)
    }

    /// A block as the app plans one: fitted to Stadig Macro's plan where there is one.
    private func plan(
        _ profile: SharedProfile, start: Day, phases: [NutritionPhase], previous: Mesocycle? = nil, keepFocus: BlockFocus? = nil,
        loadingWeeks: Int? = nil
    ) -> Mesocycle {
        let fit = BlockScheduler.fit(start: start, phases: phases, experience: profile.experience)
        var input = Fixture.input(profile)
        input.start = start
        input.phase = fit?.phase ?? phases.first ?? .assumedMaintenance
        input.loadingWeeks =
            loadingWeeks ?? fit?.loadingWeeks ?? BlockScheduler.loadingWeeks(phase: input.phase.effects, experience: profile.experience)
        input.fit = loadingWeeks == nil ? fit : nil
        input.previous = previous
        input.keepFocus = keepFocus
        return ProgramGenerator.generate(input)
    }

    private func analyse(_ mesocycles: [Mesocycle], profile: SharedProfile, sessions: [SessionRecord] = [], today: Day) -> LiftAnalysis {
        Analyst.analyse(
            LiftState(
                profile: profile, settings: LiftSettings(), gym: gym, catalog: Fixture.catalog, sessions: sessions, mesocycles: mesocycles,
                lifeModes: [], recovery: [], bodyweightKg: 80, today: today))
    }

    private func replanTarget(_ a: LiftAnalysis, profile: SharedProfile, sessions: [SessionRecord] = [], phases: [NutritionPhase], today: Day)
        -> ReplanTarget?
    {
        Replan.target(
            current: a.mesocycle, block: a.block, upcoming: a.upcoming, sessions: sessions, schedule: profile.schedule, phases: phases,
            settings: LiftSettings(),
            today: today)
    }

    private func session(_ m: Mesocycle, on day: Day) -> SessionRecord {
        let start = day.date().addingTimeInterval(18 * 3600)
        return SessionRecord(start: start, end: start.addingTimeInterval(3600), title: m.days[0].name, mesocycleID: m.id, dayID: m.days[0].id)
    }

    @Test("Five days a week and four weeks left of the lean bulk: rebuilt from today to end with it, and the block after is the cut")
    func moreDaysAndMacrosPhaseEnding() throws {
        // Planned on Monday as Stadig Lift used to: six weeks of a lean bulk's loading, four days a
        // week, while Stadig Macro's lean bulk had a little over four weeks to run before a six-week cut.
        let wednesday = monday.adding(days: 2)
        let bulk = macro(.leanBulk, weeks: 8, from: wednesday.adding(weeks: -4))
        let cut = macro(.cut, weeks: 6, from: try #require(bulk.end).adding(days: 1))
        let phases = [bulk, cut]
        let four = Fixture.profile(days: 4)
        let old = plan(four, start: monday, phases: phases, loadingWeeks: 6)
        let sessions = [session(old, on: monday), session(old, on: monday.adding(days: 1))]

        // Settings say five days now. On Wednesday, with nothing done yet today:
        let five = Fixture.profile(days: 5)
        let before = analyse([old], profile: five, sessions: sessions, today: wednesday)
        let target = try #require(replanTarget(before, profile: five, sessions: sessions, phases: phases, today: wednesday))
        #expect(target.mesocycle.id == old.id && !target.waiting && target.start == wednesday && !target.inPlace)
        #expect(target.drift == [.days(planned: 4, now: 5), .phaseEnds(phase: .leanBulk, week: 5, weeks: 7)])
        #expect(target.drift.map(\.text).last == "Stadig Macro's lean bulk ends in week 5 of this block's 7, with loading still to go.")

        let rebuilt = plan(five, start: target.start, phases: phases, previous: old, keepFocus: old.focus)
        let saved = Replan.records(replacing: target, with: rebuilt)
        #expect(saved.count == 2)
        let cutShort = try #require(saved.first { $0.id == old.id })
        let new = try #require(saved.first { $0.id != old.id })
        // What's done stays with the old block, which ends the day before.
        #expect(cutShort.block.end == monday.adding(days: 1) && cutShort.block.deloadRange == nil)
        #expect(new.days.count == 5 && new.block.start == wednesday)
        // Stadig Macro's bulk ends on a Tuesday; blocks end on the Sunday nearest, two days before.
        #expect(new.block.end == bulk.end?.nearestSunday && new.block.end.weekday == .sunday)
        #expect(new.rationale.reasons.first == Replan.reason)

        let after = analyse(saved, profile: five, sessions: sessions, today: wednesday)
        #expect(after.mesocycle?.id == new.id && after.upcoming == nil)
        // Monday's and Tuesday's sessions still count for this week; the new block starts at its first day.
        #expect(after.next?.doneThisWeek == 2 && after.next?.dayIndex == 0)
        // In step now: nothing left to say.
        #expect(replanTarget(after, profile: five, sessions: sessions, phases: phases, today: wednesday)?.drift == [])

        // The block after it is the cut, and ends with it.
        let next = plan(five, start: new.block.end.adding(days: 1), phases: phases, previous: new)
        #expect(next.phase.kind == .cut && next.block.end == cut.end?.nearestSunday && next.days.count == 5)
        #expect(Replan.drift(next, block: next.block, schedule: five.schedule, phases: phases, settings: LiftSettings()) == [])
    }

    @Test("A session done today keeps today: the rebuilt block starts tomorrow, and the old one ends tonight")
    func trainedTodayStartsTomorrow() throws {
        let profile = Fixture.profile(days: 5)
        let old = plan(Fixture.profile(days: 4), start: monday, phases: [], loadingWeeks: 5)
        let tuesday = monday.adding(days: 1)
        let sessions = [session(old, on: tuesday)]
        let target = try #require(
            replanTarget(
                analyse([old], profile: profile, sessions: sessions, today: tuesday), profile: profile, sessions: sessions, phases: [], today: tuesday
            ))
        #expect(target.start == tuesday.adding(days: 1))
        let saved = Replan.records(replacing: target, with: plan(profile, start: target.start, phases: [], previous: old, keepFocus: old.focus))
        #expect(saved.first { $0.id == old.id }?.block.end == tuesday)

        let tonight = analyse(saved, profile: profile, sessions: sessions, today: tuesday)
        #expect(tonight.mesocycle?.id == old.id && tonight.upcoming != nil)
        let tomorrow = analyse(saved, profile: profile, sessions: sessions, today: tuesday.adding(days: 1))
        #expect(tomorrow.mesocycle?.id == saved.last?.id && tomorrow.next?.doneThisWeek == 1)
    }

    @Test("A block that started today with nothing done is rebuilt in its place, under its id")
    func startedTodayIsReplacedInPlace() throws {
        let profile = Fixture.profile(days: 5)
        let old = plan(Fixture.profile(days: 3), start: monday, phases: [], loadingWeeks: 5)
        let target = try #require(replanTarget(analyse([old], profile: profile, today: monday), profile: profile, phases: [], today: monday))
        #expect(target.inPlace)
        let saved = Replan.records(replacing: target, with: plan(profile, start: monday, phases: [], previous: old, keepFocus: old.focus))
        #expect(saved.map(\.id) == [old.id] && saved[0].days.count == 5)
    }

    @Test("The block waiting for its start is rebuilt for that start, the one running now left as it is")
    func waitingBlockRebuiltForItsStart() throws {
        let profile = Fixture.profile(days: 4)
        let current = plan(profile, start: monday, phases: [], loadingWeeks: 4)
        let waiting = plan(profile, start: current.block.end.adding(days: 1), phases: [], previous: current)
        let friday = current.block.end.adding(days: -2)
        let cut = macro(.cut, weeks: 4, from: waiting.block.start)
        let five = Fixture.profile(days: 5)
        let target = try #require(
            replanTarget(analyse([current, waiting], profile: five, today: friday), profile: five, phases: [cut], today: friday))
        #expect(target.waiting && target.inPlace && target.mesocycle.id == waiting.id && target.start == waiting.block.start)
        // Planned for maintenance by Stadig Lift; Stadig Macro has a four-week cut there now, which
        // ends with two weeks of the block's loading to go.
        #expect(
            target.drift == [.days(planned: 4, now: 5), .phase(planned: .maintenance, now: .cut), .phaseEnds(phase: .cut, week: 4, weeks: 6)])
        #expect(target.drift[1].text == "Planned for maintenance; Stadig Macro has you on a cut now.")
        let saved = Replan.records(replacing: target, with: plan(five, start: target.start, phases: [cut], previous: current))
        #expect(saved.map(\.id) == [waiting.id] && saved[0].block.end == cut.end && saved[0].phase.kind == .cut)
    }

    @Test("Nothing to replan in an assessment, a deload, or with no block")
    func nothingToReplan() {
        let profile = Fixture.profile()
        let assessment = ProgramGenerator.generate(Fixture.input(profile, kind: .assessment))
        #expect(replanTarget(analyse([assessment], profile: profile, today: monday), profile: profile, phases: [], today: monday) == nil)
        let block = plan(profile, start: monday, phases: [], loadingWeeks: 4)
        let deload = block.block.effectiveDeloadStart.adding(days: 1)
        #expect(replanTarget(analyse([block], profile: profile, today: deload), profile: profile, phases: [], today: deload) == nil)
        // The last day of loading, already trained: tomorrow is the deload.
        let last = block.block.effectiveDeloadStart.adding(days: -1)
        let sessions = [session(block, on: last)]
        #expect(
            replanTarget(
                analyse([block], profile: profile, sessions: sessions, today: last), profile: profile, sessions: sessions, phases: [], today: last)
                == nil)
        #expect(replanTarget(analyse([], profile: profile, today: monday), profile: profile, phases: [], today: monday) == nil)
    }

    @Test("A block fitted to Stadig Macro's plan and the schedule has nothing out of step; a general block does once Stadig Macro sets a phase")
    func driftOnlyWhenSomethingMoved() {
        let profile = Fixture.profile(days: 4)
        let bulk = macro(.leanBulk, weeks: 12, from: monday)
        let fitted = plan(profile, start: monday, phases: [bulk])
        #expect(Replan.drift(fitted, block: fitted.block, schedule: profile.schedule, phases: [bulk], settings: LiftSettings()) == [])
        // Shorter sessions.
        #expect(
            Replan.drift(
                fitted, block: fitted.block, schedule: Fixture.profile(days: 4, minutes: 45).schedule, phases: [bulk], settings: LiftSettings())
                == [.minutes(planned: 60, now: 45)])
        // A general block, planned while Stadig Macro was still learning.
        var general = fitted
        general.block.kind = .neutral
        #expect(
            Replan.drift(general, block: general.block, schedule: profile.schedule, phases: [bulk], settings: LiftSettings()) == [
                .phase(planned: nil, now: .leanBulk)
            ])
        #expect(Replan.drift(general, block: general.block, schedule: profile.schedule, phases: [], settings: LiftSettings()) == [])
    }

    @Test("Every schedule's block is in step with it, and with the next day a week but six to seven, which go round the same six days")
    func everyScheduleIsInStepWithItsOwnBlock() {
        let blocks = (1...7).map { days in plan(Fixture.profile(days: days), start: monday, phases: [], loadingWeeks: 4) }
        for (index, block) in blocks.enumerated() {
            let days = index + 1
            #expect(block.days.count == ProgramGenerator.dayCount(for: Fixture.profile(days: days).schedule))
            #expect(
                Replan.drift(block, block: block.block, schedule: Fixture.profile(days: days).schedule, phases: [], settings: LiftSettings()) == [],
                "\(days) days")
            guard days < 7 else { continue }
            let more = Replan.drift(
                block, block: block.block, schedule: Fixture.profile(days: days + 1).schedule, phases: [], settings: LiftSettings())
            #expect(more == (days == 6 ? [] : [.days(planned: days, now: days + 1)]), "\(days) days")
        }
    }

    @Test("A replanned block keeps the focus of the block it rebuilds rather than taking the next turn")
    func replanKeepsTheFocus() {
        let profile = Fixture.profile()
        var input = Fixture.input(profile)
        input.previous = ProgramGenerator.generate(Fixture.input(profile, kind: .assessment))
        let size = ProgramGenerator.generate(input)
        #expect(size.focus == .hypertrophy)
        // Rebuilt, it carries on with its own exercises and stays a size block.
        input.previous = size
        input.keepFocus = size.focus
        #expect(ProgramGenerator.generate(input).focus == .hypertrophy)
        input.keepFocus = nil
        #expect(ProgramGenerator.generate(input).focus == .strength)
    }
}
