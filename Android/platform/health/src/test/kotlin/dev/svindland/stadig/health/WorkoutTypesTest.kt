package dev.svindland.stadig.health

import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.SleepSessionRecord
import org.junit.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class WorkoutTypesTest {
    /** The library's constants of one kind, by the rest of their names. */
    private fun constants(
        of: Class<*>,
        prefix: String,
    ): Map<String, Int> {
        val found = of.fields.filter { it.name.startsWith(prefix) && it.type == Int::class.javaPrimitiveType }
        return found.associate { it.name.removePrefix(prefix).lowercase() to it.getInt(null) }
    }

    /** Red when an update of the library brings a type: it needs a name here, and an activity in Swift's table. */
    @Test
    fun everyTypeOfTheLibraryHasAName() {
        val types = constants(ExerciseSessionRecord::class.java, "EXERCISE_TYPE_")
        assertTrue(types.size > 60, "The library's constants were found")
        assertEquals(types.keys.associateWith { it }, types.mapValues { (_, type) -> WorkoutTypes.name(type) })
    }

    /** The same names in Swift (HealthWorkoutType), which says what each counts as. */
    @Test
    fun swiftKnowsThemByTheSameNames() {
        val types = constants(ExerciseSessionRecord::class.java, "EXERCISE_TYPE_").values.map { WorkoutTypes.name(it) }
        assertEquals(types.toSortedSet(), contract("health-workout-types.json").toSortedSet())
        assertEquals(HealthKind.entries.map { it.key }, contract("health-kinds.json"))
    }

    /** One of the files in Android/bridge/Contract that is a list of names. */
    private fun contract(name: String): List<String> {
        val text =
            requireNotNull(javaClass.classLoader?.getResource(name)) {
                "$name isn't among the test resources"
            }.readText()
        return Regex("\"([^\"]+)\"").findAll(text).map { it.groupValues[1] }.toList()
    }

    @Test
    fun everyStageOfTheLibraryHasAName() {
        val stages = constants(SleepSessionRecord::class.java, "STAGE_TYPE_")
        assertTrue(stages.size > 7, "The library's constants were found")
        assertEquals(stages.keys.associateWith { it }, stages.mapValues { (_, stage) -> SleepStages.name(stage) })
    }

    @Test
    fun oneThatIsNewerThanTheLibraryIsUnknown() {
        assertEquals("unknown", WorkoutTypes.name(9_999))
        assertEquals("unknown", SleepStages.name(9_999))
    }
}
