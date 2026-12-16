import FoodDatabase
import NutritionEngine
import SwiftUI
import SystemCore

/// Today, always today: a dashboard that answers "am I on track, and what's next?". What's left as
/// the hero, at most two things waiting (Up next) and a tile for each number tracked; then the week,
/// its food, drinks, Your shape and whether the day's logging is done. On a phone (and wherever two
/// columns don't fit) that's one column, the first screen ending at the composer at the foot as on
/// every tab. With room (iPad, the Mac, Vision Pro) it's two columns under the page header: the day
/// with the composer at its foot, and the week and the rest of the day beside it.
struct TodayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase
    /// The minute it is: what's waiting moves with the clock as well as the log (a planned meal's
    /// hour coming up, What fits tonight from five), and so does the week's today.
    @State private var now = Date()
    /// The width Today has, which decides whether it's two columns: room for them until measured,
    /// as there mostly is, so a wide Today doesn't open on one column first.
    @State private var width = Double.infinity
    /// The composer's words, matches and estimates, held here rather than by either layout's
    /// composer: across a resize from one column to two, each layout's composer is a new view, which
    /// started empty.
    @State private var composer = TodayComposer()

    /// Where the water tile's tap scrolls to.
    static let drinksID = "today.drinks"
    /// Room for two columns side by side, each about a phone's width: the Mac's smallest window gives
    /// Today 756 points, and an iPad mini in portrait (744) keeps the phone's one column.
    static let columnsWidth = 750.0
    /// Between the sections, as between the tiles: at 12 the second row of tiles went under the
    /// composer's fade on a 6.1-inch phone.
    static let spacing = 10.0

    var columns: Bool { Self.columns(width: width, sizeClass: sizeClass) }

    /// Whether Today is two columns at this width. The Mac reports no size class: it always has
    /// room, for as wide as its window is.
    static func columns(width: Double, sizeClass: UserInterfaceSizeClass?) -> Bool {
        sizeClass != .compact && width >= columnsWidth
    }

    var body: some View {
        // Each worked out once a look: the screen's parts are handed what they show.
        let upNext = model.upNext(now: now)
        let glances = model.glances
        NavigationStack {
            ScrollViewReader { proxy in
                // In either layout the water tile finds Drinks: the reader scrolls whichever of its
                // scroll views has it, the second column's beside the tiles.
                let showDrinks = { withAnimation(.snappy) { proxy.scrollTo(Self.drinksID, anchor: .top) } }
                Group {
                    if columns {
                        twoColumns(upNext: upNext, glances: glances, showDrinks: showDrinks)
                    } else {
                        oneColumn(upNext: upNext, glances: glances, showDrinks: showDrinks)
                    }
                }
                .onGeometryChange(for: Double.self) {
                    $0.size.width
                } action: {
                    width = $0
                }
            }
            .navigationTitle("Today")
            // The header says it: the Mac's window doesn't again.
            .widePage(sizeClass != .compact)
            .hidesNavigationBar()
            .windowTopRoom()
        }
        // One column's composer is the page's, as on the other tabs, and a page pushed from here
        // (Your shape) has the screen to itself. Two columns' is the first column's own.
        .tabComposer(.today, isEnabled: !columns && !model.pageCoversComposer, composer: composer)
        .task {
            // Back on Today the time is now's at once, not a minute on.
            now = Date()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                now = Date()
            }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { now = Date() } }
        // Midnight: the new day's Up next and week at once, not up to a minute on.
        .onChange(of: model.today) { now = Date() }
    }

    /// The phone's one column, and a wide screen's where two don't fit: the first screen ends about
    /// where the composer starts, with the week and the rest of the day under it.
    func oneColumn(upNext: [UpNext.Item], glances: [Glance], showDrinks: @escaping () -> Void) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Self.spacing) {
                header
                firstColumn(upNext: upNext, glances: glances, showDrinks: showDrinks)
                // The first screen ends about here, at the composer.
                secondColumn
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .readableWidth()
        }
        .roomForComposer()
        .background(.pageBackground)
        .refreshable { await model.refreshHealth() }
    }

    /// The page header over two columns that scroll on their own: the day, with the composer at the
    /// foot of its column, and beside it the week and the rest of the day.
    func twoColumns(upNext: [UpNext.Item], glances: [Glance], showDrinks: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(.horizontal, 16)
            HStack(alignment: .top, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: Self.spacing) {
                        firstColumn(upNext: upNext, glances: glances, showDrinks: showDrinks)
                    }
                    .padding(.leading, 16)
                    .padding(.trailing, 8)
                    .padding(.top, 12)
                    // Clear of the composer's fade over the end (`composerGround()`). Vision Pro's
                    // page stops at the field, with no fade.
                    .padding(.bottom, Platform.isVision ? 24 : 64)
                }
                .refreshable { await model.refreshHealth() }
                // The column's width. Its inset reaches this scroll view itself, inside the
                // navigation stack, so it needs no `roomForComposer()`.
                .tabComposer(.today, isEnabled: true, composer: composer)
                .frame(minWidth: 340, maxWidth: 520)
                ScrollView {
                    VStack(alignment: .leading, spacing: Self.spacing) { secondColumn }
                        .padding(.leading, 8)
                        .padding(.trailing, 16)
                        .padding(.top, 12)
                        .padding(.bottom, 24)
                }
                .refreshable { await model.refreshHealth() }
                .frame(maxWidth: .infinity)
            }
        }
        // Wider, the cards would only stretch: the page keeps to the middle, as Progress does.
        .frame(maxWidth: 1180)
        .frame(maxWidth: .infinity)
        .inkGround()
    }

    /// The day and where the plan is, as the eyebrow over the title (over both columns, with room).
    var header: some View {
        PageHeader(eyebrow: model.todayEyebrow, title: "Today") {
            if !Platform.isMac {
                CircleIconButton(symbol: "gearshape", label: "Settings", identifier: "today.settings") { model.showSettings = true }
            }
        }
    }

    /// What's left, what's waiting and the numbers tracked: the first screen on a phone, the first
    /// column with room.
    @ViewBuilder
    func firstColumn(upNext: [UpNext.Item], glances: [Glance], showDrinks: @escaping () -> Void) -> some View {
        let targets = model.analysis?.targets
        TodayHero(
            targets: targets, intake: model.dayIntake(on: model.today), showAllMacros: model.settings.showAllMacros,
            note: TodayHero.note(targets)
        )
        .padding(.horizontal, 4)
        UpNextSection(items: upNext)
        GlanceTiles(glances: glances, showDrinks: showDrinks)
    }

    /// The week, its food, drinks, Your shape and whether the day's logging is done: under the first
    /// screen on a phone, the second column with room.
    @ViewBuilder
    var secondColumn: some View {
        ThisWeekCard(now: now)
        WeekFoodCard()
        SourcesLink(sources, screen: "today").padding(.horizontal, 4)
        GroundSection(scrollID: Self.drinksID) { DrinksSection(day: model.today) }
        YourShapeRow(tab: .today)
        GroundSection(onCard: false) { DayStateSection(day: model.today) }
    }

    /// What Today's numbers and advice rest on: the targets and the week's food, and what else is tracked.
    private var sources: [SourceTopic] {
        var topics = [MacroSources.calories, MacroSources.macros, MacroSources.quality, MacroSources.nutrients]
        if model.tracksDrinks { topics += [MacroSources.water, MacroSources.caffeine] }
        if model.tracksMealTiming { topics += [MacroSources.mealTiming, MacroSources.fasting] }
        return topics
    }
}

