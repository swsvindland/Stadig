import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore

// The supplement editor between the text in its fields and NutritionEngine's `SupplementDraft`, which has the rules: what a line counts as, the
// steps of a dose, the time a new one gets, and what's kept.

/// A draft as it was sent, read.
struct ReadSupplement {
    var draft: SupplementDraft
    /// The lines whose amount is something, and not a number.
    let unread: Set<Int>
    let servingReads: Bool

    /// What can't be read holds it: saved without, a line would go, or the label's amounts be for another serving than it says.
    var canSave: Bool { draft.canSave && servingReads && unread.isEmpty }

    /// `typed` over `stored`, or over a blank one for what's new. A number that's as the editor opened with it keeps what's stored, which may
    /// have more decimals than are shown. A new one's are all shown, also when it's saved again.
    init(_ typed: MacroSupplementDraft, over stored: Supplement?, today: Day, now: Date) throws(MacroCoreError) {
        let mark = try MacroApp.decimalMark(typed.mark)
        func number(_ text: String, opened: Double?) -> Double? {
            guard let value = TypedNumber.amount(text, decimalMark: mark) else { return nil }
            guard !typed.isNew else { return value }
            return opened.map { value == Double(MacroSupplementDraft.text($0)) ? $0 : value } ?? value
        }
        let id = try MacroApp.recordID(typed.id)
        // Each line and dose is known by its own, and the lines' go on from the last.
        let (lineIDs, doseIDs) = (Set(typed.lines.map(\.id)), Set(typed.doses.map(\.id)))
        guard lineIDs.count == typed.lines.count, doseIDs.count == typed.doses.count,
            (lineIDs.union([typed.nextLine])).allSatisfy({ (0...1_000_000).contains($0) })
        else { throw .invalidRequest("A draft's lines and doses have ids of their own") }
        var supplement = stored ?? SupplementDraft.new(id: id, now: now).supplement
        if stored == nil, let origin = typed.origin { try supplement.facts.take(origin) }
        let was = supplement.facts
        let serving = number(typed.serving, opened: was.servingCount)
        supplement.facts.name = typed.name
        let brand = typed.brand.trimmingCharacters(in: .whitespacesAndNewlines)
        supplement.facts.brand = brand.isEmpty ? nil : brand
        supplement.facts.servingCount = serving ?? 1
        supplement.facts.unit = typed.unit
        var doses: [Dose] = []
        for dose in typed.doses { doses.append(try Dose(dose, today: today)) }
        // Without a weekday it's never due, and the sheet they're chosen in has no Done. One that's stored so is opened, to put it right.
        let never = { (dose: Dose) in dose.days == .weekdays([]) }
        guard !doses.contains(where: never) || supplement.doses.contains(where: never) else { throw .invalidRequest("A dose is on some weekday") }
        supplement.doses = doses
        supplement.paused = typed.paused
        var unread: Set<Int> = []
        let lines = typed.lines.map { line in
            let amount = number(line.amount, opened: was.ingredients.indices.contains(line.id) ? was.ingredients[line.id].amount : nil)
            if amount == nil, !line.amount.allSatisfy(\.isWhitespace) { unread.insert(line.id) }
            return SupplementDraft.Line(id: line.id, name: line.name, amount: amount, unit: line.unit)
        }
        draft = SupplementDraft(supplement, lines: lines, nextLine: typed.nextLine)
        self.unread = unread
        servingReads = serving != nil
    }
}

extension SupplementFacts {
    /// Where a label came from, which a supplement keeps for as long as it's in the stack.
    fileprivate mutating func take(_ origin: MacroLabelOrigin) throws(MacroCoreError) {
        guard let source = Source(rawValue: origin.source) else { throw .invalidRequest("A label is from somewhere there is") }
        (id, self.source, barcode) = (origin.id, source, origin.barcode)
    }
}

