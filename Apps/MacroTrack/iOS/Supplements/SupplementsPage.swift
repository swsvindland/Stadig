import NutritionEngine
import SwiftUI
import SystemCore

/// The Supplements tab on a phone: the day over the title with + to add one, what's left to take
/// today as the hero, then today's doses (a tap each), the stack (each opening its editor) and a row
/// to the reminders. An empty stack is the ways to add one. The tab's composer is at its foot, as on
/// every phone tab, and what's pushed from here has the screen to itself (`pushedPage()`).
struct SupplementsPage: View {
    @Environment(AppModel.self) private var model
    @State private var adding: AddSupplementView.Mode?

    var body: some View {
        NavigationStack {
            List {
                // The header and the hero on the ground, as an empty section's header: as a row, the
                // list would round their corners off.
                Section {
                } header: {
                    VStack(alignment: .leading, spacing: 16) {
                        PageHeader(eyebrow: Format.day(model.today), title: "Supplements") { addMenu }
                        if !model.supplements.isEmpty {
                            SupplementsHero(day: model.today).padding(.horizontal, 4)
                        }
                    }
                    .textCase(nil)
                    .listRowInsets(EdgeInsets())
                }
                Group {
                    if model.supplements.isEmpty {
                        SupplementsStart(adding: $adding)
                    } else {
                        SupplementsSection(day: model.today, onTab: true)
                        if !model.activeSupplements.isEmpty {
                            Section {
                                ForEach(model.activeSupplements) { SupplementRow(supplement: $0) }
                            } header: {
                                SectionEyebrow("Your stack", detail: "Counts toward vitamins and minerals").tabEyebrow()
                            } footer: {
                                SupplementSources()
                            }
                        }
                        PausedSupplements(onTab: true)
                        Section {
                            NavigationLink {
                                RemindersPage()
                            } label: {
                                reminders
                            }
                            .accessibilityIdentifier("supplements.reminders")
                        }
                    }
                }
                .inkRows()
            }
            .insetGroupedList()
            .sectionSpacing(12)
            .roomForComposer()
            .navigationTitle("Supplements")
            .navigationDestination(item: $adding) { mode in
                AddSupplementView(mode: mode, place: .pushed)
            }
            // A supplement added: back to the page, where it now is.
            .onChange(of: model.supplements.count) { adding = nil }
            .hidesNavigationBar()
            .windowTopRoom()
        }
    }

    /// Adding one, once there's a stack: with none, the ways to add are the page.
    @ViewBuilder
    private var addMenu: some View {
        if !model.supplements.isEmpty {
            Menu {
                SupplementAddItems(adding: $adding)
            } label: {
                CircleIcon(symbol: "plus")
            }
            .circleMenuStyle()
            .accessibilityLabel("Add a supplement")
            .accessibilityIdentifier("supplements.add")
        }
    }

    private var reminders: some View {
        HStack(spacing: 12) {
            Image(systemName: "bell").foregroundStyle(Ink.text2).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text("Reminders").font(.callout.weight(.semibold)).foregroundStyle(Ink.text)
                Text(model.remindersLabel).font(.caption).foregroundStyle(Ink.text3)
            }
        }
    }
}

extension View {
    /// A section's eyebrow on a phone's Supplements tab: 4 points in from the cards, as the page's
    /// header is and as the board has it, rather than a list header's own inset. The wide tab's list
    /// keeps a list's insets, as its other sections (the reminder times) have them.
    func tabEyebrow(_ onTab: Bool = true) -> some View {
        modifier(TabEyebrow(onTab: onTab))
    }
}

private struct TabEyebrow: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass
    let onTab: Bool

    func body(content: Content) -> some View {
        if onTab {
            content.textCase(nil).listRowInsets(sizeClass == .compact ? EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4) : nil)
        } else {
            content
        }
    }
}

/// The reminders, pushed from the Supplements tab: whether to be reminded, and when each part of the
/// day is.
private struct RemindersPage: View {
    var body: some View {
        Form {
            FormHeading(eyebrow: "Supplements", title: "Reminders")
            RemindersSection().inkRows()
        }
        .inkForm()
        .formPage("Reminders")
        .pushedPage()
    }
}
