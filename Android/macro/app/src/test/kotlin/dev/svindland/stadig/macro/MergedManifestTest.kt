package dev.svindland.stadig.macro

import org.junit.Assert.assertEquals
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * Who can reach Stadig Macro's files, by the manifest its release build ships (MergedManifest.kt in build-logic): a line in
 * any module's manifest, a library's included, could open them to every app on the phone.
 */
class MergedManifestTest {
    private val manifest =
        DocumentBuilderFactory
            .newInstance()
            .apply { isNamespaceAware = true }
            .newDocumentBuilder()
            .parse(File(checkNotNull(System.getProperty("stadig.mergedManifest"))))
            .documentElement

    private fun all(tag: String): List<Element> =
        manifest.getElementsByTagName(tag).let { found -> List(found.length) { found.item(it) as Element } }

    private fun Element.android(name: String): String? =
        getAttributeNodeNS("http://schemas.android.com/apk/res/android", name)?.value

    @Test
    fun oneProviderIsOpenToOthersAndAsksForThePermission() {
        val provider = all("provider").single { it.android("exported") == "true" }
        assertEquals("dev.svindland.stadig.sharing.SharedFilesProvider", provider.android("name"))
        assertEquals("dev.svindland.stadig.macro.shared", provider.android("authorities"))
        // For reading and for writing: with no permission for writing, any app could start this one's process by it.
        assertEquals(OWN, provider.android("permission"))
        assertEquals(null, provider.android("readPermission"))
        assertEquals(null, provider.android("writePermission"))
        assertEquals("false", provider.android("grantUriPermissions"))
        assertEquals("No path has a way in of its own", 0, provider.getElementsByTagName("*").length)
    }

    /** The other's is only asked for: defined here too, it would stop the two installing side by side with two keys. */
    @Test
    fun thePermissionIsSignatureOnlyAndDefinedOnce() {
        val shared = all("permission").filter { it.android("name").orEmpty().endsWith("READ_SHARED") }
        assertEquals(listOf(OWN), shared.map { it.android("name") })
        assertEquals("signature", shared.single().android("protectionLevel"))
        assertEquals(
            listOf(OTHERS),
            all("uses-permission").map { it.android("name").orEmpty() }.filter { it.endsWith("READ_SHARED") },
        )
    }

    /** Without it Android 11 and later say the other app isn't there. */
    @Test
    fun stadigLiftIsNamedToBeSeen() {
        val seen = all("queries").flatMap { queries -> all("package").filter { it.parentNode === queries } }
        assertEquals(listOf("dev.svindland.stadig.lift"), seen.map { it.android("name") })
    }

    private companion object {
        const val OWN = "dev.svindland.stadig.macro.permission.READ_SHARED"
        const val OTHERS = "dev.svindland.stadig.lift.permission.READ_SHARED"
    }
}
