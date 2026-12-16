import SwiftUI
import SystemCore
import SystemStore

/// The six scores, read from what both apps publish. Stadig Macro measures Vitality and half of
/// Discipline; Stadig Lift the rest, which show once it's set up on this phone too.
@MainActor
@Observable
final class ShapeScores {
    private(set) var lines: [StatLine] = []
    private(set) var bothApps = false
    /// The scores as they stood a few months ago, dashed behind the figure.
    private(set) var earlier: EarlierShape?

    func read(_ model: AppModel) {
        lines = StatsBoard.lines(shared: model.shared, today: model.today)
        bothApps = StatsBoard.bothApps(shared: model.shared, today: model.today)
        earlier = StatsBoard.earlier(lines, today: model.today)
    }

    /// Measured scores first, each group in the board's order; the figure keeps its fixed corners.
    var rows: [StatLine] { lines.filter { $0.score != nil } + lines.filter { $0.score == nil } }

    var summary: String {
        let known = lines.filter { $0.score != nil }.count
        if known == lines.count || lines.isEmpty { return "Six scores, one figure. It grows where you do the work." }
        if bothApps { return "\(known) of six scores so far. The rest fill in as you log and train." }
        return "\(known == 1 ? "One score" : "\(known) scores") from your food. Stadig Lift measures the rest."
    }
}

/// The figure, its line, and a row each: which app measures it, and what it says.
private struct ShapeBody: View {
    let scores: ShapeScores
    /// Across a wide page's card: the figure beside its rows, rather than over them with the card's
    /// width empty either side of it.
    var sideBySide = false

    var body: some View {
        if sideBySide {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 36) {
                    figure.frame(width: 360)
                    VStack(alignment: .leading, spacing: 10) {
                        summary
                        rows
                    }
                    .frame(minWidth: 340)
                }
                stacked
            }
        } else {
            stacked
        }
    }

    var stacked: some View {
        VStack(alignment: .leading, spacing: 10) {
            summary
            figure
            rows
        }
    }

    var summary: some View {
        Text(scores.summary).font(.subheadline).foregroundStyle(Ink.text2).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }

    var figure: some View {
        VStack(spacing: 10) {
            ScoreShape(axes: ScoreShape.axes(scores.lines, earlier: scores.earlier))
                // Its corner labels sit outside the figure at a fixed reach: past the largest
                // standard size they run off the screen. The rows below say every score at any size.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(maxWidth: 360)
                .frame(maxWidth: .infinity)
            if let earlier = scores.earlier { ShapeLegend(earlier: earlier) }
        }
    }

    var rows: some View {
        VStack(spacing: 0) {
            ForEach(Array(scores.rows.enumerated()), id: \.element.id) { index, line in
                if index > 0 { Rectangle().fill(Ink.hairline).frame(height: 1) }
                ShapeRow(line: line, bothApps: scores.bothApps)
            }
        }
        .padding(.horizontal, 4)
    }
}

/// A score: its number, its name and which app measures it, what it says, and how far it moved this
/// month (where it's heading, before there's a month to measure).
private struct ShapeRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let line: StatLine
    let bothApps: Bool

    var body: some View {
        let lift = line.sources.isEmpty && line.app == .liftTrack && !bothApps
        let number = Text(line.score.map(String.init) ?? "–").numeral(20).foregroundStyle(line.score == nil ? Ink.text3 : Ink.text)
        let name = Text(line.stat.label).font(.subheadline.weight(.semibold)).foregroundStyle(line.score == nil ? Ink.text2 : Ink.text)
        let chip = SourceChip(apps: line.apps.isEmpty ? [line.app] : line.apps)
        let words = Text(lift ? "Measured by Stadig Lift. Also free." : line.label).font(.caption).foregroundStyle(Ink.text3)
        Group {
            if typeSize.isAccessibilitySize {
                // The score and its name on a line and the rest under them, where columns beside them
                // break the name in two.
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        number
                        name
                        Spacer(minLength: 4)
                        change
                    }
                    chip
                    words.fixedSize(horizontal: false, vertical: true)
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    number.frame(width: 34, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 7) {
                            name
                            chip
                        }
                        words.lineLimit(2)
                    }
                    Spacer(minLength: 4)
                    change
                }
            }
        }
        .frame(minHeight: 50)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("progress.shape.\(line.stat.rawValue)")
    }

    /// How far it moved this month, or before there's a month to measure, where it's heading.
    @ViewBuilder
    var change: some View {
        if let change = line.change {
            ScoreChangeLabel(change: change)
        } else if let trend = Self.trend(line.trend) {
            Text(trend.0).font(.caption.weight(.semibold)).foregroundStyle(trend.1)
        }
    }

    /// A word for where a score is heading, coloured only where it means something.
    static func trend(_ trajectory: Trajectory) -> (String, Color)? {
        switch trajectory {
        case .ahead: ("rising", Ink.good)
        case .onPace: ("steady", Ink.text2)
        case .stalled: ("stalled", Ink.ok)
        case .regressing: ("slipping", Ink.bad)
        case .notEnoughData: nil
        }
    }
}

