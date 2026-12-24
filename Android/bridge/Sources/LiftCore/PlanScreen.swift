import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

extension LiftApp {
    /// Plan, as `BridgeJSON` of a `PlanScreen`. Nothing is saved, except a session left open for hours that this call finds.
    public func planJSON(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try restoreLive(moment)
        return BridgeJSON.string(PlanScreen(try current(moment), catalog: catalog, moment: moment, sessionRunning: live != nil))
    }

    /// A day of a block in full, as `BridgeJSON` of a `PlanDayScreen`, whose day is nil when the block or the day has gone. Nothing is
    /// saved, as above.
    public func planDayJSON(mesocycleID: String, dayID: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let (blockID, dayID) = (try Self.id(mesocycleID, "block"), try Self.id(dayID, "day"))
        try restoreLive(moment)
        return BridgeJSON.string(PlanDayScreen(try current(moment), mesocycleID: blockID, dayID: dayID, catalog: catalog))
    }

    /// What a lift in a block can be swapped for until the block ends (a `ProgramSwapRequest`), as `BridgeJSON` of a `ProgramSwapScreen`.
    /// It goes by the person's usual gym, which the block outlasts any other in; a running session's own list (`swapJSON`) goes by
    /// today's. Nothing is saved, as above.
    public func programSwapJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: ProgramSwapRequest = try Self.decode(requestJSON)
        let (blockID, dayID) = (try Self.id(request.mesocycleID, "block"), try Self.id(request.dayID, "day"))
        let slotID = try Self.id(request.slotID, "slot")
        try restoreLive(moment)
        let state = try current(moment)
        guard let snapshot = state.snapshot, let (_, day) = state.planned(dayID, of: blockID),
            let slot = day.slots.first(where: { $0.id == slotID }), slot.isLift
        else { return BridgeJSON.string(ProgramSwapScreen(current: nil, options: [])) }
        let current = catalog.resolve(slot.exerciseID)
        let injuries = state.analysis?.life.injuries ?? []
        return BridgeJSON.string(
            ProgramSwapScreen(
                current: current.name,
                options: snapshot.swapCandidates(for: current.id).map {
                    SwapOption(exerciseID: $0.id, name: $0.name, reason: SwapReason.line(for: $0, replacing: current, injuries: injuries))
                }))
    }
}

extension LiftApp.ReadState {
    /// A day as it's stored, and the block it's in: any block's, so a page open on one that has just been replaced still reads.
    fileprivate func planned(_ dayID: UUID, of mesocycleID: UUID) -> (Mesocycle, PlannedDay)? {
        guard let mesocycle = mesocycles.first(where: { $0.id == mesocycleID }), let day = mesocycle.days.first(where: { $0.id == dayID })
        else { return nil }
        return (mesocycle, day)
    }

    /// The sauna or steam room after a session of the block's length.
    fileprivate func heat(after mesocycle: Mesocycle) -> PlanHeatView? {
        HeatDose.offered(heatOffer, afterMinutes: mesocycle.minutesPerSession)
            .map { PlanHeatView(exerciseID: $0.room.id, name: $0.room.name, minutes: $0.minutes) }
    }
}

// MARK: - The page

