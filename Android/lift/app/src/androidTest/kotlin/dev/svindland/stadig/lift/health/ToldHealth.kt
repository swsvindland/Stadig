package dev.svindland.stadig.lift.health

import android.content.Context
import android.content.Intent
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContract
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.health.FakeHealthGateway
import dev.svindland.stadig.health.HealthAvailability
import dev.svindland.stadig.health.HealthGateway
import dev.svindland.stadig.health.HealthKind
import kotlinx.coroutines.CompletableDeferred
import java.util.concurrent.atomic.AtomicInteger

/** An empty page that comes over the app's, as Health Connect's do. */
internal fun anotherPage() =
    Intent(InstrumentationRegistry.getInstrumentation().targetContext, ComponentActivity::class.java)

/** A Health Connect whose sheet allows [allows], at once or as a page that's over the app until it's closed. */
internal class ToldHealth(
    val fake: FakeHealthGateway = FakeHealthGateway(allowed = emptySet()),
) : HealthGateway by fake {
    var allows: Set<HealthKind> = emptySet()
    var isAPage = false

    /** Whether its own page opens. The made-up ones are none that a phone has. */
    var hasAPage = false
    val sheets = AtomicInteger()

    /** What its first word waits for, as Health Connect's can for seconds; null for nothing. */
    var answersAfter: CompletableDeferred<Unit>? = null

    override suspend fun availability(): HealthAvailability? {
        answersAfter?.await()
        return fake.availability()
    }

    override fun manage() = if (hasAPage) listOf(anotherPage()) else fake.manage()

    override fun sheet() =
        object : ActivityResultContract<Set<String>, Set<String>>() {
            override fun createIntent(
                context: Context,
                input: Set<String>,
            ) = anotherPage().also { sheets.incrementAndGet() }

            override fun getSynchronousResult(
                context: Context,
                input: Set<String>,
            ): SynchronousResult<Set<String>>? {
                if (isAPage) return null
                sheets.incrementAndGet()
                fake.allowed = allows
                return SynchronousResult(emptySet())
            }

            override fun parseResult(
                resultCode: Int,
                intent: Intent?,
            ): Set<String> = emptySet<String>().also { fake.allowed = allows }
        }
}
