import Foundation

extension Int {
    /// `value` to the nearest whole number, as a person reads it, and no larger than 32 bits hold: past them the conversion ends
    /// the app on a phone whose `Int` is that wide, and Kotlin's is on every phone. Nobody eats two billion calories, but a label
    /// read wrong can say so, and it has to be a food that can still be seen and deleted. What isn't a number is 0.
    public init(whole value: Double) {
        self = value.isNaN ? 0 : Int(Swift.min(Swift.max(value.rounded(), Double(Int32.min)), Double(Int32.max)))
    }
}
