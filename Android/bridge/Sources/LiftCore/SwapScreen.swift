import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

extension LiftApp {
    /// An exercise's swaps (a `SwapRequest`), as `BridgeJSON` of a `SwapScreen`: what `SwapOptions` offers, the same call iOS's swap
    /// sheet makes: the best fits (`Substitutions.candidates`, twenty at most) with no query, else a search of the strength
    /// exercises the gym allows and the injuries let through. Each carries `SwapReason.line`. An exercise that isn't in the session
    /// has no swaps. Nothing is saved.
    public func swapJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: SwapRequest = try Self.decode(requestJSON)
        try restoreLive(moment)
        let state = try current(moment)
        guard let live, let index = live.items.firstIndex(where: { $0.id.uuidString == request.itemID }),
            let snapshot = state.snapshot, let analysis = state.analysis
        else { return BridgeJSON.string(SwapScreen(options: [])) }
        let exercise = catalog.resolve(live.items[index].exerciseID)
        let injuries = analysis.life.injuries
        let options = SwapOptions.options(
            for: exercise, query: request.query, catalog: catalog, availability: snapshot.gymForToday.availability, injuries: injuries,
            avoid: state.settings.avoid)
        return BridgeJSON.string(
            SwapScreen(
                options: options.map {
                    SwapOption(exerciseID: $0.id, name: $0.name, reason: SwapReason.line(for: $0, replacing: exercise, injuries: injuries))
                }))
    }
}
