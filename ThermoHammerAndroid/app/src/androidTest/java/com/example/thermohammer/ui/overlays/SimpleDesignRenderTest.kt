package com.example.thermohammer.ui.overlays

import android.graphics.Bitmap
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.LocalDensity
import com.example.thermohammer.data.MyRuns
import com.example.thermohammer.data.ReadyLine
import com.example.thermohammer.ui.kit.KitIcons
import com.example.thermohammer.ui.kit.KitTabBar
import com.example.thermohammer.ui.screens.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.example.thermohammer.ThermoHammerTheme
import com.example.thermohammer.data.BenchmarkRecord
import com.example.thermohammer.network.ModelStatsDto
import com.example.thermohammer.network.ScoreSpreadDto
import com.example.thermohammer.ui.theme.Forge
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.io.FileOutputStream

/**
 * The simpler design's screens drawn with sample data at 390 x 844 dp (the design's size), at a 360 dp width with the
 * largest font scale, into the app's external files dir (result_*.png, heat_*.png, running_*.png). Not shipped: androidTest only.
 */
@RunWith(AndroidJUnit4::class)
class SimpleDesignRenderTest {

    @get:Rule val rule = createComposeRule()

    private val record = BenchmarkRecord(id = "sample", timestamp = System.currentTimeMillis() - 3_600_000, version = 5, score = 14820,
        test1Fps = 58.0, test1LowFps = 41.0, test1Points = 1800, test2Fps = 44.0, test2LowFps = 30.0, test2Points = 1900,
        gpuScore = 3700, uxScore = 2400, cpuScore = 4450, memScore = 2500, aiScore = 1770, gpuName = "Mali-G715", validityFlags = 0,
        submitted = true, osVersion = "16", deviceModel = "Samsung Galaxy A55 5G")

    private val stats = ModelStatsDto("Galaxy A55 5G", 86, ScoreSpreadDto(14410, 13900, 15300, 16800),
        mapOf("cpu" to 4300, "mem" to 2600, "gpu" to 3600, "ux" to 2300, "ai" to 1700), null, null)