extension MacroSupplementDraft {
    /// The editor as it opens, its numbers with the phone's decimal mark. A new one's have all their decimals, since they're nowhere else:
    /// for one in the stack, `ReadSupplement` knows what's stored.
    init(_ draft: SupplementDraft, isNew: Bool, mark: Character) {
        let (supplement, facts) = (draft.supplement, draft.supplement.facts)
        // Two of one id, from a damaged file, couldn't be told apart: the second gets its own.
        var ids: Set<UUID> = []
        let doses = supplement.doses.map { ids.insert($0.id).inserted ? $0 : Dose(time: $0.time, count: $0.count, days: $0.days) }
        let decimals = isNew ? 15 : 3
        let hasLabel = isNew && (facts.source != .custom || facts.barcode != nil)
        self.init(
            id: supplement.id.uuidString, isNew: isNew, name: facts.name, brand: facts.brand ?? "",
            serving: Self.text(facts.servingCount, decimals: decimals, mark: mark), unit: facts.unit,
            lines: draft.lines.map { line in
                MacroLineDraft(
                    id: line.id, name: line.name, amount: line.amount.map { Self.text($0, decimals: decimals, mark: mark) } ?? "",
                    unit: line.unit)
            }, nextLine: draft.nextLine, doses: doses.map(MacroDoseDraft.init), paused: supplement.paused, showsAll: false, mark: String(mark),
            origin: hasLabel ? MacroLabelOrigin(id: facts.id, source: facts.source.rawValue, barcode: facts.barcode) : nil)
    }

    /// Writes the numbers anew, all of them together, when the phone's decimal mark isn't theirs any more: its language was changed with the
    /// editor open. "1,000" typed after that would be read as one. What isn't a number stays as it was typed, and goes on holding Save.
    mutating func write(with mark: Character) throws(MacroCoreError) {
        let was = try MacroApp.decimalMark(self.mark)
        guard was != mark else { return }
        serving = Self.anew(serving, from: was, to: mark)
        for place in lines.indices { lines[place].amount = Self.anew(lines[place].amount, from: was, to: mark) }
        self.mark = String(mark)
    }

    /// A number typed with one decimal mark, written with another. What isn't one stays as it was typed.
    static func anew(_ text: String, from was: Character, to mark: Character) -> String {
        TypedNumber.amount(text, decimalMark: was).map { Self.text($0, decimals: 15, mark: mark) } ?? text
    }

    /// A label's number to type over, to three decimals as iOS's fields have it, or to as many as there are of what was typed.
    static func text(_ value: Double, decimals: Int = 3, mark: Character = ".") -> String {
        String(rounded(value, decimals: 0...decimals).map { $0 == "." ? mark : $0 })
    }

    /// Does what a button of the editor does. Only what it's about changes: the words in the fields are the page's.
    mutating func apply(_ edit: MacroSupplementEdit, _ read: ReadSupplement) throws(MacroCoreError) {
        var draft = read.draft
        switch (MacroSupplementEditKind(rawValue: edit.kind), edit.id) {
        case (.addLine, nil):
            draft.addLine()
            for line in draft.lines.dropFirst(lines.count) { lines.append(MacroLineDraft(id: line.id, name: line.name, amount: "", unit: line.unit)) }
            // It's the last, and the one to type in.
            (nextLine, showsAll) = (draft.nextLine, true)
        case (.addTime, nil):
            draft.addTime()
            doses = draft.supplement.doses.map(MacroDoseDraft.init)
        case (.more, let id?): try step(id, SupplementDraft.count(after:unit:))
        case (.less, let id?): try step(id, SupplementDraft.count(before:unit:))
        default: throw .invalidRequest("A supplement's editor adds a line or a time, or has more or less of a dose")
        }
    }

    private mutating func step(_ id: String, _ next: (Double, String) -> Double?) throws(MacroCoreError) {
        guard let place = doses.firstIndex(where: { $0.id == id }) else { throw .invalidRequest("The dose to step isn't in the draft") }
        doses[place].count = next(doses[place].count, unit) ?? doses[place].count
    }
}

extension MacroDoseDraft {
    init(_ dose: Dose) { self.init(id: dose.id.uuidString, time: dose.time.rawValue, count: dose.count, days: MacroDoseDays(dose.days)) }
}

extension MacroDoseDays {
    init(_ days: DoseDays) {
        let (kind, weekdays, from): (MacroDoseDaysKind, [Weekday], Day?) =
            switch days {
            case .everyDay: (.everyDay, [], nil)
            case .weekdays(let days): (.weekdays, days.sorted(), nil)
            case .everyOtherDay(let from): (.everyOtherDay, [], from)
            case .trainingDays: (.trainingDays, [], nil)
            case .restDays: (.restDays, [], nil)
            }
        self.init(kind: kind.rawValue, weekdays: weekdays.map(\.rawValue), from: from?.iso)
    }
}

