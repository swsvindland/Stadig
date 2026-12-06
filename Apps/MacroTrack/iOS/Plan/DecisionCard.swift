import NutritionEngine
import SwiftUI

/// What the plan's decision week decided, at the top of Plan while that week runs (`planDecision`):
/// when it takes effect over what follows and why ("After this deload", "5 weeks of slow gain, then
/// back to cutting. You said you couldn't keep going."), with Keep cutting where the data rather than
/// the person ended the cut. Up next has it too, with the finish line's offer; this stays for the
/// week once that's declined, so Plan still says why the weeks ahead changed.
struct DecisionCard: View {
    @Environment(AppModel.self) private var model
    let decision: PlanDecision

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(decision.title).eyebrow(Color.accentColor).accessibilityAddTraits(.isHeader)
                Text(decision.detail).font(.subheadline).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("plan.decision")
            if decision.offersKeepCutting {
                Button("Keep cutting", action: keepCutting)
                    .secondaryAction()
                    .accessibilityHint("Cuts for one more block")
                    .accessibilityIdentifier("plan.keepCutting")
            }
        }
        .inkCard()
    }

    private func keepCutting() {
        withAnimation(.snappy) { model.keepCutting() }
    }
}
