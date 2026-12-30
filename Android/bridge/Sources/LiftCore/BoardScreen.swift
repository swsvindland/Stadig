import ExerciseLibrary
import LiftEngine
import SystemCore

// The scoreboard over the bridge, from LiftEngine's facts (`BoardPane`, `BoardFacts`, `TapeFacts`): the set or the rest at a size read from
// across the room, beside the whole session as a tape. What the session's own screen says already isn't said again: the weight, the reps
// and the buttons are its dock's (`LoggerView`), and so is the rest's clock (`RestView`).

struct BoardScreen: Codable, Equatable {
    /// Nil without a session in progress.
    var board: BoardView?
}

struct BoardView: Codable, Equatable {
    var sessionID: String
    /// What fills the board beside the tape: exercise (one opened from the tape, as the session's page shows it), rest, mobility (the
    /// question before it), set, or logger, the session's own dock where the board has no size of its own.
    var pane: String
    /// With the pane set.
    var set: BoardSetView?
    /// With the pane rest.
    var rest: BoardRestView?
    /// With the pane logger, but for a session with every set done.
    var logger: BoardLoggerView?
    var tape: TapeView
}

/// The set in front of you.
struct BoardSetView: Codable, Equatable {
    var itemID: String
    var setID: String
    /// What the eyebrow begins with, one of these three: a `SetStyle` raw value, a superset, or the block's label.
    var style: String?
    var superset: Bool
    var block: String?
    var muscle: String?
    /// "Exercise 1 of 6".
    var exercise: Int
    var exercises: Int
    var name: String
    /// "Set 2 of 3", counted apart for warm-ups, work and fast sets.
    var warmup: Bool
    var fast: Bool
    var number: Int
    var count: Int
    /// Said in place of that: the block's label, for a drill done once.
    var placeBlock: String?
    /// The sets counted with this one, each done, now or open; none for a set by itself.
    var strip: [String]
    var lastTime: SetLineView?
    /// How a pair goes while it warms up, in the engine's words.
    var supersetLine: String?
    /// rate, warmup, fast, stop, max, hold, holding or log.
    var prompt: String
    /// With the prompt hold.
    var holdSeconds: Int?
    /// At the weight set now; nil for what isn't loaded with plates, and for a weight they don't make.
    var plates: PlatesView?
}

/// What goes on the bar.
struct PlatesView: Codable, Equatable {
    /// One side's plates, heaviest first, in the unit.
    var perSide: [Double]
    /// The same in kilograms, which the drawing sizes them by.
    var kilograms: [Double]
    /// One side's together.
    var side: Double
    /// The empty bar.
    var bar: Double
    /// `WeightUnit`'s raw value.
    var unit: String
}

/// What the rest's board says beside the dock's own rest.
struct BoardRestView: Codable, Equatable {
    /// The exercise the rest follows, "Rest · exercise 2 of 6"; nil when it has gone.
    var exercise: Int?
    var exercises: Int
    var name: String?
    /// The bar for the set after it.
    var nextPlates: PlatesView?
}

struct BoardLoggerView: Codable, Equatable {
    var name: String
    /// How a mobility test is done.
    var instructions: String?
}

/// The session as a tape.
struct TapeView: Codable, Equatable {
    /// "assessment", "deload" or "week" (with `blockWeek`), as `TodaySession` has them.
    var stage: String?
    var blockWeek: Int?
    var checkIn: Bool
    var rows: [TapeRowView]
    var resting: Bool
    /// The whole of the rest being taken, or of the one after the set in front of you; nil when there's none.
    var restAfterSeconds: Int?
    /// Nil once every set is done.
    var doneByMillis: Int64?
}

struct TapeRowView: Codable, Equatable {
    var itemID: String
    var name: String
    /// When it should start; nil once it's begun or been skipped, and for the sauna.
    var startMillis: Int64?
    /// Whether each warm-up is done.
    var warmups: [Bool]
    var ticks: [TickView]
    var line: TapeLineView
    var current: Bool
    /// The one the board shows.
    var shown: Bool
    var done: Bool
}

struct TickView: Codable, Equatable {
    /// done, now, next (once the rest is over), open or skipped.
    var state: String
    /// A `SetRating` raw value.
    var rating: String?
    var fast: Bool
}