extension Dose {
    /// The most of one there can be in a record: what's stored is held to it as well.
    private static let most = 1_000_000.0

    fileprivate init(_ dose: MacroDoseDraft, today: Day) throws(MacroCoreError) {
        guard let time = DoseTime(rawValue: dose.time), (0...Self.most).contains(dose.count) else {
            throw .invalidRequest("A dose is so many at a time of day")
        }
        self.init(id: try MacroApp.recordID(dose.id), time: time, count: dose.count, days: try DoseDays(dose.days, today: today))
    }
}

extension DoseDays {
    fileprivate init(_ days: MacroDoseDays, today: Day) throws(MacroCoreError) {
        switch (MacroDoseDaysKind(rawValue: days.kind), days.weekdays, days.from) {
        case (.everyDay, [], nil): self = .everyDay
        case (.trainingDays, [], nil): self = .trainingDays
        case (.restDays, [], nil): self = .restDays
        case (.everyOtherDay, [], nil): self = .everyOtherDay(from: today)
        case (.everyOtherDay, [], let from?):
            guard let from = Day(iso: from) else { throw .invalidRequest("A dose counts from a day") }
            self = .everyOtherDay(from: from)
        case (.weekdays, let numbers, nil):
            let weekdays = Set(numbers.compactMap(Weekday.init(rawValue:)))
            guard weekdays.count == Set(numbers).count else { throw .invalidRequest("A weekday is 1 to 7") }
            self = weekdays.count == Weekday.allCases.count ? .everyDay : .weekdays(weekdays.sorted())
        default: throw .invalidRequest("A dose is due every day, on weekdays, every other day, or on training or rest days")
        }
    }
}

extension MacroSupplementEditor {
    /// What's said of `typed`, which `read` is.
    init(_ typed: MacroSupplementDraft, _ read: ReadSupplement) {
        let (draft, facts) = (read.draft, read.draft.supplement.facts)
        let counted = draft.counted
        self.init(
            draft: typed, source: facts.source.rawValue, canSave: read.canSave,
            units: SupplementDraft.units + (SupplementDraft.units.contains(facts.unit) ? [] : [facts.unit]), lineUnits: SupplementDraft.lineUnits,
            times: DoseTime.allCases.map { MacroChoice(id: $0.rawValue, label: $0.label) },
            shownLines: SupplementDraft.shownLines(draft.lines.count, all: typed.showsAll),
            lineNotes: draft.lines.compactMap { line in
                read.unread.contains(line.id)
                    ? MacroLineNote(id: line.id, kind: MacroLineNoteKind.unread.rawValue) : draft.note(line).map { MacroLineNote(id: line.id, $0) }
            }, servingReads: read.servingReads,
            doses: draft.supplement.doses.map { MacroDoseRow($0, of: facts.unit) },
            usesTrainingDays: draft.supplement.doses.contains { $0.days == .trainingDays || $0.days == .restDays },
            kcal: counted.kcal.map { Int(whole: $0) },
            counted: counted.nutrients.map { MacroNutrientAmount($0.amount, of: $0.info) })
    }
}

extension MacroLineNote {
    init(id: Int, _ note: SupplementDraft.LineNote) {
        switch note {
        case .counts(let info): self.init(id: id, kind: MacroLineNoteKind.counts.rawValue, nutrient: info.inSentence)
        case .converts(let amount, let info):
            self.init(id: id, kind: MacroLineNoteKind.converts.rawValue, amount: MacroNutrientAmount(amount, of: info))
        case .omega3: self.init(id: id, kind: MacroLineNoteKind.omega3.rawValue)
        case .macros: self.init(id: id, kind: MacroLineNoteKind.macros.rawValue)
        case .untracked: self.init(id: id, kind: MacroLineNoteKind.untracked.rawValue)
        }
    }
}

extension MacroNutrientAmount {
    init(_ amount: Double, of info: NutrientInfo) { self.init(amount: MacroQuantity(amount, info.unit), name: info.inSentence) }
}

extension MacroDoseRow {
    init(_ dose: Dose, of unit: String) {
        self.init(
            id: dose.id.uuidString, time: dose.time.label, serving: MacroServing(dose.count, of: unit), days: dose.days.label,
            canLess: SupplementDraft.count(before: dose.count, unit: unit) != nil,
            canMore: SupplementDraft.count(after: dose.count, unit: unit) != nil)
    }
}
