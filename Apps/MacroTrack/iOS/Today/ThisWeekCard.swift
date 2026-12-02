import NutritionEngine
import SwiftUI
import SystemCore

/// This week on Today: each day as a vertical ruler, Monday to Sunday, its calories against that
/// day's own target (the line across it), today outlined, and the days ahead holding what the Week
/// desk puts in them (food logged for later, the meal plan's dishes), set back. The numbers are the
/// desk's (`WeekDesk.board`), so the two never disagree, and the week's average day is under it as
/// the desk's foot has it. A tap on a day opens it on the Log tab.
struct ThisWeekCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let now: Date

    var body: some View {
        let board = model.weekBoard(model.today.startOfWeek, now: now)
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("This week", detail: Self.lineNote(board))
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(board.days.enumerated()), id: \.element.id) { index, day in
                    Button {
                        model.show(day: day.day)
                    } label: {
                        WeekDayRuler(day: day, top: board.scaleTop)
                            // Half the gap each side is the day's too: 44 points to hit on a phone.
                            .padding(.horizontal, 4)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .hoverHighlight()
                    .accessibilityLabel(Self.spoken(day))
                    .accessibilityHint("Opens the day on Log")
                    .accessibilityIdentifier("today.thisWeek.day.\(index)")
                }
            }
            .padding(.horizontal, -4)
            if let average = board.average {
                Rectangle().fill(Ink.hairline).frame(height: 1)
                averages(average)
            }
        }
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today.thisWeek")
    }

    /// The week's average day: its calories, and protein against the same days' targets where
    /// there are some. One over the other at the accessibility sizes.
    func averages(_ average: WeekAverage) -> some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        return layout {
            VStack(alignment: .leading, spacing: 3) {
                Measure(value: Format.whole(average.kcal), unit: "kcal", size: 20).foregroundStyle(Ink.text)
                Text("a day · \(Self.counted(average))").font(.caption).foregroundStyle(Ink.text3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("today.thisWeek.kcal")
            if let target = average.proteinTarget, target > 0 {
                VStack(alignment: .leading, spacing: 3) {
                    Measure(value: Format.whole(average.protein), unit: "g protein", size: 20).foregroundStyle(Ink.text)
                    Text("a day, of \(Format.grams(target))").font(.caption).foregroundStyle(Ink.text3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("today.thisWeek.protein")
            }
        }
    }

    /// "2 logged, 5 planned": the days the average is over, as the desk's foot says them.
    static func counted(_ average: WeekAverage) -> String {
        let parts = [average.logged > 0 ? "\(average.logged) logged" : nil, average.planned > 0 ? "\(average.planned) planned" : nil]
        return parts.compactMap(\.self).joined(separator: ", ")
    }

    /// What the lines are: one target all week ("Line is 2,200 target"), or each day's own.
    static func lineNote(_ board: WeekBoard) -> String? {
        let targets = Set(board.days.compactMap { $0.target?.kcal }.filter { $0 > 0 }.map { $0.rounded() })
        guard let first = targets.first else { return nil }
        return targets.count == 1 ? "Line is \(Format.whole(first)) target" : "Lines are each day's target"
    }

    /// "Monday, 2,180 kcal, target 2,200"; "Today, 599 kcal so far, 640 planned"; "Friday, nothing yet".
    static func spoken(_ day: WeekDay) -> String {
        let name = day.timing == .today ? "Today" : Format.day(day.day, style: .dateTime.weekday(.wide))
        var parts: [String] = []
        switch day.timing {
        case .past:
            parts.append(day.eaten.kcal > 0 ? Format.kcal(day.eaten.kcal) : "nothing logged")
        case .today:
            parts.append("\(Format.kcal(day.eaten.kcal)) so far")
            if day.ahead.kcal >= 0.5 { parts.append("\(Format.whole(day.ahead.kcal)) planned") }
        case .ahead:
            parts.append(day.ahead.kcal >= 0.5 ? "\(Format.kcal(day.ahead.kcal)) planned" : "nothing yet")
        }
        if let target = day.target?.kcal, target > 0 { parts.append("target \(Format.whole(target))") }
        return "\(name), \(parts.joined(separator: ", "))"
    }
}

/// A day's ruler, standing: what's eaten filling from the foot, what's still to come over it set
/// back, the day's target as a line across, and the day's letter and date under it.
private struct WeekDayRuler: View {
    let day: WeekDay
    /// The calories at the top of every ruler, so a calorie is the same height in each.
    let top: Double

    static let height: CGFloat = 92
    static let radius: CGFloat = 7

    var body: some View {
        let today = day.timing == .today
        VStack(spacing: 6) {
            GeometryReader { geometry in
                let height = geometry.size.height
                let eaten = Self.length(day.eaten.kcal, of: top, in: height)
                let total = Self.length(day.total.kcal, of: top, in: height)
                ZStack(alignment: .bottom) {
                    Ink.track
                    RoundedRectangle(cornerRadius: Self.radius, style: .continuous).fill(Color.accentColor.opacity(0.35)).frame(height: total)
                    RoundedRectangle(cornerRadius: Self.radius, style: .continuous).fill(Color.accentColor.opacity(today ? 0.75 : 1))
                        .frame(height: eaten)
                }
                .clipShape(.rect(cornerRadius: Self.radius, style: .continuous))
                .overlay {
                    if today {
                        RoundedRectangle(cornerRadius: Self.radius, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 1.5)
                    }
                }
                .overlay(alignment: .bottom) {
                    if let target = day.target?.kcal, target > 0 {
                        Rectangle().fill(Ink.text).frame(height: 1.5)
                            .padding(.horizontal, -3)
                            .offset(y: -min(height, height * target / top) + 0.75)
                    }
                }
            }
            .frame(height: Self.height)
            VStack(spacing: 1) {
                Text(Format.day(day.day, style: .dateTime.weekday(.narrow))).font(.caption2.weight(.semibold))
                Text(Format.day(day.day, style: .dateTime.day())).font(.footnote.weight(.bold).monospacedDigit())
            }
            .foregroundStyle(today ? Ink.words(.accentColor) : Ink.text3)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            // The day's letter and date: past this they'd outgrow the column, and the day is said in
            // full to VoiceOver.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .frame(maxWidth: .infinity)
    }

    /// A day's calories as a height, a sliver at the least so a small day still shows.
    static func length(_ kcal: Double, of top: Double, in height: CGFloat) -> CGFloat {
        guard kcal > 0, top > 0 else { return 0 }
        return max(4, min(height, height * kcal / top))
    }
}
