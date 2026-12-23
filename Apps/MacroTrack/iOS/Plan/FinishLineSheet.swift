import NutritionEngine
import SwiftUI
import SystemCore

/// The finish line on Plan, while Leaner is among the goals: the waist a managed cut runs to, in the
/// person's length unit, and whether it's the default. Opens the sheet that sets it.
struct FinishLineRow: View {
    let waist: FinishWaist
    @State private var editing = false

    var body: some View {
        Button {
            editing = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "flag.checkered").font(.title3.weight(.light)).foregroundStyle(Ink.text2).frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(waist.isDefault ? "Finish line · \(waist.shown) · Default" : "Finish line · \(waist.shown)")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Ink.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(waist.isDefault ? "0.46 of your height: where cutting stops" : "Your own: where cutting stops")
                        .font(.caption).foregroundStyle(Ink.text3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Ink.text3)
            }
            .frame(minHeight: 36)
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.cardBackground, in: .rect(cornerRadius: 18, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Sets your finish line")
        .accessibilityIdentifier("plan.finishLine")
        .sheet(isPresented: $editing) {
            FinishLineSheet(waist: waist).macSheetSize(width: 440, height: 460)
        }
        .debugSheet("finishLine") { editing = true }
    }
}

/// Sets the finish line: a waist typed in the person's length unit, taken to the half centimetre or
/// quarter inch, or the default (0.46 of height) again. Typing the default as shown keeps the
/// default, which follows their height (`AppModel.setFinishLine(typed:)`).
struct FinishLineSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let waist: FinishWaist
    @State private var typed: String
    @FocusState private var focused: Bool

    init(waist: FinishWaist) {
        self.waist = waist
        _typed = State(initialValue: Format.editable(waist.value))
    }

    /// The waist typed, when it's one a line can be set to.
    private var value: Double? {
        Format.parse(typed).flatMap { FinishWaist.accepts($0, in: waist.unit) ? $0 : nil }
    }

    var body: some View {
        NavigationStack {
            Form {
                FormHeading(
                    eyebrow: "Plan", title: "Finish line",
                    detail:
                        "The waist where Stadig Macro's cuts end. Two tapes in a row at or under it, and the fat loss is done. So it is when the plan next decides what follows, if your last tape, moved by your weight since, is at or under it."
                )
                Section {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        TextField(Format.editable(waist.value), text: $typed)
                            .fieldKeyboard(.decimal)
                            .multilineTextAlignment(.center)
                            // The numeral's face without its shrinking to fit, which a field sized to
                            // the waist would take as room to shrink into (as the weigh-in's).
                            .font(.system(size: 48, weight: .heavy))
                            .monospacedDigit()
                            .tracking(-48 * 0.035)
                            .foregroundStyle(Ink.text)
                            .focused($focused)
                            .fixedSize()
                            .macLabelsHidden()
                            .accessibilityLabel("Waist, in \(waist.unit == .cm ? "centimetres" : "inches")")
                            .accessibilityIdentifier("finishLine.field")
                        Text(waist.unit.symbol).font(.title3.weight(.semibold)).foregroundStyle(Ink.text2)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(footer)
                        SourcesLink([MacroSources.waist, MacroSources.lossRate], screen: "finishLine")
                    }
                }
                .inkRows()
                if !waist.isDefault, let standard = model.defaultFinishWaist {
                    Section {
                        FormActionRow("Use the default, \(standard.shown)", identifier: "finishLine.default") {
                            model.setFinishLine(cm: nil)
                            dismiss()
                        }
                    }
                }
            }
            .inkForm()
            .inkSheet {
                SheetBar(label: "Cancel", identifier: "finishLine.cancel") { dismiss() }
            } foot: {
                SheetFoot {
                    Button(action: save) {
                        Text("Save").frame(maxWidth: .infinity)
                    }
                    .primaryAction()
                    .keyboardShortcut(.defaultAction)
                    .disabled(value == nil)
                    .accessibilityIdentifier("finishLine.save")
                }
            }
            .onAppear { focused = true }
        }
    }

    /// The step it's taken to, and the default to set it against.
    private var footer: String {
        let step = waist.unit == .cm ? "To the half centimetre." : "To the quarter inch."
        guard let standard = model.defaultFinishWaist else { return step }
        return waist.isDefault
            ? "\(step) This is the default, 0.46 of your height." : "\(step) The default, 0.46 of your height, is \(standard.shown)."
    }

    private func save() {
        guard let value else { return }
        model.setFinishLine(typed: value)
        dismiss()
    }
}

extension FinishWaist {
    /// "83 cm", "32.75 in".
    var shown: String { "\(Format.editable(value)) \(unit.symbol)" }
}
