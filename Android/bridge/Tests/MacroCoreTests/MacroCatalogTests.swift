import BridgeSupport
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

@testable import FoodDatabase
@testable import MacroCore
@testable import SQLiteStore

#if canImport(OSLog)
import OSLog
#endif

/// Small catalogs of made-up products, with the tables `Scripts/build-catalogs.py` writes. Their barcodes begin with a 2, which shops keep
/// for what they weigh and pack themselves, so none is a product's.
enum HandCatalogs {
    struct Packaged {
        var code: String?
        var name: String
        var kcal = 400.0
        /// "us world", or empty when it isn't known where it's sold.
        var markets = ""
    }

    struct Label {
        var id: Int
        var code: String?
        var name: String
        var kcal: Double?
    }

    static let oatBar = "2000000001111"
    static let puffsHere = "2000000002224"
    static let puffsThere = "2000000003337"
    static let shot = "2000000004440"
    static let lemonade = "2000000005553"
    static let magnesiumDrink = "2000000006666"
    static let shake = "2000000007779"
    /// In neither.
    static let unknown = "2000000008882"

    static let foods = [
        Packaged(code: oatBar, name: "Quillon bar", kcal: 420), Packaged(code: puffsHere, name: "Zorrel puffs", markets: "us"),
        Packaged(code: puffsThere, name: "Zorrel puffs", markets: "no se"), Packaged(code: shot, name: "Energy shot", kcal: 80),
        Packaged(code: lemonade, name: "Lemon powder", kcal: 380), Packaged(code: magnesiumDrink, name: "Magnesium drink", kcal: 5),
    ]
    static let labels = [
        Label(id: 1, code: shot, name: "Energy shot", kcal: 49), Label(id: 2, code: lemonade, name: "Lemon powder", kcal: 50),
        Label(id: 3, code: magnesiumDrink, name: "Magnesium drink"), Label(id: 4, code: shake, name: "Whey shake", kcal: 160),
    ]

    /// The id of the food with a code.
    static func id(_ code: String) -> String { "off:0\(code)" }

