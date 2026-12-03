package com.example.thermohammer.ui.overlays

import com.example.thermohammer.data.fmt
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.example.thermohammer.data.RunFacts
import com.example.thermohammer.data.StressCurve
import com.example.thermohammer.engine.Scorecard
import com.example.thermohammer.engine.StampV2
import com.example.thermohammer.engine.StressMode
import com.example.thermohammer.engine.StressThreadingType
import com.example.thermohammer.engine.TestDuration
import com.example.thermohammer.engine.ValidityFlag
import com.example.thermohammer.ui.kit.*
import com.example.thermohammer.ui.theme.Forge

// ─────────────────────────────────────────────────────────────────────────────
// STRESS TEST — the setup (its existing options as segmented controls) and the
// result (Stress.dc.html): "Keeps X% of its speed after N minutes", X being the
// app's own delivered capacity (average speed ÷ the starting speed), the speed
// over time with the temperature, and tiles only for what the run recorded.
// ─────────────────────────────────────────────────────────────────────────────

private fun minutesOf(d: TestDuration): Int = (d.seconds ?: 300) / 60

@Composable
fun StressSetupScreen(
    duration: TestDuration, mode: StressMode, threading: StressThreadingType,
    onDuration: (TestDuration) -> Unit, onMode: (StressMode) -> Unit, onThreading: (StressThreadingType) -> Unit,
    onStart: () -> Unit, onClose: () -> Unit
) {
    KitScreen(title = "", onClose = onClose, bottom = { PrimaryAction("Start stress test", onStart) }) {
        H1("Stress test")
        Text("Runs the chip flat out and records every second: when it slows down, how far, and how hot it gets.",
            style = Kit.body())
        val durations = listOf(TestDuration.MINUTES_5, TestDuration.MINUTES_15, TestDuration.MINUTES_30)
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Eyebrow("How long")
            Segmented(durations.map { "${minutesOf(it)} min" }, durations.indexOf(duration), { onDuration(durations[it]) })
        }
        val modes = listOf(StressMode.CPU, StressMode.GPU, StressMode.COMBINED)
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Eyebrow("What to load")
            Segmented(listOf("CPU", "Graphics", "CPU + graphics"), modes.indexOf(mode), { onMode(modes[it]) })
        }
        if (mode.usesCpu) {
            val threads = listOf(StressThreadingType.MULTI, StressThreadingType.SINGLE)
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Eyebrow("Processor cores")
                Segmented(listOf("All cores (recommended)", "One core"), threads.indexOf(threading), { onThreading(threads[it]) })
            }
        }
        Text("About ${minutesOf(duration) + 1} min  ·  Keep the app open  ·  The phone gets warm", style = Kit.mono(12f, Forge.ink1))
        Text("The rankings compare runs of the same length and load.", style = Kit.body(13f))
    }
}

/** "CPU", "graphics" or "CPU + graphics", and "one core" for a single-thread run. */
fun stressChannel(mode: Int, threading: Int): String = when (mode) {
    1 -> "graphics"
    2 -> "CPU + graphics"
    else -> "CPU"
} + if (mode != 1 && threading == 0) " · one core" else ""

