import BridgeSupport
import Foundation
import LiftEngine
import SystemCore

// Body and the tape. The facts are `BodyFacts`' and the analysis', and the change is the standings' own, so a score says the same here, on
// Progress and on Today. Asking for the page changes nothing a person made, as `planJSON` says.

extension LiftApp {
    /// Body, as `BridgeJSON` of a `BodyScreen`.
    public func bodyJSON(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try restoreLive(moment)
        return BridgeJSON.string(BodyScreen(try current(moment), photos: try photoCount(), today: moment.today))
    }

    /// Counted by their ids: a photo is too big to read for that.
    private func photoCount() throws(LiftCoreError) -> Int {
        do {
            return try database.ids(ProgressPhoto.self).count
        } catch {
            throw LiftCoreError(error)
        }
    }

    /// The tape's sheet after a `MeasurementRequest`, as `BridgeJSON` of a `MeasurementScreen`: a check-in opened, a size typed, and saved
    /// when the request says so and there's something to save. Deleting one is `recordAnswerJSON`'s.
    public func measurementJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MeasurementRequest = try Self.decode(requestJSON)
        try restoreLive(moment)
        let state = try current(moment)
        let units = state.profile?.units ?? UnitPreference()
        guard let draft = request.draft else {
            guard !request.save, request.changed == nil else { throw .invalidRequest("There's no check-in to change or save") }
            let opened = try openedMeasurements(request.id, state, moment)
            measurementRefusals = nil
            let kept = request.id == nil ? nil : opened
            return BridgeJSON.string(
                MeasurementScreen(
                    opened, opened: kept.map(MeasurementOpenedView.init), stored: kept, refusals: Refusals(), units: units, today: moment.today,
                    weightFromHealth: readsFromHealth(.weight), done: nil))
        }
        let id = try Self.id(draft.id, "check-in")
        let stored = state.measurements.first { $0.id == id }
        var measurements = try draft.measurements(over: stored, id: id, today: moment.today)
        // Another check-in's are none of this one's.
        var refusals = measurementRefusals.flatMap { $0.id == id ? $0.refusals : nil } ?? Refusals()
        if let changed = request.changed {
            let field: MeasurementField = try Self.named(changed, "size")
            guard let text = request.text?.trimmingCharacters(in: .whitespacesAndNewlines) else {
                throw .invalidRequest("What was typed says so, if only nothing")
            }
            refusals.changed(RefusedNumber(field), refused: field.read(text, into: &measurements, opened: draft.opened, units), now: moment.now)
        }
        let saves = request.save && !refusals.hold(now: moment.now) && !measurements.isEmpty
        // Kept ahead of the save, which can fail: a number put right along with it stays so, and the next Save isn't held for the old one.
        measurementRefusals = DraftRefusals(id: id, refusals: refusals)
        if saves {
            let changed = draft.changes(in: measurements, over: stored)
            // One that changes nothing is done with, as one asked for again does. So is one that would leave nothing in the check-in, what
            // the sheet shows of it having been taken away elsewhere.
            if changed != stored, !changed.isEmpty, try !isDeleted(id) {
                try save([MeasurementRecord(changed, updatedAt: moment.now)])
                let stamp = copies[MeasurementRecord.kind]?[id] ?? moment.now
                saveToHealth(MeasurementRecord(changed, updatedAt: stamp), was: stored?.bodyFatPercent, moment)
                keepWaiting()
            }
        }
        return BridgeJSON.string(
            MeasurementScreen(
                measurements, opened: draft.opened, stored: stored, refusals: refusals, units: units, today: moment.today,
                weightFromHealth: readsFromHealth(.weight), done: saves ? status(moment) : nil))
    }

    /// Whether the check-in is deleted. A Save sent before that was answered would put it back, over its Undo.
    private func isDeleted(_ id: UUID) throws(LiftCoreError) -> Bool {
        do {
            return try database.deletedIDs(MeasurementRecord.self).contains(id)
        } catch {
            throw LiftCoreError(error)
        }
    }

    /// The check-in a sheet opens on: one by its id, or a new one of today.
    private func openedMeasurements(_ id: String?, _ state: ReadState, _ moment: Moment) throws(LiftCoreError) -> BodyMeasurements {
        guard let id else { return BodyMeasurements(day: moment.today) }
        let known = try Self.id(id, "check-in")
        guard let measurements = state.measurements.first(where: { $0.id == known }) else { throw .invalidRequest("No check-in '\(id)'") }
        return measurements
    }
}
