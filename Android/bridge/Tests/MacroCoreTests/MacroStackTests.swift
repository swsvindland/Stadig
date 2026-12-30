import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

/// The stack's calls as Kotlin makes them, and what's typed into its editor.
enum HandStack {
    typealias MacroAppTests = MacroCoreSuites.MacroAppTests

    static func page(_ app: MacroApp, at millis: Int64 = HandLog.now) throws -> MacroSupplementsScreen {
        try HandLog.decode(app.supplementsJSON(nowMillis: millis, zoneID: HandLog.newYork))
    }

    static func editor(
        _ app: MacroApp, _ request: MacroSupplementEditorRequest, at millis: Int64 = HandLog.now, zone: String = HandLog.newYork
    ) throws -> MacroSupplementEditor? {
        let json = try app.supplementEditorJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: zone)
        return try HandLog.decode(json, as: MacroSupplementEditorScreen.self).editor
    }

    /// As it opens: on one in the stack, or on a new one.
    static func open(_ app: MacroApp, _ supplement: Supplement? = nil, mark: String = ".") throws -> MacroSupplementEditor {
        try #require(try editor(app, MacroSupplementEditorRequest(id: supplement?.id.uuidString, mark: mark)))
    }

    /// What's said of a draft, on a phone with the draft's own decimal mark unless it has another by now.
    static func read(
        _ app: MacroApp, _ draft: MacroSupplementDraft, _ edit: String? = nil, _ dose: String? = nil, mark: String? = nil,
        at millis: Int64 = HandLog.now, zone: String = HandLog.newYork
    ) throws -> MacroSupplementEditor {
        let edit = edit.map { MacroSupplementEdit(kind: $0, id: dose) }
        let request = MacroSupplementEditorRequest(draft: draft, edit: edit, mark: mark ?? draft.mark)
        return try #require(try editor(app, request, at: millis, zone: zone))
    }

    /// A new one with these lines, as they're typed on a phone with this decimal mark.
    static func draft(
        _ app: MacroApp, _ name: String = "Fish oil", _ lines: [(name: String, amount: String, unit: String)] = [], mark: String = "."
    ) throws -> MacroSupplementDraft {
        var draft = try open(app, mark: mark).draft
        draft.name = name
        draft.lines = lines.enumerated().map { MacroLineDraft(id: $0, name: $1.name, amount: $1.amount, unit: $1.unit) }
        draft.nextLine = lines.count
        return draft
    }

    @discardableResult
    static func save(
        _ app: MacroApp, _ draft: MacroSupplementDraft, action: String = UUID().uuidString, at millis: Int64 = HandLog.now
    ) throws -> MacroReceipt {
        let request = BridgeJSON.string(MacroSupplementSave(action: action, draft: draft))
        return try HandLog.decode(app.saveSupplementJSON(requestJSON: request, nowMillis: millis, zoneID: HandLog.newYork))
    }

    @discardableResult
    static func remove(
        _ app: MacroApp, _ supplement: Supplement, action: String = UUID().uuidString, at millis: Int64 = HandLog.now
    ) throws -> MacroReceipt {
        let request = BridgeJSON.string(MacroSupplementRemove(action: action, id: supplement.id.uuidString))
        return try HandLog.decode(app.removeSupplementJSON(requestJSON: request, nowMillis: millis, zoneID: HandLog.newYork))
    }

    @discardableResult
    static func pause(
        _ app: MacroApp, _ supplement: Supplement, _ paused: Bool = true, action: String = UUID().uuidString, at millis: Int64 = HandLog.now
    ) throws -> MacroReceipt {
        let request = BridgeJSON.string(MacroSupplementPause(action: action, id: supplement.id.uuidString, paused: paused))
        return try HandLog.decode(app.pauseSupplementJSON(requestJSON: request, nowMillis: millis, zoneID: HandLog.newYork))
    }

    static func stored(_ app: MacroApp) throws -> [Supplement] { MacroReading.supplements(try app.database.all(Supplement.self)) }

    /// Whether the tab is there.
    static func hasTab(_ app: MacroApp) throws -> Bool {
        try HandLog.decode(app.statusJSON(nowMillis: HandLog.now, zoneID: HandLog.newYork), as: MacroAppStatus.self).supplements
    }
}

extension HandLog {
    static func decode<Value: Decodable>(_ json: String, as type: Value.Type) throws -> Value { try decode(json) }
}

extension MacroCoreSuites {
    /// The stack of supplements, its editor and what a save writes. What a label's line counts as, the steps of a dose and what's kept of what
    /// was typed are NutritionEngine's (`SupplementDraftTests`), so these are about what's read and written, and that nothing typed is lost.
    @Suite("Macro's stack of supplements")
    struct MacroStackTests {
        typealias Hand = HandStack

        private static let fishOil = HandTrackers.fishOil

        private static func multi(paused: Bool = false) -> Supplement {
            var multi = HandTrackers.supplement(
                "Multivitamin",
                [
                    Dose(time: .evening), Dose(time: .morning), Dose(time: .afternoon, count: 0.5, days: .weekdays([.monday, .thursday])),
                    Dose(time: .bedtime, days: .trainingDays),
                ], unit: "tablet", [("Vitamin D3", 25, "mcg"), ("Zinc", 11, "mg")], paused: paused)
            multi.facts.brand = "Own"
            return multi
        }

