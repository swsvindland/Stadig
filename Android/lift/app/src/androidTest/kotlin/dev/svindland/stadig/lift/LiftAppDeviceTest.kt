package dev.svindland.stadig.lift

import android.database.sqlite.SQLiteDatabase
import android.system.Os
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.lift.core.LiftApp
import dev.svindland.stadig.lift.shared.ActivityDraftView
import dev.svindland.stadig.lift.shared.ActivityRequest
import dev.svindland.stadig.lift.shared.AppStatus
import dev.svindland.stadig.lift.shared.CheckInDraftView
import dev.svindland.stadig.lift.shared.CheckInRequest
import dev.svindland.stadig.lift.shared.DockKind
import dev.svindland.stadig.lift.shared.FinishRequest
import dev.svindland.stadig.lift.shared.InjuredPartView
import dev.svindland.stadig.lift.shared.InjuryChangeView
import dev.svindland.stadig.lift.shared.InjuryDraftView
import dev.svindland.stadig.lift.shared.LifeModeDraftView
import dev.svindland.stadig.lift.shared.LifeModeRequest
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiveSessionScreen
import dev.svindland.stadig.lift.shared.OnboardingAnswers
import dev.svindland.stadig.lift.shared.OnboardingRequest
import dev.svindland.stadig.lift.shared.OnboardingScreen
import dev.svindland.stadig.lift.shared.PhotoRequest
import dev.svindland.stadig.lift.shared.Rating
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RecordRequest
import dev.svindland.stadig.lift.shared.RefusedNumber
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.RowState
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.lift.shared.SetKind
import dev.svindland.stadig.lift.shared.TakesFiles
import dev.svindland.stadig.lift.shared.TodayRequest
import dev.svindland.stadig.lift.shared.TypedText
import dev.svindland.stadig.sharing.PeerFiles
import dev.svindland.stadig.sharing.PeerReading
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.DeviceZone
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.SwiftThread
import dev.svindland.stadig.swift.swiftCall
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.UUID

/**
 * Stadig Lift's app model in the app's own process: the real `LiftApp` over a file of its own in noBackupFilesDir
 * (deleted afterwards, so the app's lift.sqlite is never touched), through the real bridge. It is the device-side check
 * of what Swift's tests show on the Mac: onboarding saved and read back, Foundation's locale data and number parsing on
 * Android's Foundation, a bad request reported as invalid input, and a newer app's file refused and left alone.
 */
