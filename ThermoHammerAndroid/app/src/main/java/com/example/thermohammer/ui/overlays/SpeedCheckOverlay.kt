package com.example.thermohammer.ui.overlays

import com.example.thermohammer.data.fmt
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.os.PowerManager
import android.provider.Settings
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.example.thermohammer.data.SpeedCheckSession
import com.example.thermohammer.data.SpeedCheckStore
import com.example.thermohammer.data.Verdict
import com.example.thermohammer.engine.SpeedCheck
import com.example.thermohammer.engine.SpeedCheckRunner
import com.example.thermohammer.engine.SpeedMeasurement
import com.example.thermohammer.ui.kit.*
import com.example.thermohammer.ui.theme.Forge
import java.util.Locale
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

// ─────────────────────────────────────────────────────────────────────────────
// FIND MY LOST SPEED — a pushed screen in the redesign's kit
//
//   intro → a 30-second check (live work/s and a sparkline) → what is holding
//   the phone back, with the way to its setting → "I changed it — check again"
//   → the two checks side by side. The first check is saved, so the second
//   still works after a trip to Settings or an app restart (for an hour).
// ─────────────────────────────────────────────────────────────────────────────

private enum class SpeedPhase { INTRO, RUNNING, DIAGNOSIS, COMPARISON }

/** [busy]: a benchmark or stress run is active — no check then. [health]: the last benchmark's Phone Health, if at hand. */
@Composable
fun SpeedCheckOverlay(busy: Boolean, health: SpeedCheck.HealthNote?, onClose: () -> Unit) {
    val context = LocalContext.current
    val store = remember { SpeedCheckStore(context) }
    val runner = remember { SpeedCheckRunner(context.applicationContext) }
    val scope = rememberCoroutineScope()
    val saved = remember { store.load() }
    var first by remember { mutableStateOf(saved?.first) }
    var second by remember { mutableStateOf(saved?.second) }
    var phase by remember {
        mutableStateOf(when { saved?.second != null -> SpeedPhase.COMPARISON; saved != null -> SpeedPhase.DIAGNOSIS; else -> SpeedPhase.INTRO })
    }
    var checkingAgain by remember { mutableStateOf(false) }
    var job by remember { mutableStateOf<Job?>(null) }
    var progress by remember { mutableFloatStateOf(0f) }
    var rateNow by remember { mutableDoubleStateOf(0.0) }
    var windows by remember { mutableStateOf<List<Double>>(emptyList()) }
    var error by remember { mutableStateOf<String?>(null) }

    fun start(again: Boolean) {
        if (busy || job?.isActive == true) return
        // a first check over an hour old is no baseline any more: this one starts over
        val second2 = again && first?.let { !SpeedCheck.isExpired(it, System.currentTimeMillis()) } == true
        val back = phase
        error = null; progress = 0f; rateNow = 0.0; windows = emptyList(); checkingAgain = second2
        phase = SpeedPhase.RUNNING
        job = scope.launch {
            try {
                val m = runner.measure(onSecond = { windows = it }, onTick = { f, r -> progress = f; rateNow = r })
                val base = first
                if (second2 && base != null) {
                    second = m; store.save(SpeedCheckSession(base, m)); phase = SpeedPhase.COMPARISON
                } else {
                    first = m; second = null; store.save(SpeedCheckSession(m)); phase = SpeedPhase.DIAGNOSIS
                }
            } catch (e: CancellationException) {
                phase = back
                throw e
            } catch (e: Throwable) {
                error = e.message ?: "The check failed"
                phase = back
            }
        }
    }

    // the screen stays on while a check runs: 30 s can outlast the phone's screen timeout
    val view = LocalView.current
    DisposableEffect(phase == SpeedPhase.RUNNING) {
        val running = phase == SpeedPhase.RUNNING
        if (running) view.keepScreenOn = true
        onDispose { if (running) view.keepScreenOn = false }
    }

    val title = when (phase) {
        SpeedPhase.INTRO -> ""                                  // the page's H1 says it
        SpeedPhase.RUNNING -> if (checkingAgain) "Checking again" else "Checking"
        SpeedPhase.DIAGNOSIS -> "Find my lost speed"
        SpeedPhase.COMPARISON -> "Before and after"
    }
    val diagnosis = if (phase == SpeedPhase.DIAGNOSIS) first?.let { SpeedCheck.diagnose(it, android.os.Build.MANUFACTURER, health) } else null
    KitScreen(
        title = title, onClose = onClose, closeIcon = KitIcons.close, closeLabel = "Close",
        bottom = {
            when (phase) {
                SpeedPhase.INTRO -> PrimaryAction("Start 30-second check", { start(false) }, enabled = !busy)
                SpeedPhase.RUNNING -> SecondaryAction("Stop", { job?.cancel() })
                SpeedPhase.DIAGNOSIS -> if (diagnosis == null || diagnosis.causes.all { it.kind == SpeedCheck.Kind.NO_LOST_SPEED }) {
                    // nothing is holding it back: no setting to change — Done leads, Check again is a fresh first check
                    PrimaryAction("Done", onClose)
                    SecondaryAction("Check again", { if (!busy) { store.clear(); first = null; second = null; start(false) } },
                        enabled = !busy)
                } else {
                    PrimaryAction("I changed it — check again", { start(true) }, enabled = !busy)
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        SecondaryAction("Done", onClose, Modifier.weight(1f))
                        SecondaryAction("Start over", { if (!busy) { store.clear(); first = null; second = null; start(false) } },
                            Modifier.weight(1f), enabled = !busy)
                    }
                }
                SpeedPhase.COMPARISON -> PrimaryAction("Done", { store.clear(); onClose() })
            }
        }
    ) {
        when (phase) {
            SpeedPhase.INTRO -> Intro(busy, error)
            SpeedPhase.RUNNING -> Running(checkingAgain, progress, rateNow, windows)
            SpeedPhase.DIAGNOSIS -> first?.let { m ->
                if (diagnosis != null) Diagnosis(m, diagnosis, busy, error, onOpenSettings = { openBatterySettings(context) })
            }
            SpeedPhase.COMPARISON -> {
                val a = first
                val b = second
                if (a != null && b != null) Comparison(a, b)
            }
        }
    }
}