/// Your shape in a card, where there's room for it at the top of Progress.
struct YourShapeCard: View {
    @Environment(AppModel.self) private var model
    @State private var scores = ShapeScores()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your shape").font(.title2.weight(.bold)).foregroundStyle(Ink.text).padding(.horizontal, 4)
                .accessibilityAddTraits(.isHeader)
            ShapeBody(scores: scores, sideBySide: true)
            SourcesLink(SystemSources.shape, screen: "progress.shape").padding(.horizontal, 4)
        }
        .inkCard(padding: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progress.shape")
        // The other app's summary is read from the shared container: again whenever the analysis
        // (and this app's own summary with it) changes.
        .task(id: model.analysisVersion) { scores.read(model) }
    }
}

/// The way into Your shape at the top of a phone's Progress, and down Today: the figure small, and
/// the scores this app has in a line. The page opens on the tab's own stack.
struct YourShapeRow: View {
    @Environment(AppModel.self) private var model
    /// The tab it's on, which the page's eyebrow names.
    var tab: AppTab = .progress
    @State private var scores = ShapeScores()
    @State private var opened = false
    /// Once a launch: back on Progress, the page isn't opened again.
    private static var openedOnLaunch = false

    var body: some View {
        Button {
            opened = true
        } label: {
            HStack(spacing: 14) {
                ScoreShape(axes: ScoreShape.axes(scores.lines), showsLabels: false)
                    .frame(width: 58, height: 54)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your shape").font(.callout.weight(.semibold)).foregroundStyle(Ink.text)
                    Text(line).font(.caption.monospacedDigit()).foregroundStyle(Ink.text3).lineLimit(1)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Ink.text3)
            }
            .padding(.vertical, 10)
            .padding(.leading, 12)
            .padding(.trailing, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.cardBackground, in: .rect(cornerRadius: 18, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Your shape. \(line)")
        .accessibilityIdentifier("\(tab.rawValue).shape")
        .navigationDestination(isPresented: $opened) { YourShapeScreen(eyebrow: tab.title) }
        .task(id: model.analysisVersion) { scores.read(model) }
        .task {
            #if DEBUG
            // -showShape, with -tab progress: a phone's Your shape page, for checking it.
            guard tab == .progress, !Self.openedOnLaunch, LaunchOptions.current.has("-showShape") else { return }
            Self.openedOnLaunch = true
            opened = true
            #endif
        }
    }

    /// "Vitality 92 · Discipline 28".
    var line: String {
        let known = scores.rows.filter { $0.score != nil }
        guard !known.isEmpty else { return "Six scores, one figure" }
        return known.prefix(3).map { "\($0.stat.label) \($0.score ?? 0)" }.joined(separator: " · ")
    }
}

/// The six scores on a page of their own, opened from Progress or Today.
struct YourShapeScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// Where it was opened from.
    var eyebrow = "Progress"
    @State private var scores = ShapeScores()

    var body: some View {
        // The Mac reports no size class: it always has room.
        let wide = sizeClass != .compact
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !wide { DetailHeader(eyebrow: eyebrow, title: "Your shape") }
                ShapeBody(scores: scores)
                SourcesLink(SystemSources.shape, screen: "progress.shapeScreen").padding(.horizontal, 4)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .readableWidth(560)
        }
        .background(.pageBackground)
        .detailPage(title: "Your shape", wide: wide)
        .pushedPage()
        .accessibilityIdentifier("progress.shapeScreen")
        .task(id: model.analysisVersion) { scores.read(model) }
    }
}
