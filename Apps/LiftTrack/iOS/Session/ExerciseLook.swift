import ExerciseLibrary
import LiftEngine
import SwiftUI
import SystemCore

// Looking at another exercise mid-session (`SessionLook`): the way back to the one in front of you,
// and doing the one looked at now. The same two on the phone, the scoreboard and the two panes.

/// The way back, over the dock for as long as another exercise shows. It names the exercise in front
/// of you, since the dock under it still logs that one's set or runs its rest. Where
/// the dock is folded away (`folded(_:)`), it keeps a running rest's countdown.
struct BackToCurrent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.sessionScale) private var scale
    let live: LiveSession
    /// Whether the dock is folded away, so the rest's countdown is here.
    let folded: Bool
    let back: () -> Void

    var body: some View {
        if let index = SessionLook.followed(in: live) {
            let name = model.catalog.resolve(live.items[index].exerciseID).name
            let countdown =
                folded
                ? model.activeRest.map { Text(timerInterval: Date()...max(Date(), $0.endsAt), countsDown: true) } : nil
            Button(action: back) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(live.isComplete ? "Every set is done" : model.activeRest == nil ? "Now" : "Up next").eyebrow(.accentColor)
                        Text(name).font(scale.isLarge ? .title3.weight(.semibold) : .subheadline.weight(.semibold)).foregroundStyle(Ink.text)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        if let countdown {
                            countdown.font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Ink.text2)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    Spacer(minLength: 8)
                    Label("Back", systemImage: "arrow.uturn.backward")
                        .font((scale.isLarge ? Font.body : .subheadline).weight(.semibold))
                        .foregroundStyle(Ink.text)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 36)
                        .background(Ink.raised, in: .capsule)
                        .fixedSize()
                }
                .padding(.leading, 18)
                .padding(.trailing, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .background(.cardBackground, in: .rect(cornerRadius: 22, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Ink.hairline, lineWidth: 1) }
                .contentShape(.rect(cornerRadius: 22))
            }
            .buttonStyle(.plain)
            .hoverHighlight()
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("Back to \(name)")
            .accessibilityValue(countdown ?? Text(verbatim: ""))
            .accessibilityHint(live.isComplete ? "Every set is done" : "The exercise you're on")
            .accessibilityIdentifier("session.backToCurrent")
        }
    }
}

extension View {
    /// The dock out of the way of another exercise's sets, where it and the way back would cover them:
    /// at the accessibility text sizes, and in a short window (`tooShort(_:)`). Folded rather than gone,
    /// so a load already changed, or a drill's timer, is as it was on the way back; disabled, so its
    /// keyboard shortcuts don't log a set out of sight.
    func folded(_ folds: Bool) -> some View {
        frame(height: folds ? 0 : nil, alignment: .top)
            .opacity(folds ? 0 : 1)
            .disabled(folds)
            .accessibilityHidden(folds)
    }

    /// Notes whether a session's page is too short to show another exercise's sets over a rest: the
    /// Mac's and Vision Pro's windows at their first size, an iPhone Duo closed. The keyboard doesn't
    /// count, or typing a load would fold the dock it's typed in.
    func tooShort(_ short: Binding<Bool>) -> some View {
        background {
            Color.clear.ignoresSafeArea(.keyboard)
                .onGeometryChange(for: Bool.self) {
                    $0.size.height < 740
                } action: {
                    short.wrappedValue = $0
                }
        }
    }
}

/// Do this now, for the exercise looked at, with what becomes of the one in front of you beside it; or
/// why not, when it's done, skipped or coming up by itself.
struct DoNowRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let live: LiveSession
    let index: Int

    var body: some View {
        if let offer = DoNowOffer.of(index, in: live, catalog: model.catalog) {
            let words = offer.words(for: index, in: live, catalog: model.catalog)
            // One row, since a running rest leaves the phone's page little height; stacked at the
            // accessibility sizes, where the note beside the button would be a word to a line.
            let layout =
                typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
            layout {
                if case .ready = offer {
                    Button {
                        model.update { $0.doNext(item: index) }
                    } label: {
                        Label("Do this now", systemImage: "arrow.up.to.line")
                    }
                    .secondaryAction()
                    .fixedSize()
                    .accessibilityIdentifier("session.doNow")
                }
                // A test has no sets to tap: this is how a wrong result is put right.
                if live.canRetakeMobility(item: index) {
                    Button {
                        model.update { $0.retakeMobility(item: index) }
                    } label: {
                        Label("Take it again", systemImage: "arrow.counterclockwise")
                    }
                    .secondaryAction()
                    .fixedSize()
                    .accessibilityIdentifier("session.retakeMobility")
                }
                Text(words).font(.caption).foregroundStyle(Ink.text2).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("session.doNowNote")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension DoNowOffer {
    /// What's said under the button, or in its place.
    func words(for index: Int, in live: LiveSession, catalog: ExerciseCatalog) -> String {
        func name(_ index: Int) -> String { catalog.resolve(live.items[index].exerciseID).name }
        let item = live.items[index]
        switch self {
        case .ready(let partners, let first):
            guard let current = live.current?.item else { return "" }
            if partners.isEmpty { return "\(name(current)) waits until it's done." }
            let pair = partners.map(name).formatted(.list(type: .and))
            let order = first.map { partners.count == 1 ? ", which goes first" : ". \(name($0)) goes first" } ?? ""
            return "A superset with \(pair)\(order). \(name(current)) waits until they're done."
        case .alternates(let partners):
            return "A superset with \(partners.map(name).formatted(.list(type: .and))). You alternate, so it comes up by itself."
        case .done:
            if let result = item.mobility { return "Done: \(Format.mobility(result))." }
            return item.sets.contains(where: item.canCorrect) ? "Done. Tap a set to correct it." : "Done."
        case .skipped:
            return item.takesMoreSets ? "Skipped. To do it after all, add a set from its menu." : "Skipped."
        }
    }
}
