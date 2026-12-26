import BridgeSupport
import Foundation
import LiftEngine

// "Correct it" on a finished cardio piece: the correction that is open (`EditState`), with a cardio draft in place of a set's numbers.
// The rules are LiftEngine's (`CardioDraft.correcting`, `LiveSession.correctConditioning`).

extension LiftApp {
    /// The correction of a finished piece as it opens, or nil for one there's nothing to correct in.
    static func cardioCorrection(of index: Int, in live: LiveSession, _ context: Context) -> EditState? {
        guard live.canCorrectConditioning(item: index) else { return nil }
        let item = live.items[index]
        guard
            let cardio = CardioDraft.correcting(
                item, exercise: context.snapshot.catalog.resolve(item.exerciseID), distance: context.snapshot.profile.units.distance)
        else { return nil }
        var draft = SessionDraft()
        draft.cardio = cardio
        return EditState(itemID: item.id, setID: cardio.setID, draft: draft, rating: cardio.rated)
    }

    /// One of the open correction's numbers, stepped or typed as the dock's are.
    static func correctCardio(_ action: SessionAction, _ request: SessionRequest, _ work: inout Working, _ moment: Moment) throws(LiftCoreError) {
        guard var edit = work.edit, names(request, edit), var cardio = edit.draft.cardio else { return }
        let field = try cardioField(request)
        var refused = false
        if action == .cardioStep {
            cardio.step(field, by: try direction(request.step))
        } else {
            refused = !cardio.type(typedNumber(request), field)
        }
        edit.draft.cardio = cardio
        edit.refusals.changed(RefusedNumber(field), refused: refused, now: moment.now)
        work.edit = edit
    }

    /// Saves the open correction of a piece. Left as it was, nothing is written: the session's time would move, and with it the file, for
    /// a correction of nothing. With no rating yet it stays open, as iOS's Save waits for one.
    static func saveCardioCorrection(_ edit: EditState, _ request: SessionRequest, _ work: inout Working, _ moment: Moment) {
        guard var cardio = edit.draft.cardio, var live = work.live, let index = live.item(edit.itemID), let rating = edit.rating,
            let logged = cardio.rate(rating, now: moment.now)
        else { return }
        let before = live.items
        live.correctConditioning(item: index, minutes: logged.minutes, result: logged.result, now: moment.done(request, in: live))
        work.edit = nil
        guard live.items != before else { return }
        work.live = live
        work.changed = true
    }
}
