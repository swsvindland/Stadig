import SwiftUI

/// The question before mobility, when doing it would run past the time the person set aside. It takes
/// the engine's wording as it is (`LiveSession.mobilityPromptText(now:)`) and two answers, so it
/// stands in the phone's dock, the iPad scoreboard and the floor alike. `large` is for the two a
/// metre or more away: the words and buttons grow and the dock's slab is dropped.
struct MobilityPrompt: View {
    let text: String
    let large: Bool
    let onDoIt: () -> Void
    let onSkip: () -> Void

    var body: some View {
        if large {
            content
        } else {
            content.sessionDock()
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: large ? 28 : 14) {
            VStack(alignment: .leading, spacing: large ? 12 : 6) {
                Text("Mobility").eyebrow()
                Text(text)
                    .font(large ? .largeTitle.bold() : .title3.weight(.semibold))
                    .foregroundStyle(Ink.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(text)
            }
            HStack(spacing: large ? 20 : 10) {
                Button(action: onDoIt) {
                    Text("Do it").frame(maxWidth: .infinity, minHeight: large ? 72 : 0)
                }
                .primaryAction()
                .accessibilityIdentifier("session.mobilityDoIt")
                Button(action: onSkip) {
                    Text("Skip").frame(maxWidth: .infinity, minHeight: large ? 72 : 0)
                }
                .secondaryAction()
                .accessibilityIdentifier("session.mobilitySkip")
            }
            .controlSize(large ? .extraLarge : .large)
            .font(large ? .title2.weight(.bold) : nil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