    /// A folder of its own for a test's files.
    static func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("catalogs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Writes an `off.db`, runs `change` on it and gives its path.
    static func write(_ foods: [Packaged] = foods, in folder: URL, as name: String = "off.db", then change: String = "") throws -> String {
        try write(folder.appendingPathComponent(name)) { db in
            try db.exec(
                """
                CREATE TABLE foods (id TEXT, name TEXT NOT NULL, brand TEXT NOT NULL, barcode INTEGER, popularity REAL NOT NULL,
                                    markets TEXT NOT NULL, data TEXT NOT NULL, nova INTEGER, traits INTEGER NOT NULL DEFAULT 0);
                CREATE TABLE catalog_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
                INSERT INTO catalog_meta VALUES ('version', 'off-test'), ('nutrients', '["calories","protein","carbs","fat"]');
                """)
            for food in foods {
                try db.run(
                    "INSERT INTO foods (name, brand, barcode, popularity, markets, data) VALUES (?1, 'Made Up Foods', nullif(?2, ''), 1, ?3, ?4)",
                    [
                        .text(food.name), .text(food.code ?? ""), .text(food.markets),
                        .text(#"["g",[\#(food.kcal),10,60,12],[["1 pack",40]]]"#),
                    ])
            }
            try db.exec(
                """
                CREATE INDEX foods_barcode ON foods(barcode);
                CREATE VIRTUAL TABLE food_search USING fts5(name, brand, content='foods', content_rowid='rowid',
                                                            tokenize='unicode61 remove_diacritics 2', prefix='2 3', columnsize=0);
                INSERT INTO food_search(food_search) VALUES ('rebuild');
                CREATE TABLE terms (term TEXT PRIMARY KEY, foods INTEGER NOT NULL) WITHOUT ROWID;
                """ + change)
        }
    }

    /// The same for a `supplements.db`.
    static func write(_ labels: [Label], in folder: URL, as name: String = "supplements.db", then change: String = "") throws -> String {
        try write(folder.appendingPathComponent(name)) { db in
            try db.exec(
                """
                CREATE TABLE supplements (id INTEGER PRIMARY KEY, name TEXT NOT NULL, brand TEXT NOT NULL, barcode INTEGER,
                                          serving TEXT NOT NULL, market INTEGER NOT NULL, data TEXT NOT NULL);
                CREATE TABLE catalog_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
                INSERT INTO catalog_meta VALUES ('version', 'dsld-test');
                """)
            for label in labels {
                let lines = [label.kcal.map { #"["Calories",\#($0),"kcal"]"# }, #"["Magnesium",200,"mg"]"#].compactMap { $0 }
                try db.run(
                    "INSERT INTO supplements VALUES (?1, ?2, 'Made Up Labs', nullif(?3, ''), '2 Capsule(s)', 1, ?4)",
                    [
                        .integer(Int64(label.id)), .text(label.name), .text(label.code ?? ""),
                        .text("[\(lines.joined(separator: ","))]"),
                    ])
            }
            try db.exec(
                """
                CREATE INDEX supplements_barcode ON supplements(barcode);
                CREATE VIRTUAL TABLE supplement_search USING fts5(name, brand, content='supplements', content_rowid='id',
                                                                  tokenize='unicode61 remove_diacritics 2', prefix='2 3', columnsize=0);
                INSERT INTO supplement_search(supplement_search) VALUES ('rebuild');
                """ + change)
        }
    }

    private static func write(_ file: URL, _ fill: (SQLiteStore.SQLiteConnection) throws -> Void) throws -> String {
        let db = try SQLiteStore.SQLiteConnection(path: file.path)
        defer { db.close() }
        try fill(db)
        return file.path
    }

    static func open(_ app: MacroApp, foods: String? = nil, labels: String? = nil, region: String = "us") throws -> MacroCatalogsOpened {
        let request = BridgeJSON.string(MacroCatalogsOpen(foods: foods, supplements: labels, region: region))
        return try HandLog.decode(app.openCatalogsJSON(requestJSON: request))
    }

    /// A phone that has both, in `folder`.
    static func app(_ entries: [FoodEntry] = [], in folder: URL, region: String = "us") throws -> MacroApp {
        let app = try HandLog.app(entries, catalog: HandLog.usda)
        let opened = try open(app, foods: write(in: folder), labels: write(labels, in: folder), region: region)
        try #require(opened == MacroCatalogsOpened(foods: true, supplements: true, changed: true))
        return app
    }

    static func ask(_ app: MacroApp, _ typed: String, _ kind: String = "food", at millis: Int64 = HandLog.now) throws -> MacroBarcodeAnswer {
        let request = BridgeJSON.string(MacroBarcodeAsk(typed: typed, kind: kind))
        return try HandLog.decode(app.barcodeJSON(requestJSON: request, nowMillis: millis, zoneID: HandLog.newYork))
    }

    static func names(_ screen: MacroLoggerScreen) -> [String] { screen.groups.flatMap(\.rows).map(\.fullName) }
}

extension MacroCatalogsOpened {
    /// With no other list waiting, as nearly every answer is.
    init(foods: Bool, supplements: Bool, changed: Bool) {
        self.init(foods: foods, foodsNextTime: false, supplements: supplements, changed: changed)
    }
}

extension MacroApp {
    /// On a phone in the US, as nearly every test's is.
    convenience init(path: String, catalogPath: String, inMemory: Bool) throws(MacroCoreError) {
        try self.init(path: path, catalogPath: catalogPath, region: "us", inMemory: inMemory)
    }
}

extension MacroCoreSuites {
    /// The big catalogs as they come and go. What's found in one and in what order is FoodDatabase's, and tested there.
    @Suite("Macro's big catalogs")
    struct MacroCatalogTests {
        typealias Hand = HandCatalogs

        @Test func aCatalogArrivesWhileTheAppIsOpen() throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try HandLog.app(catalog: HandLog.usda)
            // Starred on another phone, and it came with a backup.
            try HandLog.star(app, Hand.id(Hand.oatBar))
            let before = try HandLog.logger(app)
            #expect(!before.packagedFoods && Hand.names(before).isEmpty)
            #expect(
                try Hand.names(HandLog.logger(app, "quillon")).isEmpty && HandLog.compose(app, "quillon").matches.allSatisfy { $0.kind != "food" })
            #expect(try Hand.ask(app, Hand.oatBar).meaning == "notHereYet")

            let searches = Searches(of: app)
            let opened = try Hand.open(app, foods: Hand.write(in: folder), labels: Hand.write(Hand.labels, in: folder))
            #expect(opened == MacroCatalogsOpened(foods: true, supplements: true, changed: true))
            let after = try HandLog.logger(app)
            #expect(after.packagedFoods && Hand.names(after) == ["Quillon bar"], "the favourite has its name")
            #expect(try Hand.names(HandLog.logger(app, "quillon")) == ["Quillon bar"] && searches.words == ["quillon"])
            #expect(try HandLog.compose(app, "quillon").matches.first?.fullName == "Quillon bar")
            #expect(try Hand.ask(app, Hand.oatBar).food?.id == Hand.id(Hand.oatBar))
            #expect(try Hand.ask(app, Hand.shake).supplement?.label == "dsld:4")
            #expect(try Hand.names(HandLog.logger(app, "greek yog")).contains("Yogurt, Greek, plain, lowfat"), "USDA's are there still")
        }

        /// An update of the app brings another, and ends the process. In one process a food keeps the numbers that a sheet has shown of it,
        /// which are the ones Save logs.
        @Test func anotherFoodsFileWaitsForTheNextProcess() throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Hand.app(in: folder)
            let (first, labels) = (app.openCatalogs.foods, app.openCatalogs.supplements)
            let other = try Hand.write([.init(code: Hand.oatBar, name: "Quillon bar", kcal: 210)], in: folder, as: "other.db")
            var sheet = try AmountSheet(app, food: Hand.id(Hand.oatBar))
            try sheet.type("2")
            let shown = sheet.amount.kcal
            try #require(shown > 0)

            #expect(try Hand.open(app, foods: other, labels: labels) == MacroCatalogsOpened(foods: true, supplements: true, changed: false))
            #expect(try sheet.save(record: UUID().uuidString).kcal == shown)
            #expect(try Hand.open(app, foods: other, labels: labels, region: "no").changed, "the first, for another region")
            #expect(try sheet.save(record: UUID().uuidString).kcal == shown)
            // Nor by way of none.
            #expect(try !Hand.open(app).foods && sheet.save(record: UUID().uuidString).kind == "tooLate")
            #expect(try Hand.open(app, foods: other).foods && sheet.save(record: UUID().uuidString).kcal == shown)
            _ = try Hand.open(app)
            try FileManager.default.removeItem(atPath: try #require(first))
            #expect(
                try Hand.open(app, foods: other) == MacroCatalogsOpened(foods: false, foodsNextTime: true, supplements: false, changed: false))

            let next = try HandLog.app(catalog: HandLog.usda)
            #expect(try Hand.open(next, foods: other).foods)
            sheet = try AmountSheet(next, food: Hand.id(Hand.oatBar))
            try sheet.type("2")
            #expect(sheet.amount.kcal == shown / 2)
        }

        /// A list is known by what it is. The file that's open goes on being read where it was, by the one connection that's left once the
        /// app has been out of sight, so without the new place a search would miss foods that are there, and say so of them.
        @Test func aFoodsFileThatMovedIsOpenedWhereItIs() throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Hand.app(in: folder)
            let first = try #require(app.openCatalogs.foods)
            let moved = folder.appendingPathComponent("moved.db").path
            let beside = try Hand.write(in: folder, as: "beside.db")
            var sheet = try AmountSheet(app, food: Hand.id(Hand.oatBar))
            try sheet.type("2")
            for (from, to) in [(first, moved), (moved, first)] {
                app.releaseMemory()
                try FileManager.default.moveItem(atPath: from, toPath: to)
                #expect(try Hand.open(app, foods: to) == MacroCatalogsOpened(foods: true, supplements: false, changed: true), "\(to)")
                for words in ["quillon", "zorrel puffs", "lemon powder", "magnesium drink"] {
                    #expect(try !Hand.names(HandLog.logger(app, words)).isEmpty, "\(words)")
                }
                #expect(app.catalog.failures == 0 && app.openCatalogs.foods == to)
                #expect(try sheet.save(record: UUID().uuidString).kcal == sheet.amount.kcal, "what it showed")
                #expect(try !Hand.open(app, foods: to).changed)
                // While its file is there, one beside it isn't looked at.
                #expect(try !Hand.open(app, foods: beside).changed && app.openCatalogs.foods == to)
            }
        }

        /// Another list has other numbers than a sheet that's open has shown, by whatever name its file goes. The first is looked for on.
        @Test func anotherListInItsPlaceIsNotOpened() throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Hand.app(in: folder)
            let first = try #require(app.openCatalogs.foods)
            let aside = folder.appendingPathComponent("aside.db").path
            let waits = MacroCatalogsOpened(foods: false, foodsNextTime: true, supplements: false, changed: false)
            let newer = try Hand.write(in: folder, as: "newer.db", then: "UPDATE catalog_meta SET value = 'off-next' WHERE key = 'version';")
            let longer = try Hand.write(Hand.foods + [.init(code: Hand.shake, name: "Whey shake")], in: folder, as: "longer.db")
            try FileManager.default.moveItem(atPath: first, toPath: aside)
            #expect(try Hand.open(app, foods: newer) == MacroCatalogsOpened(foods: false, foodsNextTime: true, supplements: false, changed: true))
            #expect(try Hand.names(HandLog.logger(app, "quillon")).isEmpty && Hand.ask(app, Hand.oatBar).missing.contains("foods"))
            #expect(try Hand.names(HandLog.logger(app, "greek yog")).contains("Yogurt, Greek, plain, lowfat"), "USDA's are there still")
            #expect(try Hand.open(app, foods: newer) == waits && Hand.open(app, foods: longer) == waits)
            let elsewhere = try Hand.open(app, foods: longer, region: "no")
            #expect(!elsewhere.foods && elsewhere.foodsNextTime)
            // Taken away again, or no list at all: nothing waits.
            let none = MacroCatalogsOpened(foods: false, supplements: false, changed: false)
            let half = folder.appendingPathComponent("half.db").path
            #expect(FileManager.default.createFile(atPath: half, contents: Data("half of one".utf8)))
            #expect(try Hand.open(app, region: "no") == none && Hand.open(app, foods: half, region: "no") == none)
            // At the first one's own place too.
            try FileManager.default.moveItem(atPath: longer, toPath: first)
            #expect(try Hand.open(app, foods: first).foodsNextTime)
            try FileManager.default.removeItem(atPath: first)
            #expect(try Hand.open(app, foods: aside) == MacroCatalogsOpened(foods: true, supplements: false, changed: true))
            #expect(try Hand.names(HandLog.logger(app, "quillon")) == ["Quillon bar"])
        }

