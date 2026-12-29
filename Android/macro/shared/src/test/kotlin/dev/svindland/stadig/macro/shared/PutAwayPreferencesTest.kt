package dev.svindland.stadig.macro.shared

import android.content.SharedPreferences
import kotlin.test.Test
import kotlin.test.assertEquals

/** What "Not now" has put away, as the app's own preferences keep it. */
class PutAwayPreferencesTest {
    private val kept = mutableMapOf<String, String?>()

    /** One launch's: what they hold is there for the next. */
    private fun preferences(): SharedPreferences = MapPreferences(kept)

    @Test
    fun theListOutlivesTheProcess() {
        val hidden = NutrientFixtures.AWAY + MacroPutAway("quality.ultra", 1_797_512_400_000)
        PutAwayPreferences(preferences()).keep(hidden)
        assertEquals(hidden, PutAwayPreferences(preferences()).read())
        PutAwayPreferences(preferences()).keep(emptyList())
        assertEquals(emptyList(), PutAwayPreferences(preferences()).read())
    }

    /** Cut short, another version's, or none at all: everything is up again. */
    @Test
    fun aListThatCantBeReadIsEmpty() {
        assertEquals(emptyList(), PutAwayPreferences(preferences()).read())
        PutAwayPreferences(preferences()).keep(NutrientFixtures.AWAY)
        val key = kept.keys.single()
        for (line in listOf(
            "",
            "[{\"key\":",
            "{}",
            "[{\"key\":\"sodium\"}]",
            "[{\"key\":\"sodium\",\"untilMillis\":1,\"more\":2}]",
        )) {
            kept[key] = line
            assertEquals(emptyList(), PutAwayPreferences(preferences()).read(), line)
        }
    }

    @Test
    fun aStoreInMemoryLeavesNothing() {
        PutAwayStore.NONE.keep(NutrientFixtures.AWAY)
        assertEquals(emptyList(), PutAwayStore.NONE.read())
    }
}

/** Preferences of text over a map: what the platform's do, without its files. */
private class MapPreferences(
    private val kept: MutableMap<String, String?>,
) : SharedPreferences {
    override fun getString(
        key: String,
        defValue: String?,
    ) = kept.getOrDefault(key, defValue)

    override fun contains(key: String) = key in kept

    override fun getAll(): Map<String, *> = kept

    override fun edit(): SharedPreferences.Editor =
        object : SharedPreferences.Editor {
            private val changes = mutableListOf<() -> Unit>()

            override fun putString(
                key: String,
                value: String?,
            ) = apply { changes += { kept[key] = value } }

            override fun remove(key: String) = apply { changes += { kept -= key } }

            override fun clear() = apply { changes.add(0) { kept.clear() } }

            override fun commit(): Boolean = true.also { changes.forEach { it() } }

            override fun apply() {
                commit()
            }

            override fun putStringSet(
                key: String,
                values: Set<String>?,
            ) = error("Only text is kept")

            override fun putInt(
                key: String,
                value: Int,
            ) = error("Only text is kept")

            override fun putLong(
                key: String,
                value: Long,
            ) = error("Only text is kept")

            override fun putFloat(
                key: String,
                value: Float,
            ) = error("Only text is kept")

            override fun putBoolean(
                key: String,
                value: Boolean,
            ) = error("Only text is kept")
        }

    override fun getStringSet(
        key: String,
        defValues: Set<String>?,
    ) = error("Only text is kept")

    override fun getInt(
        key: String,
        defValue: Int,
    ) = error("Only text is kept")

    override fun getLong(
        key: String,
        defValue: Long,
    ) = error("Only text is kept")

    override fun getFloat(
        key: String,
        defValue: Float,
    ) = error("Only text is kept")

    override fun getBoolean(
        key: String,
        defValue: Boolean,
    ) = error("Only text is kept")

    override fun registerOnSharedPreferenceChangeListener(
        listener: SharedPreferences.OnSharedPreferenceChangeListener,
    ) = Unit

    override fun unregisterOnSharedPreferenceChangeListener(
        listener: SharedPreferences.OnSharedPreferenceChangeListener,
    ) = Unit
}
