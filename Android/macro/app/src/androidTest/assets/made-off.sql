-- What made-off.db is: packaged foods as Scripts/build-catalogs.py writes them, with one made-up food (MadeCatalogs.kt has its name and its
-- barcode). To write it anew, here: rm made-off.db && sqlite3 made-off.db < made-off.sql
PRAGMA page_size = 512;
CREATE TABLE foods (id TEXT, name TEXT NOT NULL, brand TEXT NOT NULL, barcode INTEGER, popularity REAL NOT NULL,
                    markets TEXT NOT NULL, data TEXT NOT NULL, nova INTEGER, traits INTEGER NOT NULL DEFAULT 0);
CREATE TABLE catalog_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE terms (term TEXT PRIMARY KEY, foods INTEGER NOT NULL) WITHOUT ROWID;
INSERT INTO catalog_meta VALUES ('version', 'off-test'), ('nutrients', '["calories","protein","carbs","fat"]');
INSERT INTO foods (name, brand, barcode, popularity, markets, data)
    VALUES ('Quillon bar', 'Made Up Foods', 2000000001111, 1, '', '["g",[420,10,60,12],[["1 pack",40]]]');
CREATE INDEX foods_barcode ON foods(barcode);
CREATE VIRTUAL TABLE food_search USING fts5(name, brand, content='foods', content_rowid='rowid',
                                            tokenize='unicode61 remove_diacritics 2', prefix='2 3', columnsize=0);
INSERT INTO food_search(food_search) VALUES ('rebuild');
VACUUM;
