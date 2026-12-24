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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.layout.layout
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.example.thermohammer.data.HeatVerdict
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
    KitScreen(title = "Heat test", onClose = onClose, bottom = { PrimaryAction("Start the heat test", onStart) }) {
        Column(Modifier.fillMaxWidth().padding(top = 4.dp, bottom = 4.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            IconCircle(KitIcons.flame, Forge.ember, 72.dp)
            Spacer(Modifier.height(16.dp))
            Text("Does it slow down\nwhen hot?", style = Kit.h1(30f), textAlign = TextAlign.Center, modifier = Modifier.semantics { heading() })
            Text("The phone works flat out while we record when it slows down, how far, and how hot it gets.",
                style = Kit.body(16f), textAlign = TextAlign.Center, modifier = Modifier.padding(top = 8.dp))
        }
        val durations = listOf(TestDuration.MINUTES_5, TestDuration.MINUTES_15, TestDuration.MINUTES_30)
        val modes = listOf(StressMode.CPU, StressMode.GPU, StressMode.COMBINED)
        KitCard(gap = 18.dp, padding = 18.dp) {
            Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                Text("How long", style = Kit.title(16f))
                Segmented(durations.map { "${minutesOf(it)} min" }, durations.indexOf(duration), { onDuration(durations[it]) })
            }
            Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                Text("What works hard", style = Kit.title(16f))
                Segmented(listOf("Processor", "Graphics", "Both"), modes.indexOf(mode), { onMode(modes[it]) })
            }
            if (mode.usesCpu) {
                val threads = listOf(StressThreadingType.MULTI, StressThreadingType.SINGLE)
                Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
                    Text("Processor cores", style = Kit.title(16f))
                    Segmented(listOf("All (best)", "Only one"), threads.indexOf(threading), { onThreading(threads[it]) })
                }
            }
        }
        Text("About ${minutesOf(duration) + 1} minutes. Keep the app open; the phone gets warm. The rankings compare runs of the same length and load.",
            style = Kit.body(15f), textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth().padding(horizontal = 8.dp))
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
    worstThermal: com.example.thermohammer.engine.ThermalState? = null,
    onRunAgain: (() -> Unit)? = null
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
    val level = HeatVerdict.of(kept.toDouble())
    val levelColor = when (level) { HeatVerdict.Level.WELL -> Forge.teal; HeatVerdict.Level.LITTLE -> Forge.amber; HeatVerdict.Level.LOT -> Forge.emberText }

    KitScreen(
        title = "Heat test result", onClose = onDismiss, closeIcon = KitIcons.back, closeLabel = "Back",
        bottom = {
            PrimaryAction("See rankings", onCompare)
            if (onRunAgain != null) QuietAction("Run again", onRunAgain)
        }
    ) {
        // ── the verdict: a pill, how much of its speed it kept, and the speed over time ──
        Column(Modifier.fillMaxWidth().then(if (level == HeatVerdict.Level.WELL) Modifier.mintGlow(230.dp, 90.dp, 0.18f) else Modifier).padding(vertical = 8.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
            val size = 92f / androidx.compose.ui.platform.LocalDensity.current.fontScale.coerceAtLeast(1f)
            Text("%.0f%%".format(kept), style = Kit.display(size, tracking = -0.03f, lineHeight = 1.0f), maxLines = 1, softWrap = false,
                modifier = Modifier.semantics { heading() })
            Text("of its speed kept after $minutes minutes at full power", style = Kit.body(17f), textAlign = TextAlign.Center,
                modifier = Modifier.padding(horizontal = 12.dp))
            StatusPill(HeatVerdict.pill(level), levelColor)
        }
        if (!verified) {
            val names = notVerifiedReasons(flags).joinToString(", ")
            Text("Not verified" + (if (names.isNotEmpty()) ": $names." else ".") + " It stays on your phone and isn't ranked.",
                style = Kit.body(14f, Forge.amber))
        }
        if (curve.size > 1) HeatChart(curve, minutes, slowdown, kept)

        // the tiles: only what the run lets us compute truthfully
        val tiles = buildList<@Composable (Modifier) -> Unit> {
            if (covered) add { m -> StatTile("Slows from", slowdown?.let { HeatVerdict.startsAt(it) } ?: "Never", m) }
            temps.maxOrNull()?.let { hot -> add { m -> StatTile("Hottest", "%.0f °C".format(hot), m) } }
            if (initialBatteryLevel > 0 && finalBatteryLevel > 0) add { m ->
                StatTile("Battery used", "${(initialBatteryLevel - finalBatteryLevel).coerceAtLeast(0)}%", m) }
        }
        if (tiles.isNotEmpty()) TileRow(tiles)

        // ── what became of the run ──
        HeatRankStatus(flags, isNetworkConnected, isSubmitting, submitSuccess, submitError, onSubmit, onSavePending)

        // ── below the first screen ──
        if (lostSpeedWhileCool && onFindLostSpeed != null) KitCard {
            Text("It slowed down while still cool", style = Kit.title(17f))
            Text("That's usually a power setting, not heat. A 30-second check finds it.", style = Kit.body(15f))
            SmallAction("Find my lost speed", onFindLostSpeed, Forge.amber)
        }
        if (card != null) EveryNumber(card, elapsedSec, batteryTempStart, batteryTempEnd, worstThermal, stressChannel(stressMode.value, threading.value), model)
        if (onShare != null || onPresent != null || onExportCsv != null) KitCard(padding = 0.dp, gap = 0.dp) {
            if (onShare != null) ListRow(KitIcons.share, Forge.ink1, "Share result", "A picture of this heat test", onClick = onShare)
            if (onShare != null && (onPresent != null || onExportCsv != null)) RowDivider()
            if (onPresent != null) ListRow(KitIcons.present, Forge.ink1, "Present", "Full screen, for a camera or a reviewer", onClick = onPresent)
            if (onPresent != null && onExportCsv != null) RowDivider()
            if (onExportCsv != null) ListRow(KitIcons.download, Forge.ink1, "Export CSV", "Every second of this heat test", onClick = onExportCsv)
        }
    }
}

