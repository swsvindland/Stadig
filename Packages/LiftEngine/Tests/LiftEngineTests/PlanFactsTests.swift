import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What Plan shows and offers, before any words, and what its taps change in a record.
@Suite("Plan's facts")
struct PlanFactsTests {
    static let oslo = TimeZone(identifier: "Europe/Oslo") ?? .gmt
    /// A Wednesday.
    static let today = Day(year: 2026, month: 12, day: 16)
    let today = Self.today

    /// Loading weeks, then a week's deload.
    private func block(from start: Day, kind: BlockKind = .standard, loadingWeeks: Int = 4) -> TrainingBlock {
        TrainingBlock(kind: kind, start: start, loadingWeeks: loadingWeeks)
    }

    /// The five-week block today is in the second week of.
    private var current: TrainingBlock { block(from: Day(year: 2026, month: 12, day: 7)) }

    private func planned(_ block: TrainingBlock, priorities: [TrainingPriority] = [], days: [PlannedDay] = []) -> Mesocycle {
        Mesocycle(
            block: block, split: .fullBody, days: days, priorities: priorities, rationale: Rationale(headline: "Three days a week"),
            minutesPerSession: 60, phase: .assumedMaintenance)
    }

    private func analyse(_ mesocycles: [Mesocycle]) -> LiftAnalysis {
        let profile = Fixture.profile()
        return Analyst.analyse(
            LiftState(
                profile: profile, settings: LiftSettings(), gym: Gym.preset(profile.equipment, unit: .kg), catalog: Fixture.catalog,
                mesocycles: mesocycles, bodyweightKg: 80, today: today, now: today.at(hour: 12, minute: 0, timeZone: Self.oslo)))
    }

    private func generated(from start: Day, kind: BlockKind = .standard, loadingWeeks: Int = 4, minutes: Int = 60) -> Mesocycle {
        var input = Fixture.input(Fixture.profile(minutes: minutes), kind: kind)
        input.start = start
        input.loadingWeeks = loadingWeeks
        return ProgramGenerator.generate(input)
    }

    // MARK: The block's card

    @Test func theWeekStaysWithinTheBlock() {
        #expect(PlanFacts.week(of: current, today: today) == 2)
        #expect(PlanFacts.week(of: block(from: Day(year: 2026, month: 12, day: 21)), today: today) == 1, "still to start")
        #expect(PlanFacts.week(of: block(from: Day(year: 2026, month: 10, day: 5)), today: today) == 5, "over")
    }

    @Test func onlyAStandardBlockNamesItsPhase() {
        let cut = NutritionPhase(kind: .cut, plannedWeeks: 8, source: .macroTrack)
        #expect(PlanFacts.focus(of: current, phase: cut) == .cut)
        for kind in [BlockKind.assessment, .neutral, .minimumEffective] {
            #expect(PlanFacts.focus(of: block(from: current.start, kind: kind), phase: cut) == nil, "\(kind)")
        }
    }

    // MARK: The weeks

    private func bars(_ block: TrainingBlock, vacations: [DayRange] = []) -> [PlanFacts.WeekBar] {
        PlanFacts.weekBars(block, today: today, vacations: vacations)
    }

