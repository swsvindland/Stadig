import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

extension LiftApp {
    /// The library's list for what's typed and picked (a `LibraryRequest`), as `BridgeJSON` of a `LibraryScreen`. A read, as `planJSON` says,
    /// of the gym, the injuries and the block there are now; before setup it's the library alone.
    public func libraryJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: LibraryRequest = try Self.decode(requestJSON)
        let kind: ExerciseKind? = try Self.picked(request.kind, "kind")
        let muscle: Muscle? = try Self.picked(request.muscle, "muscle")
        let easyOn: Joint? = try Self.picked(request.easyOn, "joint")
        let (pattern, equipment): (MovementPattern?, Equipment?) =
            (try Self.picked(request.pattern, "movement"), try Self.picked(request.equipment, "equipment"))
        try restoreLive(moment)
        let state = try current(moment)
        let injuries = state.analysis?.life.injuries ?? []
        let filter = ExerciseFilter(
            kind: kind, pattern: pattern, equipment: equipment, muscle: muscle, easyOn: easyOn,
            availability: request.inMyGym ? state.gym.availability : nil, injuries: request.safe ? injuries : nil)
        let block = state.analysis?.mesocycle
        let inBlock = block?.exerciseIDs ?? []
        let rows = filter.apply(to: catalog.all, query: request.query).map { exercise in
            LibraryRowView(
                exercise,
                standing: ExerciseStanding(
                    exercise, block: block, settings: state.settings, lifeModes: state.lifeModes, today: moment.today),
                inBlock: inBlock.contains(exercise.id), ruledOut: injuries.contains { $0.excludes(exercise) })
        }
        return BridgeJSON.string(
            LibraryScreen(
                shown: rows.count, total: catalog.all.count, rows: rows,
                kinds: ExerciseKind.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) },
                patterns: ExerciseFilter.patterns(in: catalog.all, kind: kind).map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) },
                equipment: ExerciseFilter.equipment(in: catalog.all, kind: kind).map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) },
                muscles: Muscle.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) },
                joints: Joint.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: $0.label.lowercased()) },
                selectedIsShown: rows.contains { $0.id == request.selected }))
    }

    /// A filter's option by its id, or any.
    private static func picked<Value: RawRepresentable>(_ raw: String?, _ what: String) throws(LiftCoreError) -> Value?
    where Value.RawValue == String {
        guard let raw else { return nil }
        return try named(raw, what) as Value
    }
}
