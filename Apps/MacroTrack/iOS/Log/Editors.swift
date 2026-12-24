import FoodDatabase
import FoodLogging
import NutritionEngine
import SwiftUI
import SystemCore

/// Calories and protein when that's all there is: a restaurant guess, a snack on the go.
struct QuickAddView: View {
    @Environment(AppModel.self) private var model
    let close: () -> Void
    @State private var name: String
    @State private var kcal: String
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fat = ""
    @FocusState private var focus: Field?

    enum Field: CaseIterable { case kcal, protein, carbs, fat, name }

    /// `draft`: the calories typed in the search ("300 kcal"), so what's left is the protein.
    init(draft: QuickAddDraft? = nil, close: @escaping () -> Void) {
        self.close = close
        _name = State(initialValue: draft?.name ?? "")
        // Ungrouped, as it would be typed: the field reads it back.
        _kcal = State(initialValue: draft.map { $0.kcal.formatted(.number.grouping(.never).precision(.fractionLength(0...1))) } ?? "")
    }

    var body: some View {
        Form {
            Section {
                row("Calories", $kcal, "kcal", .kcal)
                row("Protein", $protein, "g", .protein)
            } footer: {
                Text(model.quickAddNote)
            }
            Section {
                row("Carbs", $carbs, "g", .carbs)
                row("Fat", $fat, "g", .fat)
                TextField("Name", text: $name).focused($focus, equals: .name).accessibilityIdentifier("quickAdd.name")
            } header: {
                SectionEyebrow("Optional")
            }
        }
        .inkRows()
        .inkForm()
        .contentMargins(.top, 4, for: .scrollContent)
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 8) {
                // A number pad has no key for the next field.
                if let next {
                    Button("Next") { focus = next }
                        .secondaryAction().controlSize(.large)
                        .accessibilityIdentifier("quickAdd.next")
                }
                Button {
                    model.quickAdd(name: name, nutrients: nutrients)
                    close()
                } label: {
                    Text("Add \(Format.kcal(nutrients.kcal))").font(.headline).frame(maxWidth: .infinity)
                }
                .primaryAction().controlSize(.large)
                .accessibilityIdentifier("quickAdd.add")
                .disabled(nutrients.kcal <= 0 && nutrients.protein <= 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            // Opaque: the rows scroll under it, and a translucent bar (or a disabled button over
            // them) showed the Fat row through "Add".
            .background(Color.pageBackground.ignoresSafeArea(edges: .horizontal))
        }
        // Calories already typed: the protein's next.
        .onAppear { focus = kcal.isEmpty ? .kcal : .protein }
    }

    /// The field after the one being typed in.
    var next: Field? {
        guard let focus, let index = Field.allCases.firstIndex(of: focus), index + 1 < Field.allCases.count else { return nil }
        return Field.allCases[index + 1]
    }

    var nutrients: Nutrients { QuickAdd.nutrients(kcal: kcal, protein: protein, carbs: carbs, fat: fat) }

    /// A number to type, its name on the left and the number large on the right, as the design
    /// sets a value: tabular, with its unit smaller beside it.
    func row(_ title: String, _ text: Binding<String>, _ unit: String, _ field: Field) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.body.weight(.medium)).foregroundStyle(Ink.text)
            Spacer()
            TextField("0", text: text, prompt: Text("0").foregroundStyle(Ink.text3))
                .fieldKeyboard(.decimal)
                .multilineTextAlignment(.trailing)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(Ink.text)
                .frame(width: 110)
                .focused($focus, equals: field)
                .accessibilityIdentifier("quickAdd.\(field)")
            Text(unit).font(.subheadline.weight(.semibold)).foregroundStyle(Ink.text2).frame(width: 34, alignment: .leading)
        }
        .frame(minHeight: 40)
    }
}

/// Change an entry's amount or time, or delete it, on the amount panel. With `saveTo` it edits a
/// food of a saved meal instead: only its amount, handed back rather than logged.
struct EntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    let entry: FoodEntry
    /// Set where the editor sits beside the log (an inspector) rather than in a sheet: what closes it.
    var close: (() -> Void)?
    var saveTo: ((FoodEntry) -> Void)?
    /// Whether it can be picked out to take elsewhere; see `AmountPanel.canTake`.
    var canTake = true

    var body: some View {
        if let close {
            AmountPanel(request: .edit(entry), saveTo: saveTo, canTake: canTake, close: close)
        } else {
            AmountPanel(request: .edit(entry), saveTo: saveTo, canTake: canTake, close: { dismiss() })
                .amountSheet(editing: true)
        }
    }
}

