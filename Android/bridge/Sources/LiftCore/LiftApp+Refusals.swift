import Foundation
import LiftEngine

// A correction's numbers that were typed as something they can't be. iOS asks for one in an alert whose Set waits for a number it takes,
// so nothing refused is ever behind its Save. Here a number is typed on the sheet itself, and what's in a field is sent by the tap on
// Save, just ahead of it: so the refusal is kept, and the Save held, until the person has had it said to them.

extension LiftApp.EditState {
    /// Half a second, as `CardioDraft` gives a button that has just come up: a Save sooner after the one that was held is its double tap.
    private static let pause: TimeInterval = 0.5

    /// A number was stepped or typed, which answers what was refused of it before. One refused now is news, so the next Save is held.
    mutating func changed(_ number: RefusedNumber, refused isRefused: Bool) {
        guard isRefused else {
            refused.removeAll { $0 == number }
            return
        }
        if !refused.contains(number) { refused.append(number) }
        heldAt = nil
    }

    /// A burst taken off took its number with it.
    mutating func forgetPartsTakenOff() {
        let parts = draft.parts?.parts.count ?? 0
        refused.removeAll { ($0.part ?? -1) >= parts }
    }

    /// Whether a Save has to wait. The first one over a refused number does, however long ago it was refused, and leaves the sheet open
    /// with the reason on it. The next saves the numbers as they show, so nobody is kept from saving by a number they've given up on.
    /// The one that always waits is a cardio piece's that would take a good number with it.
    mutating func holdsSave(now: Date) -> Bool {
        guard !refused.isEmpty else { return false }
        if dropsAGoodNumber { return true }
        guard let heldAt else {
            heldAt = now
            return true
        }
        // With the clock set back since, it doesn't wait for it to come round.
        return (0..<Self.pause).contains(now.timeIntervalSince(heldAt))
    }

    /// A piece keeps its level and its amount together or neither (`CardioResult.numbers`). With one refused and blank, saving would
    /// lose the other, which is on the screen as if it were kept.
    private var dropsAGoodNumber: Bool {
        guard let cardio = draft.cardio else { return false }
        let pair = [CardioDraft.Field.intensity, .amount]
        return refused.contains { number in pair.contains { $0.rawValue == number.number && cardio.value($0) == nil } }
            && pair.contains { cardio.value($0) != nil }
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
}
