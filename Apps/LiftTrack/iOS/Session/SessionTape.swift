import ExerciseLibrary
import LiftEngine
import SwiftUI
import SystemCore

// The scoreboard's right third: the whole session as a tape.

/// The session as a vertical tape down the right third: each exercise with its sets as ticks (done
/// ones filled with their rating's dot, the one in front of you outlined), a marker at now, when each
/// one still to come should start, and at the foot the rest and when it should all be done. A tap on
/// an exercise opens it on the board beside the tape.
struct SessionTape: View {
    @Environment(AppModel.self) private var model
    let live: LiveSession
    /// The exercise the board beside it shows.
    let shown: Int?
    let open: (Int) -> Void

    /// "6:48", without the AM or PM a glance across the room doesn't need.
    private static let time = Date.FormatStyle().hour(.defaultDigits(amPM: .omitted)).minute()
    /// Where the ticks start: past the times (52), the now-marker (14) and the gaps between (10 each).
    private static let trackX: CGFloat = 52 + 10 + 14 + 10

    var body: some View {
        EveryMinute { now in
            let tape = TapeFacts.of(
                live, rest: model.activeRest, now: now, catalog: model.catalog, unit: model.gym.unit, distance: model.units.distance)
            VStack(alignment: .leading, spacing: 0) {
                header(tape)
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 22) {
                            ForEach(Array(tape.rows.enumerated()), id: \.element.id) { index, row in
                                Button {
                                    open(index)
                                } label: {
                                    self.row(index, row)
                                }
                                .buttonStyle(.plain)
                                .hoverHighlight()
                                .accessibilityHint(shown == index ? "" : row.current ? "Goes back to it" : "Shows its sets")
                                .accessibilityAddTraits(shown == index ? .isSelected : [])
                                .accessibilityIdentifier("scoreboard.exercise")
                                .id(row.id)
                            }
                        }
                        // The tape itself: one track down the session, the sets ticked off it.
                        .background(alignment: .leading) {
                            Rectangle().fill(Ink.track).frame(width: 2).padding(.leading, Self.trackX - 2).padding(.vertical, -8)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 16)
                    }
                    .scrollIndicators(.hidden)
                    .onAppear { scroll(proxy, animated: false) }
                    .onChange(of: live.current?.item) { scroll(proxy, animated: true) }
                }
                Rectangle().fill(Ink.hairline).frame(height: 1)
                footer(tape)
                    .padding(.top, 16)
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 28)
        }
    }

    private func scroll(_ proxy: ScrollViewProxy, animated: Bool) {
        guard let index = live.current?.item else { return }
        let id = live.items[max(0, index - 1)].id
        if animated {
            withAnimation { proxy.scrollTo(id, anchor: .top) }
        } else {
            proxy.scrollTo(id, anchor: .top)
        }
    }

    private func header(_ tape: TapeFacts) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Self.eyebrow(tape)).font(.subheadline.weight(.semibold)).textCase(.uppercase).tracking(1.2)
                .foregroundStyle(Ink.text3)
            HStack(alignment: .firstTextBaseline) {
                Text(live.plan.title).font(.system(size: 34, weight: .heavy)).tracking(-1).foregroundStyle(Ink.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 8)
                Text(live.startedAt, style: .timer)
                    .font(.system(size: 34, weight: .bold)).monospacedDigit().foregroundStyle(Ink.text2)
                    .accessibilityLabel("Session time")
            }
        }
        .padding(.bottom, 8)
    }

    /// "Block week 2", "Assessment", "Deload · Check-in".
    static func eyebrow(_ tape: TapeFacts) -> String {
        var parts: [String] = []
        switch tape.stage {
        case .assessment: parts.append("Assessment")
        case .deload: parts.append("Deload")
        case .week(let week): parts.append("Block week \(week)")
        case nil: break
        }
        if tape.checkIn { parts.append("Check-in") }
        return parts.isEmpty ? "Today" : parts.joined(separator: " · ")
    }

    private func row(_ index: Int, _ row: TapeFacts.Row) -> some View {
        let name = model.catalog.resolve(row.exerciseID).name
        let detail = Self.words(row.line, unit: model.gym.unit)
        let warmups = CGFloat(row.warmups.count)
        // How many work ticks down the now-marker sits: at the set in front of you.
        let nowOffset = CGFloat(row.ticks.firstIndex { $0.state == .now || $0.state == .next } ?? 0)
        return HStack(alignment: .top, spacing: 10) {
            Text(row.start.map { $0.formatted(Self.time) } ?? "")
                .font(.callout.weight(.medium)).monospacedDigit()
                .foregroundStyle(Ink.text3)
                .frame(width: 52, alignment: .trailing)
                .padding(.top, warmups * 8)
            Image(systemName: "arrowtriangle.right.fill")
                .font(.caption)
                .foregroundStyle(Ink.text)
                .opacity(row.current ? 1 : 0)
                .frame(width: 14)
                .padding(.top, warmups * 8 + nowOffset * 26)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(row.warmups.enumerated()), id: \.offset) { _, done in
                    UnevenRoundedRectangle(bottomTrailingRadius: 2, topTrailingRadius: 2)
                        .fill(done ? Color.accentColor.opacity(0.55) : Ink.track)
                        .frame(width: 26, height: 4)
                }
                VStack(spacing: 8) {
                    ForEach(Array(row.ticks.enumerated()), id: \.offset) { _, tick in Tick(tick: tick) }
                }
            }
            .frame(width: 58)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.title3.weight(row.current ? .bold : .semibold))
                    .foregroundStyle(row.done ? Ink.text3 : row.current ? Ink.text : Ink.text2)
                    .lineLimit(2)
                Text(detail)
                    .font(.callout.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(row.current ? Color.accentColor : Ink.text3)
                    .lineLimit(2)
            }
            .padding(.top, warmups * 8 - 4)
            Spacer(minLength: 0)
            // Nothing further to open on the one the board shows; its room stays, so the names line up.
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Ink.text3)
                .opacity(shown == index ? 0 : 1)
                .padding(.top, warmups * 8)
                .padding(.leading, -6)
        }
        .padding(.vertical, row.current ? 8 : 0)
        .contentShape(.rect)
        .background {
            // A wash rather than a fill, so the track still runs through the exercise the board shows.
            if shown == index { Rectangle().fill(Ink.text.opacity(0.06)).padding(.horizontal, -24).padding(.vertical, row.current ? 0 : -8) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([name, detail, row.current ? "now" : nil].compactMap { $0 }.joined(separator: ", "))
    }

    /// What the tape says under an exercise: the set in front of you, "Rest, then set 2 of 3",
    /// "Done" (a cardio piece's numbers), or what it'll be.
    static func words(_ line: TapeFacts.Line, unit: WeightUnit) -> String {
        // A rest-pause or drop set says so, as the list's pill does.
        func which(_ place: SetPosition, _ style: SetStyle?) -> String {
            place.title.lowercased() + (style.map { " · \($0.label)" } ?? "")
        }
        switch line {
        case .set(let place, let style, let target):
            let set = which(place, style)
            return "\(set.prefix(1).uppercased())\(set.dropFirst()) · \(Format.words(target, unit: unit))"
        case .restThenSet(let place, let style): return "Rest, then \(which(place, style))"
        case .mobilityTest: return "Mobility test"
        case .restThenMobility: return "Rest, then mobility"
        case .cardio(let line): return line
        case .restThenCardio: return "Rest, then cardio"
        case .done: return "Done"
        case .skipped: return "Skipped"
        case .sets(let count, let reps, let seconds, let styled, let load):
            let sets = styled ?? "\(count) × \(seconds.map(Format.duration) ?? "\(reps)")"
            return load.map { "\(sets) · \(Format.load($0, unit: unit))" } ?? sets
        case .block(let block): return block.label
        }
    }

    private func footer(_ tape: TapeFacts) -> some View {
        // Two columns of the same width, as the board's foot has them.
        return HStack(alignment: .bottom, spacing: 16) {
            Group {
                if let seconds = tape.restAfter {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tape.resting ? "Resting" : "Rest after").font(.subheadline.weight(.semibold)).textCase(.uppercase).tracking(1.2)
                            .foregroundStyle(Ink.text3)
                        Text(Format.clock(seconds)).font(.system(size: 54, weight: .heavy)).tracking(-2.5).monospacedDigit()
                            .foregroundStyle(Ink.text2)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Group {
                if let doneBy = tape.doneBy {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Done by").font(.subheadline.weight(.semibold)).textCase(.uppercase).tracking(1.2).foregroundStyle(Ink.text3)
                        Text(doneBy.formatted(Self.time)).font(.system(size: 54, weight: .heavy)).tracking(-2.5).monospacedDigit()
                            .foregroundStyle(Ink.text)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
    }
}

/// A set on the tape: filled with its rating's dot once done, outlined while it's the one in front of
/// you (softly filled until its rest is over), the track's colour while it waits.
private struct Tick: View {
    let tick: TapeFacts.Tick

    var body: some View {
        // Square against the track, rounded at its free end.
        let shape = UnevenRoundedRectangle(bottomTrailingRadius: 5, topTrailingRadius: 5, style: .continuous)
        ZStack(alignment: .trailing) {
            switch tick.state {
            case .done(let rating):
                shape.fill(Color.accentColor)
                if let rating { Circle().fill(rating.color).frame(width: 8, height: 8).padding(.trailing, 7) }
            case .now, .next:
                shape.fill(tick.state == .next ? Color.clear : Color.accentColor.opacity(0.18))
                shape.strokeBorder(Color.accentColor, lineWidth: 2)
            case .open: shape.fill(Ink.track)
            case .skipped: shape.fill(Ink.track).opacity(0.4)
            }
        }
        .frame(height: 18)
        // A fast set is shorter than a work set, as it's less of one.
        .frame(maxWidth: tick.fast ? 34 : .infinity)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
