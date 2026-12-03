import LiftEngine
import SwiftUI

/// The question before mobility as the session screens ask it, from the model: whether to ask was settled
/// when the session reached mobility (`AppModel.asksMobility`), so only the clock in the words moves, a
/// minute at a time from the session's start.
struct MobilityAsk: View {
    @Environment(AppModel.self) private var model
    let large: Bool

    var body: some View {
        if let live = model.live {
            TimelineView(.periodic(from: live.startedAt, by: 60)) { context in
                if let text = model.mobilityPromptText(now: context.date) {
                    MobilityPrompt(text: text, large: large, onDoIt: { model.acceptMobility() }, onSkip: { model.skipMobility() })
                }
            }
        }
    }
}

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

    /// The buttons' words: the button style sets its own font on the label, so the large size goes on the text.
    private var buttonFont: Font? { large ? .title2.weight(.bold) : nil }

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
                    Text("Do it").font(buttonFont).frame(maxWidth: .infinity, minHeight: large ? 72 : 0)
                }
                .primaryAction()
                // Return, as the iPad board and the Mac take the main action elsewhere.
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("session.mobilityDoIt")
                Button(action: onSkip) {
                    Text("Skip").font(buttonFont).frame(maxWidth: .infinity, minHeight: large ? 72 : 0)
                }
                .secondaryAction()
                .accessibilityIdentifier("session.mobilitySkip")
            }
            .controlSize(large ? .extraLarge : .large)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
