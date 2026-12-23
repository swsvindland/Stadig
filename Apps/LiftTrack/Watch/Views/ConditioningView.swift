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
            case .ready:
                ready(plan, entry.draft)
            case .running:
                if let started = entry.draft.started { running(plan, started: started) }
            case .confirming, .howFar:
                // Each asks something else, so it begins at its top with a crown of its own.
                CardioConfirmView(item: item, entry: entry)
                    .id(entry.draft.stage)
            }
        }
    }

    private func ready(_ plan: ConditioningPlan, _ draft: CardioDraft) -> some View {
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
                button("Start", "play.fill") { model.startTimer(item: item, set: 0) }
                    .accessibilityIdentifier("cardio.start")
                // Only before it runs: then the face is the clock's, and the numbers are asked for after Done.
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

    /// Everything on one screen of the smallest Watch, the 40 mm's 169 points under the time, at the default text size. Done is
    /// at the foot whatever is over it, as the set's band is: a long name, larger text or a notice scrolls under it.
    private func running(_ plan: ConditioningPlan, started: Date) -> some View {
        ScrollView {
            VStack(spacing: 3) {
                NoticeRow()
                Text(model.exercise(item).name)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(plan.runningSummary)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(WatchInk.text2)
                    .multilineTextAlignment(.center)
                    // One that's for a time has its bar and its minutes to show as well.
                    .lineLimit(plan.isTimed ? 1 : 2)
                    .minimumScaleFactor(0.7)
                    .accessibilityIdentifier("cardio.target")
                if plan.isTimed {
                    timedClock(plan, started: started)
                } else {
                    clock(started, points: 40)
                }
                heartRate
            }
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 3) {
            button("Done", "checkmark") { model.endCardio(item: item) }
                .accessibilityIdentifier("cardio.done")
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
    private func clock(_ started: Date, points: CGFloat) -> some View {
        Text(timerInterval: started...started.addingTimeInterval(24 * 3600), countsDown: false)
            .font(.system(size: points * WatchFace.scale, weight: .bold).monospacedDigit())
            .tracking(-1)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .multilineTextAlignment(.center)
            .accessibilityLabel("Time")
    }

    /// The time against the planned minutes, as a fill on a track, and which part of an interval it's in beside them.
    private func timedClock(_ plan: ConditioningPlan, started: Date) -> some View {
        TimelineView(.periodic(from: started, by: 1)) { context in
            let elapsed = max(0, context.date.timeIntervalSince(started))
            let planned = Double(max(1, plan.minutes) * 60)
            let over = elapsed >= planned
            VStack(spacing: 3) {
                clock(started, points: 30)
                    .foregroundStyle(over ? WatchInk.good : WatchInk.text)
                GeometryReader { geometry in
                    Capsule()
                        .fill(over ? WatchInk.good : Color.accentColor)
                        .frame(width: geometry.size.width * min(1, elapsed / planned))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(WatchInk.track, in: .capsule)
                }
                .frame(height: 5)
                .accessibilityHidden(true)
                HStack(spacing: 6) {
                    if let phase = plan.phase(elapsed: elapsed) {
                        Label(
                            phase.work ? "Work · \(phase.left) s" : "Easy · \(phase.left) s",
                            systemImage: phase.work ? "flame.fill" : "wind"
                        )
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(phase.work ? WatchInk.ok : Color.accentColor)
                    }
                    Text("of \(plan.minutes) min")
                        .font(.caption2)
                        .foregroundStyle(WatchInk.text2)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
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
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .accessibilityElement(children: .combine)
        }
    }
}
