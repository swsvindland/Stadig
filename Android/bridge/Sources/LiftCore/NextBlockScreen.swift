import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

// Planning the next block, or rebuilding the one there is, as iOS's `NextBlockView` does it. What's planned, from when, and what it
// changes are LiftEngine's (`Assessment.nextBlock`, `LiftSnapshot.generate`, `Replan`); what's here is the plan on screen. A plan is
// generated once and kept, in memory, until another is made: what the person reads is what Start saves. Kotlin holds only its id,
// which is the block's own, so a plan started before the app was killed is found in the store and never saved again (P217).

extension LiftApp {
    /// The plan the sheet shows. iOS keeps the same in the sheet's own state.
    struct BlockPreview {
        /// As it was generated: saved as it was shown, whatever midnight or a setting has changed since.
        var block: Mesocycle
        /// The block it rebuilds, and from when. Nil for the next block.
        var target: ReplanTarget?
        /// Why it's planned as it is. Nil when it rebuilds one.
        var reason: String?
        var view: NextBlockPlanView
        /// Once it's in the store. A block rebuilt in place is there under the old one's id, not this plan's.
        var saved = false
    }

    private enum NextBlockAction: String { case show, phase, start }

    /// The next block's sheet after a `NextBlockRequest`, as `BridgeJSON` of a `NextBlockScreen`: the phase question while it's
    /// unanswered, else a plan. Showing one saves nothing, the question's answer is saved at once, and Start saves the plan on screen: once,
    /// however often it's sent. A plan that's been lost (the app was killed before Start), or rebuilds a block that has changed since, isn't
    /// started: a new one comes back to be read, and nothing is saved.
    public func nextBlockJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: NextBlockRequest = try Self.decode(requestJSON)
        let action: NextBlockAction = try Self.named(request.action, "next block action")
        var shown: UUID?
        if action == .start || request.previewID != nil { shown = try Self.id(request.previewID, "plan") }
        let phase: SelfReportedPhase? = action == .phase ? try Self.named(request.phase, "phase") : nil
        try restoreLive(moment)

