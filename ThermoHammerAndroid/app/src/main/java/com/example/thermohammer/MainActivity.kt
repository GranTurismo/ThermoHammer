package com.example.thermohammer

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import com.example.thermohammer.engine.StressEngine
import com.example.thermohammer.engine.StressEngineFactory
import com.example.thermohammer.ui.screens.MainScreen
import androidx.lifecycle.ViewModelProvider
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.navigationBars

import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import androidx.lifecycle.Lifecycle
import android.view.WindowManager
import android.content.Intent
import com.android.installreferrer.api.InstallReferrerClient
import com.android.installreferrer.api.InstallReferrerStateListener
import com.example.thermohammer.data.ChallengeLink
import com.example.thermohammer.data.ChallengeStore
import com.example.thermohammer.data.Challenges
import com.example.thermohammer.network.ChallengeSync
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // a light app: dark status and navigation bar icons whatever the phone's own light or dark mode is
        // (the scrim is only for Android versions that can't draw dark icons)
        val scrim = android.graphics.Color.argb(0x66, 0, 0, 0)
        enableEdgeToEdge(
            statusBarStyle = androidx.activity.SystemBarStyle.light(android.graphics.Color.TRANSPARENT, scrim),
            navigationBarStyle = androidx.activity.SystemBarStyle.light(android.graphics.Color.TRANSPARENT, scrim)
        )
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
        }

        val engineFactory = StressEngineFactory(this)
        val engine = ViewModelProvider(this, engineFactory)[StressEngine::class.java]
        lifecycle.addObserver(engine)
        com.example.thermohammer.telemetry.AppTelemetry.init(this, engine.getDeviceModel(), engine.getSocModel())
        // a challenge: the stored one, then one this launch brings (a link) or a fresh install's Play referrer
        ChallengeSync.load(this)
        if (savedInstanceState == null) openChallenge(intent)
        readInstallReferrer()
        // debug builds: `adb shell am start … --es benchFrom video|export` runs the benchmark from that UX test
        if (savedInstanceState == null && applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE != 0)
            intent.getStringExtra("benchFrom")?.let { engine.startBenchmark(it) }
        // test builds: `adb shell am start -n <package>/com.example.thermohammer.MainActivity --es benchOnly gpu,ai` runs
        // just those benchmark sections (the checklist's picker, without the checklist)
        if (savedInstanceState == null && com.example.thermohammer.TestBuild.PROBES)
            intent.getStringExtra("benchOnly")?.let { list ->
                val only = list.split(',').mapNotNull { n -> com.example.thermohammer.engine.BenchSection.entries.firstOrNull { it.name.equals(n.trim(), true) } }.toSet()
                if (only.isNotEmpty()) engine.startBenchmark(only = only)
            }

        // Prevent screen sleep/lock during CPU stress diagnostic runs
        lifecycleScope.launch {
            repeatOnLifecycle(Lifecycle.State.STARTED) {
                engine.state.collect { state ->
                    if (state.isRunning) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                }
            }
        }

        setContent {
            ThermoHammerTheme {
                MainScreen()
            }
        }
    }

    /** singleTask: a challenge link opened while the app runs comes here, not to a second copy of the app. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        openChallenge(intent)
    }

    /** thermohammer://challenge/{runId} — from the run page, its intent:// link, or anywhere else that opens it. */
    private fun openChallenge(intent: Intent?) {
        if (intent?.action != Intent.ACTION_VIEW) return
        val runId = ChallengeLink.parse(intent.dataString) ?: return
        ChallengeSync.open(this, runId, Challenges.SOURCE_LINK)
    }

    /**
     * Once per install: Google Play's install referrer. The run page's Play link carries utm_content=challenge_{runId}, so
     * someone who installs the app to answer a challenge finds it waiting. Never holds up the start; failures are silent,
     * and an unavailable Play service is asked again next start.
     */
    private fun readInstallReferrer() {
        val store = ChallengeStore(this)
        if (store.referrerRead) return
        val app = applicationContext
        val client = try { InstallReferrerClient.newBuilder(app).build() } catch (_: Exception) { return }
        try {
            client.startConnection(object : InstallReferrerStateListener {
                override fun onInstallReferrerSetupFinished(responseCode: Int) {
                    when (responseCode) {
                        InstallReferrerClient.InstallReferrerResponse.OK -> Thread {
                            try {
                                val details = client.installReferrer
                                store.referrerRead = true
                                val runId = ChallengeLink.fromReferrer(details.installReferrer)
                                // a link opened since the install is the newer challenge
                                if (runId != null && ChallengeStore(app).pending() == null) {
                                    val installedAt = details.installBeginTimestampSeconds * 1000
                                    ChallengeSync.open(app, runId, Challenges.SOURCE_REFERRER,
                                        receivedAt = if (installedAt > 0) installedAt else System.currentTimeMillis())
                                }
                            } catch (_: Exception) {
                            } finally {
                                try { client.endConnection() } catch (_: Exception) {}
                            }
                        }.start()
                        // no Play Store, or this build can't ask: there will never be a referrer to read
                        InstallReferrerClient.InstallReferrerResponse.FEATURE_NOT_SUPPORTED,
                        InstallReferrerClient.InstallReferrerResponse.DEVELOPER_ERROR,
                        InstallReferrerClient.InstallReferrerResponse.PERMISSION_ERROR -> {
                            store.referrerRead = true
                            try { client.endConnection() } catch (_: Exception) {}
                        }
                        else -> try { client.endConnection() } catch (_: Exception) {}
                    }
                }

                override fun onInstallReferrerServiceDisconnected() {}
            })
        } catch (_: Exception) {}
    }
}

@Composable
fun ThermoHammerTheme(content: @Composable () -> Unit) {
    // read before the padding below takes the inset: the tab bar paints its background under the navigation bar
    val density = androidx.compose.ui.platform.LocalDensity.current
    val navInset = with(density) { WindowInsets.navigationBars.getBottom(density).toDp() }
    androidx.compose.runtime.CompositionLocalProvider(com.example.thermohammer.ui.theme.LocalNavBarInset provides navInset) {
        MaterialTheme(
            colorScheme = lightColorScheme(
                background = com.example.thermohammer.ui.theme.Forge.bg,
                surface = com.example.thermohammer.ui.theme.Forge.surface,
                onBackground = com.example.thermohammer.ui.theme.Forge.ink0,
                onSurface = com.example.thermohammer.ui.theme.Forge.ink0,
                primary = com.example.thermohammer.ui.theme.Forge.teal
            ),
            content = {
                androidx.compose.foundation.layout.Box(
                    Modifier
                        .fillMaxSize()
                        .background(com.example.thermohammer.ui.theme.Forge.bg)
                        .systemBarsPadding()
                ) {
                    content()
                }
            }
        )
    }
}
