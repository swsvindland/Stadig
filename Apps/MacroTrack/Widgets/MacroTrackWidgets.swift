import AppIntents
import NutritionEngine
import SwiftUI
import SystemCore
import WidgetKit

#if canImport(UIKit)
import UIKit
#endif

@main
struct MacroTrackWidgets: WidgetBundle {
    var body: some Widget {
        RemainingWidget()
        FastWidget()
        #if os(iOS)
        FastLiveActivity()
        SnapMealControl()
        ScanBarcodeControl()
        #endif
        #if os(iOS) || os(macOS)
        // The Mac's Control Center and menu bar take controls too; it has no camera to snap or scan
        // with, so it gets the two that need none. Vision Pro has no controls.
        LogFoodControl()
        WeighInControl()
        #endif
    }
}

#if os(iOS) || os(macOS)

/// Control Center and Lock Screen buttons straight into one way of logging.
struct SnapMealControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        logControl(kind: "camera", entry: .camera, title: "Snap a Meal", symbol: "camera")
    }
}

struct ScanBarcodeControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        logControl(kind: "scan", entry: .scan, title: "Scan Barcode", symbol: "barcode.viewfinder")
    }
}

struct LogFoodControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        logControl(kind: "search", entry: .search, title: "Log Food", symbol: "fork.knife")
    }
}

struct WeighInControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "dev.svindland.stadig.macro.control.weigh") {
            ControlWidgetButton(action: OpenLoggerIntent(entry: .weigh)) {
                Label("Weigh In", systemImage: "scalemass")
            }
        }
        .displayName("Weigh In")
        .description("Opens Stadig Macro ready to record this morning's weight.")
    }
}

func logControl(kind: String, entry: LoggerEntryPoint, title: LocalizedStringResource, symbol: String) -> some ControlWidgetConfiguration {
    StaticControlConfiguration(kind: "dev.svindland.stadig.macro.control.\(kind)") {
        ControlWidgetButton(action: OpenLoggerIntent(entry: entry)) {
            Label(title, systemImage: symbol)
        }
    }
    .displayName(title)
    .description("Opens Stadig Macro ready to log.")
}

#endif

struct MacroEntry: TimelineEntry {
    let date: Date
    let reading: LeftTodayReading

    /// The snapshot, as it was written, at `date`.
    init(date: Date, snapshot: MacroSnapshot) {
        self.date = date
        reading = LeftTodayReading(snapshot, at: date, calendar: .current)
    }
}

struct MacroProvider: TimelineProvider {
    func placeholder(in context: Context) -> MacroEntry { MacroEntry(date: Date(), snapshot: .sample(on: .today, updated: Date())) }

    func getSnapshot(in context: Context, completion: @escaping (MacroEntry) -> Void) {
        completion(MacroEntry(date: Date(), snapshot: context.isPreview ? .sample(on: .today, updated: Date()) : .load()))
    }

    /// Now, one for each food logged for later today, and a fresh day at midnight.
    func getTimeline(in context: Context, completion: @escaping (WidgetKit.Timeline<MacroEntry>) -> Void) {
        let now = Date()
        let snapshot = MacroSnapshot.load()
        let moments = LeftTodayReading.moments(from: now, snapshot: snapshot, calendar: .current)
        completion(
            WidgetKit.Timeline(
                entries: moments.map { MacroEntry(date: $0, snapshot: snapshot) }, policy: .after((moments.last ?? now).addingTimeInterval(60))))
    }
}

/// Calories and protein left, with one-tap ways to log.
struct RemainingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "remaining", provider: MacroProvider()) { entry in
            RemainingView(reading: entry.reading)
                .inkWidgetBackground()
        }
        .configurationDisplayName("Left today")
        .description("Calories and protein left, with buttons to log.")
        .supportedFamilies(Self.families)
    }

    /// The Home Screen and Lock Screen on iPhone and iPad; the desktop and Notification Center on the
    /// Mac; and Vision Pro's walls and tables.
    static var families: [WidgetFamily] {
        #if os(iOS)
        return [.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline]
        #else
        return [.systemSmall, .systemMedium]
        #endif
    }
}