    @Test func barsRiseThroughTheLoadingWeeks() {
        let bars = bars(current)
        #expect(bars.map(\.number) == [1, 2, 3, 4, 5])
        #expect(bars.map(\.deload) == [false, false, false, false, true])
        for (bar, height) in zip(bars, [0.6625, 0.775, 0.8875, 1.0, 0.46]) { #expect(abs(bar.height - height) < 0.0001, "week \(bar.number)") }
    }

    /// A vacation pushes the deload back, and the last loading week goes on until it: one bar, for all fourteen days.
    @Test func aDeloadPushedBackLengthensTheLastWeek() {
        var pushed = current
        pushed.deloadStart = pushed.plannedDeloadStart.adding(weeks: 1)
        #expect(bars(pushed).map(\.number) == [1, 2, 3, 4, 5])
        #expect(bars(pushed).map(\.deload) == [false, false, false, false, true])
        // Its fourteenth day, then the deload's first.
        let deload = Day(year: 2027, month: 1, day: 11)
        for (day, now) in [(deload.adding(days: -1), 4), (deload, 5)] {
            #expect(PlanFacts.weekBars(pushed, today: day, vacations: []).filter(\.current).map(\.number) == [now], "\(day)")
            #expect(PlanFacts.week(of: pushed, today: day) == now, "\(day)")
        }
    }

    /// Five weeks of loading from a Friday, the fifth running on to Sunday, December 13, then the deload.
    private var fromAFriday: TrainingBlock {
        BlockScheduler.aligned(TrainingBlock(kind: .standard, start: Day(year: 2026, month: 11, day: 6), loadingWeeks: 5))
    }

    @Test func aBlockFromAFridayHasEachWeekOnce() {
        for (day, now) in [(1, 4), (3, 4), (4, 5), (10, 5), (11, 5), (13, 5), (14, 6), (17, 6), (20, 6)] {
            let day = Day(year: 2026, month: 12, day: day)
            let bars = PlanFacts.weekBars(fromAFriday, today: day, vacations: [])
            #expect(bars.map(\.number) == [1, 2, 3, 4, 5, 6] && bars.map(\.deload) == [false, false, false, false, false, true], "\(day)")
            // The one drawn as now is the one the count over the bars says.
            #expect(bars.filter(\.current).map(\.number) == [now] && bars.filter(\.done).count == now - 1, "\(day)")
            #expect(PlanFacts.week(of: fromAFriday, today: day) == now && fromAFriday.weeksTotal == 6, "\(day)")
        }
        let states = PlanFacts.weekBars(fromAFriday, today: Day(year: 2026, month: 12, day: 1), vacations: []).map(\.state)
        #expect(states == [.done, .done, .done, .now, .heaviest, nil])
    }

    /// Two days away in the days the fifth week gained are the fifth week's.
    @Test func aTripInTheDaysAWeekGainedIsThatWeeks() {
        let trip = DayRange(Day(year: 2026, month: 12, day: 11), Day(year: 2026, month: 12, day: 12))
        let bars = PlanFacts.weekBars(fromAFriday, today: Day(year: 2026, month: 12, day: 1), vacations: [trip])
        #expect(bars.map(\.away) == [false, false, false, false, true, false] && bars[4].state == .away)
    }

    /// Wednesday of the third week: the two weeks never reached aren't drawn, and the deload is the fourth.
    @Test func anEarlyDeloadLeavesOutTheWeeksNotReached() {
        var early = fromAFriday
        early.deloadStart = Day(year: 2026, month: 11, day: 25)
        early.endOverride = Day(year: 2026, month: 12, day: 6)
        let bars = PlanFacts.weekBars(early, today: Day(year: 2026, month: 11, day: 25), vacations: [])
        #expect(bars.map(\.number) == [1, 2, 3, 4] && bars.map(\.deload) == [false, false, false, true])
        #expect(bars.map(\.current) == [false, false, false, true] && bars.map(\.state) == [.done, .done, .done, .now])
    }

    @Test func aWeekSaysOneThing() {
        #expect(bars(current).map(\.state) == [.done, .now, nil, .heaviest, nil])
        #expect(bars(current).map(\.current) == [false, true, false, false, false])
        #expect(bars(current).map(\.done) == [true, false, false, false, false])
        // One loading week has nothing to be heavier than.
        #expect(bars(block(from: Day(year: 2026, month: 12, day: 21), loadingWeeks: 1)).map(\.state) == [nil, nil])
    }

    @Test func aVacationWinsAndThisWeekStillCounts() {
        let trip = DayRange(Day(year: 2026, month: 12, day: 18), Day(year: 2026, month: 12, day: 23))
        let bars = bars(current, vacations: [trip])
        #expect(bars.map(\.state) == [.done, .away, .away, .heaviest, nil])
        #expect(bars.map(\.away) == [false, true, true, false, false])
        #expect(bars.map(\.current) == [false, true, false, false, false], "it's drawn as this week still")
    }

    // MARK: Life

    @Test func anOpenVacationReachesToday() {
        let open = LifeModePeriod(kind: .vacation, start: Day(year: 2026, month: 12, day: 10), createdBy: .liftTrack)
        let ended = LifeModePeriod(
            kind: .vacation, start: Day(year: 2026, month: 11, day: 2), end: Day(year: 2026, month: 11, day: 8), createdBy: .liftTrack)
        let crunch = LifeModePeriod(kind: .crunch(CrunchDials()), start: today, end: today.adding(days: 6), createdBy: .liftTrack)
        #expect(
            PlanFacts.vacations([open, ended, crunch], today: today) == [
                DayRange(Day(year: 2026, month: 12, day: 10), today),
                DayRange(Day(year: 2026, month: 11, day: 2), Day(year: 2026, month: 11, day: 8)),
            ])
    }

