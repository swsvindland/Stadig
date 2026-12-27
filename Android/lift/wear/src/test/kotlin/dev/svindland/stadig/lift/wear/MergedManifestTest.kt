package dev.svindland.stadig.lift.wear

import org.junit.Assert.assertEquals
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * Who can reach the watch's app, by the manifest its release build ships. It shares `:lift:shared` with the phone's, and not the files:
 * a module of the two that came to depend on `:sharing` would have it serve them too, to a phone app there's none of here.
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

    private fun Element.android(name: String): String =
        getAttributeNodeNS("http://schemas.android.com/apk/res/android", name)?.value.orEmpty()

    private fun ours(tag: String) = all(tag).map { it.android("name") }.filter { it.startsWith("dev.svindland.") }

    @Test
    fun noProviderIsOursOrOpen() {
        assertEquals(emptyList<String>(), ours("provider"))
        assertEquals(
            emptyList<String>(),
            all("provider").filter { it.android("exported") != "false" }.map { it.android("name") },
        )
    }

    /** Neither one of its own to give, nor the phone apps' asked for. androidx's is for its own receivers. */
    @Test
    fun noPermissionIsOurs() {
        assertEquals(listOf(ANDROIDX), ours("permission"))
        assertEquals(listOf(ANDROIDX), ours("uses-permission"))
        assertEquals("signature", all("permission").single().android("protectionLevel"))
    }

    private companion object {
        const val ANDROIDX = "dev.svindland.stadig.lift.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION"
    }
}