struct RemainingView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    let reading: LeftTodayReading

    var body: some View { RemainingFace(reading: reading, family: family, desk: Self.isStandBy(showsBackground: showsBackground)) }

    /// StandBy, where the system drops the background and scales a small widget up to half the
    /// screen: only an iPhone's (an iPad's Lock Screen drops it too, at the widget's own size).
    static func isStandBy(showsBackground: Bool) -> Bool {
        #if os(iOS)
        return !showsBackground && UIDevice.current.userInterfaceIdiom == .phone
        #else
        return false
        #endif
    }
}

/// What's left today in the family given: the widget passes the system's.
struct RemainingFace: View {
    let reading: LeftTodayReading
    let family: WidgetFamily
    /// StandBy's desk view of the small widget (`RemainingView.isStandBy`).
    var desk = false

    var body: some View {
        switch family {
        #if os(iOS)
        case .accessoryCircular:
            RemainingCircular(reading: reading)
                .widgetURL(URL(string: "macrotrack://log"))
        case .accessoryRectangular:
            RemainingRectangular(reading: reading)
                .widgetURL(URL(string: "macrotrack://log"))
        case .accessoryInline:
            Text(reading.line(locale: .current))
        #endif
        case .systemMedium:
            HStack(alignment: .top, spacing: 18) {
                LeftToday(reading: reading, showsMacros: false)
                VStack(alignment: .leading, spacing: 0) {
                    MacroRows(reading: reading)
                    Spacer(minLength: 8)
                    LogButtons(weighedToday: reading.weighedToday)
                }
            }
        default:
            Group {
                if desk {
                    LeftTodayDesk(reading: reading)
                } else {
                    LeftToday(reading: reading, showsMacros: true)
                }
            }
            .widgetURL(URL(string: "macrotrack://log"))
        }
    }
}

extension LeftTodayReading.Macro {
    var color: Color {
        switch key {
        case .protein: Ink.protein
        case .carbs: Ink.carbs
        case .fat: Ink.fat
        }
    }
}

/// Kcal left as the hero over its ruler: the small widget, and the medium one's left half. The
/// small one has the macros under it in their colours, StandBy's desk view.
struct LeftToday: View {
    let reading: LeftTodayReading
    let showsMacros: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(reading.eyebrow).eyebrow().ink(.tertiary)
            Text(reading.number(locale: .current))
                .numeral(42, tightness: 0.05)
                .ink(.primary)
                .padding(.top, 2)
            Text(reading.ofTarget(locale: .current))
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .ink(.secondary)
            Spacer(minLength: 6)
            if let fraction = reading.fraction {
                Ruler(value: fraction, height: 12)
            }
            if showsMacros {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(reading.macros) { line in
                        VStack(alignment: .leading, spacing: 3) {
                            MacroAmount(line: line, size: 12)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            if let fraction = line.fraction {
                                Ruler(value: fraction, color: line.color, height: 4, divisions: 0)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.top, 9)
            } else if let badge = reading.badge {
                Text(badge).eyebrow(size: 10).ink(.tertiary).padding(.top, 6)
            } else if reading.target != nil {
                Text(reading.eatenLine(locale: .current)).eyebrow(size: 10).ink(.tertiary).padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(([reading.line(locale: .current)] + (showsMacros ? reading.macros.map(\.sentence) : [])).joined(separator: ", ")))
    }
}

/// "102 P": the grams heavy, the letter lighter in the second grey; the ruler under it carries the
/// macro's colour.
struct MacroAmount: View {
    let line: LeftTodayReading.Macro
    let size: CGFloat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: size * 0.25) {
            Text("\(line.grams)").font(.system(size: size, weight: .bold)).monospacedDigit().ink(.primary)
            Text(line.letter).font(.system(size: size, weight: .semibold)).ink(.secondary)
        }
    }
}

/// The small widget in StandBy, on the desk across the room, as the design draws it: kcal left as
/// large as the widget is wide, its words small beside it, a tall ruler of what's eaten and the
/// macros under it. StandBy scales the widget about twice over, so it's laid out on the design's
/// widget and scaled to this one.
struct LeftTodayDesk: View {
    let reading: LeftTodayReading