    @Test func lifeRowsAreUnderWayOrToCome() {
        func illness(_ start: Day, _ end: Day?) -> LifeModePeriod {
            LifeModePeriod(kind: .illness(.aboveNeck), start: start, end: end, createdBy: .liftTrack)
        }
        let started = Day(year: 2026, month: 12, day: 12)
        let over = illness(started, today.adding(days: -1))
        let lastDay = illness(started, today)
        let open = illness(started, nil)
        let toCome = illness(Day(year: 2027, month: 1, day: 11), Day(year: 2027, month: 1, day: 15))
        #expect(PlanFacts.lifeRows([over, lastDay, open, toCome], today: today) == [lastDay, open, toCome])
    }

    // MARK: Priorities

    private func priority(_ target: TrainingPriority.Target, _ emphasis: Double, _ reason: String = "It lags") -> TrainingPriority {
        TrainingPriority(target: target, emphasis: emphasis, reason: reason, source: .strength)
    }

    @Test func lessOfItIsLowercased() {
        let mesocycle = planned(
            current,
            priorities: [
                priority(.physique(.chest), -1, "Chest leads"), priority(.region(.lower), 0, "Legs are level"),
                priority(.region(.upperPull), 1, "Back lags"),
            ])
        let rows = PlanFacts.priorities(mesocycle, analysis: analyse([]))
        #expect(rows.map(\.label) == ["Chest", "Upper-body pulling"], "one that asks for neither more nor less is left out")
        #expect(rows.map(\.reason) == ["chest leads", "Back lags"])
        #expect(rows.map(\.less) == [true, false])
    }

    @Test func onlyWeighedPrioritiesAreListed() {
        let more = priority(.region(.upperPull), 1, "Back lags")
        let less = priority(.physique(.chest), -1, "Chest leads")
        let mesocycle = planned(current, priorities: [less, priority(.region(.lower), 0, "Legs are level"), more])
        #expect(mesocycle.weighedPriorities == [less, more], "in their order, their reasons as they are")
        #expect(planned(current).weighedPriorities.isEmpty)
    }

    @Test func aPriorityCarriesTheScoreItMoves() {
        var analysis = analyse([])
        analysis.strength.categories = [CategoryScore(category: .squat, oneRepMaxKg: 120, score: 52.6, exerciseID: "barbell-back-squat", day: today)]
        analysis.endurance.score = 41.4
        analysis.physique.score = 60.5
        let targets: [(TrainingPriority.Target, Int?)] = [
            (.category(.squat), 53), (.conditioning, 41), (.physique(.chest), 61),
            (.category(.floorPull), nil), (.region(.lower), nil), (.mobility(.hips), nil),
        ]
        let mesocycle = planned(current, priorities: targets.map { priority($0.0, 1) })
        #expect(PlanFacts.priorities(mesocycle, analysis: analysis).map(\.score) == targets.map(\.1))
    }

