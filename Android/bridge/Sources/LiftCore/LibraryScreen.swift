import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

// The library beside an exercise, as Kotlin receives it: `BridgeJSON` of these values, decoded into `:lift:shared`'s
// `LibraryContract.kt`, which mirrors them field for field. Internal, so jextract makes no Java for them; `library-request.json` and
// `library-screen.json` in `Android/bridge/Contract` hold the two sides to one shape (ContractTests says how to change it). What passes
// the filters, and in what order, is ExerciseLibrary's `ExerciseFilter`; the exercise beside the list is `exerciseJSON`'s.

/// What was typed and picked, each filter by the id of its option. Nil: any.
struct LibraryRequest: Codable, Equatable {
    var query: String
    var kind: String?
    var pattern: String?
    var equipment: String?
    var muscle: String?
    /// A joint loaded lightly or not at all.
    var easyOn: String?
    /// "In my gym" and "Safe with my injuries".
    var inMyGym: Bool
    var safe: Bool
    /// The exercise shown beside the list.
    var selected: String?
}

struct LibraryScreen: Codable, Equatable {
    /// "104 of 214 exercises".
    var shown: Int
    var total: Int
    /// The ones that pass, best first.
    var rows: [LibraryRowView]
    /// What each menu offers under "any". The movements and the equipment are those of the kind picked. A joint's `detail` is its name as it's
    /// said in "Easy on the knee".
    var kinds: [ChoiceOption]
    var patterns: [ChoiceOption]
    var equipment: [ChoiceOption]
    var muscles: [ChoiceOption]
    var joints: [ChoiceOption]
    /// The exercise shown is among the rows. One that isn't stays shown.
    var selectedIsShown: Bool
}

struct LibraryRowView: Codable, Equatable {
    var id: String
    var name: String
    /// "Barbell · Squat".
    var kindLine: String
    /// "In block".
    var inBlock: Bool
    var aside: Bool
    /// By an injury in force.
    var ruledOut: Bool
    /// What its menu does (a `PlanAnswer`'s action): setAside or allowBack. Nil: neither.
    var action: String?
}

extension LibraryRowView {
    init(_ exercise: Exercise, standing: ExerciseStanding, inBlock: Bool, ruledOut: Bool) {
        self.init(
            id: exercise.id, name: exercise.name, kindLine: exercise.kindLine, inBlock: inBlock, aside: standing.aside, ruledOut: ruledOut,
            action: standing.action?.rawValue)
    }
}
