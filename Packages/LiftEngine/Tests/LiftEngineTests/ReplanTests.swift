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

    /// What the app's own test checks through its model, whose days are today's: here for every weekday.
    @Test("Replanned on any weekday, a block ends on the Sunday Stadig Macro's phase does", arguments: 0..<7)
    func replannedOnAnyWeekday(weekday: Int) throws {
        let today = monday.adding(days: 7 + weekday)
        let profile = Fixture.profile(days: 4)
        let current = plan(profile, start: today.adding(days: -7), phases: [], loadingWeeks: 7)
        let end = today.adding(days: BlockScheduler.shortestRemainder - 1).endOfWeek
        let bulk = macro(.leanBulk, weeks: 8, from: end.adding(days: 1).adding(weeks: -8))
        var moved = profile
        moved.schedule.daysPerWeek = 5

        let analysis = analyse([current], profile: moved, today: today)
        let target = try #require(replanTarget(analysis, profile: moved, phases: [bulk], today: today))
        let week = current.block.start.days(until: end) / 7 + 1
        let weeks = try #require(analysis.block?.weeksTotal)
        #expect(target.drift.contains(.phaseEnds(phase: .leanBulk, week: week, weeks: weeks)))

        let rebuilt = plan(moved, start: target.start, phases: [bulk])
        #expect(rebuilt.block.start == today && rebuilt.block.end == end && rebuilt.phase.kind == .leanBulk)
    }

    @Test("A phase ending partway through a block begun on a Friday is said in the block's own weeks: week 5 of 6")
    func aPhaseEndingInABlockFromAFriday() {
        let profile = Fixture.profile(days: 4)
        let sunday = Day(year: 2026, month: 12, day: 6)
        let bulk = macro(.leanBulk, weeks: 8, from: sunday.adding(days: 1).adding(weeks: -8))
        // Week 5 runs from the Friday, December 4, to the 13th; the deload is the week after.
        var block = plan(profile, start: Day(year: 2026, month: 11, day: 6), phases: [], loadingWeeks: 5)
        block.phase = bulk
        let drift = Replan.drift(block, block: block.block, schedule: profile.schedule, phases: [bulk], settings: LiftSettings())
        #expect(drift == [.phaseEnds(phase: .leanBulk, week: 5, weeks: 6)])
        #expect(drift.first?.text == "Stadig Macro's lean bulk ends in week 5 of this block's 6, with loading still to go.")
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

    /// A block from a Wednesday as planned before weeks began on Mondays: its deload Wednesday to Tuesday.
    private func offTheWeeks(_ profile: SharedProfile) -> Mesocycle {
        var m = plan(profile, start: monday, phases: [], loadingWeeks: 4)
        m.block = TrainingBlock(kind: .standard, start: monday.adding(days: 2), loadingWeeks: 4, deloadWeeks: 1)
        return m
    }

    @Test("In a deload, Replan plans the next block from the coming Monday, the deload ending the Sunday before")
    func deloadReplansTheNextBlock() throws {
        let profile = Fixture.profile()
        let old = offTheWeeks(profile)
        let deload = try #require(old.block.deloadRange)
        #expect(deload.start.weekday == .wednesday && deload.end.weekday == .tuesday)
        let sunday = deload.start.adding(days: 4)
        let target = try #require(
            replanTarget(analyse([old], profile: profile, today: sunday), profile: profile, phases: [], today: sunday))
        #expect(target.start == sunday.adding(days: 1) && !target.waiting && !target.inPlace)
        #expect(target.deload?.id == old.id && target.mesocycle.id == old.id)
        #expect(target.drift.isEmpty)

        let next = plan(profile, start: target.start, phases: [], previous: old)
        let saved = Replan.records(replacing: target, with: next)
        #expect(saved.map(\.id) == [old.id, next.id])
        #expect(saved[0].block.end == sunday && saved[0].block.deloadRange?.start == deload.start)
        let onMonday = analyse(saved, profile: profile, today: sunday.adding(days: 1))
        #expect(onMonday.mesocycle?.id == next.id && onMonday.next?.dayIndex == 0)
    }

    @Test("A deload is never lengthened: on its last day the next block starts today, or tomorrow after a session today")
    func deloadNeverLengthened() throws {
        let profile = Fixture.profile()
        let old = offTheWeeks(profile)
        let tuesday = try #require(old.block.deloadRange).end
        let target = try #require(
            replanTarget(analyse([old], profile: profile, today: tuesday), profile: profile, phases: [], today: tuesday))
        #expect(target.start == tuesday)
        #expect(
            Replan.records(replacing: target, with: plan(profile, start: tuesday, phases: [], previous: old))[0].block.end == tuesday.adding(days: -1)
        )

        let sessions = [session(old, on: tuesday)]
        let trained = try #require(
            replanTarget(
                analyse([old], profile: profile, sessions: sessions, today: tuesday), profile: profile, sessions: sessions, phases: [],
                today: tuesday))
        #expect(trained.start == tuesday.adding(days: 1))
        // It follows the deload as planned: nothing of the old block changes.
        let next = plan(profile, start: trained.start, phases: [], previous: old)
        #expect(Replan.records(replacing: trained, with: next).map(\.id) == [next.id])
    }

    @Test("Where the next block starts: after the block running now, the coming Monday in its deload, or today")
    func nextStart() {
        let block = TrainingBlock(kind: .standard, start: monday, loadingWeeks: 4, deloadWeeks: 1)
        let loading = monday.adding(days: 10)
        #expect(Replan.nextStart(after: block, today: loading, trainedToday: false) == block.end.adding(days: 1))
        let thursday = block.effectiveDeloadStart.adding(days: 3)
        #expect(Replan.nextStart(after: block, today: thursday, trainedToday: false) == block.end.adding(days: 1))
        // A Monday in the deload is the coming Monday: the next starts today, or next week after a session.
        let first = block.effectiveDeloadStart
        #expect(Replan.nextStart(after: block, today: first, trainedToday: false) == first)
        #expect(Replan.nextStart(after: block, today: first, trainedToday: true) == block.end.adding(days: 1))
        let after = block.end.adding(days: 3)
        #expect(Replan.nextStart(after: block, today: after, trainedToday: false) == after)
        #expect(Replan.nextStart(after: nil, today: loading, trainedToday: false) == loading)
        let assessment = TrainingBlock(kind: .assessment, start: monday, loadingWeeks: 2, deloadWeeks: 0)
        #expect(Replan.nextStart(after: assessment, today: loading, trainedToday: false) == loading)
    }

    @Test("Planning the next block in a deload off the weeks starts it on the Monday and ends the deload the Sunday before")
    func nextBlockAfterADeloadOffTheWeeks() throws {
        let profile = Fixture.profile()
        let current = offTheWeeks(profile)
        let sunday = current.block.end.adding(days: -2)
        let analysis = analyse([current], profile: profile, today: sunday)
        let start = Replan.nextStart(current: analysis.mesocycle, block: analysis.block, sessions: [], today: sunday)
        #expect(start == sunday.adding(days: 1))
        #expect(analysis.nextBlockStart(sessions: [], today: sunday) == start)
        let next = plan(profile, start: start, phases: [], previous: current)
        let saved = Replan.records(next: next, current: current)
        #expect(saved.map(\.id) == [current.id, next.id] && saved[0].block.end == sunday)
        // After a session today it's the same Monday; on a block that ends on the Sunday, nothing of it changes.
        #expect(Replan.nextStart(current: current, block: current.block, sessions: [session(current, on: sunday)], today: sunday) == start)
        let onTheWeeks = plan(profile, start: monday, phases: [], loadingWeeks: 4)
        let after = plan(profile, start: onTheWeeks.block.end.adding(days: 1), phases: [], previous: onTheWeeks)
        #expect(Replan.records(next: after, current: onTheWeeks).map(\.id) == [after.id])
        #expect(Replan.records(next: after, current: nil).map(\.id) == [after.id])
        #expect(ReplanTarget(mesocycle: current, start: start, waiting: false, drift: [], deload: current).plansNext)
    }

    @Test("A next block waiting for the day after a deload off the weeks is rebuilt from the coming Monday, the deload ending the Sunday before")
    func waitingBlockAfterADeloadStartsMonday() throws {
        let profile = Fixture.profile()
        let current = offTheWeeks(profile)
        let waiting = plan(profile, start: current.block.end.adding(days: 1), phases: [], previous: current)
        let sunday = current.block.end.adding(days: -2)
        let target = try #require(
            replanTarget(analyse([current, waiting], profile: profile, today: sunday), profile: profile, phases: [], today: sunday))
        #expect(target.waiting && target.inPlace && target.mesocycle.id == waiting.id && target.deload?.id == current.id)
        #expect(target.start == sunday.adding(days: 1))
        let saved = Replan.records(replacing: target, with: plan(profile, start: target.start, phases: [], previous: current))
        #expect(saved.map(\.id) == [current.id, waiting.id])
        #expect(saved[0].block.end == sunday && saved[1].block.start == sunday.adding(days: 1))
    }

    @Test("What a replan does is said once: after a deload, for a block waiting, in place, or cutting this one short")
    func theEffectIsSaidOnce() {
        let block = plan(Fixture.profile(), start: monday, phases: [], loadingWeeks: 4)
        let wednesday = monday.adding(days: 2)
        func effect(from start: Day, waiting: Bool = false, deload: Mesocycle? = nil) -> ReplanTarget.Effect {
            ReplanTarget(mesocycle: block, start: start, waiting: waiting, drift: [], deload: deload).effect
        }
        #expect(effect(from: wednesday) == .cutShort)
        #expect(effect(from: monday) == .inPlace, "it started today")
        // A block waiting is rebuilt in place too, and the deload before one ends early.
        #expect(effect(from: monday, waiting: true) == .waiting)
        #expect(effect(from: monday, waiting: true, deload: block) == .afterDeload)
        #expect(effect(from: wednesday, deload: block) == .afterDeload)
    }

    @Test("What a replan is offered as: the waiting block rebuilt, the next one started, or this one rebuilt")
    func theOfferIsSaidOnce() {
        let block = plan(Fixture.profile(), start: monday, phases: [], loadingWeeks: 4)
        func offer(waiting: Bool = false, deload: Mesocycle? = nil) -> ReplanTarget.Offer {
            ReplanTarget(mesocycle: block, start: monday, waiting: waiting, drift: [], deload: deload).offer
        }
        #expect(offer() == .thisBlock)
        #expect(offer(waiting: true) == .waiting)
        #expect(offer(deload: block) == .startNext)
        #expect(offer(waiting: true, deload: block) == .waiting, "it's planned already, whichever day it comes forward to")
    }

    @Test("Out of step only when something moved, and from today only when it starts today")
    func outOfStepAndFromToday() {
        let block = plan(Fixture.profile(), start: monday, phases: [], loadingWeeks: 4)
        let wednesday = monday.adding(days: 2)
        var target = ReplanTarget(mesocycle: block, start: wednesday, waiting: false, drift: [])
        #expect(!target.outOfStep, "still there for what Stadig Lift can't tell")
        target.drift = [.days(planned: 4, now: 5)]
        #expect(target.outOfStep)
        #expect(target.startsToday(wednesday))
        #expect(!target.startsToday(monday.adding(days: 1)), "tomorrow, after today's session")
    }

    @Test("Stamped, the records are as they were but for the time they're saved")
    func stampedKeepsTheRecordsAndSetsTheirTime() {
        let profile = Fixture.profile()
        let old = plan(profile, start: monday, phases: [], loadingWeeks: 4)
        let new = plan(profile, start: old.block.end.adding(days: 1), phases: [], previous: old)
        let now = monday.date().addingTimeInterval(9 * 3600)
        var expected = [old, new]
        expected[0].updatedAt = now
        expected[1].updatedAt = now
        #expect(Replan.stamped([old, new], now: now) == expected)
        #expect(Replan.stamped([], now: now).isEmpty)
    }

    @Test("Nothing to replan in an assessment, or with no block")
    func nothingToReplan() {
        let profile = Fixture.profile()
        let assessment = ProgramGenerator.generate(Fixture.input(profile, kind: .assessment))
        #expect(replanTarget(analyse([assessment], profile: profile, today: monday), profile: profile, phases: [], today: monday) == nil)
        let block = plan(profile, start: monday, phases: [], loadingWeeks: 4)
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

    @Test("Nothing is offered to rebuild while a session is under way: it's saved to the block it started in")
    func noReplanWhileASessionRuns() {
        let found = ReplanTarget(
            mesocycle: plan(Fixture.profile(), start: monday, phases: []), start: monday, waiting: false, drift: [.supersets(minutes: 30)])
        #expect(Replan.offered(found, sessionRunning: true) == nil)
        #expect(Replan.offered(found, sessionRunning: false) == found)
        #expect(Replan.offered(nil, sessionRunning: false) == nil)
    }
}