        /// Somebody who has never said whether they want supplements.
        private static func app(_ stack: [Supplement] = [], tracks: Bool? = nil, path: String? = nil) throws -> MacroApp {
            try HandTrackers.app(stack, path: path) { $0.tracksSupplements = tracks }
        }

        // MARK: What's kept

        @Test func whatsKeptIsListedByName() throws {
            let paused = HandTrackers.supplement("Creatine", [Dose(time: .midday, count: 5)], unit: "g", paused: true)
            let app = try Self.app([Self.multi(), paused, Self.fishOil])
            let page = try Hand.page(app)
            #expect(page.isOn && page.count == 3 && page.pausedCount == 1 && page.today == HandLog.today)
            #expect(page.revision == app.revision && page.analysis == app.analyses)
            #expect(page.active.map(\.name) == ["Fish oil", "Multivitamin"] && page.paused.map(\.name) == ["Creatine"])
            #expect(page.paused.map(\.paused) == [true] && page.active.map(\.paused) == [false, false])
            let multi = page.active[1]
            #expect(multi.brand == "Own" && multi.form == "tablet" && page.active[0].brand == nil && page.active[0].form == "softgel")
            #expect(
                multi.schedule == [
                    MacroSchedule(serving: MacroServing(count: 1, unit: "tablet"), times: ["morning", "evening"]),
                    MacroSchedule(serving: MacroServing(count: 0.5, unit: "tablet"), times: ["afternoon"], days: "mon, thu"),
                    MacroSchedule(serving: MacroServing(count: 1, unit: "tablet"), times: ["bedtime"], days: "training days"),
                ])
        }

        @Test func withoutAStackTheresNone() throws {
            let none = try Hand.page(try Self.app())
            #expect(!none.isOn && none.count == 0 && none.pausedCount == 0 && none.active.isEmpty && none.paused.isEmpty)
            #expect(try Hand.page(try Self.app(tracks: true)).isOn, "by choice, with nothing in it yet")
            #expect(try !Hand.page(try Self.app([Self.fishOil], tracks: false)).isOn)
            #expect(try !Hand.page(try MacroApp(path: "", catalogPath: "", inMemory: true)).isOn)
        }

        // MARK: The editor as it opens

        @Test func aNewOneOpensAsACapsuleEachMorning() throws {
            let app = try Self.app()
            let editor = try Hand.open(app)
            let draft = editor.draft
            #expect(draft.isNew && draft.name.isEmpty && draft.brand.isEmpty && draft.serving == "1" && draft.unit == "capsule")
            #expect(draft.lines.isEmpty && draft.nextLine == 0 && !draft.paused && !draft.showsAll && draft.mark == ".")
            #expect(draft.doses.map(\.time) == ["morning"] && draft.doses.map(\.count) == [1] && draft.doses.map(\.days.kind) == ["everyDay"])
            #expect(!editor.canSave && editor.source == "custom" && editor.servingReads && editor.shownLines == 0 && editor.lineNotes.isEmpty)
            #expect(editor.units == SupplementDraft.units && editor.lineUnits == SupplementDraft.lineUnits)
            #expect(editor.times.map(\.id) == ["morning", "midday", "afternoon", "evening", "bedtime"] && editor.times[4].label == "Bedtime")
            let row = try #require(editor.doses.first)
            #expect(row.time == "Morning" && row.serving == MacroServing(count: 1, unit: "capsule") && row.days == "Every day")
            #expect(!row.canLess && row.canMore && row.id == draft.doses[0].id)
            #expect(editor.kcal == nil && editor.counted.isEmpty && !editor.usesTrainingDays)
            #expect(try UUID(uuidString: draft.id) != nil && Hand.open(app).draft.id != draft.id)
            #expect(try Hand.stored(app).isEmpty && !Hand.hasTab(app), "nothing is kept of it")
        }

        @Test func oneOfTheStackOpensAsItIs() throws {
            var bottle = HandTrackers.supplement(
                "Night mix", [Dose(time: .bedtime, count: 2, days: .everyOtherDay(from: HandTrackers.today.adding(days: -3)))], serving: 2.5,
                unit: "wafer", (1...13).map { ("Vitamin C", Double($0) + 0.25, "mg") }, paused: true)
            bottle.facts.ingredients[1] = SupplementIngredient(name: "Zinc", amount: nil, unit: "mg NE")
            (bottle.facts.brand, bottle.facts.source) = ("Own", .dsld)
            let app = try Self.app([bottle])
            var editor = try Hand.open(app, bottle)
            #expect(editor.draft.id == bottle.id.uuidString && !editor.draft.isNew && editor.draft.paused && editor.source == "dsld")
            #expect(editor.draft.serving == "2.5" && editor.draft.brand == "Own" && editor.canSave)
            #expect(editor.units == SupplementDraft.units + ["wafer"], "its own is there to go back to")
            #expect(editor.draft.lines[0] == MacroLineDraft(id: 0, name: "Vitamin C", amount: "1.25", unit: "mg"))
            #expect(editor.draft.lines[1] == MacroLineDraft(id: 1, name: "Zinc", amount: "", unit: "mg NE"))
            #expect(editor.shownLines == 10 && editor.draft.lines.count == 13 && editor.draft.nextLine == 13)
            #expect(editor.draft.doses.map(\.days) == [MacroDoseDays(kind: "everyOtherDay", weekdays: [], from: HandTrackers.day(3))])
            #expect(editor.doses.map(\.days) == ["Every other day"])
            editor.draft.showsAll = true
            #expect(try Hand.read(app, editor.draft).shownLines == 13)
        }