    var body: some View {
        GeometryReader { geometry in
            // The design's widget is 334 points with 28 of margin; the system's margins are already outside this.
            let u = geometry.size.width / 278
            VStack(alignment: .leading, spacing: 0) {
                Text(reading.eyebrow).eyebrow(size: 12 * u).ink(.tertiary)
                Text(reading.number(locale: .current))
                    .numeral(108 * u, weight: .heavy, tightness: 0.06)
                    .ink(.primary)
                    // The design's line is 0.8 of the size, SF's 1.19: the difference comes off both ends.
                    .padding(.vertical, -21 * u)
                    .padding(.leading, -4 * u)
                    .padding(.top, 16 * u)
                Text(reading.ofTarget(locale: .current))
                    .font(.system(size: 19 * u, weight: .semibold))
                    .lineLimit(1)
                    .ink(.secondary)
                    .padding(.top, 20 * u)
                Spacer(minLength: 0)
                if let fraction = reading.fraction {
                    Ruler(value: fraction, height: 28 * u)
                }
                HStack(alignment: .top, spacing: 12 * u) {
                    ForEach(reading.macros) { line in
                        VStack(alignment: .leading, spacing: 5 * u) {
                            MacroAmount(line: line, size: 15 * u)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            if let fraction = line.fraction {
                                Ruler(value: fraction, color: line.color, height: 6 * u, divisions: 0)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.top, 16 * u)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(([reading.line(locale: .current)] + reading.macros.map(\.sentence)).joined(separator: ", ")))
    }
}

/// Each macro's grams left over a thin ruler in its colour: the medium widget's right half.
struct MacroRows: View {
    let reading: LeftTodayReading

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(reading.macros) { line in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(line.name).font(.caption.weight(.semibold)).ink(.secondary)
                        Spacer(minLength: 4)
                        Text("\(line.grams)").font(.subheadline.weight(.bold)).monospacedDigit().ink(.primary)
                        Text(line.fraction == nil ? "g" : "g left").font(.caption.weight(.semibold)).ink(.secondary)
                    }
                    if let fraction = line.fraction {
                        Ruler(value: fraction, color: line.color, height: 5, divisions: 0)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(line.sentence))
            }
        }
    }
}

/// One-tap ways to log: search, the camera (a photo where there's none), the scanner (a typed
/// barcode) and, until it's done, the weigh-in.
struct LogButtons: View {
    let weighedToday: Bool

    static var hasCamera: Bool {
        #if os(iOS)
        return true
        #else
        return false
        #endif
    }

    var body: some View {
        HStack(spacing: 8) {
            button("Search foods", "magnifyingglass", "macrotrack://log")
            // A camera only where there's one; elsewhere the same links choose a photo and type a barcode.
            button(Self.hasCamera ? "Snap a meal" : "Choose a photo", Self.hasCamera ? "camera" : "photo.on.rectangle", "macrotrack://camera")
            button(Self.hasCamera ? "Scan a barcode" : "Type a barcode", Self.hasCamera ? "barcode.viewfinder" : "barcode", "macrotrack://scan")
            if !weighedToday { button("Weigh in", "scalemass", "macrotrack://weigh") }
        }
    }

    @ViewBuilder private func button(_ title: LocalizedStringKey, _ symbol: String, _ link: String) -> some View {
        if let url = URL(string: link) {
            Link(destination: url) {
                Label(title, systemImage: symbol)
                    .labelStyle(.iconOnly)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .background(Color.accentColor.opacity(0.16), in: .capsule)
                    .widgetAccentable()
            }
        }
    }
}

#if os(iOS)
/// Kcal left on the Lock Screen, with a slim ruler under it.
struct RemainingCircular: View {
    let reading: LeftTodayReading

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Text(reading.number(locale: .current)).numeral(19)
                Text(reading.target == nil ? "kcal" : reading.kind.word)
                    .eyebrow(size: 8)
                    .foregroundStyle(.secondary)
                if let fraction = reading.fraction {
                    Ruler(value: fraction, color: .primary, height: 4, divisions: 0)
                        .frame(width: 34)
                        .padding(.top, 3)
                }
            }
            .padding(.horizontal, 6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(reading.line(locale: .current)))
    }
}

/// The Lock Screen's line under the clock: kcal left over its ruler, then the protein to go.
struct RemainingRectangular: View {
    let reading: LeftTodayReading

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(reading.number(locale: .current)).numeral(24)
                Text("kcal \(reading.kind.word)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            if let fraction = reading.fraction {
                Ruler(value: fraction, color: .primary, height: 8)
            }
            if let proteinLine = reading.proteinLine {
                Text(proteinLine).font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text([reading.line(locale: .current), reading.proteinLine].compactMap(\.self).joined(separator: ", ")))
    }
}
#endif