/// A list's section (`DrinksSection`, `DayStateSection`, as the Log tab's list has them) on the
/// dashboard's ground, as the design's groups are: its header as an eyebrow, its rows on a card (or
/// on the ground, for buttons), and its footer under them.
private struct GroundSection<Content: View>: View {
    var onCard = true
    /// Where a scroll to it lands, set on the stack each section is drawn in: a `ForEach` of
    /// sections has no one view of its own to find.
    var scrollID: String?
    @ViewBuilder let content: Content

    var body: some View {
        ForEach(sections: content) { section in
            VStack(alignment: .leading, spacing: 8) {
                if !section.header.isEmpty {
                    // A button in the header (Drinks' Cut back) sets its own words and colour.
                    section.header
                        .eyebrow()
                        .padding(.horizontal, 4)
                        .accessibilityAddTraits(.isHeader)
                }
                if onCard {
                    VStack(alignment: .leading, spacing: 12) { section.content }.card()
                } else {
                    VStack(alignment: .leading, spacing: 8) { section.content }
                }
                if !section.footer.isEmpty {
                    section.footer.font(.caption).padding(.horizontal, 4)
                }
            }
            .id(scrollID)
        }
    }
}

/// A moment's menu item for the saved meals: save it as one, update the one it is, or nothing
/// when it's a saved meal as it was saved (or a single food).
struct MomentMealButton: View {
    @Environment(AppModel.self) private var model
    let moment: Moment
    /// Title Case, as the desktop's menus are.
    var titleCase = false
    /// Asks for the new meal's name.
    let name: () -> Void

