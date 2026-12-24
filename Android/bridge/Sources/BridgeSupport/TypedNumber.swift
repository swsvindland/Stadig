import Foundation

/// What a person typed, read whole (P45, P47, P50): any script's decimal digits and at most one '.', ',' or U+066B as the
/// decimal mark. The same answer on Android and on the Mac, in every locale: iOS's own fields still read with SwiftUI's
/// locale number format, and "1e2", which iOS's `Double()` takes, is refused here on purpose.
package enum TypedNumber {
    /// A whole number, read whole: decimal digits only (any script's own), so "1,992", "1992abc" and "1,80" are not whole
    /// numbers. Nil when it isn't one (a refused answer is a value here, not a failure).
    package static func whole(_ text: String) -> Int? {
        guard let digits = digits(text), digits.count <= 9 else { return nil }
        return digits.reduce(0) { $0 * 10 + $1 }
    }

    /// A decimal number, read whole: decimal digits (any script's own) and at most one decimal mark, which is ".", "," or the Arabic "٫" (U+066B):
    /// a phone's number keyboard often offers the one the locale doesn't use. A mark may end the number ("80," is 80, as
    /// someone part-way through "80,5" has typed) or start it (".5"), but not stand alone. No grouping, no sign, no
    /// exponent, no trailing letters: "80kg", "80.5.1" and "1e2" are not numbers.
    ///
    /// Read by hand rather than by `NumberFormatter`, which on Android reads "80.5" as 80 under nb-NO and stops there.
    package static func decimal(_ text: String) -> Double? {
        guard text.filter(isMark).count <= 1 else { return nil }
        let parts = text.split(omittingEmptySubsequences: false, whereSeparator: isMark).map(String.init)
        guard let whole = digits(parts[0], allowEmpty: parts.count > 1) else { return nil }
        // "80," is 80, so a refusal doesn't flash while "80,5" is being typed; a mark alone ("," or ".") is still no number.
        guard let fraction = parts.count > 1 ? digits(parts[1], allowEmpty: !whole.isEmpty) : [], whole.count + fraction.count <= 15
        else { return nil }
        // Back to plain digits, so Swift reads the nearest double to what was typed.
        let ascii = { (values: [Int]) in values.map(String.init).joined() }
        return Double("\(whole.isEmpty ? "0" : ascii(whole)).\(fraction.isEmpty ? "0" : ascii(fraction))")
    }

    /// A number that can run into the thousands and that nobody gives to a thousandth, as a distance in metres: read as `decimal` reads it,
    /// but for one mark with one to three digits before it and exactly three after, which keeps the thousands apart. "5,400" and "5.400" are
    /// both 5400, whichever way the phone writes it, and "5400.125" and "5,4" are what they say. A second mark is still no number.
    ///
    /// It's for the caller to know what it's reading: a weight's "1.250" is one and a quarter.
    package static func thousands(_ text: String) -> Double? {
        let parts = text.split(omittingEmptySubsequences: false, whereSeparator: isMark).map(String.init)
        guard parts.count == 2, let whole = digits(parts[0]), let rest = digits(parts[1]), whole.count <= 3, rest.count == 3 else {
            return decimal(text)
        }
        return Double((whole + rest).reduce(0) { $0 * 10 + $1 })
    }

    /// The text with any script's decimal digits written 0 to 9 and U+066B as ".", for the numbers LiftEngine reads itself: a
    /// cardio piece's, whose pace is "5:30" (`CardioDraft.type`).
    package static func plain(_ text: String) -> String {
        text.unicodeScalars.map { scalar in
            if scalar == "\u{066B}" { return "." }
            guard scalar.properties.numericType == .decimal, let value = scalar.properties.numericValue else { return String(scalar) }
            return String(Int(value))
        }.joined()
    }

    private static func isMark(_ character: Character) -> Bool { character == "." || character == "," || character == "\u{066B}" }

    /// The value of each character when every one is a decimal digit, else nil. Empty only where `allowEmpty` (".5" and "80." are
    /// numbers; "." is not).
    private static func digits(_ text: String, allowEmpty: Bool = false) -> [Int]? {
        var values: [Int] = []
        for scalar in text.unicodeScalars {
            guard scalar.properties.numericType == .decimal, let value = scalar.properties.numericValue else { return nil }
            values.append(Int(value))
        }
        return values.isEmpty && !allowEmpty ? nil : values
    }
}
