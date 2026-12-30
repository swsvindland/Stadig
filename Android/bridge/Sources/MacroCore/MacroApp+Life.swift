import BridgeSupport
import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords

// The finish line, and the days the person is away, ill or short of time: the sheets that Plan opens for them. What a line can be set to
// is NutritionEngine's (`FinishWaist`), and so is which periods are started and listed here (`MacroLifeModes`). How a period's dates
// follow each other is SystemCore's (`LifeModePeriod`). Each is saved by `change`, once, over the store's own copy.

extension MacroApp {
    // MARK: The finish line

    /// The finish line's sheet as it opens and after a key (a `MacroFinishLineRequest`), as `BridgeJSON` of a `MacroFinishLineScreen`.
    /// `.invalidRequest` where there's no line to set, so no row that opens it.
    public func finishLineJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroFinishLineRequest = try Self.decode(requestJSON)
        let (records, analysed) = try analysed(at: moment)
        guard let line = MacroFinishLine(records, analysed.analysis) else { throw .invalidRequest("There's no finish line to set") }
        let waist = FoodUnits.parseCount(request.text ?? line.waist)
        let unit = try Self.length(line.unit)
        return BridgeJSON.string(MacroFinishLineScreen(line: line, canSave: waist.map { FinishWaist.accepts($0, in: unit) } ?? false))
    }

    /// Sets the finish line, or goes back to the default (a `MacroFinishLineSave`), as `BridgeJSON` of a `MacroPlanResult`. `nothing` is
    /// for the line that's set already. A waist that nobody has is `.invalidRequest`.
    public func saveFinishLineJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroFinishLineSave = try Self.decode(requestJSON)
        let unit = try Self.length(request.unit)
        var typed: Double?
        if let text = request.text {
            // What it was isn't said: what's refused ends in the log.
            guard let waist = FoodUnits.parseCount(text), FinishWaist.accepts(waist, in: unit) else {
                throw .invalidRequest("That waist can't be a finish line")
            }
            typed = waist
        }
        let asked = "\(#function) \(typed.map { "\($0) \(unit.rawValue)" } ?? "the default")"
        return BridgeJSON.string(
            try change(request.action, asked: asked, moment) { () throws(MacroCoreError) in
                guard var profile = MacroReading.profile(try all(ProfileRecord.self)) else { return .changed }
                profile.units.length = unit
                let own = typed.flatMap { FinishWaist.kept($0, profile: profile) }
                guard MacroReading.settings(try all(MacroSettings.self)).finishWaistCm != own else { return .nothing }
                return .steps(PlanSteps([.finishLine(own)], on: moment.today))
            })
    }

    private static func length(_ symbol: String) throws(MacroCoreError) -> LengthUnit {
        guard let unit = LengthUnit.allCases.first(where: { $0.symbol == symbol }) else { throw .invalidRequest("There's no length in '\(symbol)'") }
        return unit
    }

    // MARK: Life modes

    /// A life mode's sheet as it opens and after a change to it (a `MacroLifeRequest`), as `BridgeJSON` of a `MacroLifeAnswer`. Nothing is
    /// saved. It has no screen for a period that isn't there any more.
    public func lifeModeJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroLifeRequest = try Self.decode(requestJSON)
        return BridgeJSON.string(MacroLifeAnswer(screen: try screen(for: request, moment)))
    }

    private func screen(for request: MacroLifeRequest, _ moment: Moment) throws(MacroCoreError) -> MacroLifeScreen? {
        if let draft = request.draft {
            let stored = try storedLife(draft.id)
            guard stored?.isDeleted != true, var period = try draft.period(over: stored, moment) else { return nil }
            if let moved = request.moved {
                switch (MacroLifeDate(rawValue: moved), period.end) {
                case (.start, _): period.moveStart(to: period.start)
                case (.end, let end?): period.moveEnd(to: end)
                case (.end, nil), (nil, _): throw .invalidRequest("There's no date '\(moved)' that was picked")
                }
            }
            return MacroLifeScreen(period, choice: draft.choice, openEnded: draft.openEnded, isNew: stored == nil, moment)
        }
        if let id = request.id {
            guard let stored = try storedLife(id), !stored.isDeleted else { return nil }
            return MacroLifeScreen(stored, choice: nil, openEnded: stored.end == nil, isNew: false, moment)
        }
        guard let choice = request.choice, let mode = MacroLifeModes(rawValue: choice) else {
            throw .invalidRequest("There's no life mode '\(request.choice ?? "missing")' to start")
        }
        let started = mode.period(from: moment.today, id: UUID(), now: moment.now)
        return MacroLifeScreen(started, choice: choice, openEnded: started.end == nil, isNew: true, moment)
    }

    /// The store's copy of a period. A deleted one is still there, as the copy that says so (`LifeModePeriod.deletedAt`), and `records` has
    /// only the rest.
    private func storedLife(_ id: String) throws(MacroCoreError) -> LifeModePeriod? {
        guard let id = UUID(uuidString: id) else { throw .invalidRequest("A life mode's id is a UUID") }
        return try get(LifeModeRecord.self, id: id)?.period
    }

    /// Saves, ends or deletes a life mode (a `MacroLifeSave`), as `BridgeJSON` of a `MacroPlanResult`. Only its dates are the sheet's: the
    /// rest of a period that's there stays as the store has it, the dials of a crunch made in Stadig Lift too. `nothing` is for one that
    /// has been deleted, which stays deleted. Dates that can't be are `.invalidRequest`.
    public func saveLifeModeJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroLifeSave = try Self.decode(requestJSON)
        guard let kind = MacroLifeSaveKind(rawValue: request.kind) else { throw .invalidRequest("There's no '\(request.kind)' for a life mode") }
        let draft = request.draft
        let asked = "\(#function) \(kind.rawValue) \(draft.id) \(draft.start) \(draft.end ?? "-") \(draft.openEnded)"
        return BridgeJSON.string(
            try change(request.action, asked: asked, moment) { () throws(MacroCoreError) in
                let stored = try storedLife(draft.id)
                guard stored?.isDeleted != true, var period = try draft.period(over: stored, moment) else { return .nothing }
                switch kind {
                case .save:
                    period = period.edited(openEnded: draft.openEnded)
                case .endToday:
                    guard stored != nil else { return .nothing }
                    guard MacroLifeModes.canEndToday(period, today: moment.today) else { return .changed }
                    period.moveEnd(to: moment.today)
                case .delete:
                    guard let stored else { return .nothing }
                    return .steps(PlanSteps([.life(stored.deleted(at: moment.now))], on: moment.today))
                }
                guard period.isValid else { throw .invalidRequest("Those dates can't be a life mode's") }
                return .steps(PlanSteps([.life(period)], on: moment.today))
            })
    }
}