/// A weigh-in, ready with the last weight so most mornings it's a nudge and Save, with the last
/// few to check or ignore.
struct WeighInSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var value = ""
    @State private var date = Date()
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                FormHeading(eyebrow: model.selectedDay == model.today ? "Today" : Format.day(model.selectedDay), title: "Weigh in")
                Group { weighInSections }.inkRows()
            }
            .inkForm()
            .inkSheet {
                SheetBar(label: "Cancel", identifier: "weighIn.cancel") { dismiss() }
            } foot: {
                SheetFoot {
                    Button {
                        if let kg { model.weighIn(kg: kg, date: date) }
                        dismiss()
                    } label: {
                        Text("Save").frame(maxWidth: .infinity)
                    }
                    .primaryAction()
                    .keyboardShortcut(.defaultAction)
                    .disabled(kg == nil)
                    .accessibilityIdentifier("weighIn.save")
                }
            }
            .onAppear(perform: prefill)
        }
        // Tall enough for the weight, when and Save under the title; Recent is a drag up.
        .presentationDetents([.height(540), .large])
    }

    /// One step lighter or heavier: 0.1 kg, or 0.2 lb.
    static func nudged(_ value: String, by direction: Double, in unit: WeightUnit) -> String {
        Format.editable(WeighInForm.nudged(Format.parse(value), by: direction, in: unit), digits: 1)
    }

    @ViewBuilder
    var weighInSections: some View {
        Section {
            HStack(spacing: 12) {
                nudge(-1)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    TextField("0.0", text: $value)
                        .fieldKeyboard(.decimal)
                        .multilineTextAlignment(.center)
                        // The numeral's face (`.numeral(48, weight: .heavy)`) without its shrinking to
                        // fit, which a field sized to the weight would take as room to shrink into.
                        .font(.system(size: 48, weight: .heavy))
                        .monospacedDigit()
                        .tracking(-48 * 0.035)
                        .foregroundStyle(Ink.text)
                        .focused($focused)
                        // As wide as the weight, so the unit sits beside it.
                        .fixedSize()
                        .macLabelsHidden()
                        .accessibilityIdentifier("weighIn.value")
                    Text(model.units.weight.symbol).font(.title3.weight(.semibold)).foregroundStyle(Ink.text2)
                }
                .frame(maxWidth: .infinity)
                nudge(1)
            }
            .padding(.vertical, 8)
            // The line under it runs the card's width, not from the weight.
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
            DatePicker("When", selection: $date, in: ...Date()).accessibilityIdentifier("weighIn.date")
        } footer: {
            Text("Daily, first thing, after the bathroom and before eating. Single readings are mostly water; the trend is what counts.")
        }
        let recent = model.weighIns.suffix(WeighInForm.recent).reversed()
        if !recent.isEmpty {
            Section {
                ForEach(Array(recent)) { w in
                    HStack {
                        Text(Format.day(w.day)).font(.subheadline).foregroundStyle(Ink.text2)
                        Spacer()
                        if case .health = w.source { Image(systemName: "heart.fill").font(.caption).foregroundStyle(Ink.protein) }
                        Text(Format.weight(w.kg, unit: model.units.weight)).font(.subheadline.weight(.semibold).monospacedDigit())
                            .accessibilityIdentifier("weighIn.recent")
                            .strikethrough(w.excluded)
                            .foregroundStyle(w.excluded ? Ink.text3 : Ink.text)
                    }
                    .swipeActions {
                        Button(w.excluded ? "Use" : "Ignore") { model.setExcluded(!w.excluded, weighIn: w) }.tint(.orange)
                        if WeighInForm.canDelete(w) {
                            Button("Delete", role: .destructive) { model.delete(weighIn: w) }
                        }
                    }
                    // A pointer has no swipe.
                    .contextMenu {
                        Button(w.excluded ? "Use" : "Ignore", systemImage: w.excluded ? "checkmark.circle" : "eye.slash") {
                            model.setExcluded(!w.excluded, weighIn: w)
                        }
                        if WeighInForm.canDelete(w) {
                            Button("Delete", systemImage: "trash", role: .destructive) { model.delete(weighIn: w) }
                        }
                    }
                }
            } header: {
                // A pointer has no swipe: on the Mac it's a right-click.
                SectionEyebrow("Recent", detail: Platform.isMac ? "Right-click to ignore one" : "Swipe to ignore one")
            }
        }
    }

    func nudge(_ direction: Double) -> some View {
        Button {
            value = Self.nudged(value, by: direction, in: model.units.weight)
        } label: {
            Image(systemName: direction < 0 ? "minus" : "plus")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Ink.text)
                .frame(width: 52, height: 52)
                .background(Ink.raised, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .hoverHighlight()
        .accessibilityLabel(direction < 0 ? "Lighter" : "Heavier")
        .accessibilityIdentifier(direction < 0 ? "weighIn.lighter" : "weighIn.heavier")
    }

    /// What the sheet has once it appears: the last weight to start from, and the morning of the day being looked at. It can appear
    /// again, so a weight already there stays, and on today so does `date`: the moment it opened, or the time picked since.
    static func opening(
        _ value: String, _ date: Date, weighIns: [WeighIn], in unit: WeightUnit, day: Day, today: Day
    ) -> (value: String, date: Date) {
        let start = WeighInForm.start(weighIns, in: unit, day: day, today: today, now: date, calendar: .current)
        guard value.isEmpty, let weight = start.value else { return (value, start.date) }
        return (Format.editable(weight, digits: 1), start.date)
    }

    func prefill() {
        (value, date) = Self.opening(
            value, date, weighIns: model.weighIns, in: model.units.weight, day: model.selectedDay, today: model.today)
        // With no weight to start from, type one.
        if model.latestWeighIn == nil { focused = true }
    }

    /// The weight typed, while it's one a person could be.
    static func kg(_ value: String, in unit: WeightUnit) -> Double? { WeighInForm.kg(Format.parse(value), in: unit) }

    var kg: Double? { Self.kg(value, in: model.units.weight) }
}