/** "POWER SAVING IS ON" → "Power saving is on"; "1.42× FASTER" → "1.42× faster". */
private fun sentence(s: String): String = s.lowercase(Locale.getDefault()).replaceFirstChar { it.titlecase(Locale.getDefault()) }

@Composable
private fun Intro(busy: Boolean, error: String?) {
    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        IconCircle(KitIcons.bolt, Forge.amber, 72.dp)
        Spacer(Modifier.height(4.dp))
        H1("Find my lost speed", modifier = Modifier.semantics { heading() })
        Text("See how fast your phone really runs, and what is slowing it down.", style = Kit.body(16f), textAlign = androidx.compose.ui.text.style.TextAlign.Center)
    }
    KitCard(padding = 0.dp, gap = 0.dp) {
        Eyebrow("What it can find", Modifier.padding(start = 20.dp, end = 20.dp, top = 18.dp, bottom = 4.dp), Forge.ink1)
        FindRow(KitIcons.battery, Forge.amber, "Battery saver", "It caps the processor's speed")
        RowDivider()
        FindRow(KitIcons.bolt, Forge.amber, "A power setting", "Some phones slow down after a short burst, even when cool")
        RowDivider()
        FindRow(KitIcons.thermometer, Forge.emberText, "Heat", "A hot phone slows itself down to cool off")
    }
    Text("Takes 30 seconds. Keep the app open.", style = Kit.body(15f), textAlign = androidx.compose.ui.text.style.TextAlign.Center, modifier = Modifier.fillMaxWidth())
    Notices(busy, error)
}

@Composable
private fun FindRow(icon: androidx.compose.ui.graphics.vector.ImageVector, tint: Color, title: String, sub: String) {
    Row(Modifier.fillMaxWidth().heightIn(min = 68.dp).padding(horizontal = 20.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically) {
        IconCircle(icon, tint)
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = Kit.title(17f))
            Text(sub, style = Kit.body(15f))
        }
    }
}

