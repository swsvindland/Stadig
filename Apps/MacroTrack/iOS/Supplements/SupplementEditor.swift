import FoodDatabase
import NutritionEngine
import SwiftUI
import SystemCore

/// A supplement's label and when it's taken: the name, the serving, each Supplement Facts line
/// (with what it counts as), and one or more doses with their days.
struct SupplementEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: SupplementDraft
    let isNew: Bool
    @State private var confirmingDelete = false
    @State private var showAllLines = false
    let place: Place

    /// Where the editor is: a sheet of its own (from Today, or a scanned bottle), pushed in the
    /// supplements sheet, or the Supplements pane beside its list, which keeps its bar's Save.
    enum Place { case sheet, pushed, pane }

    init(supplement: Supplement, isNew: Bool, place: Place = .pane) {
        _draft = State(initialValue: SupplementDraft(supplement))
        self.isNew = isNew
        self.place = place
    }

    var body: some View {
        Group {
            switch place {
            case .sheet:
                form.inkSheet {
                    SheetBar(label: "Cancel", identifier: "supplementEditor.cancel") { dismiss() }
                } foot: {
                    foot
                }
            case .pushed:
                // Save is the foot: pushed from the Supplements tab, the tab's composer makes way for it.
                form.formPage(title).safeAreaInset(edge: .bottom, spacing: 0) { foot }.pushedPage()
            case .pane:
                form.inlineTitle()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(isNew ? "Add" : "Save", action: save).disabled(!draft.canSave)
                        }
                    }
            }
        }
        .navigationTitle(title)
        .confirmationDialog("Remove \(draft.supplement.name)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                model.delete(supplement: draft.supplement.id)
                dismiss()
            }
        } message: {
            Text("Doses already taken keep counting on their days.")
        }
    }

    private var title: String { isNew ? "Add supplement" : draft.supplement.name }

    private func save() {
        model.save(supplement: draft.tidied)
        dismiss()
    }

    /// Add or Save, full width at the foot.
    private var foot: some View {
        SheetFoot {
            Button(action: save) {
                Text(isNew ? "Add" : "Save").frame(maxWidth: .infinity)
            }
            .primaryAction()
            .keyboardShortcut(.defaultAction)
            .disabled(!draft.canSave)
            .accessibilityIdentifier("supplementEditor.save")
        }
    }

    @ViewBuilder
    private var form: some View {
        if place == .pane {
            Form { sections }
        } else {
            Form {
                FormHeading(eyebrow: place == .sheet ? "Today · supplements" : "Supplements", title: title)
                Group { sections }.inkRows().actionRows()
                if !isNew {
                    Section {
                        FormActionRow("Remove from my supplements", destructive: true, identifier: "supplementEditor.remove") {
                            confirmingDelete = true
                        }
                    }
                }
            }
            .inkForm()
        }
    }

    @ViewBuilder
    private var sections: some View {
        Section {
            TextField("Name", text: $draft.supplement.facts.name)
            TextField(
                "Brand", text: Binding(get: { draft.supplement.facts.brand ?? "" }, set: { draft.supplement.facts.brand = $0.isEmpty ? nil : $0 }))
        } footer: {
            if draft.supplement.facts.source == .dsld {
                Text("Label from the NIH Dietary Supplement Label Database. Check it against your bottle; recipes change.")
            } else if draft.supplement.facts.source == .label {
                Text("Read from the label. Check each line against it.")
            }
        }

        doses

        let units = SupplementDraft.units
        let own = draft.supplement.facts.unit
        Section {
            HStack {
                Text("Serving")
                Spacer()
                TextField("1", value: $draft.supplement.facts.servingCount, format: .number)
                    .fieldKeyboard(.decimal).multilineTextAlignment(.trailing).frame(width: 60)
                Picker("Unit", selection: $draft.supplement.facts.unit) {
                    ForEach(units + (units.contains(own) ? [] : [own]), id: \.self) {
                        Text($0).tag($0)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            // The first ten, or all of them: shown always starts at the first line, so a delete's
            // offsets are the lines' own.
            let shown = draft.lines.prefix(SupplementDraft.shownLines(draft.lines.count, all: showAllLines))
            ForEach(shown) { line in
                LineEditor(line: binding(line.id), note: draft.note(line))
            }
            .onDelete { draft.lines.remove(atOffsets: $0) }
            if shown.count < draft.lines.count {
                Button("Show all \(draft.lines.count) lines") { showAllLines = true }
            }
            Button("Add a line", systemImage: "plus") {
                draft.addLine()
                showAllLines = true
            }
        } header: {
            Text("Supplement Facts").eyebrow()
        } footer: {
            Text(countedSummary)
        }

        if !isNew {
            Section {
                Toggle("Paused", isOn: $draft.supplement.paused)
                // Beside the list, the pane has no foot: Remove stays with Paused.
                if place == .pane {
                    Button("Remove from my supplements", role: .destructive) { confirmingDelete = true }
                }
            } footer: {
                Text("Paused supplements stay here with their history but have no doses due.")
            }
        }
    }

    /// A line by its identity: an edit committed after the line was deleted goes nowhere, rather
    /// than into whichever line took its place.
    private func binding(_ id: Int) -> Binding<SupplementDraft.Line> {
        Binding(
            get: { draft.lines.first { $0.id == id } ?? SupplementDraft.Line(id: id) },
            set: { value in if let index = draft.lines.firstIndex(where: { $0.id == id }) { draft.lines[index] = value } })
    }

    var countedSummary: String {
        let counted = draft.counted
        let kcal = counted.kcal.map { ["\(Format.whole($0)) kcal"] } ?? []
        let nutrients = counted.nutrients.map { "\(Format.nutrient($0.amount, $0.info.unit)) \($0.info.inSentence)" }
        guard !nutrients.isEmpty || !kcal.isEmpty else {
            return "Nothing on this label is a nutrient Stadig Macro tracks, so doses are ticked off but add no numbers."
        }
        return "Each serving counts as " + (kcal + nutrients).joined(separator: ", ") + "."
    }

    // MARK: Doses

    var doses: some View {
        Section {
            ForEach($draft.supplement.doses) { $dose in
                DoseEditor(dose: $dose, unit: draft.supplement.facts.unit, facts: draft.supplement.facts)
            }
            .onDelete { draft.supplement.doses.remove(atOffsets: $0) }
            Button("Add a time", systemImage: "plus") { draft.addTime() }
        } header: {
            Text("When you take it").eyebrow()
        } footer: {
            if draft.supplement.doses.contains(where: { $0.days == .trainingDays || $0.days == .restDays }) {
                Text("Training days are the days your shared schedule trains, and any day Stadig Lift logs a session.")
            }
        }
    }
}

/// One dose: the time of day, how many, and which days.
private struct DoseEditor: View {
    @Binding var dose: Dose
    let unit: String
    let facts: SupplementFacts
    @State private var choosingDays = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Picker(selection: $dose.time) {
                    ForEach(DoseTime.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                } label: {
                    EmptyView()
                }
                .labelsHidden()
                .fixedSize()
                Spacer()
                Stepper(value: $dose.count, in: step...SupplementDraft.mostPerDose, step: step) {
                    Text(facts.amountLabel(dose.count)).font(.subheadline.monospacedDigit())
                }
                .fixedSize()
            }
            Menu {
                Button("Every day") { dose.days = .everyDay }
                Button("Training days") { dose.days = .trainingDays }
                Button("Rest days") { dose.days = .restDays }
                Button("Every other day") { dose.days = .everyOtherDay(from: .today) }
                Button("Choose days…") { choosingDays = true }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "calendar")
                    Text(dose.days.label)
                    Image(systemName: "chevron.up.chevron.down").font(.caption2)
                }
                .font(.subheadline)
                .foregroundStyle(Ink.text2)
            }
        }
        .padding(.vertical, 2)
        .sheet(isPresented: $choosingDays) { WeekdayPicker(days: $dose.days).macSheetSize(width: 380, height: 440) }
    }

    private var step: Double { SupplementDraft.doseStep(unit: unit) }
}

