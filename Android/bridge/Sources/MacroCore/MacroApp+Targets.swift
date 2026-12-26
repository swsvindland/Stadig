import BridgeSupport
import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords

// The person's own targets, set on Plan or at the end of setup in place of the plan's. What the sheet makes of what's typed, why numbers
// can't be saved, and what setting them or going back saves are NutritionEngine's (`TargetsDraft`, `OwnTargets`, `CheckInSaves.own`).

extension MacroApp {
    /// The targets sheet as it opens and after each change to it (a `MacroTargetsRequest`), as `BridgeJSON` of a `MacroTargetsScreen`.
    /// Nothing is saved. With setup's answers the store isn't read either.
    public func targetsJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroTargetsRequest = try Self.decode(requestJSON)
        let beside: TargetsBeside
        if let setup = request.setup {
            beside = try TargetsBeside(setup, moment)
        } else {
            guard let analysis = try analysed(at: moment).analysed.analysis else { throw .invalidRequest("There are no targets before setup") }
            beside = TargetsBeside(analysis)
        }
        var typing = try TypedTargets(request.draft, or: beside.opening)
        if let edit = request.edit { try typing.make(edit, beside: beside.reference) }
        return BridgeJSON.string(MacroTargetsScreen(typing, beside: beside))
    }

    /// Puts the person's own targets in force from today, or goes back to the plan's (a `MacroTargetsSave`), as `BridgeJSON` of a
    /// `MacroPlanResult`. Either way the week's check-in has been seen to and is put away, but for going back in the assessment, which only
    /// takes theirs away. Going back when they aren't on is `nothing`. Numbers the sheet can't save (`OwnTargets.problem`) are
    /// `.invalidRequest`.
    ///
    /// When it throws, some of it may be saved already (`change`): send the same request to finish.
    public func saveTargetsJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroTargetsSave = try Self.decode(requestJSON)
        let numbers = try request.numbers.map(Self.targets)
        let asked = "\(#function) \(request.numbers.map { "\($0.kcal) \($0.protein) \($0.carbs) \($0.fat)" } ?? "the plan's")"
        return BridgeJSON.string(
            try change(request.action, asked: asked, moment) { () throws(MacroCoreError) in
                let (records, analysed) = try analysed(at: moment, settling: true)
                guard let analysis = analysed.analysis else { return .changed }
                if let numbers {
                    return .steps(
                        PlanSteps([.ownTargets(OwnTargets.record(numbers, analysis, today: moment.today)), .putWeekAway], on: moment.today))
                }
                switch OwnTargets.back(analysis, checkIns: records.checkIns, today: moment.today) {
                case .save(let checkIn): return .steps(PlanSteps([.ownTargets(checkIn), .putWeekAway], on: moment.today))
                case .remove(let ids): return .steps(PlanSteps([.withoutOwnTargets(ids)], on: moment.today))
                case .nothing: return .nothing
                }
            })
    }

    /// The numbers sent, when they're ones that can be saved. Which they were isn't said: what's refused ends in the log.
    static func targets(_ sent: MacroTargetNumbers) throws(MacroCoreError) -> MacroTargets {
        let numbers = MacroTargets(sent)
        guard [numbers.protein, numbers.carbs, numbers.fat].allSatisfy({ $0 >= 0 }), OwnTargets.problem(numbers) == nil else {
            throw .invalidRequest("Those targets can't be saved")
        }
        return numbers
    }
}

// MARK: - The sheet

/// The numbers beside the sheet's, and what it opens with.
private struct TargetsBeside {
    var reference: MacroTargets
    var source: OwnTargets.Source
    var opening: MacroTargets
    var canGoBack: Bool

    init(_ analysis: MacroAnalysis) {
        reference = analysis.planNumbers
        source = analysis.planSource
        opening = analysis.own?.numbers ?? analysis.planNumbers
        canGoBack = analysis.own != nil
    }

    init(_ setup: MacroOnboardingAnswers, _ moment: MacroApp.Moment) throws(MacroCoreError) {
        reference = try OnboardingRecords(setup, now: moment.now).startingPoint(today: moment.today).targets
        source = .startingPoint
        opening = reference
        canGoBack = false
    }
}