@Composable
fun StressResultScreen(
    model: String,
    testDuration: TestDuration,
    stressMode: StressMode,
    threading: StressThreadingType,
    card: Scorecard?,
    finalStability: Float,
    stamps: List<StampV2>,
    baselineIps: Double,
    initialBatteryLevel: Int, finalBatteryLevel: Int,
    isNetworkConnected: Boolean, isSubmitting: Boolean, submitSuccess: String?, submitError: String?,
    lostSpeedWhileCool: Boolean,
    onSubmit: () -> Unit, onSavePending: () -> Unit, onDismiss: () -> Unit,
    onShare: (() -> Unit)?, onFindLostSpeed: (() -> Unit)?, onPresent: (() -> Unit)?, onExportCsv: (() -> Unit)?,
    onCompare: () -> Unit,
    elapsedSec: Int = 0,
    batteryTempStart: Float = 0f, batteryTempEnd: Float = 0f,
    worstThermal: com.example.thermohammer.engine.ThermalState? = null
) {
    val minutes = minutesOf(testDuration)
    val kept = (card?.deliveredCapacity ?: finalStability)
    val flags = card?.validityFlags ?: 0
    val verified = card?.isVerified ?: false
    val curve = remember(stamps, baselineIps) { StressCurve.percentOf(stamps.map { it.ipsTotal }, baselineIps) }
    // the rule is unit-free: the raw speed works when there is no starting speed to take a percentage of
    val slow = remember(stamps) { RunFacts.firstSlowdown(stamps.map { it.elapsedMs }, stamps.map { it.ipsTotal.toDouble() }) }
    val slowdown = slow?.sec
    val covered = slow != null
    val battTemps = stamps.map { it.battTempMilliC / 1000f }.filter { it > 0f }
    val cpuTemps = stamps.map { it.cpuTempMilliC / 1000f }.filter { it > 0f }
    val temps = if (battTemps.isNotEmpty()) battTemps else cpuTemps
    val tempSource = if (battTemps.isNotEmpty()) "battery sensor" else "CPU sensor"

    KitScreen(
        title = "Stress test", onClose = onDismiss, closeIcon = KitIcons.close, closeLabel = "Close",
        action = { if (onShare != null) IconAction(KitIcons.share, "Share result", onShare) else Spacer(Modifier.size(44.dp)) },
        bottom = {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                if (onExportCsv != null) SecondaryAction("Export CSV", onExportCsv, Modifier.weight(1f))
                PrimaryAction("Compare", onCompare, Modifier.weight(1f), height = 56.dp)
            }
        }
    ) {
        Eyebrow("$minutes min · ${stressChannel(stressMode.value, threading.value)} · $model")
        H1("Keeps %.0f%% of its speed after %d minutes".format(kept, minutes))
        if (!verified) {
            val names = notVerifiedReasons(flags).joinToString(", ")
            Text("Not verified" + (if (names.isNotEmpty()) ": $names." else ".") + " It stays on your phone and isn't ranked.",
                style = Kit.body(14f, Forge.amber))
        }
        if (curve.size > 1) SpeedChart(curve, if (temps.size > 1) (if (battTemps.isNotEmpty()) stamps.map { it.battTempMilliC / 1000f }
            else stamps.map { it.cpuTempMilliC / 1000f }) else null, minutes, slowdown)

        // the tiles: only what the run lets us compute truthfully
        val tiles = buildList<@Composable (Modifier) -> Unit> {
            add { m -> StatTile("Stability", "%.0f%%".format(kept), m, "average ÷ starting speed") }
            if (covered) add { m -> StatTile("First slowdown", slowdown?.let { RunFacts.clock(it) } ?: "None", m,
                if (slowdown != null) "min:sec in" else "stayed above 90%") }
            temps.maxOrNull()?.let { hot -> add { m -> StatTile("Hottest", "%.0f °C".format(hot), m, tempSource, Forge.emberText) } }
            if (initialBatteryLevel > 0 && finalBatteryLevel > 0) add { m ->
                StatTile("Battery used", "${(initialBatteryLevel - finalBatteryLevel).coerceAtLeast(0)}%", m,
                    "$initialBatteryLevel% → $finalBatteryLevel%") }
            if ((card?.gpuBaselineFps ?: 0.0) > 0 && (card?.gpuDeliveredCapacity ?: 0f) > 0f) add { m ->
                StatTile("Graphics", "%.0f%%".format(card!!.gpuDeliveredCapacity), m, "average ÷ starting frame rate") }
        }
        for (pair in tiles.chunked(2)) Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            pair.forEach { it(Modifier.weight(1f)) }
            if (pair.size == 1) Spacer(Modifier.weight(1f))
        }

        if (card != null) EveryNumber(card, elapsedSec, batteryTempStart, batteryTempEnd, worstThermal)

        if (lostSpeedWhileCool && onFindLostSpeed != null) KitCard(border = Forge.amber.copy(alpha = 0.35f),
            background = Forge.amber.copy(alpha = 0.05f)) {
            Text("It slowed down while still cool", style = Kit.title(15f))
            Text("That's usually a power setting, not heat. A 30-second check finds it.", style = Kit.body(14f))
            SmallAction("Find my lost speed", onFindLostSpeed, Forge.amber)
        }

        // the leaderboard
        KitCard {
            Text("Rankings", style = Kit.title(15f))
            when {
                !ValidityFlag.submittable(flags) -> Text("Only verified runs go to the leaderboard. This one is kept on your phone for your own comparisons.", style = Kit.body(14f))
                submitSuccess != null && submitError == null -> Text(if (submitSuccess.startsWith("SAVED")) "Saved. Send it from Rankings › Stress test when you're online."
                    else "On the leaderboard.", style = Kit.body(14f, Forge.teal))
                isSubmitting -> Row(verticalAlignment = Alignment.CenterVertically) {
                    CircularProgressIndicator(Modifier.size(14.dp), color = Forge.teal, strokeWidth = 2.dp)
                    Spacer(Modifier.width(8.dp)); Text("Sending…", style = Kit.body(14f))
                }
                isNetworkConnected -> {
                    if (submitError != null) Text("Couldn't send it: $submitError", style = Kit.body(14f, Forge.amber))
                    else Text("Adds the model and this run to the public stress-test list, nothing about you.", style = Kit.body(14f))
                    SecondaryAction(if (submitError != null) "Try again" else "Send to rankings", onSubmit)
                }
                else -> {
                    Text("You're offline. It's saved on this phone; send it when you're back online.", style = Kit.body(14f))
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        SecondaryAction("Keep for later", onSavePending, Modifier.weight(1f))
                        SecondaryAction("Try now", onSubmit, Modifier.weight(1f))
                    }
                }
            }
        }
        if (onPresent != null) KitCard(padding = 0.dp, gap = 0.dp) {
            ListRow(KitIcons.present, Forge.ink1, "Present", "Full screen, for a camera or a reviewer", onClick = onPresent)
        }
    }
}

