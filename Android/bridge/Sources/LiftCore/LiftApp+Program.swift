import BridgeSupport
import Foundation
import LiftEngine
import SystemCore

// Program's calls: the block on its desk, a slot of it in full, the block with nothing selected, and the next block beside it. All of
// them are reads, as `planJSON` says: asking changes nothing a person made. What's shown, and of which block, is as iOS's `ProgramView`
// has it, but for a trip: iOS's desk goes by the block as it's stored, whose weeks run on past the end its own heading gives, and here
// every call goes by it as the trip leaves it, as Plan, the calendar and today's session do. What a tap there saves goes through
// `planAnswerJSON`, as Plan's do, and edits the block that's stored.

extension LiftApp {
    /// The next block as it would be planned now, for a look at it. Planning one gives its days and slots ids of their own, so it's kept, in
    /// memory, and a slot selected in it is there to ask about. `recompute` lets go of it: what it's planned from has changed. A set logged
    /// in the session changes none of that, and keeps it.
    struct OfferedBlock {
        /// Nil with none to show: none is offered, or the phase has to be asked first.
        var block: Mesocycle?
    }

    private enum DeskPane: String { case this, next }

    /// A block Program shows: the one running now, or the next.
    private struct ShownBlock {
        var mesocycle: Mesocycle
        /// It's in the store, so its lifts can be swapped.
        var saved: Bool
        var current: Bool
    }

    /// The program desk (a `DeskRequest`), as `BridgeJSON` of a `DeskScreen`.
    public func programJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: DeskRequest = try Self.decode(requestJSON)
        let pane: DeskPane = try Self.named(request.pane, "pane")
        let selected = request.selected == nil ? nil : try Self.id(request.selected, "slot")
        try restoreLive(moment)
        let state = try current(moment)
        let next = nextBlock(state, moment)
        var screen = DeskScreen(
            kind: "none", hasNext: next != nil, nextPlanned: next?.saved ?? false,
            offersNextBlock: state.analysis?.nextBlockOffered(today: moment.today) ?? false, selected: nil, desk: nil)
        guard let snapshot = state.snapshot, let analysis = state.analysis, let mesocycle = analysis.running else {
            return BridgeJSON.string(screen)
        }
        let shown = if pane == .next, let next { next } else { ShownBlock(mesocycle: mesocycle, saved: true, current: true) }
        screen.kind = shown.current ? "this" : "next"
        if let selected, [mesocycle, next?.mesocycle].contains(where: { $0?.days.contains { $0.has(selected) } ?? false }) {
            screen.selected = selected.uuidString
        }
        screen.desk = try DeskView(
            shown.mesocycle,
            desk: ProgramDeskFacts(
                shown.mesocycle, current: shown.current, in: snapshot, sessions: state.sessions, timeZone: moment.zone),
            starts: !shown.current && shown.saved ? shown.mesocycle.block.start : nil, editable: shown.saved,
            heat: state.heat(after: shown.mesocycle), scheduledToday: analysis.next?.scheduledToday == true, unit: state.gym.unit)
        return BridgeJSON.string(screen)
    }

    /// A slot of the block running now or of the next, in full (a `SlotRequest`), as `BridgeJSON` of a `SlotScreen`, whose slot is nil when
    /// neither has it. Its day at another length is worked out and shown, never saved.
    public func programSlotJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: SlotRequest = try Self.decode(requestJSON)
        let (blockID, dayID) = (try Self.id(request.mesocycleID, "block"), try Self.id(request.dayID, "day"))
        let slotID = try Self.id(request.slotID, "slot")
        guard request.minutes.map((1...600).contains) ?? true else { throw .invalidRequest("A session isn't that many minutes") }
        try restoreLive(moment)
        let state = try current(moment)
        guard let snapshot = state.snapshot, let shown = shownBlock(blockID, state, moment),
            let day = shown.mesocycle.days.first(where: { $0.id == dayID }), let slot = day.slots.first(where: { $0.id == slotID })
        else { return BridgeJSON.string(SlotScreen(slot: nil)) }
        return BridgeJSON.string(
            SlotScreen(
                slot: try SlotView(
                    slot, day: day, of: shown.mesocycle, current: shown.current, editable: shown.saved, all: request.all,
                    refit: DayFitView(day, of: shown.mesocycle, minutes: request.minutes, in: snapshot), in: snapshot, zone: moment.zone)))
    }

    /// The block running now with nothing selected, as `BridgeJSON` of a `BlockOverviewScreen`: why it's as it is, and its calendar.
    public func overviewJSON(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try restoreLive(moment)
        let state = try current(moment)
        guard let mesocycle = state.analysis?.running else { return BridgeJSON.string(BlockOverviewScreen(block: nil)) }
        let calendar = ProgramLayout.calendar(
            block: mesocycle.block, trainingDays: Set(state.profile?.schedule.trainingDays ?? []), trained: Set(state.sessions.map(\.day)),
            vacations: PlanFacts.vacations(state.lifeModes, today: moment.today), today: moment.today)
        return BridgeJSON.string(BlockOverviewScreen(block: BlockOverviewView(mesocycle, calendar: calendar)))
    }

    /// The next block in a column beside this one, as `BridgeJSON` of a `NextBlockColumnScreen`. There's none while the phase has to be asked
    /// first. The first call after the records change plans the block, as its sheet does.
    public func offeredBlockJSON(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try restoreLive(moment)
        let state = try current(moment)
        guard let snapshot = state.snapshot, let analysis = state.analysis, analysis.mesocycle != nil, let next = nextBlock(state, moment) else {
            return BridgeJSON.string(NextBlockColumnScreen(title: nil, start: nil, block: nil, canPlan: false))
        }
        return BridgeJSON.string(
            NextBlockColumnScreen(
                title: next.saved ? "starts" : "offered", start: next.saved ? next.mesocycle.block.start.iso : nil,
                block: NextBlockColumnView(next.mesocycle, heat: state.heat(after: next.mesocycle), snapshot: snapshot, catalog: catalog),
                canPlan: !next.saved && analysis.nextBlockOffered(today: moment.today)))
    }

    /// The block after this one: planned and waiting, or offered and as it would be now.
    private func nextBlock(_ state: ReadState, _ moment: Moment) -> ShownBlock? {
        if let waiting = state.analysis?.upcoming { return ShownBlock(mesocycle: waiting, saved: true, current: false) }
        if offered == nil {
            var block = state.snapshot?.offeredNextBlock(sessions: state.sessions)
            block?.createdAt = moment.now
            block?.updatedAt = moment.now
            offered = OfferedBlock(block: block)
        }
        return offered?.block.map { ShownBlock(mesocycle: $0, saved: false, current: false) }
    }

    /// The next one is only planned to look for a slot in it when the slot isn't this one's.
    private func shownBlock(_ id: UUID, _ state: ReadState, _ moment: Moment) -> ShownBlock? {
        guard let mesocycle = state.analysis?.running else { return nil }
        if mesocycle.id == id { return ShownBlock(mesocycle: mesocycle, saved: true, current: true) }
        return nextBlock(state, moment).flatMap { $0.mesocycle.id == id ? $0 : nil }
    }
}

extension LiftAnalysis {
    /// The block running now as it's trained, around its trips: `next`'s, which there's none of for a block without a day. Only to show.
    fileprivate var running: Mesocycle? {
        guard var mesocycle, let block else { return nil }
        mesocycle.block = block
        return mesocycle
    }
}

extension PlannedDay {
    fileprivate func has(_ slotID: UUID) -> Bool { slots.contains { $0.id == slotID } }
}
