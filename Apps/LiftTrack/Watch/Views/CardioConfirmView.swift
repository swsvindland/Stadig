import LiftEngine
import SwiftUI
import SystemCore

/// After a cardio piece's Done: the level and the amount it came to, the incline or the easy part and the time under them,
/// then how it went, which logs it. "Didn't finish" with the amount still at the target asks how far first. − and + or the
/// crown put a number right; there's no typing one here, as there is on the phone.
struct CardioConfirmView: View {
    @Environment(WatchModel.self) private var model
    let item: Int
    let entry: CardioEntry
    /// The number the crown turns; nil leaves the crown to scroll.
    @FocusState private var turning: CardioDraft.Field?
    /// The crown's position; each step from where it was is a step of the number.
    @State private var crown = 0.0
    /// Which of them it may turn: never one that's scrolled out of sight.
    @State private var numbers: CrownNumbers

    init(item: Int, entry: CardioEntry) {
        self.item = item
        self.entry = entry
        _numbers = State(initialValue: CrownNumbers(entry.draft))
    }

    private var draft: CardioDraft { entry.draft }
    private var asksHowFar: Bool { draft.stage == .howFar }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                NoticeRow()
                Text(asksHowFar ? "How far did you get?" : "How did it go?")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                if asksHowFar { howFar } else { confirming }
            }
        }
        .onChange(of: crown) { old, new in
            guard let field = turning else { return }
            guard let steps = numbers.turn(field, from: old, to: new) else {
                turning = nil
                return
            }
            if steps != 0 { model.stepCardio(item: item, field, by: steps) }
        }
        .onAppear {
            turning = numbers.first
            if asksHowFar { AccessibilityNotification.Announcement("How far did you get?").post() }
        }
    }

    @ViewBuilder private var confirming: some View {
        if let missing = draft.missingNumbers {
            Text(missing)
                .font(.footnote.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("cardio.needsNumbers")
        }
        ForEach(draft.fields, id: \.self) { number($0) }
        ratings
            .padding(.top, 4)
        // Last, where it's found by someone looking for a way back and not hit by someone rating.
        if let live = model.live, entry.offersKeepGoing(in: live) {
            Button("Keep going") { model.keepCardioGoing(item: item) }
                .buttonStyle(.plain)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(WatchInk.text2)
                .frame(maxWidth: .infinity, minHeight: 40)
                .contentShape(.rect)
                .accessibilityHint("Goes back to the clock, which hasn't stopped")
                .accessibilityIdentifier("cardio.keepGoing")
        }
    }

    @ViewBuilder private var howFar: some View {
        number(.amount)
        HStack(spacing: 6) {
            Button("Back") { model.backFromHowFar(item: item) }
                .buttonStyle(.glass)
                .accessibilityHint("Goes back to how it went")
                .accessibilityIdentifier("cardio.back")
            Button {
                model.logHowFar(item: item)
            } label: {
                Text("Log").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .handGestureShortcut(.primaryAction)
            .accessibilityIdentifier("cardio.logHowFar")
        }
    }

    // MARK: The numbers

    /// The setting and the time mostly stay as they are.
    private static func isQuiet(_ field: CardioDraft.Field) -> Bool { field == .setting || field == .minutes }

    private func number(_ field: CardioDraft.Field) -> some View {
        let quiet = Self.isQuiet(field)
        let blank = draft.value(field) == nil
        let turned = turning == field
        return HStack(spacing: 4) {
            step(field, by: -1, "minus")
            VStack(spacing: 1) {
                Text(draft.number(field))
                    .font(.system(size: (quiet ? 20 : 30) * WatchFace.scale, weight: .bold).monospacedDigit())
                    .tracking(quiet ? 0 : -0.6)
                    .foregroundStyle(blank ? WatchInk.text3 : WatchInk.text)
                // Which one the crown turns.
                Capsule()
                    .fill(turned ? Color.accentColor : .clear)
                    .frame(width: 24, height: 2)
                Text(draft.caption(field))
                    .font(.caption2)
                    .foregroundStyle(WatchInk.text2)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, minHeight: 40)
            .contentShape(.rect)
            // Only one on the screen: let go of, the focus can move to another by itself.
            .focusable(numbers.takes(field))
            .focused($turning, equals: field)
            .digitalCrownRotation(
                $crown, from: -1_000, through: 1_000, by: 1, sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true
            )
            .onTapGesture { turning = field }
            // Scrolled away, it lets go of the crown, which then scrolls.
            .onScrollVisibilityChange(threshold: 0.4) { visible in
                numbers.show(field, visible)
                if !visible, turning == field { turning = nil }
            }
            step(field, by: 1, "plus")
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(draft.label(field))
        .accessibilityValue(blank ? "not filled in" : [draft.number(field), draft.symbol(field)].compactMap(\.self).joined(separator: " "))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: model.stepCardio(item: item, field, by: 1)
            case .decrement: model.stepCardio(item: item, field, by: -1)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("cardio.\(field == .minutes ? "time" : field.rawValue)")
    }

    /// − or +. It takes the crown with it, so a number begun with a tap can be gone on with.
    private func step(_ field: CardioDraft.Field, by steps: Int, _ symbol: String) -> some View {
        Button {
            turning = field
            model.stepCardio(item: item, field, by: steps)
        } label: {
            Image(systemName: symbol)
                .font(.footnote.weight(.bold))
                .frame(width: 40, height: 40)
                .background(WatchInk.surface, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
    }

    // MARK: How it went

    /// Just right is the accent and Double Tap's, as a set's is, but not while there's a number to fill in first. It can be
    /// under the screen's edge: Double Tap only presses a button that's on the screen, and scrolls toward this one until it is
    /// (Apple's "Enabling double tap").
    private var ratings: some View {
        VStack(spacing: 6) {
            ForEach(SetRating.allCases) { rating in
                if rating == .orange && !draft.needsNumbers {
                    rate(rating)
                        .buttonStyle(.glassProminent)
                        .handGestureShortcut(.primaryAction)
                } else {
                    rate(rating)
                        .buttonStyle(.glass)
                }
            }
        }
    }

    private func rate(_ rating: SetRating) -> some View {
        let name =
            switch rating {
            case .green: "Easy"
            case .orange: "JustRight"
            case .red: "Missed"
            }
        return Button {
            model.rateCardio(item: item, rating)
        } label: {
            Label(CardioText.rating(rating), systemImage: rating.symbol).frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("cardio.rating\(name)")
    }
}