@RunWith(AndroidJUnit4::class)
class LiftAppDeviceTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val file = File(context.noBackupFilesDir, "lift-app-test-${UUID.randomUUID()}.sqlite")

    /**
     * A folder of this test's own, for the tests that run a session: Swift keeps the live session's file beside the store, under
     * one name, so a store in noBackupFilesDir itself would share it with the app and with every other test.
     */
    private val folder = File(context.noBackupFilesDir, "lift-session-test-${UUID.randomUUID()}")
    private val sessionFile = File(folder, "lift.sqlite")

    /** The files shared with Stadig Macro, which every handle here has of its own too: the app's are what it serves. */
    private val shared = File(folder, "shared")

    /** The zone the process had when the test began, which a test that changes the phone's zone puts back. */
    private var zoneBefore: String? = null

    @Before
    fun noteTheZone() {
        // The process's first check asks Swift for it, and waits for the library to load; none has a zone before that.
        runBlocking { DeviceZone.check().join() }
        zoneBefore = DeviceZone.zone.value
    }

    @After
    fun putTheZoneBackAndDeleteTheFile() {
        zoneBefore?.let { runBlocking { DeviceZone.apply(it) } }
        for (suffix in listOf("", "-wal", "-shm", "-journal")) File(file.path + suffix).delete()
        folder.deleteRecursively()
    }

    private fun sessionBridge() =
        RealLiftAppBridge(sessionFile.path, shared.path, inMemory = false).also {
            folder.mkdirs()
        }

    /** Onboards a fresh store, so there is a block to start a session of. */
    private suspend fun onboard(bridge: RealLiftAppBridge) {
        val welcome = bridge.onboarding(request("welcome", localeID = "en-US"), NOW, OSLO).ok()
        bridge.completeOnboarding(welcome.answers.copy(goals = listOf("stronger")), NOW, OSLO).ok()
    }

    /**
     * Starts the session and logs sets (skipping each rest) until its first work set is in: a session with nothing logged
     * finishes into nothing.
     */
    private suspend fun startAndLogSome(
        bridge: RealLiftAppBridge,
        startMillis: Long,
        zone: String,
    ): Reached {
        var screen = bridge.session(SessionRequest.of(SessionActions.START), startMillis, zone).ok()
        val id = checkNotNull(screen.live) { "No session started" }.id
        var minute = 1L
        var worked = false
        while (!worked && minute < MAX_SETS) {
            val logger = checkNotNull(screen.live?.dock?.logger) { "The session is on a set" }
            worked = logger.kind != SetKind.Warmup
            val log = SessionRequest.of(SessionActions.LOG, setID = logger.setID, rating = Rating.JustRight.raw)
            screen = bridge.session(log, startMillis + minute++ * MINUTE, zone).ok()
            if (screen.live?.dock?.kind == DockKind.Rest) {
                screen =
                    bridge
                        .session(
                            SessionRequest.of(SessionActions.REST_SKIP),
                            startMillis + minute++ * MINUTE,
                            zone,
                        ).ok()
            }
        }
        assertTrue("No work set was logged", worked && (screen.live?.progress ?: 0.0) > 0.0)
        return reached(screen)
    }

    /** What the person sees of where they are: the session, the set in front, how far along, and each row's state. */
    private data class Reached(
        val id: String,
        val setId: String?,
        val progress: Double,
        val rows: List<Pair<String, RowState>>,
    ) {
        val loggedRows get() = rows.filter { it.second == RowState.Logged }
    }

    private fun reached(screen: LiveSessionScreen): Reached {
        val live = checkNotNull(screen.live) { "No session" }
        val rows =
            live.focus
                ?.sets
                .orEmpty()
                .map { it.setID to it.state }
        return Reached(live.id, live.dock.logger?.setID, live.progress, rows)
    }

    @Test
    fun theAppPointsTMPDIRAtItsCache() {
        // Read on SwiftThread, where every setenv after the first runs: Bionic's getenv elsewhere can race it.
        val tmpdir = runBlocking { withContext(SwiftThread.dispatcher) { Os.getenv("TMPDIR") } }
        assertEquals(context.cacheDir.path, tmpdir)
        assertTrue("$tmpdir isn't a folder", File(tmpdir).isDirectory)
    }

    @Test
    fun aSessionSurvivesANewHandle() =
        runBlocking {
            val first = sessionBridge()
            val before =
                try {
                    onboard(first)
                    startAndLogSome(first, START, OSLO)
                } finally {
                    close(first)
                }
            val second = sessionBridge()
            try {
                // The live file brings the session back on a handle that has made no write: the same session, the same set in
                // front, the same progress, and the sets already logged still logged.
                val shown = second.session(SessionRequest.of(SessionActions.SHOW), START + 5 * MINUTE, OSLO).ok()
                assertEquals(before, reached(shown))
                assertTrue("Nothing was logged", before.loggedRows.isNotEmpty() || before.progress > 0.0)
            } finally {
                close(second)
            }
        }

    @Test
    fun aSessionFinishedInTokyoStaysOnItsDayOnALosAngelesPhone() =
        runBlocking {
            // 2026-06-09 20:00 UTC: already the 10th in Tokyo, still the 9th in Los Angeles.
            assertEquals("America/Los_Angeles", DeviceZone.apply("America/Los_Angeles"))
            val bridge = sessionBridge()
            try {
                onboard(bridge)
                val id = startAndLogSome(bridge, TOKYO_START, "Asia/Tokyo").id
                val finished =
                    bridge
                        .finishSession(
                            FinishRequest(id, 3, 3, emptyList(), TOKYO_START + HOUR),
                            TOKYO_START + HOUR,
                            "Asia/Tokyo",
                        ).ok()
                assertEquals(id, finished.summaryID)
                val summary = bridge.summary(id, TOKYO_START + 2 * HOUR, "America/Los_Angeles").ok()
                assertEquals("2026-06-10", summary.day)
            } finally {
                close(bridge)
            }
        }

    @Test
    fun reopeningKeepsAFinishedSession() =
        runBlocking {
            val first = sessionBridge()
            val id =
                try {
                    onboard(first)
                    val id = startAndLogSome(first, START, OSLO).id
                    assertEquals(
                        id,
                        first
                            .finishSession(
                                FinishRequest(id, 3, 3, emptyList(), START + HOUR),
                                START + HOUR,
                                OSLO,
                            ).ok()
                            .summaryID,
                    )
                    id
                } finally {
                    close(first)
                }
            val second = sessionBridge()
            try {
                // No session is running on the new handle, and the finished one's summary reads from the store.
                assertEquals(
                    null,
                    second.session(SessionRequest.of(SessionActions.SHOW), START + 2 * HOUR, OSLO).ok().live,
                )
                assertEquals(id, second.summary(id, START + 2 * HOUR, OSLO).ok().id)
            } finally {
                close(second)
            }
        }

    @Test
    fun aCommaLoadReadsOnTheDevice() =
        runBlocking {
            val bridge = sessionBridge()
            try {
                onboard(bridge)
                val started = bridge.session(SessionRequest.of(SessionActions.START), START, OSLO).ok()
                val setId = checkNotNull(started.live?.dock?.logger) { "The session opens on a set" }.setID
                val request = SessionRequest.of(SessionActions.TYPE_LOAD, setID = setId, text = "82,5")
                val typed =
                    bridge
                        .session(request, START + MINUTE, OSLO)
                        .ok()
                        .live
                        ?.dock
                        ?.logger
                assertEquals(emptyList<RefusedNumber>(), typed?.refused)
                assertEquals(
                    82.5,
                    typed?.load?.amount ?: Double.NaN,
                    0.0,
                )
            } finally {
                close(bridge)
            }
        }

    @Test
    fun onboardingEndToEnd() =
        runBlocking {
            val bridge = RealLiftAppBridge(file.path, shared.path, inMemory = false)
            val status =
                try {
                    assertEquals(
                        AppStatus(onboarded = false, revision = 0, summary = null, today = TODAY),
                        bridge.status(NOW, OSLO).ok(),
                    )
                    val welcome = bridge.onboarding(request("welcome", localeID = "en-US"), NOW, OSLO).ok()
                    val answers = welcome.answers.copy(goals = listOf("stronger"))
                    val done = bridge.completeOnboarding(answers, NOW, OSLO).ok()
                    assertTrue(done.onboarded)
                    assertEquals(TODAY, done.today)
                    assertTrue("Swift wrote nothing", done.revision > 0)
                    assertEquals(done, bridge.status(NOW, OSLO).ok())
                    done
                } finally {
                    close(bridge)
                }

            val reopened = RealLiftAppBridge(file.path, shared.path, inMemory = false)
            try {
                val again = reopened.status(NOW, OSLO).ok()
                assertTrue(again.onboarded)
                // A new handle counts its own writes from 0.
                assertEquals(0L, again.revision)
                assertEquals(status.today, again.today)
                // Finishing again over a store that is set up still answers onboarded (Swift makes no second block).
                val answers = reopened.onboarding(request("welcome", localeID = "en-US"), NOW, OSLO).ok().answers
                assertTrue(reopened.completeOnboarding(answers, NOW, OSLO).ok().onboarded)
            } finally {
                close(reopened)
            }
        }

    /** A file crosses as the bytes it is, and is read once it's in. What this app writes itself is told of, and what it took in isn't. */
    @Test
    fun sharedFilesCrossAndOwnWritesAreTold() =
        runBlocking {
            // Somebody else's setup, an hour on: its profile is the later one.
            val others = File(folder, "others")
            val theirs = RealLiftAppBridge(sessionFile.path, others.path, inMemory = false).also { folder.mkdirs() }
            try {
                val welcome = theirs.onboarding(request("welcome", localeID = "en-US"), NOW + HOUR, OSLO).ok()
                theirs.completeOnboarding(welcome.answers.copy(goals = listOf("leaner")), NOW + HOUR, OSLO).ok()
            } finally {
                close(theirs)
            }
            val profile = File(others, "core/profile.json").readBytes()

            var told = 0
            val bridge = RealLiftAppBridge(file.path, shared.path, inMemory = false, wroteShared = { told += 1 })
            try {
                onboard(bridge)
                assertTrue("Setup writes the profile", told > 0)
                val before = bridge.status(NOW, OSLO).ok()
                val byThen = told
                assertFalse(bridge.takeShared("core/profile.json", byteArrayOf(-1, 0, 123), NOW).ok())
                assertEquals(before, bridge.readShared(NOW, OSLO).ok())
                assertTrue(bridge.takeShared("core/profile.json", profile, NOW).ok())
                assertArrayEquals(profile, File(shared, "core/profile.json").readBytes())
                assertEquals("Taken as it came", byThen, told)
                assertTrue(bridge.readShared(NOW + HOUR, OSLO).ok().revision > before.revision)
            } finally {
                close(bridge)
            }
        }

    /**
     * The backup has a plan of Stadig Macro's from a phone whose clock was years ahead: of two the later stays, so only one with such a date
     * gets in the place of Macro's. Its own hasn't changed since it was handed over, and nothing but the restore says that it's to come
     * again.
     */
    @Test
    fun macrosPlanComesBackOverABackups() =
        runBlocking {
            folder.mkdirs()
            val old = RealLiftAppBridge(sessionFile.path, File(folder, "others").path, inMemory = false)
            val backup =
                try {
                    onboard(old)
                    assertTrue(old.takeShared(PLAN, plan("cut", NOW + 1_500 * DAY), NOW).ok())
                    old.makeBackup(File(folder, "backup").path, NOW, OSLO).ok()
                } finally {
                    close(old)
                }

            val answers = MutableStateFlow(true)
            val macro =
                object : PeerFiles {
                    override fun isThere() = true

                    override suspend fun read(): PeerReading {
                        answers.first { it }
                        return PeerReading.Files(mapOf(PLAN to plan("leanBulk", NOW)))
                    }

                    override fun changes(): Flow<Unit> = emptyFlow()
                }
            val here = File(shared, PLAN)
            val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
            val bridge = RealLiftAppBridge(file.path, shared.path, inMemory = false)
            onboard(bridge)
            val zone = MutableStateFlow(OSLO)
            val link = { take: TakesFiles -> MacroOnThisPhone(macro, take, scope) }
            val model =
                withContext(Dispatchers.Main) {
                    LiftAppModel(bridge, { NOW }, zone, {}, scope, RestAlarm.None, { true }, linkToMacro = link)
                }
            try {
                withTimeout(WAIT) { while (!here.exists()) delay(50) }
                assertArrayEquals(plan("leanBulk", NOW), here.readBytes())
                answers.value = false
                val restored = withContext(Dispatchers.Main) { model.restoreBackup(backup.path) }.ok()
                assertEquals(null, restored.refused)
                assertEquals("The backup's is the later", "cut", phaseIn(here))
                answers.value = true
                withTimeout(WAIT) { while (phaseIn(here) != "leanBulk") delay(50) }
            } finally {
                withContext(Dispatchers.Main) { model.close() }
                scope.cancel()
            }
        }

    /** A plan as Stadig Macro writes it. */
    private fun plan(
        phase: String,
        at: Long,
    ) = """{"schemaVersion":1,"writtenBy":"macroTrack","writtenAt":$at,"payload":{"days":[],"maintenanceKcal":2600,
        |"phase":{"kind":"$phase","ratePerWeek":0,"source":"macroTrack"},"updated":$at}}
        """.trimMargin().toByteArray()

    /** By what it says and not its bytes: what's restored is written anew. */
    private fun phaseIn(file: File): String =
        JSONObject(file.readText()).getJSONObject("payload").getJSONObject("phase").getString("kind")

    @Test
    fun theLocaleSetsTheUnitsOnTheDevice() =
        runBlocking {
            val bridge = RealLiftAppBridge(file.path, shared.path, inMemory = true)
            try {
                val us = bridge.onboarding(request("body", localeID = "en-US"), NOW, OSLO).ok()
                assertEquals("lb", us.answers.weightUnit)
                val norway = bridge.onboarding(request("body", localeID = "nb-NO"), NOW, OSLO).ok()
                assertEquals("kg", norway.answers.weightUnit)

                // Foundation's number parsing on Android: a decimal comma reads in Norwegian, and as kilograms.
                val typed =
                    bridge
                        .onboarding(
                            request(
                                "body",
                                localeID = "nb-NO",
                                answers = norway.answers,
                                typed = TypedText("bodyweight", "80,5"),
                            ),
                            NOW,
                            OSLO,
                        ).ok()
                assertFalse(typed.typedInvalid)
                assertEquals(80.5, typed.answers.bodyweightKg ?: Double.NaN, 0.0)
                assertEquals(80.5, typed.shown.bodyweight ?: Double.NaN, 0.0)

                // A thousands separator isn't a year.
                val year =
                    bridge
                        .onboarding(
                            request(
                                "body",
                                localeID = "nb-NO",
                                answers = norway.answers,
                                typed = TypedText("birthYear", "1,992"),
                            ),
                            NOW,
                            OSLO,
                        ).ok()
                assertTrue(year.typedInvalid)
                assertEquals(null, year.answers.birthYear)
            } finally {
                close(bridge)
            }
        }

    @Test
    fun typedNumbersAreReadWholeOnTheDevice() =
        runBlocking {
            val bridge = RealLiftAppBridge(file.path, shared.path, inMemory = true)
            try {
                val kilograms = bridge.onboarding(request("body", localeID = "nb-NO"), NOW, OSLO).ok().answers

                suspend fun typed(
                    locale: String,
                    field: String,
                    text: String,
                ): OnboardingScreen {
                    val typedText = TypedText(field, text)
                    val asked = request("body", localeID = locale, answers = kilograms, typed = typedText)
                    return bridge.onboarding(asked, NOW, OSLO).ok()
                }

                // Either decimal mark reads as the one decimal mark, in either locale.
                val point = typed("nb-NO", "bodyweight", "80.5")
                assertFalse(point.typedInvalid)
                assertEquals("nb-NO 80.5", 80.5, point.answers.bodyweightKg ?: Double.NaN, 0.0)
                val comma = typed("en-US", "bodyweight", "80,5")
                assertFalse(comma.typedInvalid)
                assertEquals("en-US 80,5", 80.5, comma.answers.bodyweightKg ?: Double.NaN, 0.0)

                // Another script's digits and decimal mark read the same.
                val arabic = typed("en-US", "bodyweight", "٨٠٫٥")
                assertFalse(arabic.typedInvalid)
                assertEquals("en-US ٨٠٫٥", 80.5, arabic.answers.bodyweightKg ?: Double.NaN, 0.0)

                // Whatever follows the number is refused, not dropped.
                val units = typed("en-US", "bodyweight", "80kg")
                assertTrue(units.typedInvalid)
                assertEquals(null, units.answers.bodyweightKg)
                val year = typed("en-US", "birthYear", "1,992")
                assertTrue(year.typedInvalid)
                assertEquals(null, year.answers.birthYear)
            } finally {
                close(bridge)
            }
        }

    /**
     * Today's tap and its three sheets over the real bridge: each opened, changed where there's a rule of Swift's to see, and saved,
     * with what it saved read back.
     */
    @Test
    fun todaysAnswerAndItsSheetsCrossTheBridge() =
        runBlocking {
            val bridge = RealLiftAppBridge(file.path, shared.path, inMemory = true)
            try {
                onboard(bridge)
                var revision = bridge.status(NOW, OSLO).ok().revision

                fun assertSaved(
                    what: String,
                    done: AppStatus?,
                ) {
                    val now = checkNotNull(done) { "$what wasn't saved" }.revision
                    assertTrue("$what saved nothing", now > revision)
                    revision = now
                }

                suspend fun today() = bridge.today(null, NOW, OSLO).ok()

                val putAway =
                    TodayRequest(
                        action = "putAway",
                        rooms = null,
                        week = "2026-11-30",
                        sessionID = null,
                        effort = null,
                        recovered = null,
                        recurringID = null,
                        day = null,
                        went = null,
                        actionID = null,
                    )
                assertSaved("The week put away", bridge.todayAnswer(putAway, NOW, OSLO).ok())

                // An injury can't be saved until it says where, and its note crosses as it was written.
                suspend fun lifeMode(
                    action: String,
                    draft: LifeModeDraftView?,
                    change: InjuryChangeView? = null,
                    query: String? = null,
                ) = bridge
                    .lifeMode(LifeModeRequest(action, null, "injury", draft, moved = null, change, query), NOW, OSLO)
                    .ok()
                val injury = lifeMode("show", null)
                assertFalse(injury.canSave)
                val knee =
                    InjuryDraftView(
                        parts = listOf(InjuredPartView("knee", "left")),
                        severity = "mild",
                        note = "Gikk på – 膝",
                        changes = emptyList(),
                    )
                val hurt = lifeMode("show", injury.draft.copy(injury = knee))
                assertTrue(hurt.canSave && (hurt.setAside ?: 0) > 0)
                // A tap in its list changes the draft alone, whatever case the search is in.
                val listed = checkNotNull(lifeMode("show", hurt.draft, query = "SQUAT").exercises)
                val squat = listed.first { it.out }.exerciseID
                val tap = InjuryChangeView(squat, out = false)
                val allowed = lifeMode("show", hurt.draft, change = tap, query = "SQUAT").draft
                assertEquals(knee.copy(changes = listOf(tap)), allowed.injury)
                assertSaved("The injury", lifeMode("save", allowed).done)
                val banner = today().banners.single()
                assertEquals(hurt.draft.id, banner.id)
                val stored =
                    LifeModeRequest(
                        "show",
                        banner.id,
                        choice = null,
                        draft = null,
                        moved = null,
                        change = null,
                        query = "SQUAT",
                    )
                val again = bridge.lifeMode(stored, NOW, OSLO).ok()
                // What was tapped is the injury's own by now, and no change to it.
                assertEquals(knee, again.draft.injury)
                assertEquals(false, again.exercises?.single { it.exerciseID == squat }?.out)
                // The exercise's own page says what the injury does.
                val page = bridge.exercise(squat, NOW, OSLO).ok()
                assertEquals(listOf(banner.id to false), page.standing?.injuries?.map { it.periodID to it.out })

                // "Log something else" starts on the Sunday evening of the week it's asked from, in the zone's own time.
                suspend fun activity(
                    save: Boolean,
                    draft: ActivityDraftView?,
                ) = bridge.activity(ActivityRequest(save, null, null, "2026-11-30", draft), NOW, OSLO).ok()
                val opened = activity(false, null)
                assertEquals(SUNDAY_EVENING, opened.draft.startMillis)
                val run = opened.draft.copy(type = "running", startMillis = NOW - HOUR, intensity = 9)
                val saved = activity(true, run)
                assertEquals("allOut", saved.effort)
                assertSaved("The run", saved.done)
                assertEquals(listOf(run.id), today().logged.map { it.id })

                // The check-in's number, in two scripts, which another benchmark doesn't keep; and the benchmark it was for is the one it opens on next.
                suspend fun checkIn(
                    draft: CheckInDraftView?,
                    save: Boolean = false,
                    text: String? = null,
                ) = bridge
                    .checkIn(
                        CheckInRequest(
                            save,
                            changed = text?.let { "value" },
                            test = null,
                            text = text,
                            benchmark = text?.let { draft?.benchmark },
                            draft = draft,
                        ),
                        NOW,
                        OSLO,
                    ).ok()
                val floors = checkIn(checkIn(null).draft, text = "80")
                assertEquals("stairs10min", floors.draft.enteredFor)
                assertEquals(80.0, floors.draft.benchmarkValue ?: Double.NaN, 0.0)
                var ride = checkIn(floors.draft.copy(benchmark = "bike12min"))
                assertEquals("80 floors aren't 80 metres", null, ride.draft.benchmarkValue)
                for (text in listOf("5400,5", "٥٤٠٠٫٥")) {
                    ride = checkIn(ride.draft.copy(benchmarkValue = null), text = text)
                    assertEquals(text, 5400.5, ride.draft.benchmarkValue ?: Double.NaN, 0.0)
                }
                assertTrue(ride.draft.recordTime && ride.canSave && !ride.benchmarkRefused)
                assertSaved("The check-in", checkIn(ride.draft, save = true).done)
                assertEquals("bike12min", checkIn(null).draft.benchmark)
            } finally {
                close(bridge)
            }
        }

    /** The only bytes that cross the bridge: half a megabyte there and back, every value a byte has among them, and again from the file. */
    @Test
    fun aPhotoCrossesByteForByte() =
        runBlocking {
            val jpeg = ByteArray(PHOTO_BYTES) { (it * 31 + it / 256).toByte() }
            val photo = PhotoRequest(id = UUID.randomUUID().toString().uppercase(), pose = "side")
            val first = RealLiftAppBridge(file.path, shared.path, inMemory = false)
            val added = first.addPhoto(photo, jpeg, NOW, OSLO).ok()
            assertArrayEquals(jpeg, first.photo(photo.id).ok())
            // Its answer lost, it's sent again, and kept once.
            assertEquals(added, first.addPhoto(photo, ByteArray(3), NOW + MINUTE, OSLO).ok())
            close(first)

            val second = RealLiftAppBridge(file.path, shared.path, inMemory = false)
            val screen = second.photos(NOW + MINUTE, OSLO).ok()
            val kept = screen.photos.single()
            assertEquals(Triple(photo.id, TODAY, "side"), Triple(kept.id, kept.day, kept.pose))
            assertArrayEquals(jpeg, second.photo(photo.id).ok())
            assertTrue(second.recordAnswer(RecordRequest("delete", "photo", photo.id), NOW + MINUTE, OSLO).ok().done)
            assertEquals(0, second.photo(photo.id).ok().size)
            val none = second.addPhoto(photo.copy(id = UUID.randomUUID().toString()), ByteArray(0), NOW, OSLO)
            assertEquals(BridgeProblem.InvalidInput, (none as BridgeResult.Failed).problem)
            close(second)
        }

    @Test
    fun badRequestIsInvalidInput() =
        runBlocking {
            // The bridge sends typed answers, so a bad request goes to LiftApp directly, through the same swiftCall.
            val app = SwiftHandle(open = { arena -> LiftApp.init(file.path, shared.path, true, arena) })
            try {
                val result = swiftCall("LiftAppDeviceTest") { app.use { it.completeOnboarding("{", NOW, OSLO) } }
                assertEquals(BridgeResult.Failed(BridgeProblem.InvalidInput), result)
            } finally {
                withContext(SwiftThread.dispatcher) { app.close() }
            }
        }

    @Test
    fun aNewerFileIsReportedNotOpened() =
        runBlocking {
            // A newer Stadig Lift's file, made with the platform's own SQLite (test code only).
            SQLiteDatabase.openOrCreateDatabase(file, null).use { it.version = 2 }
            val before = file.readBytes()

            val bridge = RealLiftAppBridge(file.path, shared.path, inMemory = false)
            try {
                assertEquals(BridgeResult.Failed(BridgeProblem.NewerData), bridge.status(NOW, OSLO))
                // Asking again fails the same way, and the file is as it was.
                assertEquals(BridgeResult.Failed(BridgeProblem.NewerData), bridge.status(NOW, OSLO))
            } finally {
                close(bridge)
            }
            assertEquals(before.size.toLong(), file.length())
            assertArrayEquals(before, file.readBytes())
        }

    private fun request(
        step: String,
        localeID: String,
        answers: OnboardingAnswers? = null,
        typed: TypedText? = null,
    ) = OnboardingRequest(
        step = step,
        move = 0,
        answers = answers,
        typed = typed,
        healthAvailable = false,
        localeID = localeID,
    )

    private suspend fun close(bridge: RealLiftAppBridge) = withContext(SwiftThread.dispatcher) { bridge.close() }

    /** Every result must be Ok: a Failed is Swift saying no, or its JSON failing to decode (the bridge logs why). */
    private fun <T> BridgeResult<T>.ok(): T =
        when (this) {
            is BridgeResult.Ok -> value
            is BridgeResult.Failed -> error("A call into Swift failed: $problem")
        }

    private companion object {
        /** 12 December 2026, 10:00 in Oslo. */
        const val NOW = 1_797_066_000_000L
        const val OSLO = "Europe/Oslo"
        const val START = 1_797_066_000_000L

        /** Sunday 6 December 2026, 18:00 in Oslo. */
        const val SUNDAY_EVENING = 1_796_576_400_000L

        /** 2026-06-09 20:00 UTC. */
        const val TOKYO_START = 1_781_035_200_000L
        const val MINUTE = 60_000L
        const val MAX_SETS = 20L
        const val HOUR = 3_600_000L
        const val DAY = 24 * HOUR
        const val WAIT = 30_000L
        const val PLAN = "apps/macroTrack/nutrition.json"
        const val PHOTO_BYTES = 500_000
        const val TODAY = "2026-12-12"
    }
}