@Composable
private fun Running(again: Boolean, progress: Float, rateNow: Double, windows: List<Double>) {
    val second = (progress * SpeedCheck.SECONDS).toInt().coerceAtMost(SpeedCheck.SECONDS)
    Eyebrow(if (again) "Second check · after your change" else "First check")
    Row(verticalAlignment = Alignment.Bottom) {
        Text(if (rateNow > 0) "%,.0f".fmt(rateNow) else "—", style = Kit.display(52f, tracking = -0.03f, lineHeight = 1.05f))
        Spacer(Modifier.width(8.dp))
        Text("work units a second", style = Kit.body(16f), modifier = Modifier.padding(bottom = 8.dp))
    }
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        SectionProgressBar(listOf(Forge.mint), listOf(progress.coerceIn(0f, 1f)))
        Text("Second %d of %d".format(second, SpeedCheck.SECONDS), style = Kit.mono(12f, Forge.ink1))
    }
    KitCard(padding = 20.dp, gap = 10.dp) {
        Sparkline(windows, Modifier.fillMaxWidth().height(90.dp))
        Text("Burst: seconds 1–5. Sustained: seconds 11–30.", style = Kit.body(12f))
    }
    Text("Every core works flat out, so the phone gets a little warm. Keep the app open.", style = Kit.body(13f))
}

@Composable
private fun Diagnosis(m: SpeedMeasurement, d: SpeedCheck.Diagnosis, busy: Boolean, error: String?, onOpenSettings: () -> Unit) {
    val kept = SpeedCheck.kept(m)
    val lead = d.causes.firstOrNull()?.kind ?: SpeedCheck.Kind.NO_LOST_SPEED
    H1(when (lead) {
        SpeedCheck.Kind.POWER_SAVING -> "Battery saver is holding it back"
        SpeedCheck.Kind.HELD_BACK_WHILE_COOL -> "A power setting is holding it back"
        SpeedCheck.Kind.HEAT -> "It slowed down from heat"
        SpeedCheck.Kind.NO_LOST_SPEED -> "No lost speed found"
    }, modifier = Modifier.semantics { heading() })
    KitCard(padding = 20.dp, gap = 10.dp) {
        Row(verticalAlignment = Alignment.Bottom) {
            Text("$kept%", style = Kit.display(52f, tracking = -0.03f, lineHeight = 1.05f))
            Spacer(Modifier.width(8.dp))
            Text("of its burst speed kept", style = Kit.body(16f), modifier = Modifier.padding(bottom = 8.dp))
        }
        Sparkline(m.perSecond, Modifier.fillMaxWidth().height(64.dp))
        Text("Burst %,.0f a second · sustained %,.0f a second".fmt(m.burst, m.sustained), style = Kit.mono(12f, Forge.ink1))
    }
    for (c in d.causes) CauseCard(c, onOpenSettings.takeIf {
        c.kind == SpeedCheck.Kind.POWER_SAVING || c.kind == SpeedCheck.Kind.HELD_BACK_WHILE_COOL })
    d.note?.let { Text(it, style = Kit.body(13f)) }
    Notices(busy, error)
}

@Composable
private fun Comparison(a: SpeedMeasurement, b: SpeedMeasurement) {
    val cmp = SpeedCheck.compare(a, b)
    val (color, tone) = when (cmp.change) {
        SpeedCheck.Change.FASTER -> Forge.teal to Verdict.Tone.TEAL
        SpeedCheck.Change.SLOWER -> Forge.amber to Verdict.Tone.AMBER
        SpeedCheck.Change.NO_CHANGE -> Forge.ink1 to Verdict.Tone.NEUTRAL
    }
    VerdictPill(sentence(cmp.title()), tone)
    H1(cmp.text, modifier = Modifier.semantics { heading() })
    val top = maxOf(a.burst, a.sustained, b.burst, b.sustained, 1.0)
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        RunBars("First check", a, top, Forge.ink2, Modifier.weight(1f))
        RunBars("Second check", b, top, color, Modifier.weight(1f))
    }
    Text("Work units a second. Burst: seconds 1–5 · sustained: seconds 11–30.", style = Kit.body(12f))
}

/** One check's burst and sustained as two bars on a scale shared with the other check. */
@Composable
private fun RunBars(title: String, m: SpeedMeasurement, top: Double, accent: Color, modifier: Modifier) {
    Column(
        modifier.softCard(Kit.tileShape).padding(16.dp)
            .semantics { contentDescription = "$title: burst %,.0f, sustained %,.0f work units a second".fmt(m.burst, m.sustained) },
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Eyebrow(title)
        Spacer(Modifier.height(10.dp))
        Row(Modifier.height(130.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            for ((label, v) in listOf("Burst" to m.burst, "Sustained" to m.sustained)) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Bottom,
                    modifier = Modifier.fillMaxHeight()) {
                    Text("%,.0f".fmt(v), style = Kit.mono(11f, Forge.ink0, FontWeight.Bold), maxLines = 1)
                    Spacer(Modifier.height(4.dp))
                    Box(Modifier.width(28.dp).fillMaxHeight((v / top).toFloat().coerceIn(0.02f, 0.78f))
                        .clip(RoundedCornerShape(topStart = 6.dp, topEnd = 6.dp))
                        .background(if (label == "Burst") accent.copy(alpha = 0.45f) else accent))
                    Spacer(Modifier.height(4.dp))
                    Text(label, style = Kit.mono(13f, Forge.ink1), maxLines = 1)
                }
            }
        }
    }
}

