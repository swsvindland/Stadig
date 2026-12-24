import NutritionEngine
import SwiftUI
import SystemCore

/// While typing: the header in a line, what's left now and after what's typed. Today's, and the
/// same at the top of any tab or the logger while its composer has the keyboard.
struct TypingHeader: View {
    let targets: DailyTargets?
    /// All the day's food, what's logged for later included (`DayIntake.counted`).
    let counted: Nutrients
    let adding: Nutrients?

    var body: some View {
        let line = TypingSummary(targets: targets, counted: counted, adding: adding)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(line.now.formatted()).numeral(30)
                if let after = line.after { Text("→ \(after.formatted())").numeral(30).foregroundStyle(Color.accentColor) }
                // Logged, not eaten: it can be a day ahead, or have food still to come.
                Text(line.reading == .left ? "kcal left" : "kcal logged").font(.subheadline.weight(.semibold)).foregroundStyle(Ink.text2)
            }
            .contentTransition(.numericText())
            if let fraction = line.fraction { Ruler.thin(fraction) }
            Text(Self.macros(line)).font(.caption).foregroundStyle(Ink.text2).lineLimit(1).minimumScaleFactor(0.8)
        }
        .animation(.snappy, value: adding)
        // In words, "1,601 kcal left, 1,511 after it", where the arrow would be read as one.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spoken(line))
        .accessibilityIdentifier("today.typingHeader")
    }

    static func spoken(_ line: TypingSummary) -> String {
        let after = line.after.map { ", \($0.formatted()) \(line.reading == .left ? "after" : "with") it" } ?? ""
        let kcal = "\(line.now.formatted()) \(line.reading == .left ? "kcal left" : "kcal logged")\(after)"
        let macros = macros(line)
        return macros.isEmpty ? kcal : "\(kcal). \(macros)"
    }

    /// "Then 82 g protein · 168 g carbs · 54 g fat left".
    static func macros(_ line: TypingSummary) -> String {
        let parts = [("protein", line.protein), ("carbs", line.carbs), ("fat", line.fat)]
            .compactMap { name, grams in grams.map { "\($0.formatted()) g \(name)" } }
        guard !parts.isEmpty else { return "" }
        return (line.after == nil ? "" : "Then ") + parts.joined(separator: " · ") + " left"
    }
}
