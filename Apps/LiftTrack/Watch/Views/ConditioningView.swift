import ExerciseLibrary
import HealthBridge
import LiftEngine
import SwiftUI
import SystemCore

/// A cardio piece: what it asks for and Start, then its clock and the heart rate, then the numbers it came to and how it went
/// (`CardioConfirmView`). The rules are LiftEngine's `CardioDraft`; the clock is this Watch's, or the phone's for a piece
/// started there.
struct ConditioningView: View {
    @Environment(WatchModel.self) private var model
    let item: Int

    var body: some View {
        if let live = model.live, live.items.indices.contains(item), let plan = live.items[item].cardioPlan, let entry = model.cardio(item) {
            switch entry.draft.stage {
            case .ready, .running:
                face(plan, entry.draft)
            case .confirming, .howFar:
                // Each asks something else, so it begins at its top with a crown of its own.
                CardioConfirmView(item: item, entry: entry)
                    .id(entry.draft.stage)
            }
        }
    }

    private func face(_ plan: ConditioningPlan, _ draft: CardioDraft) -> some View {
        ScrollView {
            VStack(spacing: 6) {
                NoticeRow()
                Text(model.exercise(item).name)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text(plan.summary)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(WatchInk.text2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("cardio.target")
                if let started = draft.started {
                    if plan.isTimed {
                        timedClock(plan, started: started)
                    } else {
                        clock(started)
                    }
                    heartRate
                    button("Done", "checkmark") { model.endCardio(item: item) }
                        .accessibilityIdentifier("cardio.done")
                } else {
                    button("Start", "play.fill") { model.startTimer(item: item, set: 0) }
                        .accessibilityIdentifier("cardio.start")
                }
                // Under the button: worth knowing before and during, but never in the way of Start or Done.
                if let note = draft.noteForTheEnd {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(WatchInk.text2)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("cardio.note")
                }
            }
        }
    }

    private func button(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .handGestureShortcut(.primaryAction)
    }

    /// The time so far, which is all there is to say of a piece that runs until an amount: the machine counts that.
    private func clock(_ started: Date) -> some View {
        Text(timerInterval: started...started.addingTimeInterval(24 * 3600), countsDown: false)
            .font(.system(size: 40 * WatchFace.scale, weight: .bold).monospacedDigit())
            .tracking(-1)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .multilineTextAlignment(.center)
            .accessibilityLabel("Time")
    }

    /// The time against the planned minutes, and which part of an interval it's in.
    private func timedClock(_ plan: ConditioningPlan, started: Date) -> some View {
        TimelineView(.periodic(from: started, by: 1)) { context in
            let elapsed = max(0, context.date.timeIntervalSince(started))
            let planned = Double(max(1, plan.minutes) * 60)
            VStack(spacing: 4) {
                clock(started)
                    .foregroundStyle(elapsed >= planned ? WatchInk.good : WatchInk.text)
                ProgressView(value: min(1, elapsed / planned))
                    .tint(elapsed >= planned ? WatchInk.good : Color.accentColor)
                    .accessibilityHidden(true)
                Text("of \(plan.minutes) min")
                    .font(.caption2)
                    .foregroundStyle(WatchInk.text2)
                if let phase = plan.phase(elapsed: elapsed) {
                    Label(
                        phase.work ? "Work · \(phase.left) s" : "Easy · \(phase.left) s",
                        systemImage: phase.work ? "flame.fill" : "wind"
                    )
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(phase.work ? WatchInk.ok : Color.accentColor)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// "142 bpm · Zone 3": how it's going, not something to keep to.
    @ViewBuilder private var heartRate: some View {
        if let bpm = model.heartRate {
            let zone = model.zones.zone(for: bpm)
            Label {
                Text("\(Int(bpm.rounded())) bpm · Zone \(zone)").monospacedDigit()
            } icon: {
                Image(systemName: "heart.fill").foregroundStyle(HeartRateZones.tint(for: zone))
            }
            .font(.headline)
            .accessibilityElement(children: .combine)
        }
    }
}
