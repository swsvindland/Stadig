import BridgeSupport
import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore

// A label's numbers on their way to being a food of the person's own, or a bottle's to the supplement editor. What a panel says and what's to
// be looked at again are FoodDatabase's (`LabelText`, `LabelReview`). Nothing is saved before a person has had it before them, and nothing of
// it is kept here, or in a log line, or in an error's text.

extension MacroApp {
    // MARK: - Calls

    /// Reads a photo of a label (a `MacroLabelPicture`), as `BridgeJSON` of a `MacroLabelOpened`: which way to turn it and read it again, or
    /// what it says, to be checked. Nothing is saved.
    public func readLabelJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let picture: MacroLabelPicture = try Self.decode(requestJSON)
        guard let kind = PackageScan.Kind(rawValue: picture.kind) else { throw .invalidRequest("A label is a food's or a supplement's") }
        let mark = try Self.decimalMark(picture.mark)
        var best = LabelText.BestTurn()
        var next: Int? = 0
        for turn in picture.turns {
            // Past the turn that settled it, one that was sent all the same says nothing.
            guard let asked = next else { break }
            guard turn.turned == asked else { throw .invalidRequest("A picture is read upright, and then turned as it's asked for") }
            next = best.add(LabelText(lines: turn.lines, width: turn.width, height: turn.height), turned: turn.turned)
        }
        if let next { return BridgeJSON.string(MacroLabelOpened(turn: next)) }
        var opened = MacroLabelOpened()
        switch kind {
        case .food:
            // Its name is for the person to type: a label seldom has it.
            let label = ScannedLabel(reading: best.text.nutrition, lines: best.text.lines, suggestedName: nil, brand: nil)
            opened.review = try review(label, barcode: picture.barcode, id: UUID(), mark: mark)
        case .supplement:
            if var facts = SupplementLabel.parse(lines: best.text.lines) {
                let id = UUID()
                (facts.id, facts.name) = ("custom:\(id.uuidString)", "")
                facts.barcode = picture.barcode.flatMap { Barcode.keys(for: $0).first }
                opened.supplement = try editor(on: facts, id: id, mark: mark, moment)
            }
        }
        return BridgeJSON.string(opened)
    }

    /// The review of a label with what's typed by now (a `MacroLabelCheck`), as `BridgeJSON` of a `MacroLabelReview`. Nothing is saved.
    public func labelReviewJSON(requestJSON: String) throws(MacroCoreError) -> String {
        let request: MacroLabelCheck = try Self.decode(requestJSON)
        var draft = request.draft
        try draft.typed.write(with: try Self.decimalMark(request.mark))
        return BridgeJSON.string(MacroLabelReview(draft, try ReadLabel(draft)))
    }

    /// Keeps a label's food as the person's own (a `MacroLabelSave`), and says what came of it as `BridgeJSON` of a `MacroLabelSaved`. Saved
    /// again after more was typed it's the same food, and one they've deleted meanwhile is there again: it's what they have before them.
    public func saveLabelFoodJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroLabelSave = try Self.decode(requestJSON)
        let read = try ReadLabel(request.draft)
        let saved = try once(request.action, moment) { _ throws(MacroCoreError) in
            let name = request.draft.typed.name
            guard let food = read.food else { return MacroLabelSaved(receipt: notSaved([name], moment), refused: read.refused) }
            let stored = try get(CustomFoodRecord.self, id: read.id)
            guard stored?.food != food else { return MacroLabelSaved(receipt: nothing(moment), food: food.id, refused: []) }
            let stamp = try later(than: CustomFoodRecord.self, id: read.id, moment.now)
            let record = CustomFoodRecord(id: read.id, food: food, updatedAt: stamp)
            guard try save([record], moment)[record.id] == .written else {
                return MacroLabelSaved(receipt: notSaved([name], moment), refused: [])
            }
            return MacroLabelSaved(receipt: tracked(.saved, moment), food: food.id, refused: [])
        }
        return BridgeJSON.string(saved)
    }

    // MARK: - What's opened

    /// The review of a food's label as it opens. Nil without a panel.
    func review(_ label: ScannedLabel, barcode: String?, id: UUID, mark: Character) throws(MacroCoreError) -> MacroLabelReview? {
        guard let reading = label.reading else { return nil }
        let fields = LabelReview(label, barcode: barcode).opened { MacroSupplementDraft.text($0, decimals: $1, mark: mark) }
        let draft = MacroLabelDraft(
            id: id.uuidString, reading: MacroLabelReading(reading), barcode: barcode,
            typed: MacroFoodTyped(
                name: fields.name, brand: fields.brand, kcal: fields.kcal, protein: fields.protein, carbs: fields.carbs, fat: fields.fat,
                mark: String(mark)))
        return MacroLabelReview(draft, try ReadLabel(draft))
    }

    /// The supplement editor filled in with a label that isn't in the stack yet.
    func editor(on facts: SupplementFacts, id: UUID, mark: Character, _ moment: Moment) throws(MacroCoreError) -> MacroSupplementEditor {
        let draft = MacroSupplementDraft(
            SupplementDraft(Supplement(id: id, facts: facts, updatedAt: moment.now)), isNew: true, mark: mark)
        return MacroSupplementEditor(draft, try ReadSupplement(draft, over: nil, today: moment.today, now: moment.now))
    }
}

// MARK: - The review

