package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertIs

/** The big catalogs as they come to a phone and go: when they're opened, from where, what's fetched anew, and what's said until they're there. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroCatalogsViewModelTest {
    private val fake = FakeMacroAppBridge()
    private val dispatcher = UnconfinedTestDispatcher()
    private val packs = HandPacks()

    /** Catalogs a test brings and takes away. */
    private class HandPacks : CatalogPacks {
        override val states =
            MutableStateFlow(Catalog.entries.associateWith<Catalog, PackState> { PackState.NotInThisBuild })
        val files = mutableMapOf<Catalog, String>()
        val asked = mutableListOf<Catalog>()

        /** What the next look for a file waits for. */
        var hold: CompletableDeferred<Unit>? = null

        override fun ask(catalog: Catalog) {
            asked += catalog
        }

        override suspend fun path(catalog: Catalog): String? {
            val found = files[catalog]
            hold?.await()
            return found
        }

        fun say(
            catalog: Catalog,
            state: PackState,
        ) = states.update { it + (catalog to state) }

        fun bring(catalog: Catalog) {
            files[catalog] = "/packs/${catalog.file}"
            say(catalog, PackState.Here)
        }
    }

    @BeforeTest
    fun setMain() = Dispatchers.setMain(dispatcher)

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun model(): MacroAppModel {
        fake.statusAnswers += BridgeResult.Ok(LogFixtures.STATUS)
        val scope = CoroutineScope(dispatcher)
        return MacroAppModel(fake, { 7L }, MutableStateFlow("Europe/Oslo"), {}, scope, packs = packs, region = { "NO" })
    }

    private fun opens(
        foods: Boolean = false,
        foodsNextTime: Boolean = false,
        supplements: Boolean = false,
        changed: Boolean = true,
    ) {
        fake.catalogAnswers +=
            BridgeResult.Ok(ScanFixtures.catalogsOpened(foods, foodsNextTime, supplements, changed))
    }

    private fun sent(
        foods: String? = null,
        supplements: String? = null,
    ) = MacroCatalogsOpen(foods, supplements, region = "NO")

    /** Looking for them can take as long as it likes: setup, Today and the log are there without them. */
    @Test
    fun theAppOpensWithoutWaiting() =
        runTest {
            val looking = CompletableDeferred<Unit>()
            packs.hold = looking
            packs.bring(Catalog.FOODS)
            val model = model()
            val opening = launch(dispatcher) { val _ = model.openCatalogs() }
            assertIs<MacroAppState.Ready>(model.state.value)
            fake.loggerOf = { LoggerFixtures.TYPED }
            assertIs<BridgeResult.Ok<MacroLoggerScreen>>(
                model.logger(MacroLoggerRequest("ban", null, null, search = true)),
            )
            assertEquals(emptyList(), fake.catalogCalls)
            opens(foods = true)
            looking.complete(Unit)
            opening.join()
            assertEquals(listOf(sent(foods = "/packs/off.db")), fake.catalogCalls)
        }

    @Test
    fun aPathThatIsntThereIsNone() =
        runTest {
            packs.bring(Catalog.FOODS)
            val model = model()
            val page = MacroCatalogsViewModel(model)
            assertEquals(emptyMap(), page.said.value, "They haven't been looked for")
            opens(foods = true)
            val _ = model.openCatalogs()
            assertEquals(listOf(sent(foods = "/packs/off.db")), fake.catalogCalls)
            assertEquals(mapOf<Catalog, PackState>(Catalog.SUPPLEMENTS to PackState.NotInThisBuild), page.said.value)
            assertEquals(
                emptyList(),
                packs.asked,
                "What isn't there isn't asked for: a build without them has no one to ask",
            )
        }

    /** What came can be damaged, and a second copy no better: fetching it over and over would only use the person's network. */
    @Test
    fun itAsksOnceWhenAFileWontOpen() =
        runTest {
            Catalog.entries.forEach(packs::bring)
            val model = model()
            val page = MacroCatalogsViewModel(model)
            opens(foods = false, supplements = true)
            val _ = model.openCatalogs()
            assertEquals(listOf(Catalog.FOODS), packs.asked)
            assertEquals(mapOf<Catalog, PackState>(Catalog.FOODS to PackState.Failed), page.said.value)
            opens(foods = false, supplements = true, changed = false)
            val _ = model.openCatalogs()
            assertEquals(listOf(Catalog.FOODS), packs.asked)

            opens(foods = true, supplements = true)
            page.tryAgain(Catalog.FOODS)
            assertEquals(listOf(Catalog.FOODS, Catalog.FOODS), packs.asked)
            assertEquals(3, fake.catalogCalls.size)
            assertEquals(emptyMap(), page.said.value)
        }

    /** They came, and are another list than the one that was open: fetching them again would bring the same, and "didn't arrive" isn't so. */
    @Test
    fun foodsThatWaitForTheNextStartAreNotAskedFor() =
        runTest {
            Catalog.entries.forEach(packs::bring)
            val model = model()
            val page = MacroCatalogsViewModel(model)
            repeat(2) {
                opens(foodsNextTime = true, changed = false)
                val _ = model.openCatalogs()
            }
            assertEquals(listOf(Catalog.SUPPLEMENTS), packs.asked, "The labels are no list that can be read")
            assertEquals(
                mapOf(Catalog.FOODS to PackState.NextTime, Catalog.SUPPLEMENTS to PackState.Failed),
                page.said.value,
            )

            // Once they're no catalog at all, they're asked for as any.
            opens()
            val _ = model.openCatalogs()
            assertEquals(listOf(Catalog.SUPPLEMENTS, Catalog.FOODS), packs.asked)
            assertEquals(PackState.Failed, page.said.value[Catalog.FOODS])
        }

    @Test
    fun oneThatArrivesIsOpenedAtOnce() =
        runTest {
            val model = model()
            val page = MacroCatalogsViewModel(model)
            opens(changed = false)
            val _ = model.openCatalogs()
            packs.say(Catalog.FOODS, PackState.Coming(done = 1, of = 2))
            packs.say(Catalog.FOODS, PackState.PuttingInPlace)
            assertEquals(PackState.PuttingInPlace, page.said.value[Catalog.FOODS])
            assertEquals(1, fake.catalogCalls.size, "Nothing's here yet")

            opens(foods = true)
            packs.bring(Catalog.FOODS)
            assertEquals(sent(foods = "/packs/off.db"), fake.catalogCalls.last())
            assertEquals(2, fake.catalogCalls.size)
            assertEquals(1, model.catalogs.value)
            assertEquals(setOf(Catalog.SUPPLEMENTS), page.said.value.keys)

            opens(changed = true)
            packs.files.clear()
            packs.say(Catalog.FOODS, PackState.Coming(done = 0, of = 2))
            assertEquals(sent(), fake.catalogCalls.last(), "Taken away again, it's let go of")
            assertEquals(3, fake.catalogCalls.size)
        }

    /** The activity's start opens them, and a file that's found by that same look is no arrival. */
    @Test
    fun whatTheFirstLookFindsIsOpenedOnce() =
        runTest {
            val looking = CompletableDeferred<Unit>()
            val model = model()
            packs.files[Catalog.FOODS] = "/packs/off.db"
            packs.say(Catalog.FOODS, PackState.Here)
            assertEquals(emptyList(), fake.catalogCalls, "The app isn't on screen")
            packs.hold = looking
            val opening = launch(dispatcher) { val _ = model.openCatalogs() }
            packs.say(Catalog.FOODS, PackState.PuttingInPlace)
            packs.say(Catalog.FOODS, PackState.Here)
            opens(foods = true)
            looking.complete(Unit)
            opening.join()
            assertEquals(1, fake.catalogCalls.size)
        }

    /** A look that began before one arrived would take it away again if it ended after. */
    @Test
    fun oneLookAtATime() =
        runTest {
            val model = model()
            opens(changed = false)
            val _ = model.openCatalogs()
            val looking = CompletableDeferred<Unit>()
            packs.hold = looking
            val opening = launch(dispatcher) { val _ = model.openCatalogs() }
            packs.hold = null
            opens(changed = false)
            opens(foods = true)
            packs.bring(Catalog.FOODS)
            assertEquals(1, fake.catalogCalls.size)
            looking.complete(Unit)
            opening.join()
            assertEquals(listOf(sent(), sent(), sent(foods = "/packs/off.db")), fake.catalogCalls)
        }

    /** A store that didn't answer says nothing of a file. */
    @Test
    fun aCallThatFailsIsntAFileThatWontOpen() =
        runTest {
            packs.bring(Catalog.FOODS)
            val model = model()
            val page = MacroCatalogsViewModel(model)
            fake.catalogAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            val _ = model.openCatalogs()
            assertEquals(emptyList(), packs.asked)
            assertEquals(emptyMap(), page.said.value)
        }

    /** The page of a store that won't open has a "Try again", and the one behind it would be without its lists for good. */
    @Test
    fun theyreOpenedOnceTheStoreIs() =
        runTest {
            packs.bring(Catalog.FOODS)
            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            val scope = CoroutineScope(dispatcher)
            val model =
                MacroAppModel(
                    fake,
                    { 7L },
                    MutableStateFlow("Europe/Oslo"),
                    {},
                    scope,
                    packs = packs,
                    region = { "NO" },
                )
            val page = MacroCatalogsViewModel(model)
            fake.catalogAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            val _ = model.openCatalogs()
            assertIs<MacroAppState.Failed>(model.state.value)

            fake.statusAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            model.refresh()
            assertEquals(1, fake.catalogCalls.size, "It hasn't opened")
            fake.statusOf = { LogFixtures.STATUS }
            opens(foods = true)
            model.refresh()
            assertIs<MacroAppState.Ready>(model.state.value)
            assertEquals(List(2) { sent(foods = "/packs/off.db") }, fake.catalogCalls)
            assertEquals(setOf(Catalog.SUPPLEMENTS), page.said.value.keys)
            model.refresh()
            assertEquals(2, fake.catalogCalls.size, "Once is enough")
        }

    /** What a build that has none says: the same as ever, without asking anybody. */
    @Test
    fun aBuildWithoutThemHasNone() =
        runTest {
            NoCatalogs.ask(Catalog.FOODS)
            assertEquals(listOf(null, null), Catalog.entries.map { NoCatalogs.path(it) })
            assertEquals(Catalog.entries.associateWith { PackState.NotInThisBuild }, NoCatalogs.states.value)
        }
}