/// `TapeFacts.Line`'s one case: its own fields filled, and the rest nil or false.
struct TapeLineView: Codable, Equatable {
    /// set, restThenSet, mobilityTest, restThenMobility, cardio, restThenCardio, done, skipped, sets or block.
    var kind: String
    var warmup: Bool
    var fast: Bool
    var number: Int?
    var count: Int?
    /// A `SetStyle` raw value.
    var style: String?
    /// The set's first set alone.
    var target: SetLineView?
    /// The engine's own: a cardio piece's line, a block's label.
    var words: String?
    var sets: Int?
    var reps: Int?
    var seconds: Int?
    /// The engine's words where "3 × 8" isn't all of it.
    var styled: String?
    var load: LoadView?
}

extension LiveSessionBuilder {
    /// The scoreboard as the session stands.
    func board() throws(LiftCoreError) -> BoardView {
        let rest = live.activeRest(now: moment.now)
        let pane = BoardPane.of(live, look: look, rest: rest, asksMobility: mobility.asks(live), catalog: catalog)
        var view = BoardView(sessionID: live.id.uuidString, pane: Self.token(pane), set: nil, rest: nil, logger: nil, tape: try tape(rest))
        switch pane {
        case .exercise, .mobility: break
        case .rest(let rest): view.rest = try boardRest(rest)
        case .set(let item, let set, let kind): view.set = try boardSet(item: item, set: set, kind: kind)
        case .logger(let index):
            view.logger = index.map {
                BoardLoggerView(name: catalog.resolve(live.items[$0].exerciseID).name, instructions: live.items[$0].mobilityTest?.instructions)
            }
        }
        return view
    }

    private func boardSet(item index: Int, set setIndex: Int, kind: FloorSet) throws(LiftCoreError) -> BoardSetView {
        let item = live.items[index]
        let exercise = catalog.resolve(item.exerciseID)
        let facts = BoardFacts.of(
            live, item: index, set: setIndex, kind: kind, exercise: exercise, loadKg: draft.loadKg, timing: draft.timerStart != nil,
            increments: increments(for: exercise),
            lastTime: { number in
                LastTime.set(analysis.history[exercise.id] ?? [], setNumber: number, today: moment.today, timeZone: moment.zone)
            })
        var view = BoardSetView(
            itemID: item.id.uuidString, setID: item.sets[setIndex].id.uuidString, style: nil, superset: false, block: nil, muscle: facts.muscle,
            exercise: facts.exercise, exercises: facts.exercises, name: exercise.name, warmup: facts.place.isWarmup, fast: facts.place.isFast,
            number: facts.place.number, count: facts.place.count, placeBlock: facts.block?.label, strip: facts.strip.map(Self.token),
            lastTime: nil, supersetLine: facts.supersetLine, prompt: Self.token(facts.prompt), holdSeconds: nil,
            plates: try facts.plates.map(Self.plates))
        switch facts.lead {
        case .style(let style): view.style = style.rawValue
        case .superset: view.superset = true
        case .block(let block): view.block = block.label
        }
        if case .hold(let seconds) = facts.prompt { view.holdSeconds = seconds }
        if let last = facts.lastTime {
            view.lastTime = try SetLineView(SetLineFacts.logged(last, exercise: exercise, unit: unit), plus: false, unit: unit)
        }
        return view
    }

    private func boardRest(_ rest: RestState) throws(LiftCoreError) -> BoardRestView {
        let index = live.item(rest.itemID)
        let next = NextSetFacts.after(rest, in: live, catalog: catalog, increments: { increments(for: $0) })
        return BoardRestView(
            exercise: index.map { $0 + 1 }, exercises: live.items.count, name: index.map { catalog.resolve(live.items[$0].exerciseID).name },
            nextPlates: try next.flatMap { PlateLoad($0.platesPerSide, unit: $0.plateUnit, bar: $0.barWeight ?? 0) }.map(Self.plates))
    }

    private static func plates(_ load: PlateLoad) throws(LiftCoreError) -> PlatesView {
        PlatesView(
            perSide: try finite(load.perSide) ?? [], kilograms: try finite(load.kilograms) ?? [], side: try finite(load.side) ?? 0,
            bar: try finite(load.bar) ?? 0, unit: load.unit.rawValue)
    }

