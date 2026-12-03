import LiftEngine
import SwiftUI

/// The question before mobility, when doing it would run past the time the person set aside. The
/// words are the model's (`WatchModel.mobilityPromptText(now:)`, the engine's), the same the phone shows.
struct MobilityAskView: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("Mobility")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(WatchInk.text3)
                if let live = model.live {
                    // Only the session's clock in the words moves, a minute at a time from its start.
                    TimelineView(.periodic(from: live.startedAt, by: 60)) { context in
                        if let text = model.mobilityPromptText(now: context.date) {
                            Text(text)
                                .font(.headline)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityLabel(text)
                        }
                    }
                }
                Button {
                    model.acceptMobility()
                } label: {
                    Text("Do it").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .handGestureShortcut(.primaryAction)
                .accessibilityIdentifier("session.mobilityDoIt")
                Button {
                    model.skipMobility()
                } label: {
                    Text("Skip").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .accessibilityIdentifier("session.mobilitySkip")
            }
        }
        .accessibilityIdentifier("session.mobilityAsk")
    }
}
