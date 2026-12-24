package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.Strings
import java.io.File
import java.util.Locale
import javax.xml.parsers.DocumentBuilderFactory

/**
 * This module's own English strings, read from its strings files, so the tests check the words a person sees. A unit
 * test runs in the module's folder. `<string>` and `<plurals>` (English's `one` and `other`) are found by the names
 * of R.string's and R.plurals' fields, which is how a test says which resource it means. A number in them is written in
 * [locale], as the text's is on a phone.
 */
class XmlStrings(
    private val locale: Locale = Locale.US,
) : Strings {
    private val strings: Map<Int, String>
    private val plurals: Map<Int, Map<String, String>>

    init {
        val files = File("src/main/res/values").listFiles { file -> file.extension == "xml" }.orEmpty()
        val documents = files.map { DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(it) }
        val stringsByName =
            documents
                .flatMap { it.elements("string") }
                .associate { node -> node.name() to node.textContent.unescaped() }
        val pluralsByName =
            documents.flatMap { it.elements("plurals") }.associate { node ->
                val items = node.childNodes
                node.name() to
                    (0 until items.length)
                        .map { items.item(it) }
                        .filter { it.nodeName == "item" }
                        .associate { it.attributes.getNamedItem("quantity").nodeValue to it.textContent.unescaped() }
            }
        strings =
            R.string::class.java.fields
                .filter { it.name in stringsByName }
                .associate { it.getInt(null) to stringsByName.getValue(it.name) }
        plurals =
            R.plurals::class.java.fields
                .filter { it.name in pluralsByName }
                .associate { it.getInt(null) to pluralsByName.getValue(it.name) }
    }

    override fun get(
        id: Int,
        vararg args: Any,
    ): String = String.format(locale, strings.getValue(id), *args)

    override fun plural(
        id: Int,
        count: Int,
        vararg args: Any,
    ): String {
        val forms = plurals.getValue(id)
        val form = if (count == 1) forms["one"] else forms["other"]
        return String.format(locale, checkNotNull(form) { "No English form for $count" }, *args)
    }

    private fun org.w3c.dom.Document.elements(tag: String) =
        getElementsByTagName(tag).let { list -> (0 until list.length).map { list.item(it) } }

    private fun org.w3c.dom.Node.name(): String = attributes.getNamedItem("name").nodeValue

    private fun String.unescaped() = replace("\\'", "'")
}
