package dev.svindland.stadig.lift.drivecheck

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.lifecycleScope
import com.google.android.gms.auth.api.identity.AuthorizationRequest
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.common.api.ApiException
import com.google.android.gms.common.api.Scope
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.R
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.time.Instant

// A debug tool, not app logic: it exists to prove that two builds with different package ids, under one Cloud
// project, see the same Drive appDataFolder. That is why it speaks REST in Kotlin (and parses with the platform's
// org.json) instead of going through the Swift engine. It is built only into the driveCheckA and driveCheckB
// build types and never reaches a release.

private const val DRIVE_APPDATA_SCOPE = "https://www.googleapis.com/auth/drive.appdata"
private const val UPLOAD_URL = "https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart"
private const val LIST_URL = "https://www.googleapis.com/drive/v3/files?spaces=appDataFolder&fields=files(name)"
private const val BOUNDARY = "stadig-drive-check-boundary"
private const val TIMEOUT_MS = 15_000

/** What a button press found, ready to show. */
private enum class Action { Write, List }

/** The check's one screen: two buttons and what came back. */
class DriveCheckActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            StadigTheme(accent = Ink.lift) {
                DriveCheckScreen()
            }
        }
    }

    @Composable
    private fun DriveCheckScreen() {
        // Saved (a String, a Boolean and an enum, which a Bundle holds), so turning the phone while Google's consent
        // screen is up keeps what was asked for, and the answer still runs it.
        var result by rememberSaveable { mutableStateOf(getString(R.string.drive_check_idle)) }
        var busy by rememberSaveable { mutableStateOf(false) }
        var pending by rememberSaveable { mutableStateOf<Action?>(null) }
        // Not saved: Google's authorize call and a request run in this activity's scope and end with it.
        var working by remember { mutableStateOf(false) }
        // So a screen that comes back busy, with no consent outstanding and nothing running, has nothing on its way:
        // free the buttons and say so. An answer to the consent is handed over before this runs, and starts work.
        LaunchedEffect(Unit) {
            if (busy && pending == null && !working) {
                busy = false
                result = getString(R.string.drive_check_interrupted)
            }
        }

        fun run(
            action: Action,
            token: String,
        ) {
            working = true
            result = getString(R.string.drive_check_working)
            lifecycleScope.launch {
                result = withContext(Dispatchers.IO) { perform(action, token) }
                busy = false
                working = false
            }
        }

        val consent =
            rememberLauncherForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) { outcome ->
                val action = pending
                pending = null
                if (action == null) {
                    // Nothing was waiting for this answer: don't leave the buttons off for it.
                    busy = false
                    return@rememberLauncherForActivityResult
                }
                try {
                    val authorized =
                        Identity
                            .getAuthorizationClient(
                                this,
                            ).getAuthorizationResultFromIntent(outcome.data)
                    val token = authorized.accessToken
                    if (token == null) {
                        result = getString(R.string.drive_check_auth_cancelled)
                        busy = false
                    } else {
                        run(action, token)
                    }
                } catch (e: ApiException) {
                    result = getString(R.string.drive_check_auth_failed, e.message ?: e.statusCode.toString())
                    busy = false
                }
            }

        fun start(action: Action) {
            busy = true
            working = true
            result = getString(R.string.drive_check_authorizing)
            val request =
                AuthorizationRequest
                    .builder()
                    .setRequestedScopes(listOf(Scope(DRIVE_APPDATA_SCOPE)))
                    .build()
            Identity
                .getAuthorizationClient(this)
                .authorize(request)
                .addOnSuccessListener { authorized ->
                    val intent = authorized.pendingIntent
                    val token = authorized.accessToken
                    if (authorized.hasResolution() && intent != null) {
                        pending = action
                        working = false
                        consent.launch(IntentSenderRequest.Builder(intent.intentSender).build())
                    } else if (token != null) {
                        run(action, token)
                    } else {
                        result = getString(R.string.drive_check_auth_cancelled)
                        busy = false
                        working = false
                    }
                }.addOnFailureListener { e ->
                    result = getString(R.string.drive_check_auth_failed, e.message ?: e.javaClass.simpleName)
                    busy = false
                    working = false
                }
        }

        Column(
            Modifier
                .fillMaxSize()
                .background(Ink.ground.resolve())
                .safeDrawingPadding()
                .padding(20.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text(stringResource(R.string.drive_check_title), color = Ink.text.resolve())
            Text(stringResource(R.string.drive_check_package, packageName), color = Ink.text2.resolve())
            Button(
                onClick = { start(Action.Write) },
                enabled = !busy,
                modifier = Modifier.testTag("driveCheck.write"),
            ) {
                Text(stringResource(R.string.drive_check_write))
            }
            Button(onClick = { start(Action.List) }, enabled = !busy, modifier = Modifier.testTag("driveCheck.list")) {
                Text(stringResource(R.string.drive_check_list))
            }
            Text(
                result,
                color = Ink.text.resolve(),
                modifier = Modifier.testTag("driveCheck.result").verticalScroll(rememberScrollState()),
            )
        }
    }

    /** Runs on an IO thread; the answer is the text to show, whatever happened. */
    private fun perform(
        action: Action,
        token: String,
    ): String =
        try {
            when (action) {
                Action.Write -> write(token)
                Action.List -> list(token)
            }
        } catch (e: IOException) {
            getString(R.string.drive_check_network_failed, e.message ?: e.javaClass.simpleName)
        } catch (e: JSONException) {
            // A success whose body isn't Drive's JSON, such as a Wi-Fi sign-in page: org.json's words quote its start.
            getString(R.string.drive_check_unreadable, e.message ?: e.javaClass.simpleName)
        }

    private fun write(token: String): String {
        val name = "marker-$packageName.txt"
        val metadata = JSONObject().put("name", name).put("parents", JSONArray().put("appDataFolder"))
        val body =
            "--$BOUNDARY\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$metadata\r\n" +
                "--$BOUNDARY\r\nContent-Type: text/plain; charset=UTF-8\r\n\r\n$packageName ${Instant.now()}\r\n" +
                "--$BOUNDARY--"
        val connection = open(UPLOAD_URL, token)
        try {
            connection.requestMethod = "POST"
            connection.doOutput = true
            connection.setRequestProperty("Content-Type", "multipart/related; boundary=$BOUNDARY")
            connection.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
            val status = connection.responseCode
            return if (status in 200..299) {
                getString(R.string.drive_check_written, name, status)
            } else {
                failure(connection, status)
            }
        } finally {
            connection.disconnect()
        }
    }

    private fun list(token: String): String {
        val connection = open(LIST_URL, token)
        try {
            val status = connection.responseCode
            if (status !in 200..299) return failure(connection, status)
            val files = JSONObject(connection.inputStream.bufferedReader().use { it.readText() }).optJSONArray("files")
            val names = List(files?.length() ?: 0) { files?.getJSONObject(it)?.optString("name").orEmpty() }.sorted()
            return if (names.isEmpty()) {
                getString(R.string.drive_check_none)
            } else {
                getString(R.string.drive_check_listed, names.joinToString("\n"))
            }
        } finally {
            connection.disconnect()
        }
    }

    /** The token goes in this header and nowhere else: not a URL, not a log, not the screen. */
    private fun open(
        url: String,
        token: String,
    ): HttpURLConnection {
        val connection = URL(url).openConnection() as HttpURLConnection
        connection.connectTimeout = TIMEOUT_MS
        connection.readTimeout = TIMEOUT_MS
        connection.setRequestProperty("Authorization", "Bearer $token")
        return connection
    }

    private fun failure(
        connection: HttpURLConnection,
        status: Int,
    ): String {
        val raw =
            connection.errorStream
                ?.bufferedReader()
                ?.use { it.readText() }
                .orEmpty()
        val message =
            try {
                JSONObject(raw).getJSONObject("error").optString("message", raw)
            } catch (_: JSONException) {
                raw
            }
        return getString(
            R.string.drive_check_http_failed,
            status,
            message.ifBlank { connection.responseMessage.orEmpty() },
        )
    }
}