/// The two dates of a period.
enum MacroLifeDate: String, CaseIterable { case start, end }

// MARK: - As Kotlin receives them

extension MacroFinishLine {
    /// Nil where there's none to show or set (`MacroAnalysis.finishWaist`).
    init?(_ records: MacroRecords, _ analysis: MacroAnalysis?) {
        guard let profile = records.profile, let waist = analysis?.finishWaist(own: records.settings.finishWaistCm, profile: profile) else {
            return nil
        }
        let standard = FinishWaist(own: nil, profile: profile)
        self.init(waist: waist.written, unit: waist.unit.symbol, isDefault: waist.isDefault, standard: standard.written)
    }
}

extension FinishWaist {
    /// "83", "82.5", "32.75".
    fileprivate var written: String { rounded(value, decimals: 0...2) }
}

extension MacroLifeRow {
    init(_ period: LifeModePeriod) {
        self.init(id: period.id.uuidString, kind: period.kind.name, label: period.kind.label, end: period.end?.iso)
    }
}

extension MacroLifeDraft {
    /// The period the draft says: the one that's `stored` with the draft's dates, or a new one of its kind. Nil when it's neither.
    fileprivate func period(over stored: LifeModePeriod?, _ moment: MacroApp.Moment) throws(MacroCoreError) -> LifeModePeriod? {
        guard let id = UUID(uuidString: id) else { throw .invalidRequest("A life mode's id is a UUID") }
        let first = try MacroApp.day(start, moment)
        var period: LifeModePeriod
        if let stored {
            period = stored
        } else if let choice {
            guard let mode = MacroLifeModes(rawValue: choice) else { throw .invalidRequest("There's no life mode '\(choice)' to start") }
            period = mode.period(from: first, id: id, now: moment.now)
        } else {
            return nil
        }
        period.start = first
        period.end = try end.map { iso throws(MacroCoreError) in try MacroApp.day(iso, moment) }
        return period
    }
}

extension MacroLifeScreen {
    fileprivate init(_ period: LifeModePeriod, choice: String?, openEnded: Bool, isNew: Bool, _ moment: MacroApp.Moment) {
        let edited = period.edited(openEnded: openEnded)
        self.init(
            draft: MacroLifeDraft(
                id: period.id.uuidString, choice: choice, start: period.start.iso, end: period.end?.iso, openEnded: edited.end == nil),
            kind: period.kind.name, label: period.kind.label, isNew: isNew, allowsOpenEnd: period.kind.allowsOpenEnd,
            until: period.editorEnd.iso, canSave: edited.isValid,
            canEndToday: !isNew && MacroLifeModes.canEndToday(period, today: moment.today))
    }
}

extension LifeModeKind {
    /// The kind without what it holds, as the contract names it.
    var name: String {
        switch self {
        case .vacation: "vacation"
        case .crunch: "crunch"
        case .injury: "injury"
        case .illness: "illness"
        }
    }
}
