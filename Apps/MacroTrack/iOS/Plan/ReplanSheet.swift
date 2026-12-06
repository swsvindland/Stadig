import NutritionEngine
import SwiftUI

/// Replan: the plan from today for the person's goals as they stand, laid out as the
/// recommendation is, with the goals it's for under its headline, so someone who has just changed
/// them sees what changed. Nothing is saved until Use this plan (`AppModel.start`); Choose a
/// different phase offers the person's own choice instead. The plan is the model's, worked out once
/// when the sheet opens (`replanPlan`); while the analysis for goals just changed is still coming,
/// the sheet says it's working rather than showing a plan for the old goals. Opened from Plan's
/// menu (the Mac's Plan menu), its goals card, and Today's goals and decision rows.
struct ReplanSheet: View {
    @Environment(AppModel.self) private var model
    /// The plan "Choose a different phase" was opened over, held so the chooser keeps it while
    /// starting a plan closes Replan under it.
    @State private var choosingOver: PhasePlan?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Replan").eyebrow(Color.accentColor).accessibilityAddTraits(.isHeader)
                        if let plan = model.replanPlan {
                            Text(plan.headline).font(.title3.weight(.semibold)).foregroundStyle(Ink.text)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(plan.replanLine).font(.subheadline).foregroundStyle(Ink.text2).fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("replan.goals")
                            PhaseChips(phases: plan.phases)
                            Text(plan.arc).font(.subheadline).foregroundStyle(Ink.text2).fixedSize(horizontal: false, vertical: true)
                            WhyDisclosure(reasons: plan.reasons, confidence: plan.confidence)
                            if model.analysis?.own != nil { OwnTargetsGiveWay() }
                        } else {
                            HStack(spacing: 10) {
                                ProgressView().tint(Ink.text2)
                                Text("Working out a plan for your goals…").font(.subheadline).foregroundStyle(Ink.text2)
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("replan.working")
                        }
                    }
                    .padding(.vertical, 6)
                }
                .inkRows()
            }
            .inkForm()
            .inkSheet {
                SheetBar(label: "Cancel", identifier: "replan.cancel") { model.showReplan = false }
            } foot: {
                SheetFoot {
                    Button(action: use) {
                        Text("Use this plan").frame(maxWidth: .infinity)
                    }
                    .primaryAction()
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("replan.use")
                    Button(action: choose) {
                        Text("Choose a different phase").frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Ink.words(.accentColor))
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("replan.choose")
                }
                .disabled(model.replanPlan == nil)
            }
        }
        .sheet(item: $choosingOver) { plan in
            PhaseChooser(recommended: plan).macSheetSize(width: 460, height: 560)
        }
    }

    private func use() {
        guard let plan = model.replanPlan else { return }
        model.start(plan)
    }

    private func choose() {
        choosingOver = model.replanPlan
    }
}