    /** [h] up to 1400 dp fits (drawn at density 2, so a whole scrolled page shows in one picture). */
    private fun shot(name: String, w: Int, h: Int, fontScale: Float = 1f, content: @androidx.compose.runtime.Composable () -> Unit) {
        rule.setContent {
            CompositionLocalProvider(LocalDensity provides Density(2f, fontScale)) {
                ThermoHammerTheme { Box(Modifier.size(w.dp, h.dp).background(Forge.bg)) { content() } }
            }
        }
        rule.waitForIdle()
        val root = rule.onRoot().captureToImage().asAndroidBitmap()
        val bmp = Bitmap.createBitmap(root, 0, 0, minOf(root.width, w * 2), minOf(root.height, h * 2))
        val app = InstrumentationRegistry.getInstrumentation().targetContext
        FileOutputStream(File(app.getExternalFilesDir(null), "$name.png")).use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    private fun result(r: BenchmarkRecord, s: ModelStatsDto?, onBoard: Boolean, submitting: Boolean = false, autoSend: Boolean = true,
                       online: Boolean = true): @androidx.compose.runtime.Composable () -> Unit = {
        BenchmarkResultOverlay(result = null, record = r, deviceName = "Galaxy A55 5G", history = listOf(r), recordId = r.id, osVersion = "16",
            isNetworkConnected = online, isSubmitting = submitting, onBoard = onBoard, rank = null, submitError = null,
            challengeable = onBoard, onSubmit = {}, onCopyReport = {}, onDismiss = {}, onShare = {}, onSeeRankings = {},
            shownName = "Galaxy A55 5G", autoSend = autoSend, onChangeSharing = {}, modelStats = s)
    }

    @Test fun resultNormal() = shot("result_normal", 390, 844, content = result(record, stats, onBoard = true))
    @Test fun resultSmallBig() = shot("result_360_large", 360, 740, fontScale = 1.5f, content = result(record, stats, onBoard = true))
    @Test fun resultSending() = shot("result_sending", 390, 844, content = result(record.copy(submitted = false), stats, onBoard = false, submitting = true))
    @Test fun resultOffline() = shot("result_offline", 390, 844, content = result(record.copy(submitted = false), null, onBoard = false, online = false))
    @Test fun resultNotSent() = shot("result_notsent", 390, 844, content = result(record.copy(submitted = false), stats, onBoard = false, autoSend = false))
    @Test fun resultBelow() = shot("result_below", 390, 844, content = result(record.copy(score = 11900, submitted = false, validityFlags = 4), stats, onBoard = false, autoSend = false))

    // ── Heat test result: a 20 minute run at 1 sample a second, full speed to 8 minutes, then easing down ──
    private fun stamps(endPct: Double, slowAtSec: Int = 480, total: Int = 1200) = List(total) { t ->
        val p = if (t < slowAtSec) 100.0 - 0.01 * t else (100.0 - 0.01 * slowAtSec) - (100.0 - 0.01 * slowAtSec - endPct) *
            Math.sqrt((t - slowAtSec).toDouble() / (total - slowAtSec))
        com.example.thermohammer.engine.StampV2(tNs = t * 1_000_000_000L, ipsTotal = (p * 10).toLong(),
            battTempMilliC = 31_000 + t * 12, cpuTempMilliC = 35_000 + t * 15)
    }

    private fun heat(kept: Float, endPct: Double, slowAt: Int = 480, flags: Int = 0, success: String? = null, online: Boolean = true,
                     submitting: Boolean = false): @androidx.compose.runtime.Composable () -> Unit = {
        com.example.thermohammer.ui.overlays.StressResultScreen(
            model = "Galaxy A55 5G", testDuration = com.example.thermohammer.engine.TestDuration.MINUTES_15,
            stressMode = com.example.thermohammer.engine.StressMode.CPU, threading = com.example.thermohammer.engine.StressThreadingType.MULTI,
            card = com.example.thermohammer.engine.Scorecard(baselineIps = 1000.0, deliveredCapacity = kept, sustainedRatio = kept - 3,
                throttleOnsetSec = slowAt, validityFlags = flags), finalStability = kept,
            stamps = stamps(endPct, slowAt), baselineIps = 1000.0, initialBatteryLevel = 80, finalBatteryLevel = 71,
            isNetworkConnected = online, isSubmitting = submitting, submitSuccess = success, submitError = null, lostSpeedWhileCool = false,
            onSubmit = {}, onSavePending = {}, onDismiss = {}, onShare = {}, onFindLostSpeed = {}, onPresent = {}, onExportCsv = {},
            onCompare = {}, elapsedSec = 1200, onRunAgain = {})
    }

    @Test fun heatWell() = shot("heat_well", 390, 844, content = heat(91f, 82.0, success = "OK"))
    @Test fun heatSteady() = shot("heat_steady", 390, 844, content = heat(98f, 97.0))      // the line ends near the top: its value goes under it
    @Test fun heatLot() = shot("heat_lot", 390, 844, content = heat(63f, 41.0, slowAt = 150))
    @Test fun heatSmallBig() = shot("heat_360_large", 360, 740, fontScale = 1.5f, content = heat(82f, 70.0, online = true))

    // ── Running (the portrait screen; the live landscape stage is not drawn here) ──
    private fun running(st: com.example.thermohammer.engine.StressState): @androidx.compose.runtime.Composable () -> Unit = {
        com.example.thermohammer.ui.screens.RunningScreen(st, com.example.thermohammer.engine.ClusterTopology(listOf(listOf(0, 1, 2, 3)), listOf(2_000_000L)), 7, onStop = {})
    }

    private val benchBase = com.example.thermohammer.engine.StressState(isRunning = true, runKind = com.example.thermohammer.engine.RunKind.BENCHMARK,
        phase = com.example.thermohammer.engine.RunPhase.MEASURED, cpuTemp = 33f, currentBatteryLevel = 72)

    @Test fun runningGraphics() = shot("running_graphics", 390, 844, content = running(benchBase.copy(
        benchTest = com.example.thermohammer.engine.BenchmarkTest.NEON_CITY, benchProgress = 0.4f,
        benchPlan = com.example.thermohammer.engine.BenchmarkTest.entries)))
    @Test fun runningCooldown() = shot("running_cooldown", 390, 844, content = running(benchBase.copy(
        phase = com.example.thermohammer.engine.RunPhase.COOLDOWN, cpuTemp = 41f, cooldownTargetC = 34f, cooldownElapsedSec = 75)))
    @Test fun runningSmallBig() = shot("running_360_large", 360, 740, fontScale = 1.5f, content = running(benchBase.copy(
        benchTest = com.example.thermohammer.engine.BenchmarkTest.NEON_CITY, benchProgress = 0.4f,
        benchPlan = com.example.thermohammer.engine.BenchmarkTest.entries)))
    @Test fun runningHeat() = shot("running_heat", 390, 844, content = running(com.example.thermohammer.engine.StressState(isRunning = true,
        runKind = com.example.thermohammer.engine.RunKind.STRESS, phase = com.example.thermohammer.engine.RunPhase.MEASURED, elapsedSeconds = 240,
        testDuration = com.example.thermohammer.engine.TestDuration.MINUTES_15, cpuTemp = 44f, currentBatteryLevel = 70)))

    // ── Whole pages, tall enough to show everything ──
    @Test fun resultTall() = shot("result_tall", 390, 1240, content = result(record, stats, onBoard = true))
    @Test fun resultBelowTall() = shot("result_below_tall", 390, 1400, content = result(record.copy(score = 11900, submitted = false, validityFlags = 4), stats, onBoard = false, autoSend = false))
    @Test fun resultAlone() = shot("result_alone", 390, 1140, content = result(record, ModelStatsDto("Galaxy A55 5G", 1, null, null, null, null), onBoard = true))
    @Test fun heatTall() = shot("heat_tall", 390, 1240, content = heat(82f, 74.0, success = null))

    // ── Test (Home) ──
    private fun home(ready: ReadyLine.Line, last: Boolean, banner: Boolean = false): @androidx.compose.runtime.Composable () -> Unit = {
        Box(Modifier.size(500.dp, 1400.dp)) {
            HomeScreen("Galaxy A55 5G", null, ready,
                lastCheck = if (!last) null else ({ LastCheckRow(record, stats, "Galaxy A55 5G", "Faster than 64% of Galaxy A55 5G phones", {},
                    updateLine = if (banner) "Android 17 is new. Test again to compare." else null, onDismissUpdate = {}) }),
                cards = { if (banner) ChallengeBanner(com.example.thermohammer.data.PendingChallenge(1, 0L,
                    com.example.thermohammer.data.ChallengeOpponent("Pixel 10 Pro", 2, 29870)), {}, {}) },
                benchmarkMinutes = 7, stressMinutes = "5–30 min", onRunBenchmark = {}, onStressTest = {},
                more = listOf(MoreItem(KitIcons.shield, Forge.ice, "Phone check", "A report for selling this phone") {},
                    MoreItem(KitIcons.cloud, Forge.amber, "Unsent heat tests", "Saved on this phone: send them to the rankings", "2") {}))
            KitTabBar(0, {}, Modifier.align(Alignment.BottomCenter))
        }
    }
    private val ok = ReadyLine.of(29f, false, 80, false, false)
    @Test fun homeNormal() = shot("home_normal", 390, 844, content = home(ok, last = true))
    @Test fun homeFirst() = shot("home_first", 390, 844, content = home(ok, last = false))
    @Test fun homeBanner() = shot("home_banner", 390, 844, content = home(ReadyLine.of(29f, true, 80, false, false), last = true, banner = true))
    @Test fun homeSmallBig() = shot("home_360_large", 360, 640, fontScale = 1.5f, content = home(ok, last = true))

    // ── My phone ──
    private fun history(): MyRuns.History {
        val day = 86_400_000L; val now = System.currentTimeMillis()
        return MyRuns.build(listOf(13900 to 40, 14210 to 28, 13120 to 15, 14600 to 6, 14820 to 1).mapIndexed { i, (s, d) ->
            record.copy(id = "r$i", score = s, timestamp = now - d * day, submitted = i != 2 && i != 3, validityFlags = if (i == 2) 32 else 0) },
            "Samsung Galaxy A55 5G")
    }
    private fun phone(h: MyRuns.History): @androidx.compose.runtime.Composable () -> Unit = {
        MyPhoneScreen("Galaxy A55 5G", com.example.thermohammer.data.DeviceSpecs(8, 8, "4+4", 2750, 8), h, null, true, null, null, true, {}, {}, {}, {}, null, {}, {},
            autoSend = true, onAutoSendChange = {})
    }
    @Test fun phoneRuns() = shot("phone_runs", 390, 1240, content = phone(history()))
    @Test fun phoneEmpty() = shot("phone_empty", 390, 844, content = phone(MyRuns.build(emptyList(), "x")))
    @Test fun phoneSmallBig() = shot("phone_360_large", 360, 1300, fontScale = 1.5f, content = phone(history()))

    // ── Rankings rows ──
    @Test fun rankings() = shot("rankings_parts", 390, 844) {
        androidx.compose.foundation.lazy.LazyColumn(contentPadding = androidx.compose.foundation.layout.PaddingValues(20.dp)) {
            item { YourRankCard("Galaxy A55 5G", 14, 86, "phones", ""); androidx.compose.foundation.layout.Spacer(Modifier.size(12.dp)) }
            val rows = listOf("Galaxy S25 Ultra" to 31240, "iPhone 17 Pro" to 30120, "Pixel 10 Pro" to 29870, "OnePlus 13" to 29410)
            items(4) { i -> RankingRow(i + 1, rows[i].first, null, "%,d".format(rows[i].second), false, i == 0, false, {}) }
            item { GapRow() }
            item { RankingRow(14, "Galaxy A55 5G", null, "14,820", true, false, false, {}) }
            item { RankingRow(15, "Pixel 8a", "15 min · one core", "14,610", false, false, true, {}) }
            item { androidx.compose.foundation.layout.Spacer(Modifier.size(12.dp)); YourRankCard("Galaxy A55 5G", null, 86, "phones", "Not in the rankings yet. Run a speed test to add it.") }
        }
    }

    // ── Before a run, and the ends ──
    @Test fun setup() = shot("stress_setup", 390, 844) {
        StressSetupScreen(com.example.thermohammer.engine.TestDuration.MINUTES_5, com.example.thermohammer.engine.StressMode.CPU,
            com.example.thermohammer.engine.StressThreadingType.MULTI, {}, {}, {}, {}, {})
    }
    @Test fun preflight() = shot("preflight", 390, 844) {
        fun g(id: String, ok: Boolean, block: Boolean, d: String) = com.example.thermohammer.engine.GateResult(id, id, block, ok, d)
        PreflightScreen(true, com.example.thermohammer.engine.PreflightReport(listOf(g("level", true, true, "80%"), g("charging", false, true, "charging"),
            g("starttemp", true, false, "29 °C"), g("bgload", true, false, "4%"), g("saver", false, false, "on"), g("cellular", true, false, "Wi-Fi")), false, 0),
            false, 7, null, {}, {}, {})
    }
    @Test fun ended() = shot("ended", 390, 844) { ServerErrorOverlay("The request timed out.", {}, {}) }
    @Test fun duel() {
        shot("banner_compare", 390, 844) {
            BenchmarkCompareOverlay(entry(1, "Galaxy A55 5G", 4450, 2500, 3700, 2400, 1770), 14, entry(2, "Pixel 10 Pro", 7400, 5100, 6900, 5600, 4870), 3, true, onDismiss = {})
        }
    }
    private fun entry(id: Int, name: String, c: Int, m: Int, g: Int, u: Int, a: Int) = com.google.gson.Gson().fromJson(
        """{"id":$id,"deviceModel":"$name","deviceManufacturer":"","os":2,"osVersion":"16","totalScore":${c + m + g + u + a},"cpuScore":$c,"memScore":$m,"score":$g,"uxScore":$u,"aiScore":$a,"createdAt":"2026-12-01T10:00:00Z"}""",
        com.example.thermohammer.network.BenchmarkDto::class.java)
}