    // MARK: The tape

    private func tape(_ rest: RestState?) throws(LiftCoreError) -> TapeView {
        let facts = TapeFacts.of(live, rest: rest, now: moment.now, catalog: catalog, unit: unit, distance: distance)
        let shown = look.shown(in: live).map { live.items[$0].id }
        var rows: [TapeRowView] = []
        for row in facts.rows {
            rows.append(
                TapeRowView(
                    itemID: row.id.uuidString, name: catalog.resolve(row.exerciseID).name, startMillis: row.start.map(Self.millis),
                    warmups: row.warmups, ticks: row.ticks.map(TickView.init), line: try TapeLineView(row.line, unit: unit), current: row.current,
                    shown: row.id == shown, done: row.done))
        }
        let (stage, week) = Self.stage(facts.stage)
        return TapeView(
            stage: stage, blockWeek: week, checkIn: facts.checkIn, rows: rows, resting: facts.resting, restAfterSeconds: facts.restAfter,
            doneByMillis: facts.doneBy.map(Self.millis))
    }

    static func stage(_ stage: HeroFacts.Stage?) -> (String?, Int?) {
        switch stage {
        case .assessment: ("assessment", nil)
        case .deload: ("deload", nil)
        case .week(let week): ("week", week)
        case nil: (nil, nil)
        }
    }

    static func token(_ pane: BoardPane) -> String {
        switch pane {
        case .exercise: "exercise"
        case .rest: "rest"
        case .mobility: "mobility"
        case .set: "set"
        case .logger: "logger"
        }
    }

    static func token(_ segment: BoardFacts.Segment) -> String {
        switch segment {
        case .done: "done"
        case .now: "now"
        case .open: "open"
        }
    }

    static func token(_ prompt: BoardFacts.Prompt) -> String {
        switch prompt {
        case .rate: "rate"
        case .warmup: "warmup"
        case .fast: "fast"
        case .stopAtFormBreakdown: "stop"
        case .asManyAsYouCan: "max"
        case .hold: "hold"
        case .holding: "holding"
        case .logWhenDone: "log"
        }
    }
}

extension TickView {
    init(_ tick: TapeFacts.Tick) {
        switch tick.state {
        case .done(let rating): self.init(state: "done", rating: rating?.rawValue, fast: tick.fast)
        case .now: self.init(state: "now", rating: nil, fast: tick.fast)
        case .next: self.init(state: "next", rating: nil, fast: tick.fast)
        case .open: self.init(state: "open", rating: nil, fast: tick.fast)
        case .skipped: self.init(state: "skipped", rating: nil, fast: tick.fast)
        }
    }
}

extension TapeLineView {
    init(_ line: TapeFacts.Line, unit: WeightUnit) throws(LiftCoreError) {
        self.init(
            kind: "", warmup: false, fast: false, number: nil, count: nil, style: nil, target: nil, words: nil, sets: nil, reps: nil, seconds: nil,
            styled: nil, load: nil)
        switch line {
        case .set(let place, let style, let target):
            kind = "set"
            fill(place, style)
            self.target = try SetLineView(target, plus: false, unit: unit)
        case .restThenSet(let place, let style):
            kind = "restThenSet"
            fill(place, style)
        case .mobilityTest: kind = "mobilityTest"
        case .restThenMobility: kind = "restThenMobility"
        case .cardio(let words):
            kind = "cardio"
            self.words = words
        case .restThenCardio: kind = "restThenCardio"
        case .done: kind = "done"
        case .skipped: kind = "skipped"
        case .sets(let count, let reps, let seconds, let styled, let load):
            kind = "sets"
            sets = count
            self.reps = reps
            self.seconds = seconds
            self.styled = styled
            self.load = try load.map { (load) throws(LiftCoreError) in try LoadView(load, unit: unit) }
        case .block(let block):
            kind = "block"
            words = block.label
        }
    }

    private mutating func fill(_ place: SetPosition, _ style: SetStyle?) {
        warmup = place.isWarmup
        fast = place.isFast
        number = place.number
        count = place.count
        self.style = style?.rawValue
    }
}