    @Test func prioritiesShowForAStandardBlockEvenEmpty() {
        #expect(PlanFacts.showsPriorities(planned(current)))
        let assessment = block(from: current.start, kind: .assessment)
        #expect(!PlanFacts.showsPriorities(planned(assessment)))
        #expect(PlanFacts.showsPriorities(planned(assessment, priorities: [priority(.conditioning, 1)])))
    }

    // MARK: What's offered

    @Test func aDeloadsReplanGivesWayToTheNextBlock() {
        let mesocycle = planned(current)
        let afterDeload = ReplanTarget(mesocycle: mesocycle, start: today, waiting: false, drift: [], deload: mesocycle)
        #expect(!PlanFacts.offersReplan(afterDeload, nextBlockOffered: true))
        #expect(PlanFacts.offersReplan(afterDeload, nextBlockOffered: false))
        #expect(PlanFacts.offersReplan(ReplanTarget(mesocycle: mesocycle, start: today, waiting: false, drift: []), nextBlockOffered: true))
        #expect(!PlanFacts.offersReplan(nil, nextBlockOffered: false))
    }

    @Test func thePromptFollowsTheAnalysis() throws {
        let running = generated(from: current.start)
        #expect(analyse([running]).nextBlockPrompt(today: today) == nil, "in the middle of the block")
        let waiting = generated(from: running.block.end.adding(days: 1))
        #expect(analyse([running, waiting]).nextBlockPrompt(today: today) == .waiting(waiting))

        let over = generated(from: Day(year: 2026, month: 11, day: 9))
        #expect(over.block.end == Day(year: 2026, month: 12, day: 13))
        #expect(analyse([over]).nextBlockPrompt(today: today) == .wrappingUp)

        var assessing = analyse([generated(from: current.start, kind: .assessment)])
        #expect(assessing.nextBlockPrompt(today: today) == nil, "still assessing")
        assessing.assessment?.canFinishEarly = true
        #expect(assessing.nextBlockPrompt(today: today) == .assessmentEarly)
        assessing.assessment?.complete = true
        #expect(assessing.nextBlockPrompt(today: today) == .assessmentDone)
    }

    // MARK: A day

    @Test func aDaysExtrasAreWhatIsntLiftedOrMobility() {
        let kinds: [SessionBlockKind] = [.main, .accessory, .conditioning, .cooldown, .recovery]
        let day = PlannedDay(name: "Full body A", focus: .full, blocks: kinds.map { SessionBlockPlan(kind: $0, minutes: 10, slots: []) })
        #expect(PlanFacts.extras(day).map(\.kind) == [.conditioning, .recovery])
    }

    /// Only mobility goes: it's offered after the hour, and with no minutes there's nothing to offer.
    @Test func aDaysPageHasNoCardForMobilityWithNoMinutes() {
        func day(mobility: Int) -> PlannedDay {
            PlannedDay(
                name: "Full body A", focus: .full,
                blocks: [
                    SessionBlockPlan(kind: .main, minutes: 40, slots: []), SessionBlockPlan(kind: .conditioning, minutes: 0, slots: []),
                    SessionBlockPlan(kind: .cooldown, minutes: mobility, slots: []),
                ])
        }
        #expect(PlanFacts.cards(day(mobility: 9)).map(\.kind) == [.main, .conditioning, .cooldown])
        #expect(PlanFacts.cards(day(mobility: 0)).map(\.kind) == [.main, .conditioning])
    }

    private func slot(_ role: SlotRole, sets: [Int] = [], seconds: Int? = nil, conditioning: ConditioningPlan? = nil) -> SlotPlan {
        SlotPlan(
            exerciseID: "barbell-back-squat", role: role, sets: sets, repRange: RepRange(5, 8), restSeconds: 120, seconds: seconds,
            conditioning: conditioning)
    }

