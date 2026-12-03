package com.example.thermohammer.ui.components

import com.example.thermohammer.data.fmt
import com.example.thermohammer.ui.kit.testName
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.example.thermohammer.engine.AiTest
import com.example.thermohammer.engine.BenchmarkTest
import com.example.thermohammer.engine.MemTest
import com.example.thermohammer.engine.RunKind
import com.example.thermohammer.engine.RunPhase
import com.example.thermohammer.engine.StressEngine
import com.example.thermohammer.engine.StressMode
import com.example.thermohammer.engine.StressState
import com.example.thermohammer.engine.UxTest
import com.example.thermohammer.engine.cpu.CpuTest
import com.example.thermohammer.ui.kit.Kit
import com.example.thermohammer.ui.kit.SectionDot
import com.example.thermohammer.ui.kit.SectionProgressBar
import com.example.thermohammer.ui.share.sectionColor
import com.example.thermohammer.ui.theme.Forge
import com.example.thermohammer.ui.theme.Ramp
import kotlin.math.ceil

// ─────────────────────────────────────────────────────────────────────────────
// THE TESTING STRIP (Running.dc.html) — the only chrome over a live test: the
// section's dot and name, "{i} of 5", the five-segment bar in section colours,
// the phone's temperature on the heat ramp, and Stop (asks first, as the old
// hold-to-abort did). On a translucent bg so the test stays visible.
// ─────────────────────────────────────────────────────────────────────────────

private val SECTIONS = listOf("CPU", "MEM", "GPU", "UX", "AI")

/** Where a benchmark is: the section (1…5, null before the first), a word on the test, and each section's fill. */
data class BenchPosition(val index: Int?, val test: String, val fill: List<Float>)

fun benchPosition(state: StressState): BenchPosition {
    val gpu = state.benchPlan.ifEmpty { BenchmarkTest.entries }
    fun part(done: Float, total: Float) = if (total <= 0f) 0f else (done / total).coerceIn(0f, 1f)
    val ai = state.aiTest; val cpu = state.cpuTest; val mem = state.memTest; val ux = state.uxTest; val g = state.benchTest
    val idx = when { ai != null -> 5; cpu != null -> 1; mem != null -> 2; ux != null -> 4; g != null -> 3; else -> null }
    val current = when (idx) {
        1 -> part(CpuTest.entries.filter { it.number < cpu!!.number }.sumOf { it.seconds } + state.cpuProgress * cpu!!.seconds,
            CpuTest.entries.sumOf { it.seconds }.toFloat())
        2 -> part(MemTest.entries.filter { it.number < mem!!.number }.sumOf { it.seconds } + state.memProgress * mem!!.seconds,
            MemTest.entries.sumOf { it.seconds }.toFloat())
        3 -> part(gpu.filter { it.number < g!!.number }.sumOf { it.seconds } + state.benchProgress * g!!.seconds,
            gpu.sumOf { it.seconds }.toFloat())
        4 -> part(UxTest.entries.filter { it.number < ux!!.number }.sumOf { it.seconds } + state.uxProgress * ux!!.seconds,
            UxTest.entries.sumOf { it.seconds }.toFloat())
        5 -> part(AiTest.entries.filter { it.number < ai!!.number }.sumOf { it.seconds } + state.aiProgress * ai!!.seconds,
            AiTest.entries.sumOf { it.seconds }.toFloat())
        else -> 0f
    }
    val fill = List(5) { i -> when { idx == null -> 0f; i + 1 < idx -> 1f; i + 1 == idx -> current; else -> 0f } }
    val test = when (idx) {
        1 -> testName(cpu!!) + state.cpuRate.takeIf { it >= 0 }?.let { " · %s ops/s".format(num(it)) }.orEmpty()
        2 -> testName(mem!!) + state.memRate.takeIf { it >= 0 }?.let { " · %s %s".format(num(it), state.memUnit.lowercase()) }.orEmpty()
        3 -> testName(g!!) +
            state.gpuFps.takeIf { it >= 0 }?.let { " · %.1f fps".format(it) }.orEmpty()
        4 -> testName(ux!!) + state.uxValue.takeIf { it >= 0 }?.let { " · %s %s".format(num(it), state.uxUnit.lowercase()) }.orEmpty()
        5 -> testName(ai!!) + state.aiRate.takeIf { it >= 0 }?.let { " · %s inferences/s".format(num(it)) }.orEmpty()
        else -> if (state.phase == RunPhase.COOLDOWN) (if (state.busyWait) "Waiting for the phone to settle" else "Cooling down")
            else "Getting ready"
    }
    return BenchPosition(idx, test, fill)
}

private fun num(v: Double) = if (v < 100) "%.1f".fmt(v) else "%,.0f".fmt(v)