/** The scorecard's other figures (the old summary's rows), in words, behind one tap. */
@Composable
private fun EveryNumber(card: Scorecard, elapsedSec: Int, battStart: Float, battEnd: Float,
                        worst: com.example.thermohammer.engine.ThermalState?) {
    var open by androidx.compose.runtime.saveable.rememberSaveable { androidx.compose.runtime.mutableStateOf(false) }
    val rows = buildList {
        if (elapsedSec > 0) add(Triple("Test time", RunFacts.clock(elapsedSec), null))
        if (card.baselineIps > 0) add(Triple("Starting speed", "%,.0f work units/s".fmt(card.baselineIps), null))
        add(Triple("Average ÷ starting speed", "%.1f%%".format(card.deliveredCapacity), "the stability above"))
        add(Triple("Last quarter ÷ starting speed", "%.1f%%".format(card.sustainedRatio), null))
        // what each counts, so they don't read as contradicting the First slowdown tile (10 s below 90 %)
        add(Triple("Slowest 5 s held back by heat", card.minSustained?.let { "%.0f%%".format(it) } ?: "Never held back",
            "of the starting speed"))
        add(Triple("First short dip", card.throttleOnsetSec?.let { RunFacts.clock(it) } ?: "None",
            "3 s below 90%, any cause (the tile counts 10 s)"))
        if (card.timeInThrottlePct > 0f) add(Triple("Time held back by heat", "%.0f%%".format(card.timeInThrottlePct), null))
        worst?.let { add(Triple("Hottest thermal state", com.example.thermohammer.ui.components.thermalName(it), "what Android reported")) }
        if (battStart > 0f && battEnd > 0f) add(Triple("Battery temperature", "%.1f → %.1f °C".format(battStart, battEnd), null))
        card.perfPerWatt?.let { add(Triple("Work per watt", "%,.0f units/s per W".fmt(it * 1000f), "estimated from the battery gauge")) }
        if (card.gpuBaselineFps > 0) {
            add(Triple("Graphics: starting frame rate", "%.1f fps".format(card.gpuBaselineFps), card.gpuName.ifBlank { null }))
            if (card.gpuDeliveredCapacity > 0f) add(Triple("Graphics: average ÷ start", "%.1f%%".format(card.gpuDeliveredCapacity), null))
            if (card.gpuSustainedRatio > 0f) add(Triple("Graphics: last quarter ÷ start", "%.1f%%".format(card.gpuSustainedRatio), null))
        }
        add(Triple("Confidence", "${card.confidence}%", "how complete the sensor data was"))
    }
    KitCard(padding = 0.dp, gap = 0.dp) {
        ListRow(KitIcons.list, Forge.ink1, "Every number", if (open) null else "The full scorecard of this run", onClick = { open = !open })
        if (open) rows.forEach { (label, value, note) ->
            RowDivider()
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).padding(horizontal = 16.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(label, style = Kit.title(14f))
                    if (note != null) Text(note, style = Kit.body(12f))
                }
                Spacer(Modifier.width(10.dp))
                Text(value, style = Kit.mono(13f, Forge.ink0))
            }
        }
    }
}

/**
 * Speed (% of [reference], teal) over the run, the temperature (ember, dashed) on its own scale when [temps] has it, and
 * the first slowdown (amber, dashed). Samples are taken as evenly spaced over [minutes]. Also the Rankings' stress detail.
 */
