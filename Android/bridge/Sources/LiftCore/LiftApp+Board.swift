import BridgeSupport
import LiftEngine

// The session's scoreboard. It has no action of its own: what's logged, changed or skipped on it is `sessionJSON`'s.

extension LiftApp {
    /// The scoreboard of the session in progress, as `BridgeJSON` of a `BoardScreen`: the exercise `sessionJSON` last had open is the one it
    /// shows. A read, asked after each answer of `sessionJSON` and at each new minute, which moves when what's left should start.
    public func boardJSON(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try restoreLive(moment)
        guard let live else { return BridgeJSON.string(BoardScreen(board: nil)) }
        let context = try context(try current(moment))
        // The numbers as `sessionJSON` would have them for the set in front now: a rest that has run out has brought the next one to it.
        var work = Working(live: live, draft: draft, mobility: mobility, look: look)
        prepareDraft(&work, context, moment)
        let builder = LiveSessionBuilder(
            live: live, draft: work.draft, mobility: mobility, look: look, snapshot: context.snapshot, analysis: context.analysis, moment: moment)
        return BridgeJSON.string(BoardScreen(board: try builder.board()))
    }
}
