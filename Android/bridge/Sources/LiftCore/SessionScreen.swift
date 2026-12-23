import ExerciseLibrary
import LiftEngine
import SystemCore

// What Stadig Lift's session screen shows, as Kotlin receives it: `BridgeJSON` of these values, decoded into
// `SessionScreen.kt`'s mirror of them. Internal, so jextract makes no Java for them; the golden files in
// `Android/bridge/Contract` hold the two sides to one shape (ContractTests says how to change it). Every
// number and word choice is made here or in LiftEngine: Kotlin only prints them.

/// The session at one moment: the set in front of the person, and how far along they are.
struct SessionScreen: Codable, Equatable {
    var title: String
    /// The next open set, warm-ups included; nil once the session is complete.
    var prompt: SetView?
    /// Every set the session walks through, warm-ups included, so the two meet once it's complete.
    var done: Int
    var total: Int
    /// LiftEngine's answer, which the screen shows as it is.
    var isComplete: Bool
}

/// One set as the person sees it before doing it.
struct SetView: Codable, Equatable {
    var exerciseName: String
    var position: PositionView
    var targetReps: Int
    var load: LoadView
}

/// Which set this is, as LiftEngine's `SetPosition` counts it: "Warm-up 1 of 2", "Set 2 of 3", "Fast 1 of 2".
struct PositionView: Codable, Equatable {
    var warmup: Bool
    var fast: Bool
    /// 1-based within its group.
    var number: Int
    var count: Int
}

/// A load as the set shows it: the kind picks the words, and the amount, in `unit`, is the number, unrounded
/// (each platform prints at most two decimals).
struct LoadView: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable {
        /// No load yet: "Pick a weight".
        case pick
        /// Bodyweight-plus or assisted at 0 kg or less: "Bodyweight".
        case bodyweight
        /// An exercise that takes no load (`LoadBasis.none`): the set shows its reps alone, on the phone and the
        /// watch, as iOS's do.
        case none
        case external
        case perHand
        case added
        case assisted
    }

    var kind: Kind
    /// Nil for the kinds that are words alone or nothing (pick, bodyweight, none), and only for them: Kotlin's
    /// `LoadView` fails to decode any other pairing.
    var amount: Double?
    /// `WeightUnit`'s raw value: "kg" or "lb".
    var unit: String
}

extension PositionView {
    init(_ position: SetPosition) {
        self.init(warmup: position.isWarmup, fast: position.isFast, number: position.number, count: position.count)
    }
}

extension LoadView {
    /// A set's load, `kg` read by how the exercise is loaded. An exercise that takes no load shows none, whatever
    /// weight its set carries, as iOS's scoreboard and the watch's set face do: so the basis comes before the
    /// weight, where `LoadReading` reads a missing weight first.
    ///
    /// Throws `.storage` for an amount that isn't a finite number (a file or a calculation gone wrong), which JSON can't hold.
    init(kg: Double?, basis: LoadBasis, unit: WeightUnit) throws(LiftCoreError) {
        guard let reading = LoadReading.shown(kg: kg, unit: unit, basis: basis) else {
            self.init(kind: .none, amount: nil, unit: unit.rawValue)
            return
        }
        try self.init(reading, unit: unit)
    }

    init(_ reading: LoadReading, unit: WeightUnit) throws(LiftCoreError) {
        let (kind, amount): (Kind, Double?) =
            switch reading {
            case .pickWeight: (.pick, nil)
            case .bodyweight: (.bodyweight, nil)
            // Never shown, so never sent.
            case .unloaded: (.none, nil)
            case .external(let value): (.external, value)
            case .perHand(let value): (.perHand, value)
            case .added(let value): (.added, value)
            case .assisted(let value): (.assisted, value)
            }
        if let amount, !amount.isFinite { throw .storage("A load that isn't a number: \(amount)") }
        self.init(kind: kind, amount: amount, unit: unit.rawValue)
    }
}

extension SetView {
    /// Set `index` of `item`, its load read in `unit` by how the exercise is loaded, as iOS's scoreboard shows it.
    init(item: LiveItem, set index: Int, catalog: ExerciseCatalog, unit: WeightUnit) throws(LiftCoreError) {
        let exercise = catalog.resolve(item.exerciseID)
        let prescription = item.sets[index].prescription
        self.init(
            exerciseName: exercise.name, position: PositionView(SetPosition(index, in: item.sets)), targetReps: prescription.targetReps,
            load: try LoadView(kg: prescription.loadKg, basis: exercise.loadBasis, unit: unit))
    }
}
