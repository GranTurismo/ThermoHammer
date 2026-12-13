package com.example.thermohammer.ui.overlays

import android.graphics.Bitmap
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.LocalDensity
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

    private fun shot(name: String, w: Int, h: Int, fontScale: Float = 1f, content: @androidx.compose.runtime.Composable () -> Unit) {
        rule.setContent {
            val d = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(d.density, fontScale)) {
                ThermoHammerTheme { Box(Modifier.size(w.dp, h.dp).background(Forge.bg)) { content() } }
            }
        }
        rule.waitForIdle()
        val bmp: Bitmap = rule.onRoot().captureToImage().asAndroidBitmap()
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
}
