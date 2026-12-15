import LiftEngine
import SwiftUI
import SystemCore

/// A mobility hold's clock and its button, at the check-in and in a session: Start, then the time
/// counting up with Stop under it, then what was held, with Again. It stops by itself at a minute and
/// says so with a haptic, since nobody in a deep squat is reading the screen.
struct HoldControls: View {
    @Binding var clock: HoldClock
    var clockSize: CGFloat = 56
    /// Start and Stop as the screen's one filled button; the check-in, where that's Save, has them plain.
    var prominent = true
    /// For UI tests: the buttons are "<identifier>.start", ".stop" and ".again".
    let identifier: String
    @State private var stoppedItself = 0

    var body: some View {
        VStack(spacing: 10) {
            if let held = clock.held {
                HStack(alignment: .center) {
                    Measure(value: "\(held)", unit: "s held", size: clockSize * 0.7)
                    Spacer()
                    Button("Again") { clock.start(now: Date()) }
                        .secondaryAction()
                        .fixedSize()
                        .accessibilityLabel("Take the hold again")
                        .accessibilityIdentifier("\(identifier).again")
                }
            } else if let started = clock.started, let end = clock.endsAt {
                Text(timerInterval: started...end, countsDown: false)
                    .numeral(clockSize, weight: .heavy)
                    .foregroundStyle(Ink.text)
                    .frame(maxWidth: .infinity)
                button("Stop", "stop.fill", "stop") { clock.stop(now: Date()) }
            } else {
                button("Start the hold", "timer", "start") { clock.start(now: Date()) }
            }
        }
        .task(id: clock.started) {
            guard let end = clock.endsAt else { return }
            do { try await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow))) } catch { return }
            clock.stop(now: Date())
            stoppedItself += 1
            AccessibilityNotification.Announcement("\(MobilityTest.longestHold) seconds. That's all that counts.").post()
        }
        .sensoryFeedback(.success, trigger: stoppedItself)
    }

    @ViewBuilder
    private func button(_ title: String, _ symbol: String, _ name: String, action: @escaping () -> Void) -> some View {
        let label = Button(action: action) {
            Label(title, systemImage: symbol).font(.headline).frame(maxWidth: .infinity)
        }
        .controlSize(.large)
        .accessibilityIdentifier("\(identifier).\(name)")
        if prominent { label.primaryAction() } else { label.secondaryAction() }
    }
}
