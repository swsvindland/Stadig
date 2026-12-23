import Foundation
import LiftEngine

// Looking at another exercise mid-session on Android: LiftEngine's `SessionLook` and `DoNowOffer`, as iOS's page uses them. Kotlin
// keeps the id of the exercise looked at and names it in every request (`SessionRequest.look`); the answer says whether it still
// shows (`LiveView.look`), so what ends a look is the engine's to say and never Kotlin's.

extension LiftApp {
    /// The look a request is made from. The one this handle holds, while the request still names its exercise: it knows how the session
    /// stood when it was opened, and so ends when iOS's does. One opened now, for another exercise, or for the same one when a tap asks
    /// for it (`opening`, the action `look`): iOS's tap on the row that shows opens it again. None when the request names none, or an
    /// exercise that isn't in the session: the page then follows the session, and that is no error.
    static func look(_ named: String?, opening: Bool, held: SessionLook, in live: LiveSession?) -> SessionLook {
        guard let live, let named, let index = live.items.firstIndex(where: { $0.id.uuidString == named }) else { return SessionLook() }
        if !opening, held.away(in: live) == index { return held }
        var look = SessionLook()
        look.open(index, in: live)
        return look
    }
}

extension LiveSessionBuilder {
    /// What the page adds while another exercise shows, or nil while it follows the session.
    func lookView() -> LookView? {
        guard let index = look.away(in: live), let followed = SessionLook.followed(in: live) else { return nil }
        let offer = DoNowOffer.of(index, in: live, catalog: catalog)
        return LookView(
            itemID: live.items[index].id.uuidString,
            doNow: offer.map {
                DoNowView(
                    offered: Self.offered($0), words: $0.words(for: index, in: live, catalog: catalog),
                    retake: live.canRetakeMobility(item: index))
            },
            back: BackView(name: catalog.resolve(live.items[followed].exerciseID).name, state: backState()))
    }

    /// The choices of the exercise that shows, for the session's menu; nil once every set is done and none is looked at. "Do this now" is
    /// on the page itself while looking, so the menu never has it.
    func shownOptions() -> ItemOptionsView? {
        guard let index = look.away(in: live) ?? live.current?.item else { return nil }
        var options = ItemOptionsView(ItemOptions.of(index, in: live, current: live.current?.item == index, catalog: catalog))
        options.doNow = false
        return options
    }

    /// Whether the button shows: not for a partner that comes up by itself, or an exercise done or skipped.
    private static func offered(_ offer: DoNowOffer) -> Bool {
        if case .ready = offer { return true }
        return false
    }

    /// What the exercise in front of you is to someone looking at another.
    private func backState() -> String {
        live.isComplete ? "done" : live.activeRest(now: moment.now) == nil ? "now" : "upNext"
    }
}
