import BridgeSupport
import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore
import Testing

@testable import MacroCore

/// Looking a bottle up in the label database, and the editor on what was found.
private enum Hand {
    static func search(_ app: MacroApp, _ text: String) throws -> MacroSupplementMatches {
        try HandLog.decode(
            app.supplementMatchesJSON(
                requestJSON: BridgeJSON.string(MacroSupplementSearch(text: text)), nowMillis: HandLog.now, zoneID: HandLog.newYork))
    }

    static func start(
        _ app: MacroApp, label: String? = nil, barcode: String? = nil, name: String? = nil, mark: String = "."
    ) throws -> MacroSupplementEditor? {
        let start = MacroSupplementStart(label: label, barcode: barcode, name: name)
        return try HandStack.editor(app, MacroSupplementEditorRequest(start: start, mark: mark))
    }

    static func stack(_ app: MacroApp) throws -> [Supplement] { try app.all(Supplement.self) }

    /// A phone with only the label database, and of it only `labels`.
    static func app(_ labels: [HandCatalogs.Label] = HandCatalogs.labels, in folder: URL, then change: String = "") throws -> MacroApp {
        let app = try HandLog.app(catalog: HandLog.usda)
        _ = try HandCatalogs.open(app, labels: HandCatalogs.write(labels, in: folder, then: change))
        return app
    }
}

extension MacroCoreSuites {
    /// A bottle found by its name, its barcode or its label. What a search finds and in what order is FoodDatabase's and FoodLogging's.
    @Suite("Macro's supplement labels")
    struct MacroSupplementLabelTests {
        private func folder(_ test: (URL) throws -> Void) throws {
            let folder = try HandCatalogs.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            try test(folder)
        }

        /// With the serving and what's most worth saying of it, as the iPhone's row has it.
        @Test func aSearchFindsTheirsAndThenTheLabels() throws {
            try folder { folder in
                let app = try Hand.app(in: folder)
                var own = try HandStack.draft(app, "Energy bites", [("Caffeine", "100", "mg"), ("Zinc", "11", "mg"), ("Vitamin C", "45", "mg")])
                own.brand = "Mine"
                try HandStack.save(app, own)
                let found = try Hand.search(app, "energy")
                #expect(found.isHere && found.matches.map(\.name) == ["Energy bites", "Energy shot"])
                #expect(found.matches.map(\.stack) == [own.id, nil] && found.matches.map(\.label) == [nil, "dsld:1"])
                #expect(found.matches.map(\.brand) == ["Mine", "Made Up Labs"])
                #expect(found.matches.map(\.serving) == [MacroServing(1, of: "capsule"), MacroServing(2, of: "capsule")])
                #expect(found.matches[0].highlights.map(\.name) == ["caffeine", "zinc"])
                #expect(found.matches[1].highlights == [MacroNutrientAmount(amount: MacroQuantity(value: 200, unit: "mg"), name: "magnesium")])
                #expect(try Hand.search(app, "made up labs").matches.count == 4, "by the brand")
                #expect(try Hand.search(app, "Energy bites ") == Hand.search(app, "energy bites"), "a finished word has a space after it")
                #expect(try Hand.search(app, "bites").matches.count == 1 && Hand.search(app, "nothing like it").matches.isEmpty)
                #expect(try Hand.search(app, "e").matches.map(\.stack) == [own.id])
            }
        }

        /// One letter is too little to look for, which says nothing of what's there.
        @Test func thatNothingMatchesIsSaidOfASearch() throws {
            try folder { folder in
                let app = try Hand.app(in: folder)
                for text in ["", " ", "D", "K", "B.", "D ", "7"] {
                    #expect(try Hand.search(app, text) == MacroSupplementMatches(isHere: true, noMatches: false, matches: []), "\(text)")
                }
                for text in ["K2", "nothing like it", "D 3"] {
                    #expect(try Hand.search(app, text) == MacroSupplementMatches(isHere: true, noMatches: true, matches: []), "\(text)")
                }
                #expect(try !Hand.search(app, "energy").noMatches)
                try HandStack.save(app, try HandStack.draft(app, "Unlisted"))
                #expect(try !Hand.search(app, "unlisted").noMatches, "theirs is a match")
                _ = try HandCatalogs.open(app)
                #expect(try !Hand.search(app, "nothing like it").noMatches, "nobody looked")
            }
        }