        if let phase {
            try answer(phase: phase, moment)
        } else if let shown {
            if preview?.block.id == shown {
                if action == .start { try startPreview(moment) }
                if let preview { return BridgeJSON.string(screen(preview, moment)) }
            }
            let state = try current(moment)
            if let snapshot = state.snapshot, let started = state.mesocycles.first(where: { $0.id == shown }) {
                return BridgeJSON.string(planned(started, snapshot, moment))
            }
        }
        return BridgeJSON.string(try newPlan(replan: request.replan, moment))
    }

    /// The phase question, or a plan generated now and kept as the one on screen.
    private func newPlan(replan: Bool, _ moment: Moment) throws(LiftCoreError) -> NextBlockScreen {
        let state = try current(moment)
        let target = replan ? Replan.offered(state.replanFound, sessionRunning: live != nil) : nil
        guard let snapshot = state.snapshot, let analysis = state.analysis, !replan || target != nil else {
            return NextBlockScreen(kind: .nothing, status: status(moment))
        }
        // A page behind the store can still ask for one: a second would follow the first, whether that's waiting or was started here and
        // is running now. That one's own next block is planned once it's due.
        if target == nil {
            if let waiting = analysis.waiting { return planned(waiting, snapshot, moment) }
            if let held = preview, held.saved, held.block.id == analysis.mesocycle?.id, !analysis.nextBlockOffered(today: moment.today) {
                return screen(held, moment)
            }
        }
        let decision = Assessment.nextBlock(nutrition: snapshot.nutrition, selfReported: state.settings.selfReportedPhase)
        guard !decision.askPhase else { return NextBlockScreen(kind: .question, status: status(moment)) }
        let start = target?.start ?? analysis.nextBlockStart(sessions: state.sessions, today: moment.today)
        let block = generated(decision.kind, from: start, phase: decision.phase, replanning: target, snapshot, moment)
        let made = BlockPreview(
            block: block, target: target, reason: target == nil ? decision.reason : nil,
            view: NextBlockPlanView(block, snapshot: snapshot, catalog: catalog))
        preview = made
        return screen(made, moment)
    }

    private func screen(_ preview: BlockPreview, _ moment: Moment) -> NextBlockScreen {
        NextBlockScreen(preview, analysis: read?.analysis, today: moment.today, status: status(moment))
    }

    /// A block that's in the store already: there's nothing to start.
    private func planned(_ block: Mesocycle, _ snapshot: LiftSnapshot, _ moment: Moment) -> NextBlockScreen {
        let view = NextBlockPlanView(block, snapshot: snapshot, catalog: catalog)
        return screen(BlockPreview(block: block, view: view, saved: true), moment)
    }

    /// The question's answer, saved before anything is planned from it, as iOS saves it. The one there already isn't saved again.
    private func answer(phase: SelfReportedPhase, _ moment: Moment) throws(LiftCoreError) {
        let state = try current(moment)
        var settings = state.settings
        settings.selfReportedPhase = phase
        try save(settings, over: state, moment)
    }

    /// Saves the plan on screen, unless it has been. Nothing is read again after the save, as for a tap on Today: a read that failed would
    /// report a block that was kept as one that wasn't. A plan that rebuilds a block which has changed since isn't saved but forgotten:
    /// it would put the block back as it was when the plan was made.
    private func startPreview(_ moment: Moment) throws(LiftCoreError) {
        guard let held = preview, !held.saved else { return }
        if let target = held.target {
            let stored = try current(moment).mesocycles
            guard [target.mesocycle, target.deload].allSatisfy({ $0.map(stored.contains) ?? true }) else {
                preview = nil
                return
            }
            try save(Replan.stamped(Replan.records(replacing: target, with: held.block), now: moment.now))
        } else {
            try accept(next: held.block, moment)
        }
        preview?.saved = true
    }

    /// Saves the next block, with the one running now cut short the day before when it starts sooner: both or neither.
    func accept(next block: Mesocycle, _ moment: Moment) throws(LiftCoreError) {
        try save(Replan.stamped(Replan.records(next: block, current: try current(moment).analysis?.mesocycle), now: moment.now))
    }

    /// A block generated now, stamped with the moment given rather than the clock's.
    func generated(
        _ kind: BlockKind, from start: Day, phase: NutritionPhase? = nil, replanning target: ReplanTarget? = nil, _ snapshot: LiftSnapshot,
        _ moment: Moment
    ) -> Mesocycle {
        var block = snapshot.generate(kind: kind, start: start, phase: phase, replanning: target)
        (block.createdAt, block.updatedAt) = (moment.now, moment.now)
        return block
    }
}

extension NextBlockScreen {
    fileprivate enum Kind: String { case question, plan, nothing }

    /// With no plan: the question, or nothing to rebuild.
    fileprivate init(kind: Kind, status: AppStatus) {
        self.init(
            kind: kind.rawValue,
            phases: kind == .question ? SelfReportedPhase.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) } : [],
            reason: nil, replan: nil, plan: nil, status: status, done: false)
    }

    fileprivate init(_ preview: LiftApp.BlockPreview, analysis: LiftAnalysis?, today: Day, status: AppStatus) {
        self.init(
            kind: Kind.plan.rawValue, phases: [], reason: preview.reason,
            replan: preview.target.map { ReplanEffectView($0, start: analysis?.shownStart(of: $0) ?? $0.start, today: today) }, plan: preview.view,
            status: status, done: preview.saved)
    }
}

extension ReplanEffectView {
    /// `start` is the day that's said (`LiftAnalysis.shownStart`).
    fileprivate init(_ target: ReplanTarget, start: Day, today: Day) {
        self.init(title: target.offer.rawValue, effect: target.effect.rawValue, start: start.iso, startsToday: target.startsToday(today))
    }
}

extension NextBlockPlanView {
    fileprivate init(_ block: Mesocycle, snapshot: LiftSnapshot, catalog: ExerciseCatalog) {
        self.init(
            previewID: block.id.uuidString, split: block.split.label, loadingWeeks: block.block.loadingWeeks, minutes: block.minutesPerSession,
            headline: block.rationale.headline, reasons: block.rationale.reasons, confidence: block.rationale.confidence,
            days: block.days.map { stored in
                // As its sessions will run, with the time Plan's cards give it.
                let day = snapshot.shown(stored, minutes: block.minutesPerSession)
                return NextBlockDayView(
                    name: day.name, minutes: day.minutes, mobilityMinutes: day.offeredMobility,
                    lifts: day.strengthSlots.map { catalog.resolve($0.exerciseID).name })
            })
    }
}