extension PlanScreen {
    init(_ state: LiftApp.ReadState, catalog: ExerciseCatalog, moment: LiftApp.Moment, sessionRunning: Bool) {
        let today = moment.today
        let nextBlockOffered = state.analysis?.nextBlockOffered(today: today) ?? false
        let replan = Replan.offered(state.replanFound, sessionRunning: sessionRunning)
        self.init(
            block: nil, canStartAssessment: LiftReading.onboarded(profile: state.profile, settings: state.settings) && state.mesocycles.isEmpty,
            prompt: nil, replan: nil,
            options: PlanOptionsView(
                planNextBlock: nextBlockOffered,
                replan: PlanFacts.offersReplan(replan, nextBlockOffered: nextBlockOffered) ? replan.map(PlanOptionsView.token) : nil,
                autoPrioritise: state.settings.autoPrioritise),
            priorities: nil, week: nil,
            life: PlanFacts.lifeRows(state.lifeModes, today: today).map(PlanLifeRow.init))
        guard let snapshot = state.snapshot, let analysis = state.analysis, let mesocycle = analysis.mesocycle, let block = analysis.block
        else { return }
        self.block = PlanBlockView(
            mesocycle, block: block, phase: PlanFacts.focus(of: block, phase: analysis.phase), nextIndex: analysis.next?.dayIndex,
            bars: PlanFacts.weekBars(block, today: today, vacations: PlanFacts.vacations(state.lifeModes, today: today)),
            week: PlanFacts.week(of: block, today: today), heat: state.heat(after: mesocycle), snapshot: snapshot, catalog: catalog)
        prompt = analysis.nextBlockPrompt(today: today).map(NextBlockPromptView.init)
        if let replan, !replan.drift.isEmpty {
            self.replan = ReplanPromptView(waiting: replan.waiting, fromToday: replan.start == today, reasons: replan.drift.map(\.text))
        }
        if PlanFacts.showsPriorities(mesocycle) {
            priorities = PlanFacts.priorities(mesocycle, analysis: analysis)
                .map { PriorityView(label: $0.label, reason: $0.reason, less: $0.less, score: $0.score) }
        }
        let rows = ThisWeek.sessions(
            next: analysis.next, records: state.sessions, trainingDays: state.profile?.schedule.trainingDays ?? [], today: today)
        week = PlanWeekView(
            done: rows.filter { $0.state == .done }.count, planned: analysis.next?.plannedThisWeek, rows: rows.map(PlanSessionRow.init))
    }
}

extension PlanBlockView {
    /// `block` is the mesocycle's own as vacations and early deloads leave it.
    fileprivate init(
        _ mesocycle: Mesocycle, block: TrainingBlock, phase: PhaseKind?, nextIndex: Int?, bars: [PlanFacts.WeekBar], week: Int,
        heat: PlanHeatView?, snapshot: LiftSnapshot, catalog: ExerciseCatalog
    ) {
        let days = mesocycle.days.enumerated().map { index, day in
            PlanDayCard(day, of: mesocycle, next: index == nextIndex, heat: heat, snapshot: snapshot, catalog: catalog)
        }
        self.init(
            id: mesocycle.id.uuidString, start: block.start.iso, end: block.end.iso, split: mesocycle.split.label, phase: phase?.label,
            kind: block.kind.label, week: week, weeks: block.weeksTotal, deloadReason: block.deloadReason,
            bars: bars.map {
                WeekBarView(
                    number: $0.number, deload: $0.deload, height: $0.height, state: $0.state?.rawValue, current: $0.current, done: $0.done,
                    away: $0.away)
            },
            days: days, nextDayID: days.first(where: \.next)?.dayID, minutes: mesocycle.minutesPerSession,
            headline: mesocycle.rationale.headline, reasons: mesocycle.rationale.reasons, confidence: mesocycle.rationale.confidence)
    }
}

extension PlanDayCard {
    fileprivate init(
        _ stored: PlannedDay, of mesocycle: Mesocycle, next: Bool, heat: PlanHeatView?, snapshot: LiftSnapshot, catalog: ExerciseCatalog
    ) {
        let day = snapshot.shown(stored, minutes: mesocycle.minutesPerSession)
        let lines = snapshot.setLines(for: stored, of: mesocycle)
        self.init(
            dayID: day.id.uuidString, name: day.name, minutes: day.minutes, mobilityMinutes: day.offeredMobility, next: next,
            lifts: day.strengthSlots.map {
                PlanLiftView(name: catalog.resolve($0.exerciseID).name, sets: $0.sets(week: 0), reps: $0.repRange.label, line: lines[$0.id])
            },
            extras: PlanFacts.extras(day).map { PlanExtraView(label: $0.kind.label, minutes: $0.minutes) }, heat: heat)
    }
}

extension PlannedDay {
    /// Its mobility, when there is any to say.
    fileprivate var offeredMobility: Int? { mobilityMinutes > 0 ? mobilityMinutes : nil }
}