        /// As in the logger: no bottle's name is that long, and a word that's in many labels, over and over, would hold the store's one
        /// thread for seconds.
        @Test func aPagePastedInIsNotLookedFor() throws {
            try folder { folder in
                let app = try Hand.app(in: folder)
                func page(_ length: Int) -> String { String(String(repeating: "energy ", count: length).prefix(length)) }
                #expect(try Hand.search(app, page(TypedText.most)).matches.map(\.name) == ["Energy shot"])
                #expect(try Hand.search(app, page(TypedText.most + 1)) == MacroSupplementMatches(isHere: true, noMatches: true, matches: []))
                #expect(try Hand.search(app, "energy" + String(repeating: " ", count: TypedText.most)).matches.count == 1, "only spaces after it")
                _ = try HandCatalogs.open(app)
                #expect(try !Hand.search(app, page(TypedText.most + 1)).noMatches)
            }
        }

        @Test func aLabelOpensTheEditorFilledIn() throws {
            try folder { folder in
                let app = try Hand.app(in: folder)
                let editor = try #require(try Hand.start(app, label: "dsld:1", mark: ","))
                let draft = editor.draft
                #expect(draft.isNew && draft.name == "Energy shot" && draft.brand == "Made Up Labs" && editor.canSave)
                #expect(draft.serving == "2" && draft.unit == "capsule" && draft.mark == ",")
                #expect(draft.lines.map(\.name) == ["Calories", "Magnesium"] && draft.lines.map(\.amount) == ["49", "200"])
                #expect(draft.doses.map(\.time) == ["morning"] && draft.doses.map(\.count) == [2] && !draft.paused)
                #expect(draft.origin == MacroLabelOrigin(id: "dsld:1", source: "dsld", barcode: "0" + HandCatalogs.shot))
                #expect(editor.source == "dsld" && editor.kcal == 49)
                #expect(try Hand.stack(app).isEmpty, "to look at first")
                #expect(try Hand.start(app, label: "dsld:99") == nil && Hand.start(app, label: "usda:1") == nil)
            }
        }

        /// A code that nothing knew goes with what's typed in, and what was searched for is its name.
        @Test func theBarcodeStaysWithTheBottle() throws {
            try folder { folder in
                let app = try Hand.app(in: folder)
                var draft = try #require(try Hand.start(app, barcode: HandCatalogs.unknown)).draft
                #expect(draft.name.isEmpty && draft.lines.isEmpty && draft.isNew)
                #expect(draft.origin == MacroLabelOrigin(id: "custom:" + draft.id, source: "custom", barcode: "0" + HandCatalogs.unknown))
                draft.name = "Bottle"
                #expect(try HandStack.read(app, draft).source == "custom")
                try HandStack.save(app, draft)
                #expect(try HandCatalogs.ask(app, HandCatalogs.unknown, "supplement").supplement?.stack == draft.id)
                // One of the database's is found by its own.
                let listed = try #require(try Hand.start(app, label: "dsld:4")).draft
                try HandStack.save(app, listed)
                #expect(try HandCatalogs.ask(app, HandCatalogs.shake, "supplement").supplement?.stack == listed.id)

                let named = try #require(try Hand.start(app, name: "Sleep well"))
                #expect(named.draft.name == "Sleep well" && named.draft.origin == nil && named.canSave)
                let blank = try #require(try Hand.start(app))
                #expect(blank.draft.name.isEmpty && blank.draft.origin == nil && blank.draft.unit == "capsule" && !blank.canSave)
            }
        }

