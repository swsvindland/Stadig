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

    /// A number typed in a field of its own, on a phone whose own decimal mark is `decimalMark`. That one is always the decimal mark, and
    /// so is "٫", which nobody groups by. The other of "." and "," groups thousands where it stands as they're written: before three
    /// digits each time, after one to three with no 0 first. Else it's a decimal mark too, as in `decimal`. So "1,000" is a thousand on an
    /// English phone and one on a Norwegian one, and "1,5" is one and a half on both. Spaces of any kind between groups go, "1 000", and so
    /// does "٬" (U+066C), which is for nothing else. The full-width marks a Japanese keyboard has are read as "." and ",". Else as `decimal`.
    package static func amount(_ text: String, decimalMark: Character) -> Double? {
        let text = String(text.trimmingCharacters(in: .whitespacesAndNewlines).map { fullWidth[$0] ?? $0 })
        let point = text.firstIndex { $0 == decimalMark || $0 == arabicMark } ?? text.endIndex
        var whole = String(text[..<point])
        for mark in marks where mark != decimalMark && mark != arabicMark { whole = ungrouped(whole) { $0 == mark } ?? whole }
        let plain = whole + text[point...]
        let end = plain.firstIndex(where: isMark) ?? plain.endIndex
        let separates = { (character: Character) in character.isWhitespace || character == arabicGroups }
        return decimal((ungrouped(String(plain[..<end]), by: separates) ?? String(plain[..<end])) + plain[end...])
    }

    /// The digits of a whole number whose thousands are apart, or nil when that isn't how it's written.
    private static func ungrouped(_ text: String, by separates: (Character) -> Bool) -> String? {
        let groups = text.split(omittingEmptySubsequences: false, whereSeparator: separates).map(String.init)
        guard groups.count > 1, let first = digits(groups[0]), first.count <= 3, first[0] != 0,
            groups.dropFirst().allSatisfy({ digits($0)?.count == 3 })
        else { return nil }
        return groups.joined()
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

    private static let arabicMark: Character = "\u{066B}"
    private static let arabicGroups: Character = "\u{066C}"
    private static let marks: [Character] = [".", ",", arabicMark]
    private static let fullWidth: [Character: Character] = ["\u{FF0E}": ".", "\u{FF0C}": ","]

    private static func isMark(_ character: Character) -> Bool { marks.contains(character) }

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
