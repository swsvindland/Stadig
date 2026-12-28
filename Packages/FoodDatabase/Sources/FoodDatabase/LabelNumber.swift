import Foundation

/// How a label prints a number, and what its commas mean.
///
/// A comma with three digits after it stands between thousands ("1,160 mg", "2,400mg", "1,000,000"), unless there's only a zero before
/// it. Any other with up to three is a decimal comma ("37,5 g", "1,25 mg", "0,125 g"), and with more than three it stands between two
/// numbers, but after a zero it's always a decimal one ("0,0250 mg"). "1,250 g" could be either, and is taken for thousands: a label prints
/// those every day, and three decimals only under one.
enum LabelNumber {
    private static let thousands = Pattern(#"(\d+)((?:,\d{3})+)(?!\d)"#)

    /// A number in a pattern, for text without thousands' commas.
    static let form = #"(?:(?<!\d)0,\d+|\d+(?:\.\d+|,\d{1,3}(?!\d))?)"#

    /// Right after a number in a pattern: that it's no % Daily Value ("29%", "1,5 %"), nor the first digits of one. A share of the day is
    /// never an amount.
    static let noPercentage = #"(?![\d.,]*\s*%)"#

    /// The text with the commas between thousands left out. The commas still in it are decimal ones, or stand between words and numbers.
    static func withoutThousands(_ text: String) -> String {
        thousands.replacing(in: text) { match in
            match[1] == "0" ? match.whole : (match[1] ?? "") + (match[2] ?? "").replacingOccurrences(of: ",", with: "")
        }
    }

    /// A number that may have a space between its thousands ("1 000 ml"). Only before three digits that begin with a zero, since they're no
    /// number of their own: "5 10 or 20 g" is three, and "2 500 ml" two bottles.
    static let spaced = #"(?:(?<![\d.,])\d{1,3}\s(?=0\d\d(?!\d)))?"# + form

    private static let bareMark = Pattern(#"(?<![^\s<(])(?<!(?<![A-Za-z\d])\d{1,4}\s)(?<![.,]\s)(?=[.,]\d)(?!,\d{3}(?!\d))"#)

    /// The text with a zero before a mark that has none: ".5 g" is 0.5 g. The mark stands at the start of a word, so the dots up to an amount
    /// ("Total Fat .....5 g") aren't one, nor the comma that lost its space ("2/3 cup,55g"). After another number it could be that one's, but
    /// the 12 of "Vitamin B12 .5 mcg" is a name. And a comma with three digits after it is a thousand's that lost its number.
    static func withLeadingZeros(_ text: String) -> String { bareMark.replacing(in: text, with: "0") }

    /// What a number in ``form`` or ``spaced`` is.
    static func value(_ text: String) -> Double? { Double(text.filter { !$0.isWhitespace }.replacingOccurrences(of: ",", with: ".")) }
}