private struct WeekdayPicker: View {
    @Binding var days: DoseDays
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Set<Weekday> = []

    var body: some View {
        NavigationStack {
            Form {
                FormHeading(eyebrow: "Supplement · when you take it", title: "Which days")
                Section {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 8)], spacing: 8) {
                        ForEach(Weekday.allCases) { day in
                            ChoiceChip(title: day.short, isOn: chosen.contains(day), identifier: "weekdays.\(day.rawValue)") {
                                if chosen.contains(day) { chosen.remove(day) } else { chosen.insert(day) }
                            }
                            .accessibilityLabel(day.name)
                        }
                    }
                    .padding(.vertical, 8)
                }
                .inkRows()
            }
            .inkForm()
            .inkSheet {
                SheetBar(label: "Cancel", identifier: "weekdays.cancel") { dismiss() }
            } foot: {
                SheetFoot {
                    Button {
                        days = chosen.count == 7 ? .everyDay : .weekdays(chosen.sorted())
                        dismiss()
                    } label: {
                        Text("Done").frame(maxWidth: .infinity)
                    }
                    .primaryAction()
                    .keyboardShortcut(.defaultAction)
                    .disabled(chosen.isEmpty)
                    .accessibilityIdentifier("weekdays.done")
                }
            }
            .onAppear {
                if case .weekdays(let list) = days { chosen = Set(list) } else { chosen = Set(Weekday.allCases) }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// A Supplement Facts line: its name, amount and unit, and what Stadig Macro counts it as.
private struct LineEditor: View {
    @Binding var line: SupplementDraft.Line
    let note: SupplementDraft.LineNote?

    var body: some View {
        let units = SupplementDraft.lineUnits
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                TextField("Name", text: $line.name, prompt: Text("Name")).font(.subheadline)
                TextField("Amount", value: $line.amount, format: .number, prompt: Text("0"))
                    .fieldKeyboard(.decimal).multilineTextAlignment(.trailing).frame(width: 70).font(.subheadline.monospacedDigit())
                Picker("Unit", selection: $line.unit) {
                    ForEach(units + (units.contains(line.unit) ? [] : [line.unit]), id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
            }
            // The Mac's form would put each field's name beside it; the line reads as one row.
            .macLabelsHidden()
            if let note { Text(Self.words(note)).font(.caption2).foregroundStyle(note == .untracked ? Ink.words(Ink.ok) : Ink.text3) }
        }
    }

    private static func words(_ note: SupplementDraft.LineNote) -> String {
        switch note {
        case .counts(let info): "Counts as \(info.inSentence)"
        case .converts(let amount, let info): "Counts as \(Format.nutrient(amount, info.unit)) \(info.inSentence)"
        case .omega3: "Part of omega-3"
        case .macros: "Counts toward your macros"
        case .untracked: "Not something Stadig Macro tracks, so it won't be kept"
        }
    }
}
