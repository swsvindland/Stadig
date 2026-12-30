import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import SystemStore
import Testing

@testable import LiftTrack

/// Blocks, today's session and outside training: the wiring between the model and the engine.
@MainActor
@Suite("Planning")
struct PlanningTests {
    @Test("Today's session is planned from the block the analysis shows")
    func planFollowsTheAnalysis() throws {
        let model = TestApp().onboarded()
        let analysis = try #require(model.analysis)
        let plan = try #require(model.plan())
        let next = try #require(analysis.next)
        #expect(plan.mesocycleID == analysis.mesocycle?.id)
        #expect(plan.dayID == next.day.id)
        #expect(plan.assessment)
        #expect(plan.deload == (analysis.block?.week(of: model.today) == .deload))
    }

    @Test("Plan's strip has each week of a block begun on a Friday once, one of them now")
    func theStripOfABlockFromAFriday() {
        // Five weeks of loading, the last running on to Sunday, December 13, then the deload.
        let block = BlockScheduler.aligned(TrainingBlock(kind: .standard, start: Day(year: 2026, month: 11, day: 6), loadingWeeks: 5))
        func said(on day: Int, away: [DayRange] = []) -> [String] {
            let strip = WeekStrip(block: block, today: Day(year: 2026, month: 12, day: day), vacations: away)
            #expect(strip.bars.filter(\.current).count == 1)
            return strip.bars.map { "\(strip.label($0)) \(strip.state($0))" }
        }
        #expect(said(on: 1) == ["Week 1 Done", "Week 2 Done", "Week 3 Done", "Week 4 Now", "Week 5 Heaviest", "Deload  "])
        for day in 11...13 {
            #expect(said(on: day) == ["Week 1 Done", "Week 2 Done", "Week 3 Done", "Week 4 Done", "Week 5 Now", "Deload  "], "December \(day)")
        }
        for day in 14...20 {
            #expect(said(on: day) == ["Week 1 Done", "Week 2 Done", "Week 3 Done", "Week 4 Done", "Week 5 Done", "Deload Now"], "December \(day)")
        }
        // Two days away in week 5's last three are week 5's, not the deload's.
        let away = DayRange(Day(year: 2026, month: 12, day: 11), Day(year: 2026, month: 12, day: 12))
        #expect(said(on: 1, away: [away]).suffix(2) == ["Week 5 Away", "Deload  "])
    }

