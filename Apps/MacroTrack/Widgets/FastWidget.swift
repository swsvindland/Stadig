import NutritionEngine
import SwiftUI
import SystemCore
import WidgetKit

struct FastEntry: TimelineEntry {
    let date: Date
    /// Nil while meal timing is off, or with no meal logged to count from.
    let reading: FastReading?
    let tracksMealTiming: Bool

    /// The snapshot, as it was written, at `date`.
    init(date: Date, snapshot: MacroSnapshot) {
        self.date = date
        reading = FastReading.at(date, snapshot: snapshot)
        tracksMealTiming = snapshot.tracksMealTiming == true
    }
}

/// An entry now, at each new phase and the goal, and every half hour between, so the ring and the
/// phase move on without the app.
struct FastProvider: TimelineProvider {
    func placeholder(in context: Context) -> FastEntry { FastEntry(date: Date(), snapshot: .fastSample(now: Date(), calendar: .current)) }

    func getSnapshot(in context: Context, completion: @escaping (FastEntry) -> Void) {
        completion(FastEntry(date: Date(), snapshot: context.isPreview ? .fastSample(now: Date(), calendar: .current) : .load()))
    }

    func getTimeline(in context: Context, completion: @escaping (WidgetKit.Timeline<FastEntry>) -> Void) {
        let now = Date()
        let snapshot = MacroSnapshot.load()
        let horizon: TimeInterval = 24 * 3600
        let moments = FastReading.moments(from: now, horizon: horizon, every: 1800, snapshot: snapshot)
        guard !moments.isEmpty else {
            completion(WidgetKit.Timeline(entries: [FastEntry(date: now, snapshot: snapshot)], policy: .never))
            return
        }
        let entries = moments.map { FastEntry(date: $0, snapshot: snapshot) }
        completion(WidgetKit.Timeline(entries: entries, policy: .after(now.addingTimeInterval(horizon))))
    }
}

/// How long since the last meal, or into a fast, with its phase, over a ruler toward the goal.
struct FastWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "fast", provider: FastProvider()) { entry in
            FastWidgetView(entry: entry)
                .inkWidgetBackground()
        }
        .configurationDisplayName("Fasting")
        .description("How long since you last ate, or into a fast, and what's likely happening.")
        .supportedFamilies(Self.families)
    }

    static var families: [WidgetFamily] {
        #if os(iOS)
        return [.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline]
        #else
        return [.systemSmall]
        #endif
    }
}

struct FastWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: FastEntry

    var body: some View {
        FastWidgetFace(entry: entry, family: family)
            .widgetURL(URL(string: "macrotrack://fast"))
    }
}

/// The fast in the family given: the widget passes the system's.
struct FastWidgetFace: View {
    let entry: FastEntry
    let family: WidgetFamily

    var body: some View {
        if let reading = entry.reading {
            switch family {
            #if os(iOS)
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 1) {
                        Image(systemName: reading.symbol).font(.system(size: 11, weight: .semibold))
                        Text(reading.wholeHours).numeral(20)
                        Ruler(value: reading.progress, color: .primary, height: 4, divisions: 0)
                            .frame(width: 34)
                            .padding(.top, 2)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(reading.sentence))
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Label(reading.phase?.title ?? reading.title, systemImage: reading.symbol)
                        .eyebrow()
                        .widgetAccentable()
                    Text(reading.from, style: .timer).numeral(24)
                    Ruler(value: reading.progress, color: .primary, height: 8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Text(reading.line)
            #endif
            default:
                small(reading)
            }
        } else {
            FastOff(tracksMealTiming: entry.tracksMealTiming, family: family)
        }
    }

    private func small(_ reading: FastReading) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(reading.title).eyebrow().ink(.tertiary)
            Text(reading.from, style: .timer)
                .numeral(34, tightness: 0.05)
                .ink(.primary)
                .padding(.top, 4)
            Label(reading.phaseTitle, systemImage: reading.symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tint)
                .widgetAccentable()
                .lineLimit(1)
            Spacer(minLength: 6)
            Ruler(value: reading.progress, height: 12)
            HStack {
                Text(reading.towardTitle)
                Spacer(minLength: 4)
                // When the goal is reached. Between meals the end says nothing, but stays: an empty text is as high as
                // one with a time in it, so the ruler stands where it does over a fast.
                Text(reading.goalHours == nil ? "" : reading.toward.formatted(date: .omitted, time: .shortened))
            }
            .eyebrow(size: 10)
            .ink(.tertiary)
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }
}

/// Meal timing off, or no meal logged to count from.
struct FastOff: View {
    let tracksMealTiming: Bool
    let family: WidgetFamily

    private var words: String { tracksMealTiming ? "Log a meal to start the clock" : "Turn on meal timing in Stadig Macro" }

    var body: some View {
        switch family {
        #if os(iOS)
        case .accessoryInline:
            Text(words)
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "timer").font(.title3)
            }
            .accessibilityLabel(Text(words))
        #endif
        default:
            VStack(alignment: .leading, spacing: 4) {
                Text("Fasting").eyebrow().ink(.tertiary)
                Text(words)
                    .font(.footnote.weight(.semibold))
                    .ink(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
