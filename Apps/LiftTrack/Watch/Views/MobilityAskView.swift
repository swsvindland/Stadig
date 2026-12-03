import LiftEngine
import SwiftUI

/// The question before mobility, when doing it would run past the time the person set aside. The
/// words are the engine's (`LiveSession.mobilityPromptText(now:)`), the same the phone shows.
struct MobilityAskView: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("Mobility")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(WatchInk.text3)
                if let live = model.live {
                    let text = live.mobilityPromptText(now: Date())
                    Text(text)
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(text)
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
