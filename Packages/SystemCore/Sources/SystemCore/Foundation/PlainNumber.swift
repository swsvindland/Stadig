import Foundation

/// Numbers as a table for other software has them: two decimals at most, a point, no grouping,
/// whatever the phone's own format.
///
/// The same text as a format style gives, written directly. An export writes a few dozen of these for
/// every food or set ever logged, and a format style takes the long way round for each.
public enum PlainNumber {
    private static let style = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...2)).grouping(.never)
        .locale(Locale(identifier: "en_US_POSIX"))

    public static func text(_ value: Double) -> String {
        let hundredths = value * 100
        let rounded = hundredths.rounded()
        // Left to the style: what isn't a number or is past ten million, a zero with a minus sign,
        // and what's all but halfway between two hundredths, where it goes by the digits the number
        // is written with rather than the number.
        guard hundredths.magnitude < 1e9, rounded != 0 || value.sign == .plus,
            ((hundredths - rounded).magnitude - 0.5).magnitude > 1e-4
        else { return value.formatted(style) }
        let (whole, part) = Int(rounded.magnitude).quotientAndRemainder(dividingBy: 100)
        let sign = rounded < 0 ? "-" : ""
        if part == 0 { return "\(sign)\(whole)" }
        if part.isMultiple(of: 10) { return "\(sign)\(whole).\(part / 10)" }
        return part < 10 ? "\(sign)\(whole).0\(part)" : "\(sign)\(whole).\(part)"
    }
}
