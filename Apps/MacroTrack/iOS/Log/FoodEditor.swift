import FoodDatabase
import FoodLogging
import NutritionEngine
import SwiftUI
import SystemCore

/// A food's name and numbers, corrected to what the package in front of the person says. The
/// numbers are typed for the amount on screen; a catalog food keeps them as the person's
/// correction (its barcode, searches and Log Again use them from then on) and one of their own
/// foods is changed in place. Foods already logged keep theirs.
struct FoodEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let food: Food
    /// The food's numbers for an amount: the one on screen, or 100 g.
    let numbers: FoodNumbers
    /// The food as saved, or the catalog's once a correction is taken away.
    let saved: (Food) -> Void
    @State private var typed = FoodNumbers.Fields()
    /// The fields as they opened: saved unchanged, nothing is corrected.
    @State private var opened: FoodNumbers.Fields?

    init(food: Food, count: Double, unit: PortionUnit, saved: @escaping (Food) -> Void) {
        self.food = food
        numbers = FoodNumbers(food: food, count: count, unit: unit)
        self.saved = saved
    }

    var body: some View {
        NavigationStack {
            Form {
                FormHeading(eyebrow: "Logging · \(FoodLabel.short(food.name))", title: "Your numbers")
                Section {
                    FoodNameFields(name: $typed.name, brand: $typed.brand, identifier: "foodEditor")
                } header: {
                    SectionEyebrow("Food")
                }
                .inkRows()
                Section {
                    NumberFieldRow(title: "Calories", text: $typed.kcal, unit: "kcal", identifier: "foodEditor.kcal")
                    NumberFieldRow(title: "Protein", text: $typed.protein, unit: "g", identifier: "foodEditor.protein")
                    NumberFieldRow(title: "Carbs", text: $typed.carbs, unit: "g", identifier: "foodEditor.carbs")
                    NumberFieldRow(title: "Fat", text: $typed.fat, unit: "g", identifier: "foodEditor.fat")
                } header: {
                    SectionEyebrow("Per \(numbers.per)")
                } footer: {
                    Text(note)
                }
                .inkRows()
                if model.isCorrected(food.id) {
                    Section {
                        FormActionRow("Use the numbers from \(Self.catalogName(food))", destructive: true, identifier: "foodEditor.removeCorrection")
                        {
                            if let original = model.removeCorrection(of: food.id) { saved(original) }
                            dismiss()
                        }
                    } footer: {
                        Text("Goes back to the numbers the food database has. Foods already logged keep theirs.")
                    }
                }
            }
            .inkForm()
            .navigationTitle("Your numbers")
            .inkSheet {
                SheetBar(label: "Cancel", identifier: "foodEditor.cancel") { dismiss() }
            } foot: {
                SheetFoot {
                    Button {
                        save()
                    } label: {
                        Text("Save").frame(maxWidth: .infinity)
                    }
                    .primaryAction()
                    .keyboardShortcut(.defaultAction)
                    .disabled(corrected == nil)
                    .accessibilityIdentifier("foodEditor.save")
                }
            }
            .onAppear(perform: fill)
        }
        .loggerGround()
        .macSheetSize(width: 460, height: 560)
    }

    var note: String {
        if CustomFoodRecord.recordID(fromFoodID: food.id) != nil {
            return "Type what the package says for this amount. Foods already logged keep their numbers."
        }
        return
            "Type what the package says for this amount. They're kept as your numbers for this food: its barcode, searches and Log Again use them from now on. Foods already logged keep theirs."
    }

    /// "USDA", "Open Food Facts": whose numbers a correction stands in for.
    static func catalogName(_ food: Food) -> String {
        switch food.source {
        case .usda: "USDA"
        case .off: "Open Food Facts"
        case .custom, .recipe, .label: "the food database"
        }
    }

    /// The food with what's typed; nil when it can't be saved.
    var corrected: Food? { numbers.corrected(typed, number: Format.parse) }

    func fill() {
        // Once: a field typed in survives the view appearing again.
        guard opened == nil else { return }
        typed = numbers.opened { Format.editable($0, digits: $1) }
        opened = typed
    }

    func save() {
        // Unchanged, the numbers as they opened (rounded for typing) aren't made a correction.
        guard typed != opened else {
            dismiss()
            return
        }
        guard let corrected else { return }
        saved(model.saveCorrection(corrected))
        dismiss()
    }
}

/// The pencil beside a food's star: its numbers, corrected to the package's.
struct EditFoodButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            CircleIcon(symbol: "pencil")
        }
        .accessibilityLabel("Edit this food's numbers")
        .accessibilityIdentifier("portion.editFood")
        .help("Edit this food's numbers")
    }
}

/// A number typed in a form: its name on the left, the number large and tabular on the right with
/// its unit smaller beside it, as the design sets a value.
struct NumberFieldRow: View {
    let title: String
    @Binding var text: String
    let unit: String
    var identifier: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.body.weight(.medium)).foregroundStyle(Ink.text)
            Spacer()
            TextField("0", text: $text, prompt: Text("0").foregroundStyle(Ink.text3))
                .labelsHidden()
                .fieldKeyboard(.decimal)
                .multilineTextAlignment(.trailing)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(Ink.text)
                .frame(width: 110)
                .accessibilityIdentifier(identifier ?? "")
            Text(unit).font(.subheadline.weight(.semibold)).foregroundStyle(Ink.text2).frame(width: 34, alignment: .leading)
        }
        .frame(minHeight: 40)
    }
}
