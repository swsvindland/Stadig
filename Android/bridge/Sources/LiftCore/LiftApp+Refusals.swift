import Foundation
import LiftEngine

// Numbers typed as something they can't be, in the dock and in a correction. iOS asks for one in an alert whose Set waits for a number it
// takes, so nothing refused is ever behind a rating or a Save. Here a number is typed where it shows, and what's in a field is sent by the
// tap that logs or saves it, just ahead of it: so the refusal is kept, and the tap held, until the person has had it said to them.

extension LiftApp {
    /// Whether a tap comes within half a second of what an earlier one did, as `CardioDraft` counts it for a button that has just come up:
    /// longer than between a double tap's two, shorter than anyone reads in. With the clock set back since, nothing waits for it to come
    /// round.
    static func isDoubleTap(of moment: Date?, _ now: Date) -> Bool {
        moment.map { (0..<0.5).contains(now.timeIntervalSince($0)) } ?? false
    }

    /// What was refused of one set's numbers, or one cardio piece's.
    struct Refusals {
        /// Each until it's stepped or typed again. The last is the one to say.
        private(set) var numbers: [RefusedNumber] = []
        /// How many times there has been something to say.
        private(set) var news = 0
        /// When there last was.
        private var saidAt: Date?
        /// When a tap was first held over them.
        private var heldAt: Date?

        /// A number was stepped or typed, which answers what was refused of it before. One refused now is news, so the next tap is held.
        mutating func changed(_ number: RefusedNumber, refused: Bool, now: Date) {
            numbers.removeAll { $0 == number }
            guard refused else { return }
            numbers.append(number)
            heldAt = nil
            say(now)
        }

        /// A burst taken off took its number with it.
        mutating func forgetParts(from count: Int) {
            numbers.removeAll { ($0.part ?? -1) >= count }
        }

        /// Whether a tap that logs or saves the numbers has to wait. The first one over a refused number does, however long ago it was
        /// refused, and leaves everything as it was with the reason said. The next takes the numbers as they show, so nobody is kept from
        /// going on by a number they've given up on, and nothing is refused any more. The one that always waits is a `cardio` piece's that
        /// would take a good number with it.
        mutating func hold(now: Date, cardio: CardioDraft? = nil) -> Bool {
            guard let last = numbers.last else { return false }
            if let cardio, let holding = numbers.last(where: { Self.dropsAGoodNumber($0, of: cardio) }) {
                // It's what has to be put right, whatever else was refused since.
                numbers.removeAll { $0 == holding }
                numbers.append(holding)
                if holding != last || !LiftApp.isDoubleTap(of: saidAt, now) { say(now) }
                return true
            }
            if let heldAt, !LiftApp.isDoubleTap(of: heldAt, now) {
                numbers = []
                return false
            }
            if heldAt == nil { heldAt = now }
            // The tap that brought the refused number with it: it has only just been said.
            if !LiftApp.isDoubleTap(of: saidAt, now) { say(now) }
            return true
        }

        private mutating func say(_ now: Date) {
            news += 1
            saidAt = now
        }

        /// A piece keeps its level and its amount together or neither (`CardioResult.numbers`). With one refused and blank, logging it would
        /// lose the other, which is on the screen as if it were kept.
        private static func dropsAGoodNumber(_ number: RefusedNumber, of cardio: CardioDraft) -> Bool {
            let pair = [CardioDraft.Field.intensity, .amount]
            return pair.contains { $0.rawValue == number.number && cardio.value($0) == nil } && pair.contains { cardio.value($0) != nil }
        }
    }

    /// What the dock keeps for the set in front beside its numbers (`SessionDraft`, `HeatDraft`). In memory only, as they are.
    struct DockState {
        /// The draft's: another set starts with none of it.
        var setID: UUID?
        var refusals = Refusals()
        /// "How many did you get?" is up.
        var asksMissed = false
    }
}

extension RefusedNumber {
    /// The number of a set that an action steps or types; nil for one that does neither.
    init?(of action: LiftApp.SessionAction, part: Int?) {
        switch action {
        case .load, .typeLoad: self.init(number: "load", part: nil)
        case .reps, .typeReps: self.init(number: "reps", part: nil)
        case .partLoad, .typePartLoad: self.init(number: "load", part: part)
        case .partReps, .typePartReps: self.init(number: "reps", part: part)
        default: return nil
        }
    }

    init(_ field: CardioDraft.Field) { self.init(number: field.rawValue, part: nil) }

    /// The sauna's thermometer.
    static let temperature = RefusedNumber(number: "temperature", part: nil)
}
