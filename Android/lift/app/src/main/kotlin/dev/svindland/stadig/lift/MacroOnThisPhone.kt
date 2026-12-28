package dev.svindland.stadig.lift

import android.content.Context
import dev.svindland.stadig.lift.shared.MacroLink
import dev.svindland.stadig.lift.shared.TakesFiles
import dev.svindland.stadig.sharing.Family
import dev.svindland.stadig.sharing.InstalledPeerFiles
import dev.svindland.stadig.sharing.PeerFiles
import dev.svindland.stadig.sharing.SharedLink
import kotlinx.coroutines.CoroutineScope
import kotlin.time.Duration
import kotlin.time.Duration.Companion.seconds

/** Stadig Macro on this phone, as its [files], over `:sharing`'s link, for as long as [scope]. */
internal class MacroOnThisPhone(
    private val files: PeerFiles,
    take: TakesFiles,
    scope: CoroutineScope,
) : MacroLink {
    /** Stadig Macro as it's installed here: what its provider serves. */
    constructor(
        context: Context,
        take: TakesFiles,
        scope: CoroutineScope,
    ) : this(InstalledPeerFiles(context, Family.macro), take, scope)

    private val link = SharedLink(files, take, scope, limit = 5.seconds)

    override fun isThere() = files.isThere()

    override fun ask() = link.ask()

    override fun askAfresh() = link.askAfresh()

    override suspend fun askAndWait(atMost: Duration) = link.askAndWait(atMost)

    override fun changes() = files.changes()

    override fun close() = link.close()
}