/** Where the heat test stands with the rankings: in them, being sent, or the buttons that send it (the same choices as before). */
@Composable
private fun HeatRankStatus(flags: Int, online: Boolean, submitting: Boolean, submitSuccess: String?, submitError: String?,
                           onSubmit: () -> Unit, onSavePending: () -> Unit) {
    KitCard(padding = 20.dp, gap = 10.dp) {
        when {
            !ValidityFlag.submittable(flags) -> Text("Only heat tests run under normal conditions go to the rankings. This one stays on your phone for your own comparisons.", style = Kit.body(14f))
            submitSuccess != null && submitError == null -> Row(verticalAlignment = Alignment.CenterVertically) {
                IconCircle(KitIcons.check, Forge.teal)
                Spacer(Modifier.width(14.dp))
                Text(if (submitSuccess.startsWith("SAVED")) "Saved. Add it from Rankings › Stays fast when you're online."
                    else "Added to the rankings", style = Kit.title(17f))
            }
            submitting -> Row(verticalAlignment = Alignment.CenterVertically) {
                CircularProgressIndicator(Modifier.size(22.dp), color = Forge.teal, strokeWidth = 2.dp)
                Spacer(Modifier.width(12.dp)); Text("Adding to the rankings…", style = Kit.title(16f))
            }
            online -> {
                if (submitError != null) Text("Couldn't add it: $submitError", style = Kit.body(14f, Forge.amber))
                else Text("Not in the rankings yet. Adds the phone's model and this heat test, nothing about you.", style = Kit.body(14f))
                SecondaryAction(if (submitError != null) "Try again" else "Add it to the rankings", onSubmit)
            }
            else -> {
                Text("You're offline. It's saved on this phone; add it when you're back online.", style = Kit.body(14f))
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    SecondaryAction("Keep for later", onSavePending, Modifier.weight(1f))
                    SecondaryAction("Try now", onSubmit, Modifier.weight(1f))
                }
            }
        }
    }
}

/**
 * "Speed over time" (Heat.dc.html): the speed as a share of the starting speed, mint until the slowdown starts and ember
 * after it, a dashed marker where it starts slowing, and the value at the end. Samples are taken as evenly spaced over [minutes].
 */