        /// Added before, and by whatever name they gave it: theirs is what opens, not a second one.
        @Test func oneOfTheirsOpensItself() throws {
            try folder { folder in
                let app = try Hand.app(in: folder)
                var draft = try #require(try Hand.start(app, label: "dsld:4")).draft
                draft.name = "After the gym"
                draft.brand = ""
                draft.lines[0].amount = "150"
                draft.lines[1].amount = "7"
                try HandStack.save(app, draft)
                let again = try #require(try Hand.start(app, label: "dsld:4"))
                #expect(
                    again.draft.id == draft.id && !again.draft.isNew && again.draft.name == "After the gym" && again.draft.lines[0].amount == "150")
                #expect(again.source == "dsld" && again.draft.origin == nil)
                for text in ["whey", "gym"] {
                    let found = try Hand.search(app, text).matches
                    #expect(found.count == 1 && found.first?.stack == draft.id && found.first?.label == nil, "\(text)")
                    #expect(found.first?.name == "After the gym" && found.first?.brand == nil, "as it's called here")
                    #expect(found.first?.highlights.map(\.amount) == [MacroQuantity(value: 7, unit: "mg")], "and with what's in it here")
                }
                let all = try Hand.search(app, "made up labs").matches
                #expect(all.map(\.stack) == [draft.id, nil, nil, nil], "before the database's")
                #expect(all.compactMap(\.label).sorted() == ["dsld:1", "dsld:2", "dsld:3"])
            }
        }

        /// Two phones can each have added a label before they synced. Two rows with one id would be one too many for a list.
        @Test func twoOfOneLabelAreTwoRows() throws {
            try folder { folder in
                let app = try Hand.app(in: folder)
                let first = try #require(try Hand.start(app, label: "dsld:4")).draft
                var second = try #require(try Hand.start(app, label: "dsld:4")).draft
                let third = try #require(try Hand.start(app, label: "dsld:4")).draft
                second.name = "Whey shake, big"
                for draft in [first, second, third] { try HandStack.save(app, draft) }
                let found = try Hand.search(app, "whey").matches
                #expect(Set(found.map(\.stack)) == [first.id, second.id, third.id] && found.count == 3)
                #expect(try Hand.search(app, "big").matches.map(\.stack) == [second.id], "the one with the name")
            }
        }

        /// By neither's own name, but by the label's.
        @Test func bothOfOneLabelAreFoundByIt() throws {
            try folder { folder in
                let app = try Hand.app(in: folder)
                var morning = try #require(try Hand.start(app, label: "dsld:4")).draft
                var evening = try #require(try Hand.start(app, label: "dsld:4")).draft
                (morning.name, evening.name) = ("Morning", "Evening")
                for draft in [morning, evening] { try HandStack.save(app, draft) }
                let found = try Hand.search(app, "whey").matches
                #expect(Set(found.map(\.stack)) == [morning.id, evening.id] && Set(found.map(\.name)) == ["Morning", "Evening"])
                #expect(try found.count == 2 && Hand.search(app, "morning").matches.map(\.stack) == [morning.id])
            }
        }

        @Test func aNewOneTurnsSupplementsOn() throws {
            try folder { folder in
                let app = try Hand.app(in: folder)
                try HandSettings.put(app, at: HandLog.now) { $0.tracksSupplements = false }
                let draft = try #require(try Hand.start(app, label: "dsld:1")).draft
                #expect(try HandSettings.stored(app).tracksSupplements == false, "not for looking")
                #expect(try HandStack.save(app, draft).kind == "saved")
                #expect(try HandSettings.stored(app).tracksSupplements == true && HandStack.page(app).isOn)
            }
        }

        @Test func savedAgainItsOneBottle() throws {
            try folder { folder in
                let app = try Hand.app(in: folder)
                var draft = try #require(try Hand.start(app, label: "dsld:1")).draft
                let action = UUID().uuidString
                #expect(try HandStack.save(app, draft, action: action).kind == "saved")
                #expect(try HandStack.save(app, draft, action: action).repeated)
                #expect(try HandStack.save(app, draft).kind == "nothing")
                draft.doses[0].count = 1
                #expect(try HandStack.save(app, draft).kind == "saved")
                let kept = try #require(try Hand.stack(app).first)
                #expect(try Hand.stack(app).count == 1 && kept.doses.map(\.count) == [1] && kept.facts.id == "dsld:1" && kept.facts.source == .dsld)
            }
        }