/** A stress run's progress, 0…1, and how long is left (s): warm-up + the starting-speed window + the chosen length. */
fun stressProgress(state: StressState): Pair<Float, Int> {
    val warm = StressEngine.WARMUP_MS / 1000f
    val cal = StressEngine.CALIBRATION_MS / 1000f
    val measured = (state.testDuration.seconds ?: 300).toFloat()
    val total = warm + cal + measured
    val elapsed = when (state.phase) {
        RunPhase.WARMUP, RunPhase.CALIBRATION -> (state.preRunIps.size * StressEngine.SAMPLE_MS / 1000f).coerceAtMost(warm + cal)
        RunPhase.MEASURED -> warm + cal + state.elapsedSeconds
        else -> 0f
    }.coerceIn(0f, total)
    return elapsed / total to ceil(total - elapsed).toInt().coerceAtLeast(0)
}

fun stressPhaseWords(state: StressState): String = when (state.phase) {
    RunPhase.COOLDOWN -> if (state.busyWait) "Waiting for the phone to settle" else "Cooling down first"
    RunPhase.WARMUP -> "Warming up"
    RunPhase.CALIBRATION -> "Measuring the starting speed"
    RunPhase.MEASURED -> "Under load"
    RunPhase.IDLE -> "Getting ready"
}

@Composable
fun TestingStrip(state: StressState, onStop: () -> Unit, modifier: Modifier = Modifier) {
    val bench = state.runKind == RunKind.BENCHMARK
    var confirm by remember { mutableStateOf(false) }
    val name: String
    val dot: Color
    val step: String?
    val detail: String
    val colors: List<Color>
    val fill: List<Float>
    if (bench) {
        val p = benchPosition(state)
        name = p.index?.let { com.example.thermohammer.ui.kit.sectionLabel(SECTIONS[it - 1]) } ?: "Benchmark"
        dot = p.index?.let { sectionColor(SECTIONS[it - 1]) } ?: Forge.ice
        step = p.index?.let { "$it of 5" }
        detail = p.test
        colors = SECTIONS.map { sectionColor(it) }
        fill = p.fill
    } else {
        val (f, left) = stressProgress(state)
        name = "Stress test"
        dot = if (state.stressMode == StressMode.GPU) Forge.phaseCalibration else com.example.thermohammer.ui.theme.cpuColor()
        step = if (state.phase == RunPhase.MEASURED) "%d:%02d left".format(left / 60, left % 60) else null
        detail = stressPhaseWords(state) + state.gpuFps.takeIf { it >= 0 && state.stressMode != StressMode.CPU }
            ?.let { " · %.1f fps".format(it) }.orEmpty()
        colors = listOf(Forge.teal)
        fill = listOf(f)
    }
    val shown = fill.map { animateFloatAsState(it, tween(400, easing = LinearEasing), label = "strip").value }

    Column(
        modifier.fillMaxWidth().background(Forge.bg.copy(alpha = 0.8f)).padding(horizontal = 16.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            SectionDot(dot, 10.dp)
            Spacer(Modifier.width(8.dp))
            Text(name, style = Kit.title(15f), maxLines = 1)
            Spacer(Modifier.width(8.dp))
            Text(detail, style = Kit.mono(12f, Forge.ink1), maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f))
            if (step != null) {
                Spacer(Modifier.width(8.dp))
                Text(step, style = Kit.mono(12f, Forge.ink0))
            }
            if (state.cpuTemp > 0f) {
                Spacer(Modifier.width(12.dp))
                SectionDot(Ramp.forTemp(state.cpuTemp), 8.dp)
                Spacer(Modifier.width(5.dp))
                Text("%.0f °C".format(state.cpuTemp), style = Kit.mono(12f, Forge.ink0))
            }
            Spacer(Modifier.width(10.dp))
            Box(
                Modifier.height(44.dp).clip(RoundedCornerShape(12.dp)).border(1.dp, Forge.hair2, RoundedCornerShape(12.dp))
                    .clickable(role = Role.Button) { confirm = true }.padding(horizontal = 14.dp),
                contentAlignment = Alignment.Center
            ) { Text("Stop", style = Kit.title(14f)) }
        }
        SectionProgressBar(colors, shown)
    }

    if (confirm) AlertDialog(
        onDismissRequest = { confirm = false },
        containerColor = Forge.raised,
        title = { Text(if (bench) "Stop the benchmark?" else "Stop the stress test?", style = Kit.title(18f)) },
        text = { Text(if (bench) "The run ends here and isn't scored." else "The run ends here and isn't saved.", style = Kit.body(14f)) },
        confirmButton = { TextButton(onClick = { confirm = false; onStop() }) { Text("Stop", style = Kit.title(15f, Forge.amber)) } },
        dismissButton = { TextButton(onClick = { confirm = false }) { Text("Keep going", style = Kit.title(15f, Forge.teal)) } }
    )
}