@Composable
internal fun HeatChart(curve: List<Double>, minutes: Int, slowdownSec: Int?, kept: Float) {
    val lo0 = curve.min(); val hi0 = curve.max()
    val top = (kotlin.math.ceil(maxOf(100.0, hi0) / 10) * 10)
    val bottom = (kotlin.math.floor((lo0 - 3) / 10) * 10).coerceIn(0.0, 80.0)
    val mid = (top + bottom) / 2
    val plotH = 150.dp
    val fs = androidx.compose.ui.platform.LocalDensity.current.fontScale.coerceIn(1f, 1.6f)
    val axisW = 42.dp * fs
    val large = largeText()
    val slowFrac = slowdownSec?.let { (it / (minutes * 60f)).coerceIn(0f, 1f) }
    val description = "Speed over $minutes minutes as a share of the starting speed, ending at %.0f%%".format(curve.last()) +
        (slowdownSec?.let { "; it starts slowing at ${HeatVerdict.startsAt(it)}" } ?: "")
    KitCard(padding = 20.dp, gap = 10.dp) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text("Speed over time", style = Kit.title(17f), modifier = Modifier.weight(1f))
            if (!large) Text("Higher is better", style = Kit.body(14f, Forge.ink1))
        }
        Row(Modifier.fillMaxWidth()) {
            Box(Modifier.width(axisW).height(plotH)) {
                for (g in listOf(top, mid, bottom)) Text("%.0f%%".format(g), style = Kit.body(14f, Forge.ink1), maxLines = 1,
                    modifier = Modifier.offset(y = plotH * (1 - ((g - bottom) / (top - bottom)).toFloat()) - 10.dp))
            }
            BoxWithConstraints(Modifier.weight(1f).height(plotH).semantics { contentDescription = description }) {
                val w = maxWidth
                Canvas(Modifier.fillMaxSize()) {
                    val padR = 6.dp.toPx()
                    fun x(i: Int) = (size.width - padR) * i / (curve.size - 1).coerceAtLeast(1)
                    fun y(p: Double) = (size.height * (1 - (p - bottom) / (top - bottom))).toFloat()
                    for (g in listOf(top, mid, bottom)) drawLine(Forge.divider, Offset(0f, y(g)), Offset(size.width, y(g)), 1.dp.toPx())
                    val path = Path()
                    curve.forEachIndexed { i, p -> if (i == 0) path.moveTo(x(i), y(p)) else path.lineTo(x(i), y(p)) }
                    val stroke = Stroke(3.dp.toPx(), cap = StrokeCap.Round, join = androidx.compose.ui.graphics.StrokeJoin.Round)
                    val sx = slowFrac?.let { (size.width - padR) * it }
                    if (sx == null) drawPath(path, Forge.mint, style = stroke)
                    else {
                        drawPath(path, Forge.ember, style = stroke)
                        clipRect(0f, 0f, sx, size.height) { drawPath(path, Forge.mint, style = stroke) }
                        drawLine(Forge.ember.copy(alpha = 0.7f), Offset(sx, 0f), Offset(sx, size.height), 1.5.dp.toPx(),
                            pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())))
                    }
                    drawCircle(if (sx == null) Forge.mint else Forge.ember, 5.dp.toPx(), Offset(x(curve.lastIndex), y(curve.last())))
                }
                // the value at the end, above the last point (under it when the line ends near the top)
                val endY = plotH * (1 - ((curve.last() - bottom) / (top - bottom)).toFloat())
                Text("%.0f%%".format(curve.last()), style = Kit.title(15f), maxLines = 1,
                    modifier = Modifier.align(Alignment.TopEnd).offset(x = (-4).dp, y = if (endY < 32.dp * fs) endY + 10.dp else endY - 30.dp * fs))
                if (slowFrac != null) {
                    // beside the marker, on the side with room: left of it when it is in the right half
                    val markerX = (w - 6.dp) * slowFrac
                    val label = (if (large) "Slows at " else "Starts slowing at ") + HeatVerdict.startsAt(slowdownSec)
                    // never past an edge: a wide label slides back in
                    Text(label, style = Kit.title(14f, Forge.emberText), maxLines = 1,
                        modifier = Modifier.align(Alignment.BottomStart).offset(y = (-8).dp).layout { m, c ->
                            val p = m.measure(c.copy(minWidth = 0)); val gap = 8.dp.roundToPx(); val at = markerX.roundToPx()
                            val want = if (slowFrac > 0.5f) at - gap - p.width else at + gap
                            layout(c.maxWidth, p.height) { p.place(want.coerceIn(0, (c.maxWidth - p.width).coerceAtLeast(0)), 0) }
                        })
                }
            }
        }
        Row(Modifier.fillMaxWidth().padding(start = axisW)) {
            Text("Start", style = Kit.body(14f, Forge.ink1), modifier = Modifier.weight(1f))
            Text(if (minutes >= 2) "${minutes / 2} min" else "", style = Kit.body(14f, Forge.ink1))
            Text("$minutes min", style = Kit.body(14f, Forge.ink1), textAlign = TextAlign.End, modifier = Modifier.weight(1f))
        }
    }
}