        /// Not here yet, or not to be read just now: their own are found, and nobody is told that no label matches.
        @Test func withoutTheLabelsItSaysSo() throws {
            try folder { folder in
                let app = try HandLog.app(catalog: HandLog.usda)
                try HandStack.save(app, try HandStack.draft(app, "Energy bites"))
                let without = try Hand.search(app, "energy")
                #expect(!without.isHere && !without.noMatches && without.matches.map(\.name) == ["Energy bites"])
                // Tapped as the list went. That it's gone is for nobody to say who couldn't look.
                #expect(throws: MacroCoreError.storage("A supplement's label couldn't be read")) { try Hand.start(app, label: "dsld:1") }
                _ = try HandCatalogs.open(app, labels: HandCatalogs.write(HandCatalogs.labels, in: folder))
                #expect(try Hand.search(app, "energy").matches.count == 2 && Hand.search(app, "energy").isHere)

                let broken = try HandCatalogs.write(
                    HandCatalogs.labels, in: folder, as: "broken.db", then: "ALTER TABLE supplements RENAME COLUMN serving TO gone;")
                _ = try HandCatalogs.open(app, labels: broken)
                #expect(try Hand.search(app, "energy") == without)
                #expect(throws: MacroCoreError.storage("A supplement's label couldn't be read")) { try Hand.start(app, label: "dsld:1") }
            }
        }

        @Test func thirtyAtMost() throws {
            try folder { folder in
                let app = try Hand.app((1...35).map { HandCatalogs.Label(id: $0, name: "Zinc \($0)") }, in: folder)
                #expect(try Hand.search(app, "zinc").matches.count == 30)
                try HandStack.save(app, try HandStack.draft(app, "My zinc"))
                let found = try Hand.search(app, "zinc").matches
                #expect(found.count == 31 && found.first?.name == "My zinc", "30 of the database's")
            }
        }

        /// The draft has all of it, so it goes on without the list it was opened from.
        @Test func theLabelsGoneWhileTheEditorIsOpen() throws {
            try folder { folder in
                let app = try Hand.app(in: folder)
                let editor = try #require(try Hand.start(app, label: "dsld:1"))
                _ = try HandCatalogs.open(app)
                #expect(try app.supplementCatalog == nil && HandStack.read(app, editor.draft) == editor)
                #expect(try HandStack.save(app, editor.draft).kind == "saved")
                let kept = try #require(try Hand.stack(app).first)
                #expect(kept.facts.barcode == "0" + HandCatalogs.shot && kept.facts.ingredients.map(\.amount) == [49, 200])
            }
        }

        @Test func whatIsntAStartIsRefused() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let draft = try HandStack.open(app).draft
            let start = MacroSupplementStart(name: "Zinc")
            #expect(throws: MacroCoreError.self) { try Hand.start(app, label: "dsld:1", name: "Zinc") }
            #expect(throws: MacroCoreError.self) { try Hand.start(app, label: "dsld:1", barcode: HandCatalogs.shot) }
            #expect(throws: MacroCoreError.self) {
                try HandStack.editor(app, MacroSupplementEditorRequest(id: UUID().uuidString, start: start, mark: "."))
            }
            #expect(throws: MacroCoreError.self) { try HandStack.editor(app, MacroSupplementEditorRequest(start: start, draft: draft, mark: ".")) }
        }

        /// Settings says what it is and whose, as its notice asks.
        @Test func theLabelsNameTheirSource() throws {
            try folder { folder in
                let notice = "INSERT INTO catalog_meta VALUES ('attribution', 'Labels from https://dsld.example.org, in the public domain.');"
                let app = try Hand.app(in: folder, then: notice)
                app.beforeRead = { .storage("read for the food list") }
                let data: MacroFoodData = try HandLog.decode(app.foodDataJSON())
                let labels = try #require(data.labels)
                #expect(labels.name == "NIH Dietary Supplement Label Database" && labels.labels == 4 && labels.license == "Public domain")
                #expect(labels.attribution.hasPrefix("Labels from") && labels.links.map(\.url) == ["https://dsld.example.org"])
                #expect(data.sources.map(\.name) == ["USDA FoodData Central"] && !data.packagedFoods)
                _ = try HandCatalogs.open(app)
                #expect(try HandLog.decode(app.foodDataJSON(), as: MacroFoodData.self).labels == nil)
            }
        }
    }
}