        // MARK: What's said of what's typed

        @Test func whatALineCountsAs() throws {
            let app = try Self.app()
            let draft = try Hand.draft(
                app, "Mix",
                [
                    ("Vitamin C", "90", "mg"), ("Vitamin D3", "1000", "IU"), ("EPA", "650", "mg"), ("Protein", "20", "g"), ("Calories", "10", "kcal"),
                    ("Ashwagandha", "600", "mg"), ("", "5", "mg"), ("Zinc", "", "mg"), ("Iron", "5x", "mg"), ("Caffeine", "2000", "mg"),
                ])
            let notes = try Hand.read(app, draft).lineNotes
            #expect(
                notes == [
                    MacroLineNote(id: 0, kind: "counts", nutrient: "vitamin C"),
                    MacroLineNote(
                        id: 1, kind: "converts", amount: MacroNutrientAmount(amount: MacroQuantity(value: 25, unit: "µg"), name: "vitamin D")),
                    MacroLineNote(id: 2, kind: "omega3"), MacroLineNote(id: 3, kind: "macros"), MacroLineNote(id: 5, kind: "untracked"),
                    MacroLineNote(id: 8, kind: "unread"), MacroLineNote(id: 9, kind: "untracked"),
                ], "the calories' line says it itself, and no serving has two grams of caffeine")
        }

        @Test func theFooterSaysWhatCounts() throws {
            let app = try Self.app()
            let draft = try Hand.draft(
                app, "Mix", [("Calories", "9.6", "kcal"), ("Zinc", "11", "mg"), ("Vitamin D3", "1000", "IU"), ("Rhodiola", "3", "mg")])
            let read = try Hand.read(app, draft)
            #expect(read.kcal == 10 && read.counted.count == 2)
            #expect(
                Set(read.counted.map { "\($0.amount.value) \($0.amount.unit) \($0.name)" }) == ["25.0 µg vitamin D", "11.0 mg zinc"])
            let nothing = try Hand.read(app, try Hand.draft(app, "Calm", [("Rhodiola", "300", "mg"), ("Calories", "0.4", "kcal")]))
            #expect(nothing.kcal == nil && nothing.counted.isEmpty && nothing.canSave)
        }

        /// A thousand units of vitamin D are 25 µg, however the phone writes a thousand. Read as one they'd be a fortieth of one.
        @Test func aThousandIsAThousand() throws {
            let app = try Self.app()
            func counts(_ amount: String, _ mark: String) throws -> MacroNutrientAmount? {
                try Hand.read(app, try Hand.draft(app, "D3", [("Vitamin D3", amount, "IU")], mark: mark)).lineNotes.first?.amount
            }
            let thousand = MacroNutrientAmount(amount: MacroQuantity(value: 25, unit: "µg"), name: "vitamin D")
            for (written, mark) in [
                ("1000", "."), ("1,000", "."), ("1.000", ","), ("1 000", ","), ("1\u{00A0}000", ","), ("1000", ","), ("١٠٠٠", "٫"), ("١٬٠٠٠", "٫"),
            ] {
                #expect(try counts(written, mark) == thousand, "\(written) with \(mark)")
            }
            #expect(try counts("1,5", ",")?.amount == MacroQuantity(value: 0.04, unit: "µg") && counts("1.5", ",")?.amount.value == 0.04)
            // And it's saved as what it's read as.
            var draft = try Hand.draft(app, "D3", [("Vitamin D3", "1.000", "IU")], mark: ",")
            draft.serving = "0,5"
            try Hand.save(app, draft)
            let facts = try #require(try Hand.stored(app).first).facts
            #expect(facts.ingredients.map(\.amount) == [1000] && facts.ingredients.map(\.value) == [25] && facts.servingCount == 0.5)
        }

        @Test func aLineThatCantBeReadHoldsSave() throws {
            let app = try Self.app()
            var draft = try Hand.draft(app, "Mix", [("Zinc", "11 mg", "mg"), ("Iron", "8", "mg")])
            #expect(try !Hand.read(app, draft).canSave)
            #expect(throws: MacroCoreError.self) { try Hand.save(app, draft) }
            draft.lines[0].amount = "11"
            #expect(try Hand.read(app, draft).canSave)
            // What the label's numbers are for is as much a part of them. One left empty isn't one of something.
            for serving in ["", " ", "two", "-1", "."] {
                draft.serving = serving
                let read = try Hand.read(app, draft)
                #expect(!read.canSave && !read.servingReads, "\(serving)")
                #expect(throws: MacroCoreError.self) { try Hand.save(app, draft) }
            }
            #expect(try Hand.stored(app).isEmpty && !Hand.hasTab(app), "nor are they turned on for it")
        }

        @Test func aNameAndATimeAreNeeded() throws {
            let app = try Self.app()
            var draft = try Hand.draft(app, "  ")
            #expect(try !Hand.read(app, draft).canSave)
            draft.name = "Zinc"
            #expect(try Hand.read(app, draft).canSave)
            draft.doses = []
            #expect(try !Hand.read(app, draft).canSave && Hand.read(app, draft).doses.isEmpty)
            #expect(throws: MacroCoreError.self) { try Hand.save(app, draft) }
        }

        // MARK: Its buttons

        /// What's in the fields is the page's: an answer has it letter for letter, whatever else it changes.
        @Test func whatsTypedComesBackAsItWas() throws {
            let app = try Self.app()
            var draft = try Hand.draft(app, " Fish  oil ", [("epa ", "1,000", "mg"), ("", "", "g"), ("DHA", "x", "mg")])
            (draft.brand, draft.serving, draft.unit) = (" Own", "2.", "softgel")
            #expect(try Hand.read(app, draft).draft == draft)
            var added = draft
            added.lines.append(MacroLineDraft(id: 3, name: "", amount: "", unit: "mg"))
            (added.nextLine, added.showsAll) = (4, true)
            #expect(try Hand.read(app, draft, "addLine").draft == added)
        }

        @Test func aDeletedLinesIdIsntGivenAgain() throws {
            let app = try Self.app()
            var draft = try Hand.read(app, try Hand.draft(app, "Mix", [("Zinc", "1", "mg")]), "addLine").draft
            draft.lines.removeLast()
            draft = try Hand.read(app, draft, "addLine").draft
            #expect(draft.lines.map(\.id) == [0, 2] && draft.nextLine == 3)
            // Sent back with a number that's behind its own lines, it goes on after them.
            draft.nextLine = 1
            draft = try Hand.read(app, draft, "addLine").draft
            #expect(draft.lines.map(\.id) == [0, 2, 3] && draft.nextLine == 4)
        }

        @Test func aNewTimeIsTheFirstThatsFree() throws {
            let app = try Self.app()
            var draft = try Hand.draft(app)
            draft.doses[0].count = 2
            draft.doses[0].days = MacroDoseDays(kind: "weekdays", weekdays: [1, 4])
            draft = try Hand.read(app, draft, "addTime").draft
            #expect(draft.doses.map(\.time) == ["morning", "midday"] && draft.doses[1].count == 2 && draft.doses[1].days.weekdays == [1, 4])
            #expect(Set(draft.doses.map(\.id)).count == 2 && draft.doses.allSatisfy { UUID(uuidString: $0.id) != nil })
            // With every time used it's another in the evening, and with none left the label's own serving each morning.
            for _ in 0..<4 { draft = try Hand.read(app, draft, "addTime").draft }
            #expect(draft.doses.map(\.time).suffix(3) == ["evening", "bedtime", "evening"])
            (draft.doses, draft.serving) = ([], "3")
            draft = try Hand.read(app, draft, "addTime").draft
            #expect(draft.doses.map(\.time) == ["morning"] && draft.doses[0].count == 3 && draft.doses[0].days.kind == "everyDay")
        }

        @Test func noDoseOverFifty() throws {
            let app = try Self.app()
            func step(_ count: Double, _ kind: String, _ unit: String = "capsule") throws -> Double {
                var draft = try Hand.draft(app)
                (draft.unit, draft.doses[0].count) = (unit, count)
                return try Hand.read(app, draft, kind, draft.doses[0].id).draft.doses[0].count
            }
            #expect(try step(1, "more") == 2 && step(2, "less") == 1 && step(1, "less") == 1)
            #expect(try step(49, "more") == 50 && step(50, "more") == 50)
            #expect(try step(1, "more", "scoop") == 1.5 && step(1, "less", "scoop") == 0.5 && step(0.5, "less", "scoop") == 0.5)
            #expect(try step(80, "less") == 50, "from a backup")
            var draft = try Hand.draft(app)
            draft.doses[0].count = 50
            let row = try #require(try Hand.read(app, draft).doses.first)
            #expect(!row.canMore && row.canLess && row.serving == MacroServing(count: 50, unit: "capsules"))
        }

        @Test func everyOtherDayIsFromTheCallsToday() throws {
            let app = try Self.app()
            var draft = try Hand.draft(app)
            draft.doses[0].days = MacroDoseDays(kind: "everyOtherDay", weekdays: [])
            // Nine in the evening in New York is the day after in Oslo.
            let evening = HandLog.at(21)
            #expect(try Hand.read(app, draft, at: evening).draft.doses[0].days.from == HandLog.today)
            let kept = try Hand.read(app, draft, at: evening, zone: "Europe/Oslo").draft
            #expect(kept.doses[0].days.from == HandTrackers.day(-1))
            #expect(try Hand.read(app, kept, at: HandLog.at(9, daysAgo: -5)).draft.doses[0].days.from == HandTrackers.day(-1), "chosen once")
            try Hand.save(app, kept)
            #expect(try Hand.stored(app).first?.doses.map(\.days) == [.everyOtherDay(from: HandTrackers.today.adding(days: 1))])
        }

        @Test func allSevenDaysIsEveryDay() throws {
            let app = try Self.app()
            var draft = try Hand.draft(app)
            draft.doses[0].days = MacroDoseDays(kind: "weekdays", weekdays: [7, 6, 5, 4, 3, 2, 1])
            #expect(try Hand.read(app, draft).draft.doses[0].days == MacroDoseDays(kind: "everyDay", weekdays: []))
            draft.doses[0].days.weekdays = [4, 1, 4]
            let read = try Hand.read(app, draft)
            #expect(read.draft.doses[0].days.weekdays == [1, 4] && read.doses[0].days == "Mon, Thu")
        }

        @Test func trainingDaysHaveToBeExplained() throws {
            let app = try Self.app()
            var draft = try Hand.draft(app)
            for (kind, explained) in [("trainingDays", true), ("restDays", true), ("everyDay", false)] {
                draft.doses[0].days = MacroDoseDays(kind: kind, weekdays: [])
                #expect(try Hand.read(app, draft).usesTrainingDays == explained, "\(kind)")
            }
        }

        // MARK: Saving

        @Test func aNewSupplementTurnsThemOn() throws {
            for tracks in [nil, false, true] {
                let app = try Self.app(tracks: tracks)
                var draft = try Hand.draft(app, " Fish oil ", [("EPA", "650", "mg"), ("Rhodiola", "3", "mg")])
                (draft.brand, draft.serving, draft.unit) = (" ", "2", "softgel")
                let receipt = try Hand.save(app, draft)
                #expect(receipt.kind == "saved" && receipt.undo == nil && receipt.status.supplements && receipt.status.revision == app.revision)
                #expect(try HandSettings.stored(app).tracksSupplements == true && Hand.hasTab(app))
                let kept = try #require(try Hand.stored(app).first)
                #expect(kept.id.uuidString == draft.id && kept.name == "Fish oil" && kept.facts.brand == nil && kept.facts.servingCount == 2)
                #expect(kept.facts.ingredients.map(\.name) == ["EPA"] && kept.updatedAt == MacroAppTests.date(HandLog.now))
                #expect(kept.facts.id == "custom:\(draft.id)" && kept.facts.source == .custom)
                #expect(try Hand.page(app).active.map(\.name) == ["Fish oil"])
            }
        }

        /// The switch first: the other way round, somebody who had them off would have a supplement that no page shows.
        @Test func stoppedAfterTheSwitchItGoesOn() throws {
            let app = try Self.app(tracks: false)
            let (draft, action) = (try Hand.draft(app), UUID().uuidString)
            app.breakWrites(of: MacroSettings.self)
            #expect(throws: MacroCoreError.self) { try Hand.save(app, draft, action: action) }
            app.mend()
            #expect(try Hand.stored(app).isEmpty && !Hand.hasTab(app))
            app.breakWrites(of: Supplement.self)
            #expect(throws: MacroCoreError.self) { try Hand.save(app, draft, action: action) }
            app.mend()
            #expect(try Hand.stored(app).isEmpty && Hand.hasTab(app), "a tab with the ways to add one, and what couldn't be saved")
            #expect(try Hand.save(app, draft, action: action).kind == "saved")
            #expect(try Hand.stored(app).count == 1 && Hand.hasTab(app))
        }

        /// The answer was lost with the app: the page has its draft back, and nothing says that it's in.
        @Test func savedAgainAfterTheProcessDiedItsOne() throws {
            try MacroAppTests.withFolder { path in
                let app = try Self.app(path: path)
                let (draft, action) = (try Hand.draft(app), UUID().uuidString)
                try Hand.save(app, draft, action: action)
                #expect(try Hand.save(app, draft, action: action).repeated == true)
                let back = try MacroApp(path: path, catalogPath: "", inMemory: false)
                let revision = back.revision
                #expect(try Hand.save(back, draft, action: action, at: HandLog.at(10)).kind == "nothing")
                #expect(try Hand.save(back, draft, at: HandLog.at(10)).kind == "nothing" && back.revision == revision)
                #expect(try Hand.stored(back).count == 1)
                // Typed on, it's still that one.
                var typed = draft
                typed.name = "Fish oil, strong"
                #expect(try Hand.save(back, typed, at: HandLog.at(10)).kind == "saved")
                #expect(try Hand.stored(back).map(\.name) == ["Fish oil, strong"])
            }
        }

        /// A new one shows all its decimals, so what's typed over it is what's meant, though to three of them it's what was kept.
        @Test func aNewOnesAmountIsTheOneOnScreen() throws {
            let app = try Self.app()
            var draft = try Hand.draft(app, "B12", [("Vitamin B12", "0.0024", "mg")])
            draft.serving = "0.3333"
            try Hand.save(app, draft)
            (draft.lines[0].amount, draft.serving) = ("0.002", "0.333")
            #expect(try Hand.save(app, draft).kind == "saved")
            let kept = try #require(try Hand.stored(app).first).facts
            #expect(kept.ingredients.map(\.amount) == [0.002] && kept.servingCount == 0.333)
        }

        /// Only one that's new says that somebody wants them.
        @Test func editingLeavesThemOff() throws {
            let app = try Self.app([Self.fishOil], tracks: false)
            var draft = try Hand.open(app, Self.fishOil).draft
            draft.name = "Fish oil, strong"
            #expect(try Hand.save(app, draft).kind == "saved")
            #expect(try Hand.stored(app).map(\.name) == ["Fish oil, strong"] && !Hand.hasTab(app))
            // Nor does a new one that's in already: they were turned off since.
            let added = try Hand.draft(app, "Zinc")
            try Hand.save(app, added)
            try HandSettings.put(app, at: HandLog.now + 1) { $0.tracksSupplements = false }
            var typed = added
            typed.name = "Zinc, mild"
            #expect(try Hand.save(app, typed, at: HandLog.at(10)).kind == "saved" && !Hand.hasTab(app))
        }

        /// The same tap sent again after they were turned off doesn't turn them on: it has its answer.
        @Test func aSaveSentAgainTurnsNothingOn() throws {
            let app = try Self.app()
            let (draft, action) = (try Hand.draft(app), UUID().uuidString)
            try Hand.save(app, draft, action: action)
            try HandSettings.put(app, at: HandLog.now + 1) { $0.tracksSupplements = false }
            try Hand.remove(app, try #require(try Hand.stored(app).first))
            #expect(try Hand.save(app, draft, action: action, at: HandLog.at(10)).repeated == true)
            #expect(try Hand.stored(app).isEmpty && !Hand.hasTab(app))
        }

        /// What the editor doesn't show stays: a bottle's barcode, the label's id and where it's from. So does a number it shows shorter than
        /// it is, until it's typed over.
        @Test func editingKeepsTheRest() throws {
            var bottle = Self.multi()
            (bottle.facts.barcode, bottle.facts.id, bottle.facts.source) = ("00000000000017", "dsld:17", .dsld)
            bottle.facts.ingredients[0] = SupplementIngredient(name: "Vitamin D3", amount: 25.00049, unit: "mcg")
            bottle.facts.servingCount = 1.0004
            let app = try Self.app([bottle])
            var draft = try Hand.open(app, bottle).draft
            #expect(draft.lines[0].amount == "25" && draft.serving == "1")
            #expect(try Hand.save(app, draft).kind == "nothing", "as it was")
            draft = try Hand.read(app, draft, mark: ",").draft
            (draft.lines[1].amount, draft.brand) = ("12,5", "")
            draft.doses.removeFirst()
            #expect(try Hand.save(app, draft).kind == "saved")
            var expected = bottle
            expected.facts.brand = nil
            expected.facts.ingredients[1] = SupplementIngredient(name: "Zinc", amount: 12.5, unit: "mg")
            expected.doses.removeFirst()
            expected.updatedAt = MacroAppTests.date(HandLog.now)
            #expect(try Hand.stored(app) == [expected])
            (draft.lines[0].amount, draft.brand) = ("25,1", " Own ")
            try Hand.save(app, draft)
            let facts = try #require(try Hand.stored(app).first).facts
            #expect(facts.ingredients[0].value == 25.1 && facts.brand == "Own")
        }

        @Test func editingOneThatsGone() throws {
            let app = try Self.app([Self.fishOil], tracks: false)
            let draft = try Hand.open(app, Self.fishOil).draft
            try Hand.remove(app, Self.fishOil)
            #expect(try Hand.editor(app, MacroSupplementEditorRequest(id: Self.fishOil.id.uuidString, mark: ".")) == nil)
            #expect(try Hand.editor(app, MacroSupplementEditorRequest(draft: draft, mark: ".")) == nil)
            #expect(try Hand.save(app, draft).kind == "tooLate")
            #expect(try Hand.stored(app).isEmpty && !Hand.hasTab(app))
        }

        /// The bottle was saved by a clock that was ahead, or this one has been set back since.
        @Test func aSaveOnAnOlderClockIsKept() throws {
            var bottle = Self.fishOil
            bottle.updatedAt = MacroAppTests.date(HandLog.now + 3 * HandLog.hour)
            let app = try Self.app([bottle])
            var draft = try Hand.open(app, bottle).draft
            draft.paused = true
            #expect(try Hand.save(app, draft).kind == "saved")
            #expect(try Hand.stored(app).map(\.paused) == [true])
            #expect(try Hand.pause(app, bottle, false).kind == "saved" && Hand.stored(app).map(\.paused) == [false])
        }

        /// None of it is saved, and none of what was typed is in the error, which ends in the log.
        @Test func whatNoPageSendsIsRefused() throws {
            let app = try Self.app()
            let draft = try Hand.draft(app, "Fish oil", [("Zinc", "11", "mg")])
            let changes: [(inout MacroSupplementDraft) -> Void] = [
                { $0.id = "fish" }, { $0.mark = "" }, { $0.mark = "ab" }, { $0.doses[0].id = "fish" }, { $0.doses[0].time = "fish" },
                { $0.doses[0].count = -1 }, { $0.doses[0].count = 2_000_000 }, { $0.doses[0].days.kind = "fish" },
                { $0.doses[0].days = MacroDoseDays(kind: "weekdays", weekdays: [0]) },
                { $0.doses[0].days = MacroDoseDays(kind: "weekdays", weekdays: []) },
                { $0.doses[0].days = MacroDoseDays(kind: "everyOtherDay", weekdays: [], from: "fish") },
                { $0.lines[0].id = -1 }, { $0.lines[0].id = .max }, { $0.nextLine = .max }, { $0.lines.append($0.lines[0]) },
                { $0.doses.append($0.doses[0]) },
            ]
            func refused(_ of: String, _ work: () throws -> Void) {
                do {
                    try work()
                    Issue.record("\(of) went through")
                } catch {
                    let words = "\(error)".lowercased()
                    #expect(!words.contains("fish") && !words.contains("zinc") && !words.contains("11"), "\(of): \(words)")
                }
            }
            for (place, change) in changes.enumerated() {
                var changed = draft
                change(&changed)
                refused("\(place) read") { _ = try Hand.read(app, changed) }
                refused("\(place) saved") { try Hand.save(app, changed) }
            }
            refused("an edit") { _ = try Hand.read(app, draft, "fish") }
            refused("another's dose") { _ = try Hand.read(app, draft, "more", UUID().uuidString) }
            refused("no dose") { _ = try Hand.read(app, draft, "less") }
            refused("an edit of nothing") {
                _ = try Hand.editor(app, MacroSupplementEditorRequest(edit: MacroSupplementEdit(kind: "addLine"), mark: "."))
            }
            for mark in ["", "ab"] {
                refused("a mark") { _ = try Hand.read(app, draft, mark: mark) }
                refused("a mark to open with") { _ = try Hand.open(app, mark: mark) }
            }
            refused("an action") { try Hand.save(app, draft, action: "again") }
            #expect(try Hand.stored(app).isEmpty && !Hand.hasTab(app))
        }

        /// From a file somebody wrote by hand: the editor can be opened on them, to put them right.
        @Test func aStoredOneNoPageWouldSaveOpens() throws {
            let one = Dose(time: .morning, days: .weekdays([]))
            let mix = HandTrackers.supplement("Mix", [one, Dose(id: one.id, time: .evening, count: 2)], unit: "tablet", [("Zinc", 11, "mg")])
            let app = try Self.app([mix])
            var draft = try Hand.open(app, mix).draft
            #expect(draft.doses[0].id == one.id.uuidString && Set(draft.doses.map(\.id)).count == 2, "the second has an id of its own now")
            #expect(draft.doses.map(\.count) == [1, 2] && draft.doses[0].days == MacroDoseDays(kind: "weekdays", weekdays: []))
            draft.name = "Zinc"
            #expect(try Hand.save(app, draft).kind == "saved", "as the iPhone does, which asks for a weekday only where they're chosen")
            #expect(try Hand.stored(app).first?.doses.map(\.count) == [1, 2])
        }

        /// The store has what only a newer version of the app can read, whatever this one's stamp, so that nothing is written: it's said.
        @Test func whatANewerVersionHasIsntSaved() throws {
            let app = try Self.app()
            let draft = try Hand.draft(app)
            let id = try #require(UUID(uuidString: draft.id))
            try app.putNewer(Supplement(id: id, facts: Self.fishOil.facts, updatedAt: MacroAppTests.date(HandLog.now)), Supplement.kind)
            #expect(try Hand.save(app, draft).kind == "notSaved" && Hand.stored(app).isEmpty)
            try app.putNewer(HandSettings.stored(app), MacroSettings.kind)
            #expect(try Hand.save(app, try Hand.draft(app)).kind == "notSaved" && Hand.stored(app).isEmpty)
            #expect(try HandTracking.change(app, "drinks", on: true).kind == "notSaved")
        }

        // MARK: A language changed under it

        /// Android ends the page with the language, and the draft comes back on a phone that writes a thousand as the draft wrote one. All of
        /// its numbers are written anew together, so that what's typed next is read as the phone writes it.
        @Test func aLanguageChangedUnderTheOpenEditor() throws {
            var bottle = HandTrackers.supplement(
                "Mix", [Dose(time: .morning)], serving: 2.5, unit: "g", [("Zinc", 33.3333, "mg"), ("Vitamin D3", 50, "IU"), ("Iron", 8, "mg")])
            bottle.facts.ingredients.append(SupplementIngredient(name: "Iodine", amount: nil, unit: "mcg"))
            let app = try Self.app([bottle])
            var draft = try Hand.open(app, bottle, mark: ",").draft
            #expect(draft.serving == "2,5" && draft.lines.map(\.amount) == ["33,333", "50", "8", ""] && draft.mark == ",")
            (draft.lines[1].amount, draft.lines[2].amount) = ("1.000", "1,")

            var english = try Hand.read(app, draft, mark: ".")
            #expect(english.draft.serving == "2.5" && english.draft.lines.map(\.amount) == ["33.333", "1000", "1", ""] && english.draft.mark == ".")
            #expect(english.canSave)
            var expected = draft
            (expected.serving, expected.lines, expected.mark) = (english.draft.serving, english.draft.lines, ".")
            #expect(english.draft == expected, "and nothing else")
            english.draft.lines[1].amount = "1,000"
            let thousand = MacroNutrientAmount(amount: MacroQuantity(value: 25, unit: "µg"), name: "vitamin D")
            #expect(try Hand.read(app, english.draft).lineNotes[1].amount == thousand)

            let back = try Hand.read(app, english.draft, "addLine", mark: ",").draft
            #expect(back.serving == "2,5" && back.lines.map(\.amount) == ["33,333", "1000", "1", "", ""] && back.mark == ",")
            try Hand.save(app, back)
            let facts = try #require(try Hand.stored(app).first).facts
            #expect(facts.ingredients.map(\.amount) == [33.3333, 1000, 1] && facts.servingCount == 2.5, "nor has the zinc lost its decimals")
        }

        @Test func whatCantBeReadStaysAsItWasTyped() throws {
            let app = try Self.app()
            var draft = try Hand.draft(app, "Mix", [("Zinc", "11 mg", "mg"), ("Iron", "1.5.5", "mg"), ("Vitamin C", " 90 ", "mg")], mark: ",")
            draft.serving = "to"
            let read = try Hand.read(app, draft, mark: ".")
            #expect(read.draft.lines.map(\.amount) == ["11 mg", "1.5.5", "90"] && read.draft.serving == "to")
            #expect(!read.canSave && !read.servingReads && read.lineNotes.filter { $0.kind == "unread" }.map(\.id) == [0, 1])
        }

        /// Whatever was typed, it's the same number written with the other mark, to its last decimal.
        @Test func aNumberIsTheSameInEveryLanguage() throws {
            let app = try Self.app()
            var random = SampleRandom(seed: 21)
            for _ in 0..<300 {
                let (whole, decimals) = (Int.random(in: 0...8, using: &random), Int.random(in: 0...6, using: &random))
                func digits(_ count: Int) -> String { (0..<count).map { _ in "\(Int.random(in: 0...9, using: &random))" }.joined() }
                var draft = try Hand.draft(app, "Mix", [("Zinc", "\(digits(whole + 1)),\(digits(decimals))", "mg")], mark: ",")
                draft.serving = "0,\(digits(decimals))1"
                let anew = try Hand.read(app, draft, mark: ".").draft
                func number(_ text: String, _ mark: Character) throws -> Double { try #require(TypedNumber.amount(text, decimalMark: mark)) }
                #expect(try number(anew.lines[0].amount, ".") == number(draft.lines[0].amount, ","), "\(draft.lines[0].amount)")
                #expect(try number(anew.serving, ".") == number(draft.serving, ","), "\(draft.serving)")
            }
        }

        // MARK: Pausing and removing

        /// Its lines, its amounts and its name stay letter for letter, whatever a save from the editor would drop or hold: somebody who takes a
        /// break from it hasn't said anything of its label.
        @Test func pausingChangesThatAlone() throws {
            var odd = HandTrackers.supplement("Mix", [Dose(time: .morning)], unit: "tablet", [("Rhodiola", 300, "mg"), ("Zinc", 11, "mg")])
            odd.facts.ingredients.append(SupplementIngredient(name: "Iron", amount: nil, unit: "mg"))
            (odd.facts.name, odd.facts.brand) = (" Mix ", " Own ")
            var bare = Self.fishOil
            (bare.facts.name, bare.doses) = ("", [])
            let app = try Self.app([odd, bare])
            for one in [odd, bare] {
                #expect(try Hand.pause(app, one).kind == "saved")
                var expected = try #require(try Hand.stored(app).first { $0.id == one.id })
                #expect(expected.paused && expected.updatedAt > one.updatedAt)
                (expected.paused, expected.updatedAt) = (false, one.updatedAt)
                #expect(expected == one)
            }
            #expect(try Hand.page(app).pausedCount == 2 && Hand.pause(app, odd).kind == "nothing")
            #expect(try Hand.pause(app, odd, false, at: HandLog.at(10)).kind == "saved")
            #expect(try Hand.page(app).active.map(\.name) == [" Mix "])
        }

        @Test func aPauseSentAgainOrTooLate() throws {
            let app = try Self.app([Self.fishOil], tracks: false)
            let action = UUID().uuidString
            #expect(try Hand.pause(app, Self.fishOil, action: action).kind == "saved" && !Hand.hasTab(app), "nor does it turn them on")
            try Hand.pause(app, Self.fishOil, false)
            #expect(try Hand.pause(app, Self.fishOil, action: action).repeated == true)
            #expect(try Hand.stored(app).map(\.paused) == [false])
            try Hand.remove(app, Self.fishOil)
            #expect(try Hand.pause(app, Self.fishOil).kind == "tooLate" && Hand.stored(app).isEmpty)
            #expect(throws: MacroCoreError.self) { try Hand.pause(app, Self.fishOil, action: "again") }
        }

        @Test func pausingTheLastOneKeepsTheTab() throws {
            let app = try Self.app([Self.fishOil])
            #expect(try Hand.pause(app, Self.fishOil).status.supplements)
            let page = try Hand.page(app)
            #expect(page.isOn && page.count == 1 && page.pausedCount == 1 && page.active.isEmpty)
            #expect(try HandTrackers.page(app).doses?.times.isEmpty == true, "and nothing is due")
        }

        @Test func removingTheLastOneTakesIt() throws {
            let app = try Self.app([Self.fishOil, HandTrackers.gummy])
            #expect(try Hand.remove(app, Self.fishOil).status.supplements)
            let last = try Hand.remove(app, HandTrackers.gummy)
            #expect(last.kind == "saved" && last.undo == nil && !last.status.supplements)
            #expect(try !Hand.hasTab(app) && Hand.stored(app).isEmpty)
            #expect(try Hand.remove(app, HandTrackers.gummy).kind == "nothing")
            // Somebody who has turned them on keeps the tab, with nothing in it.
            let on = try Self.app([Self.fishOil], tracks: true)
            #expect(try Hand.remove(on, Self.fishOil).status.supplements)
        }

        @Test func removingKeepsWhatWasTaken() throws {
            let shot = HandTrackers.supplement("Pre-workout", [Dose(time: .morning)], unit: "scoop", [("Caffeine", 150, "mg")])
            let app = try Self.app([shot, Self.fishOil])
            _ = try HandTrackers.mark(app, HandTrackers.ids(shot))
            let logs = try HandTrackers.logs(app)
            #expect(try logs.count == 1 && HandTrackers.page(app).drinks?.caffeine?.total == 150)
            try Hand.remove(app, shot)
            #expect(try HandTrackers.logs(app) == logs && HandTrackers.page(app).drinks?.caffeine?.total == 150)
        }
    }
}