/** The scorecard's other figures (the old summary's rows), in words, behind one tap. */
@Composable
private fun EveryNumber(card: Scorecard, elapsedSec: Int, battStart: Float, battEnd: Float,
                        worst: com.example.thermohammer.engine.ThermalState?, channel: String, model: String) {
    var open by androidx.compose.runtime.saveable.rememberSaveable { androidx.compose.runtime.mutableStateOf(false) }
    val rows = buildList {
        add(Triple("What ran", channel, model))
        if (elapsedSec > 0) add(Triple("Test time", RunFacts.clock(elapsedSec), null))
        if (card.baselineIps > 0) add(Triple("Starting speed", "%,.0f work units/s".fmt(card.baselineIps), null))
        add(Triple("Average ÷ starting speed", "%.1f%%".format(card.deliveredCapacity), "the share kept above"))
        add(Triple("Last quarter ÷ starting speed", "%.1f%%".format(card.sustainedRatio), null))
        // what each counts, so they don't read as contradicting the First slowdown tile (10 s below 90 %)
        add(Triple("Slowest 5 s held back by heat", card.minSustained?.let { "%.0f%%".format(it) } ?: "Never held back",
            "of the starting speed"))
        add(Triple("First short dip", card.throttleOnsetSec?.let { RunFacts.clock(it) } ?: "None",
            "3 s below 90%, any cause (the result counts 10 s)"))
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
        ListRow(KitIcons.list, Forge.ink1, "Every number", if (open) null else "The full scorecard of this heat test", onClick = { open = !open })
        if (open) rows.forEach { (label, value, note) ->
            RowDivider()
            Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(horizontal = 20.dp, vertical = 9.dp),
                verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(label, style = Kit.title(15f))
                    if (note != null) Text(note, style = Kit.body(14f))
                }
                Spacer(Modifier.width(10.dp))
                Text(value, style = Kit.mono(15f, Forge.ink0))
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
                drawPath(path, Forge.mint, style = Stroke(2.5.dp.toPx(), cap = StrokeCap.Round))
                slowdownSec?.let { s ->
                    val x = size.width * (s / (minutes * 60f)).coerceIn(0f, 1f)
                    drawLine(Forge.amber, Offset(x, 0f), Offset(x, size.height), 1.dp.toPx(),
                        pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())))
                }
            }
            // the scale, level with its gridlines
            Box(Modifier.height(chartH).width(46.dp)) {
                for (g in listOf(100, 50)) Text("$g%", style = Kit.mono(13f, Forge.ink1),
                    modifier = Modifier.offset(y = chartH * (1 - g / yMax).toFloat() - 9.dp).padding(start = 6.dp))
            }
        }
        Row(Modifier.fillMaxWidth().padding(end = 46.dp)) {
            Text("0", style = Kit.mono(13f, Forge.ink1), modifier = Modifier.weight(1f))
            Text("$minutes min", style = Kit.mono(13f, Forge.ink1))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Row(verticalAlignment = Alignment.CenterVertically) { SectionDot(Forge.mint); Spacer(Modifier.width(6.dp)); Text("Speed", style = Kit.body(14f)) }
            if (temps != null) Row(verticalAlignment = Alignment.CenterVertically) {
                SectionDot(Forge.ember); Spacer(Modifier.width(6.dp))
                Text("Temperature" + (hottest?.let { " · up to %.0f °C".format(it) } ?: ""), style = Kit.body(14f))
            }
            if (slowdownSec != null) Row(verticalAlignment = Alignment.CenterVertically) {
                SectionDot(Forge.amber); Spacer(Modifier.width(6.dp)); Text("First slowdown", style = Kit.body(14f))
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
