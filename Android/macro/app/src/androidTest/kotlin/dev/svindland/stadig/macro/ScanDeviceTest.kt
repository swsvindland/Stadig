package dev.svindland.stadig.macro

import dev.svindland.stadig.macro.shared.MacroBarcodeAsk
import dev.svindland.stadig.macro.shared.MacroBarcodeMeanings
import dev.svindland.stadig.macro.shared.MacroLabelCheck
import dev.svindland.stadig.macro.shared.MacroLabelPicture
import dev.svindland.stadig.macro.shared.MacroLabelSave
import dev.svindland.stadig.macro.shared.MacroLabelTurn
import dev.svindland.stadig.macro.shared.MacroPackageKinds
import dev.svindland.stadig.macro.shared.MacroReadCode
import dev.svindland.stadig.macro.shared.MacroReceipts
import dev.svindland.stadig.macro.shared.MacroScanEnd
import dev.svindland.stadig.macro.shared.MacroScanFrame
import dev.svindland.stadig.macro.shared.MacroScanHints
import dev.svindland.stadig.macro.shared.MacroSymbologies
import dev.svindland.stadig.macro.shared.RealMacroAppBridge
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.UUID

/** A label read on a device, from a recogniser's words to the food it makes. What it says is Swift's to know, and tested on the Mac. */
class ScanDeviceTest {
    private val lines = LabelRows.of(LabelRows.PANEL)
    private val scan = UUID.randomUUID().toString()

    @Test
    fun aLabelBecomesAFoodThatsFoundByItsBarcode() =
        withBridge { bridge ->
            val codes = listOf(MacroReadCode(CODE, MacroSymbologies.EAN13))
            val frame = MacroScanFrame(scan, MacroPackageKinds.FOOD, paused = false, 1080, 1920, lines, codes)
            val first = bridge.scanFrame(frame, NOW, OSLO).ok()
            assertEquals(MacroScanHints.STILL_READING, first.hint.kind)
            assertEquals("Once isn't sure", 0, first.sure)
            val second = bridge.scanFrame(frame, NOW, OSLO).ok()
            assertEquals(MacroScanHints.READY, second.hint.kind)
            assertEquals(CODE, second.newBarcode)
            assertEquals(listOf(230.0, 8.0, 37.0, 3.0), second.core.map { it.amount?.value })

            val review = checkNotNull(bridge.reviewScan(MacroScanEnd(scan, ","), NOW, OSLO).ok().review)
            assertEquals("55 g of it", 55.0, review.draft.reading.servingGrams)
            assertTrue("It has no name yet", !review.canSave)
            val typed = review.draft.copy(typed = review.draft.typed.copy(name = "Oats", protein = "3,5"))
            assertTrue(bridge.labelReview(MacroLabelCheck(typed, ",")).ok().canSave)
            val save = MacroLabelSave(UUID.randomUUID().toString(), typed)
            val saved = bridge.saveLabelFood(save, NOW, OSLO).ok()
            assertEquals(MacroReceipts.SAVED, saved.receipt.kind)
            assertTrue(
                "The same tap again",
                bridge
                    .saveLabelFood(save, NOW, OSLO)
                    .ok()
                    .receipt.repeated,
            )
            val found = bridge.barcode(MacroBarcodeAsk(CODE, MacroPackageKinds.FOOD), NOW, OSLO).ok()
            assertEquals(MacroBarcodeMeanings.FOOD, found.meaning)
            assertEquals(saved.food, found.food?.id)
        }

    @Test
    fun aPhotoOnItsSideIsReadTurned() =
        withBridge { bridge ->
            val upright = MacroLabelTurn(turned = 0, width = 1920, height = 1080, lines = emptyList())
            val picture = MacroLabelPicture(MacroPackageKinds.FOOD, barcode = null, turns = listOf(upright), mark = ".")
            assertEquals(90, bridge.readLabel(picture, NOW, OSLO).ok().turn)
            val turned = upright.copy(turned = 90, width = 1080, height = 1920, lines = lines)
            val opened = bridge.readLabel(picture.copy(turns = listOf(upright, turned)), NOW, OSLO).ok()
            assertEquals(
                "230",
                opened.review
                    ?.draft
                    ?.typed
                    ?.kcal,
            )
        }

    private fun withBridge(test: suspend (RealMacroAppBridge) -> Unit) {
        val bridge = RealMacroAppBridge("", catalogPath = { null }, region = { "US" }, inMemory = true)
        runBlocking {
            try {
                test(bridge)
            } finally {
                withContext(SwiftThread.dispatcher) { bridge.close() }
            }
        }
    }

    private fun <Value> BridgeResult<Value>.ok(): Value = (this as BridgeResult.Ok).value

    private companion object {
        const val CODE = "2000000008882"

        /** 12 December 2026, ten in the morning in Oslo. */
        const val NOW = 1_797_066_000_000L
        const val OSLO = "Europe/Oslo"
    }
}