extension NextBlockPromptView {
    fileprivate init(_ prompt: NextBlockPrompt) {
        switch prompt {
        case .waiting(let upcoming):
            self.init(kind: "waiting", start: upcoming.block.start.iso, headline: upcoming.rationale.headline)
        case .assessmentDone: self.init(kind: "assessmentDone", start: nil, headline: nil)
        case .assessmentEarly: self.init(kind: "assessmentEarly", start: nil, headline: nil)
        case .wrappingUp: self.init(kind: "wrappingUp", start: nil, headline: nil)
        }
    }
}

extension PlanOptionsView {
    fileprivate static func token(_ target: ReplanTarget) -> String {
        if target.waiting { return "waiting" }
        return target.plansNext ? "startNext" : "thisBlock"
    }
}

extension PlanSessionRow {
    fileprivate init(_ row: WeekSession) {
        let state =
            switch row.state {
            case .done: "done"
            case .today: "today"
            case .planned: "planned"
            }
        self.init(
            day: row.day.iso, title: row.title, minutes: row.minutes, state: state, dayID: row.state == .done ? nil : row.dayID?.uuidString,
            sessionID: row.sessionID?.uuidString)
    }
}

extension PlanLifeRow {
    fileprivate init(_ period: LifeModePeriod) {
        let kind: LifeModeChoice =
            switch period.kind {
            case .vacation: .vacation
            case .crunch: .crunch
            case .injury: .injury
            case .illness: .illness
            }
        self.init(periodID: period.id.uuidString, kind: kind.rawValue, start: period.start.iso, end: period.end?.iso)
    }
}

// MARK: - A day

extension PlanDayScreen {
    fileprivate init(_ state: LiftApp.ReadState, mesocycleID: UUID, dayID: UUID, catalog: ExerciseCatalog) {
        guard let snapshot = state.snapshot, let (mesocycle, stored) = state.planned(dayID, of: mesocycleID) else {
            self.init(day: nil)
            return
        }
        // As the session runs it: a day stored before the order changed loses its warm-up here too.
        let day = snapshot.shown(stored, minutes: mesocycle.minutesPerSession)
        let lines = snapshot.setLines(for: stored, of: mesocycle)
        self.init(
            day: PlanDayView(
                mesocycleID: mesocycle.id.uuidString, dayID: day.id.uuidString, name: day.name, minutes: day.minutes,
                mobilityMinutes: day.offeredMobility, liftCount: day.strengthSlots.count,
                blocks: PlanFacts.cards(day).map { block in
                    PlanDayBlock(
                        label: block.kind.label, minutes: block.minutes, optional: block.kind.isOptionalExtra,
                        slots: block.slots.map { PlanSlotView($0, line: lines[$0.id], catalog: catalog) })
                },
                heat: state.heat(after: mesocycle), recoveryLabel: SessionBlockKind.recovery.label, overflow: day.overflow.map(\.title)))
    }
}

extension PlanSlotView {
    fileprivate init(_ slot: SlotPlan, line: String?, catalog: ExerciseCatalog) {
        let exercise = catalog.resolve(slot.exerciseID)
        self.init(
            slotID: slot.id.uuidString, exerciseID: slot.exerciseID, name: exercise.name, swaps: slot.isLift, weekSets: nil, restSeconds: nil,
            safety: nil, line: line, reason: slot.reason, filler: slot.restFiller.map { catalog.resolve($0).name },
            amount: slot.amount.map(SlotAmountView.init))
        guard slot.isLift else { return }
        weekSets = slot.setsWhenTheyChange
        restSeconds = slot.startingRest(exercise)
        safety = exercise.safetyTier.label.lowercased()
    }
}

extension SlotAmountView {
    fileprivate init(_ amount: SlotPlan.Amount) {
        self.init(text: nil, low: nil, high: nil, reps: nil, seconds: nil)
        switch amount {
        case .conditioning(let summary): text = summary
        case .sets(let low, let high, let reps): (self.low, self.high, self.reps) = (low, high, reps)
        case .seconds(let seconds): self.seconds = seconds
        }
    }
}
