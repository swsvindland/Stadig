import ExerciseLibrary
import LiftEngine
import SwiftUI
import SystemCore

// The scoreboard (docs/lift.md): an iPad propped against the wall three metres from the bar.
// In landscape the session's left two-thirds is the set at cinema scale, with three rating zones big
// enough for a knuckle; the right third is the whole session as a tape. Rest takes the left side
// over with the countdown at the same scale. Everything it does goes through the calls the dock
// makes (`SetDraft`, `AppModel.update`), so logging here is logging there.

/// The iPad's scoreboard: the set or the rest on the left, the session's tape on the right. A tap on the
/// tape opens an exercise on the left, over the set's logger or the rest, until it's closed.
struct Scoreboard: View {
    @Environment(AppModel.self) private var model
    let live: LiveSession
    @Binding var look: SessionLook
    let swap: (Int) -> Void
    let edit: (Int, Int) -> Void
    let finish: () -> Void

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                left
                    .frame(width: geometry.size.width * 2 / 3)
                    .frame(maxHeight: .infinity)
                SessionTape(live: live, shown: look.shown(in: live)) { look.open($0, in: live) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.cardBackground)
            }
        }
        .background(.pageBackground)
        // A container of its own, so the identifier isn't given to every element in it.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("session.scoreboard")
        // Read from across the room: the screen stays on while the board is up.
        .onAppear { Platform.keepScreenAwake(true) }
        .onDisappear { Platform.keepScreenAwake(false) }
    }

    @ViewBuilder
    private var left: some View {
        switch BoardPane.of(live, look: look, rest: model.activeRest, asksMobility: model.asksMobility, catalog: model.catalog) {
        case .exercise:
            ExercisePane(live: live, look: $look, swap: swap, edit: edit, finish: finish)
                .padding(.vertical, 16)
        case .rest(let rest):
            BoardRest(live: live, rest: rest)
        case .mobility:
            // In place of the first drill's board, as on the floor.
            MobilityAsk(large: true)
                .padding(40)
                .frame(maxHeight: .infinity)
        case .set(let item, let set, let kind):
            BoardSet(live: live, item: item, set: set, kind: kind)
                .id(live.items[item].sets[set].id)
        case .logger(let index):
            // A conditioning piece, the sauna, a mobility test, or every set done: the logger as the two panes have it.
            VStack(alignment: .leading, spacing: 16) {
                if let index {
                    Text(model.catalog.resolve(live.items[index].exerciseID).name)
                        .font(.system(size: 56, weight: .heavy)).tracking(-2)
                        .foregroundStyle(Ink.text)
                        .lineLimit(2).minimumScaleFactor(0.5)
                    if let test = live.items[index].mobilityTest {
                        Text(test.instructions).font(.title2).foregroundStyle(Ink.text2).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                BottomPanel(finish: finish)
            }
            .padding(40)
        }
    }
}
