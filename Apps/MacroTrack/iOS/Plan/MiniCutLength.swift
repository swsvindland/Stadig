import NutritionEngine
import SwiftUI
import SystemCore

/// How long a mini-cut runs, pushed from "Choose a different phase": until the person's trip when
/// one starts two to six weeks out, chosen to begin with, else two to six weeks with four chosen
/// (`MiniCutChoice`). Start begins it today, as the person's own plan.
struct MiniCutLength: View {
    @Environment(AppModel.self) private var model
    /// Until the trip, if there's one, then two to six weeks.
    let choices: [MiniCutChoice]
    /// What it's chosen over, for the plan's reasons.
    let recommended: PhasePlan?
    /// Closes "Choose a different phase" once the mini-cut has started.
    let started: () -> Void
    @State private var chosenID: MiniCutChoice.ID?

    init(choices: [MiniCutChoice], recommended: PhasePlan?, started: @escaping () -> Void) {
        self.choices = choices
        self.recommended = recommended
        self.started = started
        _chosenID = State(initialValue: MiniCutChoice.standard(in: choices)?.id)
    }

    var body: some View {
        let chosen = choices.first { $0.id == chosenID }
        Form {
            FormHeading(
                eyebrow: "Choose a phase", title: "Mini-cut",
                detail:
                    "A short, hard cut at about 1.5% a week, as far as your resting burn allows, then maintenance or a slow gain. It's meant to be over quickly, not a way to eat for long."
            )
            Section {
                // The chips as the fast's goals are: the trip across the row, the weeks in a grid
                // that wraps at the larger text sizes.
                VStack(spacing: 8) {
                    if let trip = choices.first(where: \.isTrip) { chip(trip) }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 8)], spacing: 8) {
                        ForEach(choices.filter { !$0.isTrip }, content: chip)
                    }
                }
                .padding(.vertical, 6)
            } header: {
                SectionEyebrow("How long")
            } footer: {
                if let chosen { Text(Self.dates(chosen)) }
            }
            .inkRows()
        }
        .inkForm()
        .formPage("Mini-cut")
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SheetFoot {
                Button(action: start) {
                    Text("Start mini-cut").frame(maxWidth: .infinity)
                }
                .primaryAction()
                .keyboardShortcut(.defaultAction)
                .disabled(chosen == nil)
                .accessibilityIdentifier("phaseChooser.miniCut.start")
            }
        }
    }

    private func chip(_ choice: MiniCutChoice) -> some View {
        ChoiceChip(title: choice.label, isOn: choice.id == chosenID, identifier: "phaseChooser.miniCut.\(choice.id)") {
            chosenID = choice.id
        }
    }

    private func start() {
        guard let chosen = choices.first(where: { $0.id == chosenID }) else { return }
        model.startMiniCut(chosen.range, over: recommended)
        started()
    }

    /// "From today to Thu, Jan 1.", or for the trip, "From today to Wed, Dec 24, the day before your trip."
    static func dates(_ choice: MiniCutChoice) -> String {
        let end = Format.day(choice.range.end)
        return choice.isTrip ? "From today to \(end), the day before your trip." : "From today to \(end)."
    }
}