    var body: some View {
        switch model.saveState(of: moment.entries) {
        case .new:
            if moment.entries.count > 1 {
                Button(titleCase ? "Save as Meal…" : "Save as meal…", systemImage: "square.and.arrow.down", action: name)
                    .accessibilityIdentifier("today.saveMeal")
            }
        case .changed(let meal):
            Button("Update \(meal.name)", systemImage: "arrow.triangle.2.circlepath") { model.update(meal, from: moment.entries) }
                .accessibilityIdentifier("today.updateMeal")
        case .saved:
            EmptyView()
        }
    }
}

struct EntryRow: View {
    @Environment(AppModel.self) private var model
    let entry: FoodEntry
    /// A food in a saved meal is a template: its date means nothing.
    var isLogged = true

    var body: some View {
        let later = isLogged && model.foodLog.isUpcoming(entry)
        HStack(spacing: 10) {
            if later { LaterMark() }
            FoodTile(name: entry.name)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name).font(.body).lineLimit(1)
                Text([entry.brand, entry.amountLabel].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(entry.isEstimate ? "≈" : "")\(Format.whole(entry.nutrients.kcal))").font(.body.monospacedDigit())
                Text("\(Format.grams(entry.nutrients.protein)) P").font(.caption.monospacedDigit()).foregroundStyle(Ink.words(Macro.protein.color))
            }
        }
        // Dimmed until its time: it's in the day's log, but it doesn't count yet.
        .setBack(later, opacity: 0.55)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// The mark on food logged for later, read by the shape as well as the row's dimming.
struct LaterMark: View {
    var body: some View {
        Image(systemName: "clock").font(.caption).foregroundStyle(.secondary).accessibilityLabel("Later")
    }
}

/// Whether the day's log is finished: complete days teach the estimate; partial days don't.
struct DayStateSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let day: Day

    var body: some View {
        let state = model.state(of: day)
        let hasEntries = !model.allEntries(on: day).isEmpty
        if hasEntries || state != nil || day < model.today {
            Section {
                // One over the other at the accessibility sizes, where side by side breaks the words.
                (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))) {
                    ForEach(choices(hasEntries: hasEntries), id: \.self) { choice in
                        Button {
                            model.setState(state == choice ? nil : choice, for: day)
                        } label: {
                            // The unpicked one's words in the second grey: the secondary tint's own
                            // grey on its wash is under 4.5:1.
                            Text(choice.label).font(.subheadline.weight(.medium)).frame(maxWidth: .infinity)
                                .foregroundStyle(state == choice ? AnyShapeStyle(.tint) : AnyShapeStyle(Ink.text2))
                        }
                        .buttonStyle(.bordered)
                        .choiceTint(state == choice)
                        .buttonBorderShape(.capsule)
                        .accessibilityAddTraits(state == choice ? .isSelected : [])
                        .accessibilityIdentifier("today.dayState.\(choice.rawValue)")
                    }
                }
                // A plain list draws one under the last row too, from where the first button's words start.
                .listRowSeparator(.hidden)
                if Platform.isMac { Text(Self.note).font(.caption).foregroundStyle(.secondary) }
            } header: {
                Text(day == model.today ? "Done logging today?" : "How complete is this day?")
            } footer: {
                // The Mac's list footers are one line: there the note is a row of the section. A plain
                // list, as the Log tab's foot is in, leaves a footer's text at the size of a row's.
                if !Platform.isMac { Text(Self.note).font(.footnote).foregroundStyle(.secondary) }
            }
        }
    }

    static let note = "Complete days teach your maintenance estimate. Partly logged days are left out, never counted as eating less."

    func choices(hasEntries: Bool) -> [DayState] { hasEntries ? [.complete, .partial] : [.fasting, .partial] }
}