/// The draft as it's changed, with the field someone is in.
private struct TypedTargets {
    var draft: TargetsDraft
    var field: TargetsDraft.Field?
    var text: String?

    init(_ sent: MacroTargetsDraft?, or opening: MacroTargets) throws(MacroCoreError) {
        draft = TargetsDraft(sent.map { MacroTargets($0.numbers) } ?? opening, base: sent?.base.map(MacroTargets.init))
        field = try sent?.field.map(Self.field)
        text = sent?.text
    }

    mutating func make(_ edit: MacroTargetsEdit, beside reference: MacroTargets) throws(MacroCoreError) {
        guard let kind = MacroTargetsEditKind(rawValue: edit.kind) else { throw .invalidRequest("Targets can't be changed by '\(edit.kind)'") }
        let edited = try edit.field.map(Self.field)
        switch (kind, edited) {
        case (.enter, let edited?):
            field = edited
            text = String(Int(whole: draft.value(edited)))
        case (.type, let edited?):
            field = edited
            text = edit.text ?? ""
            draft.type(text ?? "", in: edited, read: FoodUnits.parseCount)
        case (.nudge, let edited?):
            leave()
            draft.nudge(edited, by: Double(edit.direction))
        case (.leave, _):
            leave()
        case (.reference, _):
            leave()
            draft.start(from: reference)
        case (.enter, nil), (.type, nil), (.nudge, nil):
            throw .invalidRequest("There's no field to change")
        }
    }

    /// The field's number shows again as the draft has it.
    private mutating func leave() {
        field = nil
        text = nil
    }

    private static func field(_ raw: String) throws(MacroCoreError) -> TargetsDraft.Field {
        guard let field = TargetsDraft.Field(rawValue: raw) else { throw .invalidRequest("Targets have no '\(raw)'") }
        return field
    }
}

extension MacroTargets {
    init(_ sent: MacroTargetNumbers) { self.init(kcal: sent.kcal, protein: sent.protein, carbs: sent.carbs, fat: sent.fat) }
}

extension MacroTargetNumbers {
    init(_ numbers: MacroTargets) { self.init(kcal: numbers.kcal, protein: numbers.protein, carbs: numbers.carbs, fat: numbers.fat) }
}

extension MacroWholeTargets {
    init(_ numbers: MacroTargets) {
        self.init(
            kcal: Int(whole: numbers.kcal), protein: Int(whole: numbers.protein), carbs: Int(whole: numbers.carbs), fat: Int(whole: numbers.fat))
    }
}

extension OnboardingRecords {
    /// The formula's first guess, which the person's own targets at the end of setup are set beside.
    func startingPoint(today: Day) throws(MacroCoreError) -> StartingPoint {
        guard let point = MacroOnboarding.startingPoint(profile: profile, weightKg: weightKg, today: today) else {
            throw .invalidRequest("There's no starting point without a weight")
        }
        return point
    }
}

extension MacroTargetsScreen {
    fileprivate init(_ typed: TypedTargets, beside: TargetsBeside) {
        let draft = typed.draft
        let shares = draft.numbers.shares
        func field(_ field: TargetsDraft.Field) -> MacroTargetsField {
            let share: Double? =
                switch field {
                case .kcal: nil
                case .protein: shares.protein
                case .carbs: shares.carbs
                case .fat: shares.fat
                }
            return MacroTargetsField(
                id: field.rawValue, amount: Int(whole: draft.value(field)), share: share, percent: share.map { Int(whole: $0 * 100) })
        }
        self.init(
            draft: MacroTargetsDraft(
                numbers: MacroTargetNumbers(draft.numbers), base: draft.base.map(MacroTargetNumbers.init), field: typed.field?.rawValue,
                text: typed.text),
            fields: TargetsDraft.Field.allCases.map(field), problem: draft.problem, reference: MacroWholeTargets(beside.reference),
            source: beside.source.rawValue, gap: Int(whole: draft.gap(from: beside.reference)), canStartFrom: draft.numbers != beside.reference,
            canSave: draft.problem == nil, canGoBack: beside.canGoBack)
    }
}