        #if canImport(OSLog)
        /// It's looked at each time the app comes to the front, and the log has it once: the two versions, and neither file. Only an Apple
        /// system lets a test read its log back.
        @Test func aListThatWaitsIsLoggedOnce() throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let start = Date()
            let app = try HandLog.app(catalog: HandLog.usda)
            let versions = (1...3).map { "off-\($0)-\(UUID().uuidString)" }
            let files = try versions.map {
                try Hand.write(in: folder, as: "\($0).db", then: "UPDATE catalog_meta SET value = '\($0)' WHERE key = 'version';")
            }
            #expect(try Hand.open(app, foods: files[0]).foods)
            try FileManager.default.removeItem(atPath: files[0])
            for file in [files[1], files[1], files[2]] { #expect(try Hand.open(app, foods: file).foodsNextTime) }
            #expect(try !Hand.open(app).foodsNextTime && Hand.open(app, foods: files[2]).foodsNextTime)
            let expected = versions.dropFirst().map { "Packaged foods \($0) open with the next start: \(versions[0]) were open in this one" }
            var lines: [String] = []
            for _ in 0..<20 where lines.count < expected.count {
                let store = try OSLogStore(scope: .currentProcessIdentifier)
                lines = try store.getEntries(
                    at: store.position(date: start), matching: NSPredicate(format: "subsystem == %@", "dev.svindland.stadig.macro")
                ).map(\.composedMessage).filter { $0.contains(versions[0]) }
            }
            #expect(lines == expected)
        }
        #endif

