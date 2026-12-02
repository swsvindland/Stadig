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

    /// Where the water tile's tap scrolls to.
    static let drinksID = "today.drinks"
    /// Room for two columns side by side, each about a phone's width.
    static let columnsWidth = 760.0
    /// Between the sections, as between the tiles: at 12 the second row of tiles went under the
    /// composer's fade on a 6.1-inch phone.
    static let spacing = 10.0

    /// The Mac reports no size class: it always has room, for as wide as its window is.
    var columns: Bool { sizeClass != .compact && width >= Self.columnsWidth }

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
        .tabComposer(.today, isEnabled: !columns && !model.pageCoversComposer)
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
                .tabComposer(.today, isEnabled: true)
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
        GroundSection(scrollID: Self.drinksID) { DrinksSection(day: model.today) }
        YourShapeRow(tab: .today)
        GroundSection(onCard: false) { DayStateSection(day: model.today) }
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

/// Meal timing, the supplements (where a reminder's tap scrolls to), drinks, and today's
/// food-quality suggestions. A past day's foot on the Log tab is this too, without the suggestions.
struct TodayMore: View {
    @Environment(AppModel.self) private var model
    let day: Day

    var body: some View {
        MealTimingSection(day: day)
        SupplementsSection(day: day).id(SupplementsSection.scrollID)
        DrinksSection(day: day)
        if day == model.today { FoodSuggestionsSection() }
    }
}

/// What today asks for, in a line: the mode and its note.
struct ModeLine: View {
    let targets: DailyTargets
    let assessment: AssessmentProgress?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let pill { Pill(text: pill.0, symbol: pill.1, color: pill.2) }
            Text(targets.note).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    var pill: (String, String, Color)? {
        switch targets.mode {
        case .assessment:
            assessment.map { ("Day \($0.day) of \($0.totalDays)", "magnifyingglass", .accentColor) } ?? (
                "Assessment", "magnifyingglass", .accentColor
            )
        case .dietBreak: ("Diet break", "pause.circle", .teal)
        case .bulkDeload: ("Deload week", "pause.circle", .teal)
        case .crunch: ("Crunch", "briefcase.fill", .orange)
        case .illness: ("Ill", "thermometer.medium", .purple)
        case .vacation: ("Vacation", "airplane", .blue)
        case .own: ("Your targets", "slider.horizontal.3", .accentColor)
        case .phase: nil
        }
    }
}

/// The prescriptive cards: what was seen, and the one thing to do. Above the food: the plan's
/// actions, and a nutrient over its safe upper limit, which is about safety, not food quality. The
/// week's check-in is over the day, in Up next, and the rest of what the
/// week's food calls for is `FoodSuggestionsSection`, below the log.
struct ActionsSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let analysis = model.analysis {
            let actions = Self.actions(analysis)
            let urgent = Self.foodActions(analysis, model: model).filter(\.isUrgent)
            if !actions.isEmpty || !urgent.isEmpty {
                Section {
                    ForEach(Array(actions)) { action in
                        ActionRow(action: action)
                    }
                    ForEach(urgent) { action in
                        FoodActionRow(action: action, report: analysis.quality)
                    }
                }
            }
        }
    }

    /// The analysis's own actions, two at most. The weigh-in has its own row.
    static func actions(_ analysis: MacroAnalysis) -> ArraySlice<MacroAction> {
        analysis.actions.filter { $0.kind != .weighIn }.prefix(2)
    }

    enum FoodAction: Identifiable {
        case nutrient(NutrientReading)
        case quality(QualityActionRow.Kind)

        var id: String {
            switch self {
            case .nutrient(let r): r.nutrient.key
            case .quality(let kind): QualityActionRow.hideKey(kind)
            }
        }

        /// Over a safe upper limit: said above the food rather than among the suggestions.
        var isUrgent: Bool {
            if case .nutrient(let reading) = self { return reading.overUpper }
            return false
        }
    }

    /// What the week's food calls for, while there's room among the day's actions (two things
    /// worth doing at most, wherever on Today they sit): a lot of ultra-processed food first, then
    /// the shortest nutrient, then fermented foods. `room` says how many where the day's actions
    /// have a place of their own (Today's Up next).
    static func foodActions(_ analysis: MacroAnalysis, model: AppModel, room: Int? = nil) -> [FoodAction] {
        let taken = actions(analysis).count
        let room = room ?? (taken == 0 ? 2 : (taken < 2 ? 1 : 0))
        guard room > 0 else { return [] }
        let todays = model.entries(on: model.today)
        var list: [FoodAction] = []
        if analysis.quality.ultraStatus == .off, !model.isNutrientHidden(QualityActionRow.hideKey(.ultra)) {
            list.append(.quality(.ultra))
        }
        if let nutrient = analysis.micros.flagged.first(where: { !model.isNutrientHidden($0.nutrient.key) }) {
            // Done for today once its food is logged; the week's numbers catch up tomorrow.
            let fixed =
                model.microFix.map { fix in fix.nutrient.key == nutrient.nutrient.key && todays.contains { $0.foodID == fix.food.id } } ?? false
            if !fixed { list.append(.nutrient(nutrient)) }
        }
        if analysis.quality.fermentedStatus == .off, !model.isNutrientHidden(QualityActionRow.hideKey(.fermented)),
            !todays.contains(where: Fermented.isFermented)
        {
            list.append(.quality(.fermented))
        }
        return Array(list.prefix(room))
    }
}

/// What the week's food calls for, below the day's log: the ultra-processed swap, the shortest
/// nutrient's fix and a fermented food, in the room `ActionsSection` leaves.
struct FoodSuggestionsSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let analysis = model.analysis {
            let suggestions = ActionsSection.foodActions(analysis, model: model).filter { !$0.isUrgent }
            if !suggestions.isEmpty {
                Section {
                    ForEach(suggestions) { action in
                        FoodActionRow(action: action, report: analysis.quality)
                    }
                } header: {
                    Text("This week's food")
                }
            }
        }
    }
}

/// One of the week's food actions, as its row.
struct FoodActionRow: View {
    let action: ActionsSection.FoodAction
    let report: QualityReport

    var body: some View {
        switch action {
        case .nutrient(let reading): NutrientActionRow(reading: reading)
        case .quality(let kind): QualityActionRow(kind: kind, report: report)
        }
    }
}

struct ActionRow: View {
    @Environment(AppModel.self) private var model
    let action: MacroAction

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).foregroundStyle(Color.accentColor).frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(action.title).font(.subheadline.weight(.semibold))
                Text(action.detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Text(action.action).font(.caption.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if let button {
                Button(button.0, action: button.1).buttonStyle(.bordered).buttonBorderShape(.capsule).font(.subheadline)
                    .accessibilityIdentifier("today.action")
            }
        }
    }

    var symbol: String {
        switch action.kind {
        case .weighIn, .weighInSoon: "scalemass"
        case .protein: "fish"
        case .logYesterday: "calendar.badge.exclamationmark"
        case .planReady: "sparkles"
        case .whoosh: "drop"
        case .reviewPlan: "checklist"
        case .fastWater: "drop.triangle"
        }
    }

    var button: (String, () -> Void)? {
        switch action.kind {
        case .planReady, .reviewPlan: ("See plan", { model.tab = .plan })
        case .logYesterday: ("Catch up", { model.show(day: model.today.adding(days: -1)) })
        case .protein: ("Log", { model.openLogger(.search) })
        default: nil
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