    @Test("Plan's strip draws a block from a Monday by sevens, as it always has: rising to the last week, short for the deload")
    func theStripOfABlockFromAMonday() {
        let block = TrainingBlock(kind: .standard, start: Day(year: 2026, month: 11, day: 2), loadingWeeks: 4)
        let strip = WeekStrip(block: block, today: Day(year: 2026, month: 11, day: 15), vacations: [])
        #expect(strip.bars.map(strip.label) == ["Week 1", "Week 2", "Week 3", "Week 4", "Deload"])
        #expect(strip.bars.map(strip.state) == ["Done", "Now", " ", "Heaviest", " "])
        #expect(strip.bars.map(\.done) == [true, false, false, false, false] && strip.bars.map(\.current) == [false, true, false, false, false])
        for (bar, height) in zip(strip.bars, [0.6625, 0.775, 0.8875, 1, 0.46]) { #expect(abs(bar.height - height) < 0.0001) }
    }

    @Test("Short on time refits today's session to the minutes chosen")
    func refitToMinutes() throws {
        let model = TestApp().onboarded()
        let full = try #require(model.plan())
        let short = try #require(model.plan(minutes: 30))
        #expect(short.estimatedMinutes < full.estimatedMinutes)
        #expect(short.title == full.title)
    }

    @Test("Today's plan carries the time it was planned for, whether chosen or the program's")
    func planCarriesItsBudget() throws {
        let model = TestApp().onboarded()
        let short = try #require(model.plan(minutes: 45))
        #expect(short.minutesBudget == 45)
        let next = try #require(model.analysis?.next)
        #expect(try #require(model.plan()).minutesBudget == next.mesocycle.minutesPerSession)
    }

    @Test("Mobility after training off plans no mobility")
    func mobilityOffPlansNone() throws {
        let model = TestApp().onboarded()
        var settings = model.settings
        settings.offersMobility = false
        model.save(settings: settings)
        let plan = try #require(model.plan())
        #expect(plan.items.allSatisfy { $0.block != .cooldown })
        #expect(plan.mobilityMinutes == 0)
    }

    @Test("Skipping mobility leaves the session complete but for the sauna")
    func skippingMobilityLeavesTheSauna() throws {
        let model = TestApp().onboarded()
        model.answerRecovery([.sauna])
        var live = LiveSession(plan: try #require(model.plan()), device: "iPhone")
        try #require(live.items.contains { $0.plan.block == .cooldown }, "the default plan offers mobility")
        try #require(live.items.contains { $0.plan.block == .recovery })
        for index in live.items.indices where ![.cooldown, .recovery].contains(live.items[index].plan.block) { live.skip(item: index) }
        let skipped = live.skipMobility()
        #expect(skipped.count == live.items.filter { $0.plan.block == .cooldown }.count)
        #expect(live.items.filter { !$0.isDone }.allSatisfy { $0.plan.block == .recovery })
        #expect(live.current.map { live.items[$0.item].plan.block } == .recovery)
        #expect(!live.isComplete)
    }

    /// Today's session started, and every lift and cardio skipped `minutes` in: the session at its mobility block.
    private func atMobility(_ model: AppModel, reachedAfter minutes: Double) throws -> LiveSession {
        model.start(try #require(model.plan()))
        let live = try #require(model.live)
        try #require(live.items.contains { $0.plan.block == .cooldown }, "the default plan offers mobility")
        for index in live.items.indices where !live.items[index].plan.block.isOptionalExtra {
            model.update { $0.skip(item: index, now: live.startedAt + minutes * 60) }
        }
        return try #require(model.live)
    }

    @Test("Mobility reached with time for it isn't asked, however late it then gets")
    func mobilityReachedInTimeIsntAsked() throws {
        let model = TestApp().onboarded()
        model.answerRecovery([.sauna])
        let live = try atMobility(model, reachedAfter: 1)
        let budget = try #require(live.plan.minutesBudget)
        #expect(model.mobilityReached[live.id] == live.startedAt + 60)
        #expect(!model.asksMobility)
        // A change past the hour that leaves the session at mobility: the sauna skipped first.
        let late = live.startedAt + Double(budget + 10) * 60
        let sauna = try #require(live.items.firstIndex { $0.plan.block == .recovery })
        model.update { $0.skip(item: sauna, now: late) }
        #expect(model.mobilityReached[live.id] == live.startedAt + 60)
        #expect(!model.asksMobility)
        #expect(model.mobilityPromptText(now: late) == nil)
    }

    @Test("Mobility reached at the end of the time is asked, until Do it; Skip moves past it")
    func mobilityReachedLateIsAsked() throws {
        let model = TestApp().onboarded()
        let plan = try #require(model.plan())
        let budget = try #require(plan.minutesBudget)
        let live = try atMobility(model, reachedAfter: Double(budget))
        #expect(model.asksMobility)
        let later = live.startedAt + Double(budget + 2) * 60
        #expect(model.mobilityPromptText(now: later) == live.mobilityPromptText(now: later))
        model.acceptMobility()
        #expect(!model.asksMobility)

        let again = TestApp().onboarded()
        _ = try atMobility(again, reachedAfter: Double(budget))
        try #require(again.asksMobility)
        again.skipMobility()
        #expect(!again.asksMobility)
        #expect(again.mobilityReached.isEmpty)
    }

    @Test("A drill logged, here or on the Watch, settles the question")
    func aLoggedDrillSettlesTheQuestion() throws {
        let model = TestApp().onboarded()
        let plan = try #require(model.plan())
        let budget = try #require(plan.minutesBudget)
        let live = try atMobility(model, reachedAfter: Double(budget))
        try #require(model.asksMobility)
        model.logNext(1, now: live.startedAt + Double(budget + 1) * 60)
        #expect(model.live?.loggedMobility == true)
        #expect(!model.asksMobility)
    }

    @Test("Plan shows a stored day as its session runs, and no mobility while it's off")
    func planShowsTheSessionsOrder() throws {
        let model = TestApp().onboarded()
        let day = try #require(model.analysis?.next?.day)
        let minutes = try #require(model.analysis?.next?.mesocycle.minutesPerSession)
        let shown = model.inSessionOrder(day, minutes: minutes)
        #expect(shown.blocks.allSatisfy { $0.kind != .warmup && $0.kind != .limiter })
        #expect(shown.mobilityMinutes > 0)
        #expect(Format.mobilityNote(shown) == " · +\(shown.mobilityMinutes) min mobility")
        let planned = shown.blocks.filter { $0.kind != .cooldown }.flatMap(\.slots).map(\.id)
        #expect(Set(planned).isSubset(of: Set(day.slots.map(\.id))), "the ledger and selection match slots by id")
        // The mobility is the day's own, with a test the stored day hasn't got: its ids only have to hold still.
        #expect(Set(shown.slots.map(\.id)).count == shown.slots.count)
        #expect(model.inSessionOrder(day, minutes: minutes) == shown)

        var settings = model.settings
        settings.offersMobility = false
        model.save(settings: settings)
        let off = model.inSessionOrder(day, minutes: minutes)
        #expect(off.blocks.allSatisfy { $0.kind != .cooldown })
        #expect(off.minutes == shown.minutes, "mobility is outside the time either way")
        #expect(Format.mobilityNote(off).isEmpty)
    }

    @Test("A next block planned while the current one runs starts after it, so its deload and check-in stay")
    func nextBlockWaitsForTheCurrentOne() throws {
        let app = TestApp()
        let model = app.onboarded()
        // A real block three weeks in, the assessment long done.
        var current = model.generate(kind: .standard, start: Day.today.adding(days: -21))
        current.block.loadingWeeks = 4
        for assessment in model.mesocycles { app.store.delete(Mesocycle.self, id: assessment.id) }
        model.save(current)
        let block = try #require(model.analysis?.block)
        #expect(model.analysis?.mesocycle?.id == current.id)
        #expect(model.nextBlockStart == block.end.adding(days: 1))

        let next = model.generate(kind: .standard, start: model.nextBlockStart)
        model.accept(nextBlock: next)
        #expect(model.analysis?.mesocycle?.id == current.id)
        #expect(model.analysis?.upcoming?.id == next.id)
        #expect(model.mesocycles.first { $0.id == current.id }?.block.end == block.end)
    }

    @Test("A next block follows Stadig Macro's plan, ending with its phase; only without one does Stadig Lift choose")
    func nextBlockFollowsMacrosPlan() throws {
        let app = TestApp()
        let model = app.onboarded()
        // A Monday, whatever day the test runs: Stadig Macro's phases run Monday to Sunday.
        let start = model.nextBlockStart.mondayOnOrAfter
        // Maintaining, by the person's answer: the usual five weeks.
        #expect(model.generate(kind: .standard, start: start).block.loadingWeeks == 5)

        // Week 5 of Stadig Macro's eight-week lean bulk: three weeks of loading and the deload, not
        // the six weeks of loading a lean bulk gets on its own.
        let bulk = NutritionPhase(kind: .leanBulk, plannedWeeks: 8, start: start.adding(weeks: -4), source: .macroTrack)
        let cut = NutritionPhase(kind: .cut, plannedWeeks: 4, start: try #require(bulk.end).adding(days: 1), source: .macroTrack)
        let summary = NutritionSummary(phase: bulk, upcoming: [cut], maintenanceKcal: 2_600, days: [])
        try TestApp.container(in: app.folder).write(summary, to: .nutrition, by: .macroTrack)
        model.readShared()
        let decision = Assessment.nextBlock(nutrition: model.nutrition, selfReported: model.settings.selfReportedPhase)
        let block = model.generate(kind: decision.kind, start: start, phase: decision.phase)
        #expect(block.block.loadingWeeks == 3 && block.block.end == bulk.end)
        #expect(block.phase.kind == .leanBulk)
        #expect(block.rationale.reasons.contains { $0.hasPrefix("This block ends with Stadig Macro's lean bulk, 4 weeks") })

        // The one after is planned for the cut, and ends with it.
        let after = model.generate(kind: .standard, start: block.block.end.adding(days: 1), phase: decision.phase)
        #expect(after.phase.kind == .cut && after.block.loadingWeeks == 3 && after.block.end == cut.end)

        // With Stadig Macro's 15-week cut and a 5-week lean bulk after it, the block from the cut's
        // start and the one from the bulk's start are each four loading weeks and the deload.
        let longCut = NutritionPhase(kind: .cut, plannedWeeks: 15, start: start, source: .macroTrack)
        let gain = NutritionPhase(kind: .leanBulk, plannedWeeks: 5, start: start.adding(weeks: 15), source: .macroTrack)
        try TestApp.container(in: app.folder).write(
            NutritionSummary(phase: longCut, upcoming: [gain], maintenanceKcal: 2_600, days: []), to: .nutrition, by: .macroTrack)
        model.readShared()
        let managed = Assessment.nextBlock(nutrition: model.nutrition, selfReported: model.settings.selfReportedPhase)
        let fromCut = model.generate(kind: managed.kind, start: start, phase: managed.phase)
        #expect(fromCut.phase.kind == .cut && fromCut.block.loadingWeeks == 4 && fromCut.block.weeksTotal == 5)
        let fromBulk = model.generate(kind: .standard, start: start.adding(weeks: 15), phase: managed.phase)
        #expect(fromBulk.phase.kind == .leanBulk && fromBulk.block.loadingWeeks == 4 && fromBulk.block.end == gain.end)
    }

    /// A block planned a week ago for four days a week, the assessment long done.
    private func blockRunningAWeek(_ app: TestApp, _ model: AppModel) -> Mesocycle {
        let current = model.generate(kind: .standard, start: Day.today.adding(days: -7))
        for assessment in model.mesocycles { app.store.delete(Mesocycle.self, id: assessment.id) }
        model.save(current)
        return current
    }

    @Test("Replan rebuilds the block running now from today, for the new schedule and to end with Stadig Macro's phase")
    func replanTheBlockRunningNow() throws {
        let app = TestApp()
        let model = app.onboarded()
        var current = blockRunningAWeek(app, model)
        // Seven weeks of loading, as a lean bulk's block was planned before it was fitted to Stadig Macro's plan.
        // Made afresh, since the block it replaces may carry its own end, on the Sunday nearest a shorter one's.
        current.block = BlockScheduler.aligned(
            TrainingBlock(id: current.block.id, kind: .standard, start: current.block.start, loadingWeeks: 7))
        model.save(current)
        #expect(model.replanTarget?.mesocycle.id == current.id)
        #expect(model.replanTarget?.drift == [], "nothing has moved yet")

        // Stadig Macro's lean bulk has four weeks left, to the Sunday its phases end on, and the
        // schedule goes to five days.
        let bulkEnd = Day.today.adding(days: BlockScheduler.shortestRemainder - 1).endOfWeek
        let bulk = NutritionPhase(kind: .leanBulk, plannedWeeks: 8, start: bulkEnd.adding(days: 1).adding(weeks: -8), source: .macroTrack)
        try TestApp.container(in: app.folder).write(NutritionSummary(phase: bulk, maintenanceKcal: 2_600, days: []), to: .nutrition, by: .macroTrack)
        model.readShared()
        let profile = try #require(model.profile)
        var edited = profile
        edited.schedule.daysPerWeek = 5
        model.save(profileEdits: edited, from: profile)

        let target = try #require(model.replanTarget)
        #expect(target.start == model.today && !target.waiting && !target.inPlace)
        #expect(target.drift.contains(.days(planned: 4, now: 5)))
        let endsInWeek = current.block.start.days(until: bulkEnd) / 7 + 1
        let weeks = try #require(model.analysis?.block?.weeksTotal)
        #expect(target.drift.contains(.phaseEnds(phase: .leanBulk, week: endsInWeek, weeks: weeks)))

        let decision = Assessment.nextBlock(nutrition: model.nutrition, selfReported: model.settings.selfReportedPhase)
        let rebuilt = model.generate(kind: decision.kind, start: target.start, phase: decision.phase, replanning: target)
        model.replan(target, with: rebuilt)
        // What was done stays with the old block, which ended yesterday.
        #expect(model.mesocycles.first { $0.id == current.id }?.block.end == model.today.adding(days: -1))
        #expect(model.analysis?.mesocycle?.id == rebuilt.id && model.analysis?.upcoming == nil)
        #expect(model.analysis?.block?.end == bulk.end && model.currentMesocycle?.days.count == 5)
        #expect(model.currentMesocycle?.rationale.reasons.first == Replan.reason)
        #expect(model.replanTarget?.drift == [])
        #expect(model.plan()?.mesocycleID == rebuilt.id)
    }

    @Test("Replan rebuilds a block waiting for its start in its place, and leaves the block running now as it is")
    func replanTheWaitingBlock() throws {
        let app = TestApp()
        let model = app.onboarded()
        var current = blockRunningAWeek(app, model)
        // Four weeks of loading: with one, its deload would begin today on a Monday, and the next block start today instead of waiting.
        current.block.loadingWeeks = 4
        model.save(current)
        let end = try #require(model.analysis?.block?.end)
        let next = model.generate(kind: .standard, start: model.nextBlockStart)
        model.accept(nextBlock: next)

        let profile = try #require(model.profile)
        var edited = profile
        edited.schedule.minutesPerSession = 45
        model.save(profileEdits: edited, from: profile)
        let target = try #require(model.replanTarget)
        #expect(target.waiting && target.inPlace && target.mesocycle.id == next.id)
        #expect(target.drift == [.minutes(planned: 60, now: 45)])

        model.replan(target, with: model.generate(kind: .standard, start: target.start, replanning: target))
        #expect(model.mesocycles.count == 2)
        #expect(model.analysis?.upcoming?.id == next.id && model.analysis?.upcoming?.minutesPerSession == 45)
        #expect(model.analysis?.mesocycle?.id == current.id && model.analysis?.block?.end == end)
    }

    @Test("A trip over a planned next block's first days moves the date that's said, and a swap and a replan keep the one it's planned for")
    func aTripOverTheNextBlocksStart() throws {
        let app = TestApp()
        let model = app.onboarded()
        _ = blockRunningAWeek(app, model)
        let start = model.nextBlockStart
        model.accept(nextBlock: model.generate(kind: .standard, start: start))
        let next = try #require(model.analysis?.upcoming)
        let trip = LifeModePeriod(kind: .vacation, start: start, end: start.adding(days: 6), createdBy: .liftTrack)
        #expect(model.save(lifeMode: trip))
        #expect(model.analysis?.waiting?.block.start == start.adding(days: 7) && model.analysis?.upcoming?.block == next.block)

        let day = try #require(next.days.first)
        let slot = try #require(day.strengthSlots.first)
        let other = try #require(model.swapCandidates(for: slot.exerciseID).first)
        #expect(model.swap(slot: slot.id, day: day.id, of: next.id, to: other.id))
        let swapped = try #require(model.mesocycles.first { $0.id == next.id })
        #expect(swapped.block == next.block && swapped.days.first?.strengthSlots.first?.exerciseID == other.id)

        let target = try #require(model.replanTarget)
        #expect(target.waiting && target.start == start)
        model.replan(target, with: model.generate(kind: .standard, start: target.start, replanning: target))
        #expect(model.mesocycles.first { $0.id == next.id }?.block.start == start)
        #expect(model.analysis?.waiting?.block.start == start.adding(days: 7))
    }

    @Test("An assessment finished early gives way today and ends yesterday")
    func assessmentFinishedEarly() throws {
        let model = TestApp().onboarded()
        var assessment = try #require(model.mesocycles.first)
        assessment.block.start = Day.today.adding(days: -14)
        model.save(assessment)
        #expect(model.nextBlockStart == model.today)

        let next = model.generate(kind: .standard, start: model.nextBlockStart)
        model.accept(nextBlock: next)
        #expect(model.mesocycles.first { $0.id == assessment.id }?.block.end == Day.today.adding(days: -1))
        #expect(model.analysis?.mesocycle?.id == next.id)
        #expect(model.analysis?.upcoming == nil)
        #expect(model.plan()?.mesocycleID == next.id)
    }

    @Test("A new block is built on the block running now, not one already planned to follow it")
    func generateUsesTheCurrentBlock() throws {
        let model = TestApp().onboarded()
        let first = try #require(model.mesocycles.first)
        let ahead = model.generate(kind: .standard, start: Day.today.adding(days: 60))
        model.save(ahead)
        #expect(model.analysis?.mesocycle?.id == first.id)
        #expect(model.analysis?.upcoming?.id == ahead.id)
        // The latest-starting block is the one planned ahead: the generator is handed the current one.
        #expect(model.mesocycles.last?.id == ahead.id)
        let profile = try #require(model.profile)
        let input = model.generatorInput(
            profile: profile, gym: model.gym, kind: .standard, start: model.nextBlockStart, loadingWeeks: 4, phase: .assumedMaintenance)
        #expect(input.previous?.id == first.id)
        // Which exercises carry over is the engine's to test; this only checks it plans at all from here.
        let again = model.generate(kind: .standard, start: model.nextBlockStart)
        #expect(!again.days.isEmpty)
    }

    @Test("Deload now does nothing until the Fatigue Budget offers one")
    func deloadNowNeedsASuggestion() throws {
        let model = TestApp().onboarded()
        #expect(model.analysis?.suggestedDeload == nil)
        let before = try #require(model.currentMesocycle)
        model.deloadNow(reason: "Tired")
        #expect(model.currentMesocycle?.block == before.block)
    }

    // MARK: Rest-pause, drop sets and supersets

    @Test("Rest-pause and drop sets off plans straight sets")
    func setStylesSettingReachesThePlanner() throws {
        let model = TestApp().hardWeek()
        #expect(try #require(model.plan()).items.contains { $0.workSets.contains { $0.style != nil } })
        var settings = model.settings
        settings.plansSetStyles = false
        model.save(settings: settings)
        #expect(try #require(model.plan()).items.allSatisfy { $0.workSets.allSatisfy { $0.style == nil } })
    }

    @Test("Supersets off unpairs today and asks to replan a block that pairs")
    func supersetsOff() throws {
        let model = TestApp().hardWeek(minutes: 30)
        let mesocycle = try #require(model.currentMesocycle)
        #expect(try #require(model.plan()).items.contains { $0.supersetGroup != nil })
        #expect(letters(model, mesocycle).contains { !$0.isEmpty }, "the desk letters the pairs")
        #expect(model.replanTarget?.drift.contains(.supersets(minutes: 30)) == false)

        var settings = model.settings
        settings.pairsSupersets = false
        model.save(settings: settings)
        #expect(try #require(model.plan()).items.allSatisfy { $0.supersetGroup == nil })
        #expect(try #require(model.replanTarget).drift.contains(.supersets(minutes: 30)))
        // Every screen shows a stored day as `inSessionOrder` gives it: no letters, partners or pills.
        #expect(
            mesocycle.days.allSatisfy { model.inSessionOrder($0, minutes: mesocycle.minutesPerSession).slots.allSatisfy { $0.supersetGroup == nil } })
        #expect(letters(model, mesocycle).allSatisfy { $0.isEmpty })

        settings.pairsSupersets = true
        model.save(settings: settings)
        let drift = try #require(model.replanTarget).drift
        #expect(!drift.contains { if case .supersets = $0 { true } else { false } }, "turning them back on asks for nothing")
    }

    /// The program desk's superset letters, for every lift of the block.
    private func letters(_ model: AppModel, _ mesocycle: Mesocycle) -> [String] {
        DeskContent(mesocycle: mesocycle, current: true, model: model).days.flatMap(\.lifts).map(\.row.superset)
    }

    @Test("The Plan screens show the weeks a slot is styled")
    func planScreensShowTheStyle() throws {
        let model = TestApp().hardWeek()
        let mesocycle = try #require(model.currentMesocycle)
        let styled = mesocycle.days.flatMap { day in
            model.slotStyles(for: day, of: mesocycle).map { (day: day, slotID: $0.key, weeks: $0.value) }
        }
        let found = try #require(styled.first { $0.weeks[3] != nil }, "week 4 styles an accessory")
        let slot = try #require(found.day.slots.first { $0.id == found.slotID })
        let weeks = ProgramLayout.setsByWeek(slot, block: mesocycle.block, styles: found.weeks)
        let line = try #require(ProgramLayout.styleLine(weeks, reps: slot.repRange.label))
        #expect(line.hasPrefix("Week"))
        #expect(model.knownNow.styleLines(for: found.day, of: mesocycle)[slot.id] == line, "the day cards and pages say it")
        let cells = DeskContent(mesocycle: mesocycle, current: true, model: model).days.flatMap(\.lifts).flatMap(\.cells)
        #expect(cells.contains { $0.state == .planned && $0.style != nil }, "the desk tags the weeks to come")

        var settings = model.settings
        settings.plansSetStyles = false
        model.save(settings: settings)
        #expect(model.slotStyles(for: found.day, of: mesocycle).isEmpty)
        #expect(model.knownNow.styleLines(for: found.day, of: mesocycle).isEmpty)
    }

    // MARK: Outside training

    private func workout(id: UUID = UUID(), hoursAgo: Double) -> ActivityLog {
        ActivityLog(
            id: id, type: .running, start: Date().addingTimeInterval(-hoursAgo * 3600), minutes: 40,
            source: .health(id, sourceName: "Trail Log"))
    }

    @Test("Workouts from Health are imported once")
    func healthImportsOnce() {
        let model = TestApp().onboarded()
        let run = workout(hoursAgo: 20)
        #expect(model.importOutside([run]) == 1)
        model.reload()
        #expect(model.activities.map(\.id) == [run.id])
        #expect(model.importOutside([run]) == 0)
        model.reload()
        #expect(model.activities.count == 1)
    }

    @Test("A workout from Health deleted here stays deleted when Health reports it again")
    func deletedImportStaysDeleted() {
        let app = TestApp()
        let model = app.onboarded()
        let run = workout(hoursAgo: 20)
        model.importOutside([run])
        model.reload()
        model.delete(activity: run.id)
        #expect(model.activities.isEmpty)
        model.importOutside([run])
        model.reload()
        #expect(model.activities.isEmpty)
        #expect(app.model().activities.isEmpty)
    }

    @Test("Manual activities aren't taken for Health imports")
    func manualActivitiesIgnored() {
        let model = TestApp().onboarded()
        let manual = ActivityLog(type: .bjj, start: Date().addingTimeInterval(-7_200), minutes: 60)
        #expect(model.importOutside([manual]) == 0)
        model.save(activity: manual)
        #expect(model.activities.map(\.id) == [manual.id])
    }
}