@Composable
private fun CauseCard(c: SpeedCheck.Cause, onOpenSettings: (() -> Unit)?) {
    val (accent, icon) = when (c.kind) {
        SpeedCheck.Kind.POWER_SAVING -> Forge.amber to KitIcons.battery
        SpeedCheck.Kind.HELD_BACK_WHILE_COOL -> Forge.amber to KitIcons.bolt
        SpeedCheck.Kind.HEAT -> Forge.emberText to KitIcons.thermometer
        SpeedCheck.Kind.NO_LOST_SPEED -> Forge.teal to KitIcons.check
    }
    KitCard(padding = 20.dp, gap = 10.dp) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconCircle(icon, accent)
            Spacer(Modifier.width(14.dp))
            Text(sentence(c.title), style = Kit.title(17f), modifier = Modifier.weight(1f))
        }
        Text(c.text, style = Kit.body(15f))
        for (step in c.steps) Row {
            Text("›", style = Kit.title(14f, accent), modifier = Modifier.width(14.dp))
            Text(step, style = Kit.body(15f))
        }
        if (onOpenSettings != null) SmallAction("Open battery settings", onOpenSettings, accent)
    }
}

@Composable
private fun Notices(busy: Boolean, error: String?) {
    if (busy) Text("A speed test or heat test is running. The check can start when it has finished.",
        style = Kit.body(13f, Forge.amber))
    if (error != null) Text("The check didn't finish: $error", style = Kit.body(13f, Forge.amber))
}

/** Work units per second, one point a second, from 0 up — the check's shape at a glance. */
@Composable
private fun Sparkline(values: List<Double>, modifier: Modifier) {
    val description = if (values.isEmpty()) "Work per second: no samples yet"
        else "Work per second over %d seconds, from %,.0f to %,.0f".fmt(values.size, values.first(), values.last())
    Canvas(modifier.clip(RoundedCornerShape(14.dp)).background(Forge.inset).semantics { contentDescription = description }) {
        if (values.size < 2) return@Canvas
        val top = (values.maxOrNull() ?: 1.0).coerceAtLeast(1.0) * 1.1
        val stepX = size.width / (SpeedCheck.SECONDS - 1)
        fun pt(i: Int) = Offset(i * stepX, (size.height - (values[i] / top).toFloat() * size.height))
        val line = Path().apply { moveTo(pt(0).x, pt(0).y); for (i in 1 until values.size) lineTo(pt(i).x, pt(i).y) }
        val area = Path().apply { addPath(line); lineTo(pt(values.size - 1).x, size.height); lineTo(0f, size.height); close() }
        drawPath(area, Brush.verticalGradient(listOf(Forge.mint.copy(alpha = 0.25f), Forge.mint.copy(alpha = 0f))))
        drawPath(line, Forge.mint, style = Stroke(2.5.dp.toPx(), join = StrokeJoin.Round))
    }
}

/**
 * Where the power settings are: the battery saver page while saver is on, else the battery page, else Settings —
 * whichever this phone has.
 */
fun openBatterySettings(context: Context) {
    val saverOn = try { (context.getSystemService(Context.POWER_SERVICE) as PowerManager).isPowerSaveMode } catch (_: Exception) { false }
    val pages = listOfNotNull(
        if (saverOn) Settings.ACTION_BATTERY_SAVER_SETTINGS else null,
        Intent.ACTION_POWER_USAGE_SUMMARY,
        Settings.ACTION_SETTINGS
    )
    for (action in pages) {
        try {
            context.startActivity(Intent(action).apply { if (context !is android.app.Activity) addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) })
            return
        } catch (_: ActivityNotFoundException) {
        } catch (_: SecurityException) {
        }
    }
}