@Composable
internal fun SpeedChart(curve: List<Double>, temps: List<Float>?, minutes: Int, slowdownSec: Int?,
                        reference: String = "the starting speed") {
    val hottest = temps?.filter { it > 0f }?.maxOrNull()
    val description = "Speed over $minutes minutes as a share of $reference, ending at %.0f%%".format(curve.last()) +
        (hottest?.let { "; hottest %.0f °C".format(it) } ?: "") + (slowdownSec?.let { "; first slowdown at ${RunFacts.clock(it)}" } ?: "")
    val yMax = maxOf(110.0, curve.max())
    val chartH = 170.dp
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(Modifier.fillMaxWidth()) {
            Canvas(Modifier.weight(1f).height(chartH).semantics { contentDescription = description }) {
                fun y(p: Double) = (size.height * (1 - p / yMax)).toFloat()
                for (g in listOf(100.0, 75.0, 50.0)) drawLine(Forge.divider, Offset(0f, y(g)), Offset(size.width, y(g)), 1.dp.toPx())
                if (temps != null) {
                    val valid = temps.filter { it > 0f }
                    val lo = (valid.minOrNull() ?: 0f) - 2f
                    val hi = (valid.maxOrNull() ?: 1f) + 2f
                    val path = Path()
                    var started = false
                    temps.forEachIndexed { i, c ->
                        if (c <= 0f) return@forEachIndexed
                        val x = size.width * i / (temps.size - 1).coerceAtLeast(1)
                        val yy = size.height * (1 - (c - lo) / (hi - lo))
                        if (!started) { path.moveTo(x, yy); started = true } else path.lineTo(x, yy)
                    }
                    drawPath(path, Forge.ember, style = Stroke(1.5.dp.toPx(), cap = StrokeCap.Round,
                        pathEffect = PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 4.dp.toPx()))))
                }
                val path = Path()
                curve.forEachIndexed { i, p ->
                    val x = size.width * i / (curve.size - 1).coerceAtLeast(1)
                    if (i == 0) path.moveTo(x, y(p)) else path.lineTo(x, y(p))
                }
                drawPath(path, Forge.teal, style = Stroke(2.dp.toPx(), cap = StrokeCap.Round))
                slowdownSec?.let { s ->
                    val x = size.width * (s / (minutes * 60f)).coerceIn(0f, 1f)
                    drawLine(Forge.amber, Offset(x, 0f), Offset(x, size.height), 1.dp.toPx(),
                        pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())))
                }
            }
            // the scale, level with its gridlines
            Box(Modifier.height(chartH).width(40.dp)) {
                for (g in listOf(100, 50)) Text("$g%", style = Kit.mono(10f, Forge.ink2),
                    modifier = Modifier.offset(y = chartH * (1 - g / yMax).toFloat() - 7.dp).padding(start = 6.dp))
            }
        }
        Row(Modifier.fillMaxWidth().padding(end = 40.dp)) {
            Text("0", style = Kit.mono(10f, Forge.ink2), modifier = Modifier.weight(1f))
            Text("$minutes min", style = Kit.mono(10f, Forge.ink2))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Row(verticalAlignment = Alignment.CenterVertically) { SectionDot(Forge.teal); Spacer(Modifier.width(6.dp)); Text("Speed", style = Kit.body(12f)) }
            if (temps != null) Row(verticalAlignment = Alignment.CenterVertically) {
                SectionDot(Forge.ember); Spacer(Modifier.width(6.dp))
                Text("Temperature" + (hottest?.let { " · up to %.0f °C".format(it) } ?: ""), style = Kit.body(12f))
            }
            if (slowdownSec != null) Row(verticalAlignment = Alignment.CenterVertically) {
                SectionDot(Forge.amber); Spacer(Modifier.width(6.dp)); Text("First slowdown", style = Kit.body(12f))
            }
        }
    }
}

/** Why a stress run isn't verified, in plain words (the engine's flag names are jargon). */
private fun notVerifiedReasons(flags: Int): List<String> = buildList {
    if (flags and ValidityFlag.WARM_STARTED != 0) add("it started warm")
    if (flags and ValidityFlag.INTERFERENCE != 0) add("other apps were busy")
    if (flags and ValidityFlag.POWER_EVENT != 0) add("a charger was plugged in or out")
    if (flags and ValidityFlag.FREQ_MISSING != 0) add("clock speeds couldn't be read")
    if (flags and ValidityFlag.SHORT_RUN != 0) add("it ended early")
    if (flags and ValidityFlag.ENV_CAPPED != 0) add("battery saver was on")
    if (flags and ValidityFlag.SUSPICIOUS_BOOST != 0) add("an unusual speed burst")
    if (flags and ValidityFlag.COOLDOWN_TIMEOUT != 0) add("it didn't cool down first")
    if (flags and ValidityFlag.BASELINE_EXCEEDED != 0) add("it got faster than its own start")
    if (flags and ValidityFlag.TEST_PROBES != 0) add("a test build's extra checks ran")
}