    @Test func aSlotsAmount() {
        #expect(slot(.main, sets: [3, 3, 4]).amount == .sets(low: 3, high: 4, reps: "5–8"))
        #expect(slot(.accessory, sets: [3, 3, 3]).amount == .sets(low: 3, high: 3, reps: "5–8"))
        #expect(slot(.main).amount == .sets(low: 3, high: 3, reps: "5–8"), "the usual three where none are planned")
        let steady = ConditioningPlan(minutes: 20, zones: 2...3, style: .steady)
        #expect(slot(.conditioning, conditioning: steady).amount == .conditioning(steady.summary))
        #expect(slot(.mobility, seconds: 45).amount == .seconds(45))
        #expect(slot(.warmup).amount == nil)
        #expect(slot(.main).isLift && slot(.accessory).isLift && !slot(.conditioning).isLift && !slot(.mobility).isLift)
    }

    @Test func setsAreListedOnlyWhenTheyChange() {
        #expect(slot(.main, sets: [3, 3, 4]).setsWhenTheyChange == [3, 3, 4])
        #expect(slot(.main, sets: [3, 3, 3]).setsWhenTheyChange == nil)
        #expect(slot(.main).setsWhenTheyChange == nil)
    }

    // MARK: What a tap changes

    @Test func swappingSaysWhy() throws {
        let stored = generated(from: current.start, minutes: 30)
        let day = try #require(stored.days.first { $0.strengthSlots.contains { $0.supersetGroup != nil } })
        let slot = try #require(day.strengthSlots.first { $0.supersetGroup != nil })
        let name = Fixture.catalog.resolve(slot.exerciseID).name

        var swapped = try #require(stored.swapping(slot: slot.id, day: day.id, to: "machine-hip-thrust", catalog: Fixture.catalog))
        let new = try #require(swapped.days.first { $0.id == day.id }?.slots.first { $0.id == slot.id })
        #expect(new.exerciseID == "machine-hip-thrust" && new.reason == "You swapped this in for \(name).")
        #expect(new.supersetGroup == slot.supersetGroup)
        // Put back, it's the block as stored: nothing else moved.
        for d in swapped.days.indices {
            for b in swapped.days[d].blocks.indices {
                for s in swapped.days[d].blocks[b].slots.indices where swapped.days[d].blocks[b].slots[s].id == slot.id {
                    swapped.days[d].blocks[b].slots[s] = slot
                }
            }
        }
        #expect(swapped == stored)

        #expect(stored.swapping(slot: slot.id, day: day.id, to: slot.exerciseID, catalog: Fixture.catalog) == nil, "it's that already")
        #expect(stored.swapping(slot: UUID(), day: day.id, to: "machine-hip-thrust", catalog: Fixture.catalog) == nil)
        let another = try #require(stored.days.first { $0.id != day.id })
        #expect(stored.swapping(slot: slot.id, day: another.id, to: "machine-hip-thrust", catalog: Fixture.catalog) == nil, "not on that day")
        #expect(stored.swapping(slot: slot.id, day: UUID(), to: "machine-hip-thrust", catalog: Fixture.catalog) == nil)
    }

    @Test func aNewPhaseAnswerIsDatedToday() {
        let now = today.at(hour: 9, minute: 0, timeZone: Self.oslo)
        let answered = Day(year: 2026, month: 10, day: 1)
        let stored = LiftSettings(selfReportedPhase: .maintaining, selfReportedPhaseSince: answered)

        var changed = stored
        changed.selfReportedPhase = .cutting
        var expected = changed
        expected.selfReportedPhaseSince = today
        expected.updatedAt = now
        #expect(changed.saved(over: stored, today: today, now: now) == expected)

        var other = stored
        other.autoPrioritise = false
        let saved = other.saved(over: stored, today: today, now: now)
        #expect(saved.selfReportedPhaseSince == answered && saved.updatedAt == now && !saved.autoPrioritise)
    }
}
