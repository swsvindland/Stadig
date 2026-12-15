import LiftEngine
import SwiftUI
import SystemCore
import WatchKit

/// The session's mobility test: a hold counted up from Start, or the ratings, then whether it hurt
/// and Save. The phone's dock, on the wrist.
struct MobilityTestView: View {
    @Environment(WatchModel.self) private var model
    let item: Int
    @State private var draft: MobilityTestDraft

    init(item: Int, test: MobilityTest) {
        self.item = item
        _draft = State(initialValue: MobilityTestDraft(test))
    }

    var body: some View {
        let test = draft.test
        ScrollView {
            VStack(spacing: 8) {
                NoticeRow()
                Text("Mobility test")
                    .font(.caption2)
                    .foregroundStyle(WatchInk.text2)
                Text(test.label)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                if test.measure == .seconds { hold }
                // How it's done, out of the way once the clock runs.
                if !draft.clock.isRunning && draft.value == nil {
                    Text(test.instructions)
                        .font(.footnote)
                        .foregroundStyle(WatchInk.text2)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if test.measure == .quality {
                    ForEach(test.ratings.indices, id: \.self) { rating($0) }
                }
                if !draft.clock.isRunning && (test.measure == .quality || draft.value != nil) {
                    Toggle("It hurt", isOn: $draft.painful)
                        .accessibilityIdentifier("mobilityTest.hurt")
                    Button {
                        guard let value = draft.value else { return }
                        model.logMobility(item: item, value: value, painful: draft.painful)
                    } label: {
                        Text("Save").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .handGestureShortcut(.primaryAction)
                    .disabled(draft.value == nil)
                    .accessibilityIdentifier("mobilityTest.save")
                }
            }
        }
        // It stops by itself at a minute, with a tap on the wrist: nobody in a deep squat is reading the screen.
        .task(id: draft.clock.started) {
            guard let end = draft.clock.endsAt else { return }
            do { try await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow))) } catch { return }
            draft.clock.stop(now: Date())
            WKInterfaceDevice.current().play(.success)
        }
    }

    @ViewBuilder private var hold: some View {
        if let held = draft.clock.held {
            Text("\(held) s held")
                .font(.title2.weight(.semibold).monospacedDigit())
            Button("Again") { draft.clock.start(now: Date()) }
                .buttonStyle(.glass)
                .accessibilityLabel("Take the hold again")
                .accessibilityIdentifier("mobilityTest.again")
        } else if let started = draft.clock.started, let end = draft.clock.endsAt {
            Text(timerInterval: started...end, countsDown: false)
                .font(.system(size: 44, weight: .bold).monospacedDigit())
                .tracking(-1.5)
                .multilineTextAlignment(.center)
            button("Stop", "stop.fill") { draft.clock.stop(now: Date()) }
                .accessibilityIdentifier("mobilityTest.stop")
        } else {
            button("Start", "play.fill") { draft.clock.start(now: Date()) }
                .accessibilityLabel("Start the hold")
                .accessibilityIdentifier("mobilityTest.start")
        }
    }

    private func button(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .handGestureShortcut(.primaryAction)
    }

    private func rating(_ index: Int) -> some View {
        let picked = draft.rating == index
        return Button {
            draft.rating = index
        } label: {
            HStack {
                Text(draft.test.ratings[index])
                Spacer()
                if picked { Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(Color.accentColor) }
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityAddTraits(picked ? .isSelected : [])
        .accessibilityIdentifier("mobilityTest.rating\(index)")
    }
}
