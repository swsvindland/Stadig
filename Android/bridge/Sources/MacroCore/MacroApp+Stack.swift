import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore

// The stack of supplements, and the editor one is typed into (`SupplementEditorScreen.swift`). What's typed is the page's until it's saved:
// nothing of it is kept here, or in a log line, or in an error's text.

extension MacroApp {
    // MARK: - Calls

    /// Everything in the stack, as `BridgeJSON` of a `MacroSupplementsScreen`.
    public func supplementsJSON(nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let records = try records(at: moment)
        return BridgeJSON.string(MacroSupplementsScreen(records, status: status(moment)))
    }

    /// The editor on a supplement, on a new one, or on what's been typed by now (a `MacroSupplementEditorRequest`), as `BridgeJSON` of a
    /// `MacroSupplementEditorScreen`. Nothing is saved.
    public func supplementEditorJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroSupplementEditorRequest = try Self.decode(requestJSON)
        return BridgeJSON.string(MacroSupplementEditorScreen(editor: try editor(request, moment)))
    }

    /// Saves a supplement (a `MacroSupplementSave`), as `BridgeJSON` of a `MacroReceipt`: "saved", which the page shows. It's put on the
    /// store's own copy, so a label's barcode, id and source stay. What can't be saved yet is `.invalidRequest`, one that's as it was
    /// "nothing", and one that's gone "tooLate".
    ///
    /// A new one turns supplements on, as on iOS: somebody who adds one wants them. That's saved first and stays saved: stopped after it,
    /// there's a tab with nothing in it, and the same request goes on from there. The other way round, somebody who had them off would have a
    /// supplement that no page shows.
    public func saveSupplementJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroSupplementSave = try Self.decode(requestJSON)
        let action = try Self.actionID(request.action)
        let stored = try get(Supplement.self, id: try Self.recordID(request.draft.id))
        let read = try ReadSupplement(request.draft, over: stored, today: moment.today, now: moment.now)
        guard read.canSave else { throw .invalidRequest("A supplement has a name, a time of day and numbers that can be read") }
        var supplement = read.draft.tidied
        // Not for the same tap again: they may have been turned off since.
        if request.draft.isNew, stored == nil, actions.answered(action) == nil {
            guard try putSettings(moment, { $0.tracksSupplements = true }) else {
                return BridgeJSON.string(notSaved([supplement.name], moment))
            }
        }
        let receipt = try once(request.action, moment) { _ throws(MacroCoreError) in
            guard stored != nil || request.draft.isNew else { return tooLate(moment) }
            guard supplement != stored else { return nothing(moment) }
            supplement.updatedAt = try later(than: Supplement.self, id: supplement.id, moment.now)
            guard try save([supplement], moment)[supplement.id] == .written else { return notSaved([supplement.name], moment) }
            return tracked(.saved, moment)
        }
        return BridgeJSON.string(receipt)
    }

    /// Pauses a supplement or takes it up again (a `MacroSupplementPause`), as `BridgeJSON` of a `MacroReceipt`: "nothing" for how it is
    /// already, and "tooLate" for one that's gone. The rest of it stays as it's stored, lines that no save would keep included.
    public func pauseSupplementJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroSupplementPause = try Self.decode(requestJSON)
        let id = try Self.recordID(request.id)
        let receipt = try once(request.action, moment) { _ throws(MacroCoreError) in
            guard var supplement = try get(Supplement.self, id: id) else { return tooLate(moment) }
            guard supplement.paused != request.paused else { return nothing(moment) }
            supplement.paused = request.paused
            supplement.updatedAt = try later(than: Supplement.self, id: id, moment.now)
            guard try save([supplement], moment)[id] == .written else { return notSaved([supplement.name], moment) }
            return tracked(.saved, moment)
        }
        return BridgeJSON.string(receipt)
    }

    /// Takes a supplement out of the stack (a `MacroSupplementRemove`), as `BridgeJSON` of a `MacroReceipt`. The doses that were taken stay,
    /// and go on counting on their days: each has its own amounts.
    public func removeSupplementJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroSupplementRemove = try Self.decode(requestJSON)
        let id = try Self.recordID(request.id)
        let receipt = try once(request.action, moment) { _ throws(MacroCoreError) in
            guard try get(Supplement.self, id: id) != nil else { return nothing(moment) }
            try delete(Supplement.self, ids: [id], moment)
            return tracked(.saved, moment)
        }
        return BridgeJSON.string(receipt)
    }

    // MARK: - The editor

    /// The editor on one that's in the stack.
    func editor(on stored: Supplement, mark: Character, _ moment: Moment) throws(MacroCoreError) -> MacroSupplementEditor {
        let draft = MacroSupplementDraft(SupplementDraft(stored), isNew: false, mark: mark)
        return MacroSupplementEditor(draft, try ReadSupplement(draft, over: stored, today: moment.today, now: moment.now))
    }

    private func editor(_ request: MacroSupplementEditorRequest, _ moment: Moment) throws(MacroCoreError) -> MacroSupplementEditor? {
        func read(_ draft: MacroSupplementDraft, _ stored: Supplement?) throws(MacroCoreError) -> ReadSupplement {
            try ReadSupplement(draft, over: stored, today: moment.today, now: moment.now)
        }
        let mark = try Self.decimalMark(request.mark)
        switch (request.id, request.start, request.draft, request.edit) {
        case (nil, let start, nil, nil): return try newSupplement(start, mark: mark, moment)
        case (let id?, nil, nil, nil):
            guard let stored = try get(Supplement.self, id: try Self.recordID(id)) else { return nil }
            return try editor(on: stored, mark: mark, moment)
        case (nil, nil, var draft?, let edit):
            let stored = try get(Supplement.self, id: try Self.recordID(draft.id))
            guard stored != nil || draft.isNew else { return nil }
            try draft.write(with: mark)
            if let edit { try draft.apply(edit, try read(draft, stored)) }
            let read = try read(draft, stored)
            // What the fields don't show: from when a dose counts.
            for (place, dose) in read.draft.supplement.doses.enumerated() { draft.doses[place].days = MacroDoseDays(dose.days) }
            return MacroSupplementEditor(draft, read)
        default: throw .invalidRequest("The editor opens on a supplement, on a new one, or on a draft of either")
        }
    }
}

// MARK: - The stack

extension MacroSupplementsScreen {
    init(_ records: MacroRecords, status: MacroAppStatus) {
        let stack = SupplementStack(records.supplements)
        self.init(
            today: status.today, revision: status.revision, analysis: status.analysis, isOn: records.tracksSupplements, count: stack.count,
            pausedCount: stack.paused.count, active: stack.active.map(MacroStackItem.init), paused: stack.paused.map(MacroStackItem.init))
    }
}

extension MacroStackItem {
    init(_ supplement: Supplement) {
        let facts = supplement.facts
        self.init(
            id: supplement.id.uuidString, name: supplement.name, brand: facts.brand, form: facts.form.rawValue,
            schedule: supplement.schedule.map { MacroSchedule($0, of: facts.unit) }, paused: supplement.paused)
    }
}

extension MacroSchedule {
    init(_ schedule: SupplementSchedule, of unit: String) {
        self.init(
            serving: MacroServing(schedule.count, of: unit), times: schedule.times.map { $0.label.lowercased() },
            days: schedule.days == .everyDay ? nil : schedule.days.label.lowercased())
    }
}
