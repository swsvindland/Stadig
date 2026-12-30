package dev.svindland.stadig.macro

import androidx.test.platform.app.InstrumentationRegistry
import java.io.File

/** The packaged food that [writeFoods] brings, which no catalog has. */
const val MADE_FOOD = "Quillon bar"

/** Its barcode is a shop's own, as they begin with a 2, so it's no product's. */
const val MADE_FOODS_BARCODE = "2000000001111"

/** By its barcode, as every packaged food's. */
const val MADE_FOOD_ID = "off:0$MADE_FOODS_BARCODE"

/**
 * Puts packaged foods at [file], with one made-up food. They're the test's own asset, as their search is of a kind that Android's own SQLite
 * needn't have (the emulator's hasn't): the app reads it with one that comes with it. `made-off.sql` beside it says what's in it.
 */
fun writeFoods(file: File) {
    val assets = InstrumentationRegistry.getInstrumentation().context.assets
    assets.open("made-off.db").use { made -> file.outputStream().use { made.copyTo(it) } }
}