        /// What a page has offered was the food, and is logged as it was though the catalog it's from is another by the tap.
        @Test func whatWasOfferedStaysGood() throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try HandLog.app(catalog: HandLog.usda)
            let row = try #require(try HandLog.logger(app, "greek yog").groups.first?.rows.first)
            let pick = try #require(try HandLog.compose(app, "greek yog").matches.first?.id)
            _ = try Hand.open(app, foods: Hand.write(in: folder))
            let add = MacroLoggerAdd(action: UUID().uuidString, row: row.id)
            let logged: MacroReceipt = try HandLog.decode(
                app.loggerAddJSON(requestJSON: BridgeJSON.string(add), nowMillis: HandLog.now, zoneID: HandLog.newYork))
            #expect(logged.kind == "logged" && logged.kcal > 0)
            #expect(try HandLog.send(app, "greek yog", pick: pick).receipt.kind == "logged")
        }

        @Test func theSameFilesAgainChangeNothing() throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try HandLog.app(catalog: HandLog.usda)
            let (foods, labels) = try (Hand.write(in: folder), Hand.write(Hand.labels, in: folder))
            #expect(try Hand.open(app) == MacroCatalogsOpened(foods: false, supplements: false, changed: false), "there were none, and are none")
            #expect(try Hand.open(app, foods: foods, labels: labels).changed)
            let (catalog, supplements) = (app.catalog, app.supplementCatalog)
            _ = try HandLog.logger(app, "quillon")
            for region in ["us", "US", ""] {
                let again = try Hand.open(app, foods: foods, labels: labels, region: region)
                #expect(again == MacroCatalogsOpened(foods: true, supplements: true, changed: false), "\(region)")
            }
            #expect(app.catalog === catalog && app.supplementCatalog === supplements, "neither was opened again")
            #expect(try !HandLog.logger(app, "quillon", search: false).searching, "and what was found is known still")
            // One of the two leaves the other alone.
            #expect(try Hand.open(app, foods: foods) == MacroCatalogsOpened(foods: true, supplements: false, changed: true))
            #expect(app.catalog === catalog && app.supplementCatalog == nil)
        }

        @Test func aFileThatIsntOneIsLeftOut() throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try HandLog.app(catalog: HandLog.usda)
            let file = folder.appendingPathComponent("half.db").path
            #expect(FileManager.default.createFile(atPath: file, contents: Data("half of one".utf8)))
            let labels = try Hand.write(Hand.labels, in: folder)
            #expect(try Hand.open(app, foods: file, labels: labels) == MacroCatalogsOpened(foods: false, supplements: true, changed: true))
            #expect(try Hand.open(app, foods: file, labels: file) == MacroCatalogsOpened(foods: false, supplements: false, changed: true))
            let catalog = app.catalog
            #expect(try Hand.open(app, foods: file, labels: file) == MacroCatalogsOpened(foods: false, supplements: false, changed: false))
            #expect(app.catalog === catalog && app.catalog.sources.count == 1, "USDA's are there as they were")
            #expect(try Hand.names(HandLog.logger(app, "greek yog")).contains("Yogurt, Greek, plain, lowfat"))
            // It was brought again, and to the same place.
            try FileManager.default.removeItem(atPath: file)
            _ = try Hand.write(in: folder, as: "half.db")
            #expect(try Hand.open(app, foods: file) == MacroCatalogsOpened(foods: true, supplements: false, changed: true))
        }

        @Test func aCatalogTakenAwayIsLeftOut() throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Hand.app(in: folder)
            #expect(try Hand.names(HandLog.logger(app, "quillon")) == ["Quillon bar"])
            #expect(try Hand.open(app) == MacroCatalogsOpened(foods: false, supplements: false, changed: true))
            #expect(try Hand.names(HandLog.logger(app, "quillon")).isEmpty && !HandLog.logger(app).packagedFoods)
            #expect(try Hand.ask(app, Hand.oatBar).missing == ["foods", "supplements"])
            // Moved, and gone from where it's said to be.
            try FileManager.default.removeItem(at: folder.appendingPathComponent("off.db"))
            let gone = folder.appendingPathComponent("gone/off.db").path
            #expect(try Hand.open(app, foods: gone) == MacroCatalogsOpened(foods: false, supplements: false, changed: false))
        }

        /// The path that's open is given again, and its file has left. The connection goes on reading, and no other can be opened: a search
        /// would say of foods that are there that nothing was found.
        @Test func aFileThatLeftIsNotOpen() throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Hand.app(in: folder)
            let (foods, labels) = try (#require(app.openCatalogs.foods), #require(app.openCatalogs.supplements))
            let aside = folder.appendingPathComponent("aside.db").path
            try FileManager.default.moveItem(atPath: foods, toPath: aside)
            #expect(try Hand.open(app, foods: foods, labels: labels) == MacroCatalogsOpened(foods: false, supplements: true, changed: true))
            #expect(try !HandLog.logger(app).packagedFoods && Hand.ask(app, Hand.oatBar).missing == ["foods"])
            #expect(try Hand.open(app, foods: foods, labels: labels) == MacroCatalogsOpened(foods: false, supplements: true, changed: false))
            // The labels' too.
            try FileManager.default.removeItem(atPath: labels)
            #expect(try Hand.open(app, foods: foods, labels: labels) == MacroCatalogsOpened(foods: false, supplements: false, changed: true))
            #expect(app.supplementCatalog == nil)
            // And back again.
            try FileManager.default.moveItem(atPath: aside, toPath: foods)
            #expect(try Hand.open(app, foods: foods, labels: labels) == MacroCatalogsOpened(foods: true, supplements: false, changed: true))
            #expect(try Hand.names(HandLog.logger(app, "quillon")) == ["Quillon bar"])
        }

        @Test func soldHereComesFirst() throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Hand.app(in: folder)
            func first() throws -> String? {
                _ = try HandLog.logger(app)
                return app.search.list(for: "zorrel puffs", searching: true)?.first?.food.id
            }
            #expect(try first() == Hand.id(Hand.puffsHere))
            let (foods, labels) = (app.openCatalogs.foods, app.openCatalogs.supplements)
            for region in ["no", "NO", "se"] {
                #expect(try Hand.open(app, foods: foods, labels: labels, region: region).foods)
                #expect(try first() == Hand.id(Hand.puffsThere), "\(region)")
            }
            // A phone that says no region has iOS's.
            #expect(try Hand.open(app, foods: foods, labels: labels, region: "").changed)
            #expect(try first() == Hand.id(Hand.puffsHere))
        }

        /// What some foods are called goes by it too, with no packaged food here.
        @Test func theRegionIsKnownFromTheStart() throws {
            for (region, name) in [("us", "Potato chips"), ("GB", "French fr"), ("", "Potato chips")] {
                let app = try MacroApp(path: "", catalogPath: HandLog.usda, region: region, inMemory: true)
                let first = try #require(app.catalog.search("chips", limit: 1).first?.food.name)
                #expect(first.localizedCaseInsensitiveContains(name), "\(region): \(first)")
                #expect(try !Hand.open(app, region: region).changed, "\(region)")
            }
        }

        /// The catalogs are the phone's, and nothing of the person's: they're there after the person's data has gone or others' has come.
        @Test func theCatalogsStayThroughAnEraseAndARestore() throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Hand.app(in: folder)
            let (catalog, supplements) = (app.catalog, app.supplementCatalog)
            _ = try HandData.restore(app, from: try HandLog.app())
            _ = try HandData.erase(app)
            #expect(app.catalog === catalog && app.supplementCatalog === supplements && app.openCatalogs.foods != nil)
            #expect(try Hand.ask(app, Hand.oatBar).meaning == "food" && Hand.ask(app, Hand.shake).meaning == "supplement")
        }

        @Test func memoryIsLetGoOfAndFoundAgain() throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Hand.app(in: folder)
            _ = try (Hand.ask(app, Hand.oatBar), Hand.ask(app, Hand.shake), HandLog.logger(app, "quillon"))
            let labels = try #require(app.supplementCatalog?.pool)
            try labels.with { _ in try labels.with { _ in } }
            try #require(labels.idleCount == 2)
            app.releaseMemory()
            #expect(labels.idleCount == 1)
            #expect(try HandLog.logger(app, "quillon", search: false).searching)
            #expect(try Hand.ask(app, Hand.oatBar).meaning == "food" && Hand.ask(app, Hand.shake).meaning == "supplement")
            #expect(try Hand.names(HandLog.logger(app, "quillon")) == ["Quillon bar"])
        }

        /// A food for what the week calls for that wasn't found, or was found among fewer, is looked for again.
        @Test func theWeeksFoodIsLookedForAgain() throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try HandLog.app(catalog: HandLog.usda)
            app.fixes.keep(nil, for: .fermented, on: HandTrackers.today)
            #expect(!app.fixes.isDue(.fermented, on: HandTrackers.today))
            _ = try Hand.open(app, foods: Hand.write(in: folder))
            #expect(app.fixes.isDue(.fermented, on: HandTrackers.today))
        }

        /// The rows' barcodes are whole numbers of fourteen digits, over what 32 bits hold. A phone of 32 bits builds this and none here
        /// runs it.
        @Test func theFourteenDigitsFit() throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try HandLog.app(catalog: HandLog.usda)
            let code = "92000000001114"
            try #require(Barcode.isValid(code))
            let foods = try Hand.write([.init(code: code, name: "Case of bars")], in: folder)
            _ = try Hand.open(app, foods: foods, labels: Hand.write([.init(id: 5, code: code, name: "Case of capsules", kcal: 90)], in: folder))
            #expect(try Hand.ask(app, code).food?.id == "off:\(code)")
            #expect(try Hand.ask(app, code, "supplement").supplement?.label == "dsld:5")
        }
    }
}