/// A review as it was sent, read.
private struct ReadLabel {
    let id: UUID
    let review: LabelReview
    let fields: LabelReview.Fields
    /// Reads a number typed with the draft's mark. Nil for what isn't one, and for more than anybody eats.
    let number: (String) -> Double?

    init(_ draft: MacroLabelDraft) throws(MacroCoreError) {
        guard let id = UUID(uuidString: draft.id) else { throw .invalidRequest("A label's food is named by a UUID") }
        let typed = draft.typed
        let mark = try MacroApp.decimalMark(typed.mark)
        self.id = id
        review = LabelReview(
            ScannedLabel(reading: try LabelReading(draft.reading), lines: [], suggestedName: nil, brand: nil), barcode: draft.barcode)
        fields = LabelReview.Fields(
            name: typed.name, brand: typed.brand, kcal: typed.kcal, protein: typed.protein, carbs: typed.carbs, fat: typed.fat)
        number = { MacroApp.typedNumber($0, mark: mark) }
    }

    var refused: [String] {
        let refused = Set(review.refused(fields, number: number))
        return MacroFoodField.allCases.map(\.rawValue).filter(refused.contains)
    }

    /// What a save makes of it, or nil when it can't.
    var food: Food? { review.food(fields, id: CustomFoodRecord.foodID(id), number: number) }
}

extension MacroLabelReview {
    fileprivate init(_ draft: MacroLabelDraft, _ read: ReadLabel) {
        let per: MacroReadServing? =
            switch read.review.serving {
            case .serving: nil
            case .named(let measure): MacroReadServing(label: measure, amount: nil)
            case .grams(let grams): MacroReadServing(label: nil, grams: grams, milliliters: nil)
            case .milliliters(let milliliters): MacroReadServing(label: nil, grams: nil, milliliters: milliliters)
            }
        self.init(
            draft: draft, per: per, notes: read.review.notes.map(MacroLabelNote.init), refused: read.refused,
            canSave: read.review.canSave(read.fields, number: read.number))
    }
}

extension MacroLabelNote {
    init(_ note: LabelReview.Note) {
        let (kind, values): (MacroLabelNoteKind, [String]) =
            switch note {
            case .unread(let keys): (.unread, keys)
            case .estimated: (.estimated, [])
            case .dontAddUp: (.dontAddUp, [])
            case .partOverTotal: (.partOverTotal, [])
            case .check: (.check, [])
            }
        self.init(kind: kind.rawValue, values: values)
    }
}

extension MacroFoodTyped {
    /// Writes the numbers anew when the phone's decimal mark isn't theirs any more, as a supplement's (`MacroSupplementDraft.write`).
    fileprivate mutating func write(with mark: Character) throws(MacroCoreError) {
        let was = try MacroApp.decimalMark(self.mark)
        guard was != mark else { return }
        for field in [\MacroFoodTyped.kcal, \.protein, \.carbs, \.fat] {
            self[keyPath: field] = MacroSupplementDraft.anew(self[keyPath: field], from: was, to: mark)
        }
        self.mark = String(mark)
    }
}

// MARK: - The reading there and back

extension MacroLabelReading {
    init(_ reading: LabelReading) {
        let nutrients = reading.nutrients
        var amounts = reading.extras
        for (key, value) in [
            ("kcal", nutrients.kcal), ("protein", nutrients.protein), ("carbs", nutrients.carbs), ("fat", nutrients.fat),
            ("fiber", nutrients.fiber), ("sugar", nutrients.sugar), ("saturatedFat", nutrients.saturatedFat), ("sodium", nutrients.sodium),
        ] {
            amounts[key] = value
        }
        self.init(
            servingLabel: reading.servingLabel, servingGrams: reading.servingGrams, servingMilliliters: reading.servingMilliliters,
            amounts: amounts, estimatedCalories: reading.estimatedCalories, warnings: reading.warnings.map(\.rawValue),
            missing: reading.missing)
    }
}

extension LabelReading {
    init(_ sent: MacroLabelReading) throws(MacroCoreError) {
        var amounts = sent.amounts
        func core(_ key: String) -> Double { amounts.removeValue(forKey: key) ?? 0 }
        func part(_ key: String) -> Double? { amounts.removeValue(forKey: key) }
        let nutrients = Nutrients(
            kcal: core("kcal"), protein: core("protein"), carbs: core("carbs"), fat: core("fat"), fiber: part("fiber"), sugar: part("sugar"),
            saturatedFat: part("saturatedFat"), sodium: part("sodium"))
        let warnings = sent.warnings.compactMap(Warning.init(rawValue:))
        guard warnings.count == sent.warnings.count else { throw .invalidRequest("A label's warning is one there is") }
        self.init(
            servingLabel: sent.servingLabel, servingGrams: sent.servingGrams, servingMilliliters: sent.servingMilliliters,
            nutrients: nutrients, extras: amounts, fieldsRead: sent.amounts.count, estimatedCalories: sent.estimatedCalories,
            warnings: warnings, missing: sent.missing)
    }
}

extension MacroLabelSaved: MacroAnswer {
    var wrote: Bool { receipt.wrote }
    var said: MacroReceiptKind? { receipt.said }

    func again(with status: MacroAppStatus) -> MacroLabelSaved {
        var saved = self
        saved.receipt = receipt.again(with: status)
        return saved
    }
}
