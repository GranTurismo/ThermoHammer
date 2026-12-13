package com.example.thermohammer.ui.screens

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.example.thermohammer.data.RunFacts
import com.example.thermohammer.engine.RunKind
import com.example.thermohammer.engine.RunPhase
import com.example.thermohammer.engine.StressMode
import com.example.thermohammer.ui.components.CancelTestDialog
import com.example.thermohammer.ui.components.benchOverall
import com.example.thermohammer.ui.components.benchPosition
import com.example.thermohammer.ui.components.stressProgress
import com.example.thermohammer.ui.components.timeLeftWords
import com.example.thermohammer.ui.kit.*
import com.example.thermohammer.ui.theme.Forge

/**
 * Running.dc.html: what shows while a run is on but no live test covers the screen: a header with Cancel, the progress ring
 * (percent and time left), the steps, the phone's temperature and battery, and one calm tip. The speed test's cooldown before
 * its first test and the heat test use it; the live tests keep their own full-screen stage (GpuStage), whose render
 * surfaces are untouched. The heat test keeps its live chart, cores and sensors below the first screen.
 */
@Composable
fun RunningScreen(
    state: com.example.thermohammer.engine.StressState,
    topology: com.example.thermohammer.engine.ClusterTopology,
    benchmarkMinutes: Int,
    onStop: () -> Unit
) {
    val bench = state.runKind == RunKind.BENCHMARK
    var confirm by remember { mutableStateOf(false) }
    val temp = state.cpuTemp.takeIf { it > 0f } ?: state.batteryTemp.takeIf { it > 0f }
    val cooling = state.phase == RunPhase.COOLDOWN

    // the ring: how far, and what is left. Only the timed tests count for the speed test; its cooldown has no fixed length.
    val progress: Float; val centre: String; val sub: String; val description: String
    if (bench) {
        val (all, left) = benchOverall(state)
        val started = benchPosition(state).index != null
        progress = if (started) all else 0f
        centre = if (started) "${(all * 100).toInt()}%" else if (state.busyWait) "Waiting" else "Getting ready"
        sub = if (started) timeLeftWords(left) else "then about $benchmarkMinutes min of tests"
        description = if (started) "Speed test ${centre}, ${sub}" else "Speed test getting ready"
    } else {
        val (f, left) = stressProgress(state)
        progress = f
        val running = f > 0f
        centre = if (running) "${(f * 100).toInt()}%" else if (cooling) "Cooling down" else "Getting ready"
        sub = if (running) timeLeftWords(left) else "then ${(state.testDuration.seconds ?: 300) / 60} min at full power"
        description = "Heat test ${centre}, ${sub}"
    }

    Column(Modifier.fillMaxSize()) {
        // header: the test's name and Cancel (asks first)
        Row(Modifier.fillMaxWidth().padding(start = Kit.screenPadding, end = 8.dp, top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(if (bench) "Speed test" else "Heat test", style = Kit.display(22f, tracking = -0.01f), modifier = Modifier.weight(1f)
                .semantics { heading() })
            Box(Modifier.heightIn(min = 48.dp).clip(androidx.compose.foundation.shape.RoundedCornerShape(12.dp))
                .clickable(role = Role.Button) { confirm = true }.padding(horizontal = 14.dp), contentAlignment = Alignment.Center) {
                Text("Cancel", style = Kit.title(17f, Forge.ink1))
            }
        }
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = Kit.screenPadding),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(18.dp)
        ) {
            Spacer(Modifier.height(2.dp))
            ProgressRing(progress, description = description) {
                val fs = LocalDensity.current.fontScale.coerceAtLeast(1f)
                Text(centre, style = Kit.display(if (centre.endsWith("%")) 56f / fs else 26f / fs, tracking = -0.02f), maxLines = 2,
                    textAlign = androidx.compose.ui.text.style.TextAlign.Center)
                Text(sub, style = Kit.body(16f), textAlign = androidx.compose.ui.text.style.TextAlign.Center)
            }

            // the steps: where the run is, in plain words
            val steps: List<Pair<String, StepState>> = if (bench) {
                val idx = benchPosition(state).index
                // the run's order: processor, memory, graphics, smoothness (everyday apps), AI features
                listOf("Processor", "Memory", "Graphics", "Smoothness", "AI features").mapIndexed { i, name ->
                    name to when {
                        idx == null -> if (i == 0) StepState.NEXT else StepState.WAITING
                        i + 1 < idx -> StepState.DONE
                        i + 1 == idx -> StepState.NOW
                        i + 1 == idx + 1 -> StepState.NEXT
                        else -> StepState.WAITING
                    }
                }
            } else {
                val order = listOf(RunPhase.COOLDOWN, RunPhase.WARMUP, RunPhase.CALIBRATION, RunPhase.MEASURED)
                val at = order.indexOf(state.phase).coerceAtLeast(0)
                listOf("Cooling down", "Warming up", "Measuring the starting speed", "Under full load").mapIndexed { i, name ->
                    name to when { i < at -> StepState.DONE; i == at -> StepState.NOW; i == at + 1 -> StepState.NEXT; else -> StepState.WAITING }
                }
            }
            KitCard(padding = 8.dp, gap = 0.dp, modifier = Modifier.fillMaxWidth()) {
                steps.forEach { (name, st) -> StepRow(name, st) }
            }

            // the phone: its temperature and its battery, as they are now
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                StatTile("Temperature", temp?.let { "%.0f °C".format(it) } ?: "—", Modifier.weight(1f),
                    suffix = temp?.let { tempWord(it) }, suffixColor = temp?.let { tempColor(it) } ?: Forge.ink1)
                if (state.currentBatteryLevel > 0) StatTile("Battery", "${state.currentBatteryLevel}%", Modifier.weight(1f))
            }

            // one calm line
            Text(when {
                state.busyWait -> "Android is busy in the background. The test starts by itself when it is quiet."
                cooling && temp != null && state.cooldownTargetC > 0f ->
                    "Cooling the phone from %.0f °C to %.0f °C first, so every run starts the same. The test starts by itself.".format(temp, state.cooldownTargetC)
                bench -> "Leave the screen on and put the phone down. It is normal for it to get a little warm."
                else -> "Keep the app open. The phone gets warm: that is what this test measures."
            }, style = Kit.body(16f), textAlign = androidx.compose.ui.text.style.TextAlign.Center, modifier = Modifier.padding(horizontal = 8.dp))

            // the heat test keeps its live chart, cores and sensors
            if (!bench) {
                Text(state.chartPoints.lastOrNull()?.let { "Speed now: %.0f%% of the start.".format(it.score) } ?: "", style = Kit.body(14f))
                com.example.thermohammer.ui.components.StabilityChart(
                    points = state.chartPoints, events = state.thermalEvents, stamps = state.recordedStamps,
                    baselineIps = state.baselineIps, preRunIps = state.preRunIps, preRunMarkIdx = state.calibrationMarkIdx,
                    gpuBaselineFps = if (state.stressMode == StressMode.COMBINED) state.gpuBaselineFps else 0.0,
                    preRunGpuFps = state.preRunGpuFps)
                if (state.coreImpacts.isNotEmpty()) com.example.thermohammer.ui.components.CoreStatusView(
                    coreImpacts = state.coreImpacts, cpuFrequencies = state.cpuFrequencies, topology = topology)
                com.example.thermohammer.ui.components.ThermalMonitoringPanel(state)
            }
            Spacer(Modifier.height(16.dp))
        }
    }
    if (confirm) CancelTestDialog(bench, { confirm = false }, { confirm = false; onStop() })
}

private enum class StepState { DONE, NOW, NEXT, WAITING }

@Composable
private fun StepRow(name: String, st: StepState) {
    val label = when (st) { StepState.DONE -> "Done"; StepState.NOW -> "Testing now"; StepState.NEXT -> "Next"; StepState.WAITING -> "Waiting" }
    Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(horizontal = 10.dp).semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.CenterVertically) {
        Canvas(Modifier.size(26.dp)) {
            val c = Offset(size.width / 2, size.height / 2)
            when (st) {
                StepState.DONE -> {
                    drawCircle(Forge.teal, size.minDimension / 2)
                    val p = androidx.compose.ui.graphics.Path().apply {
                        moveTo(size.width * 0.29f, size.height * 0.52f); lineTo(size.width * 0.44f, size.height * 0.67f); lineTo(size.width * 0.72f, size.height * 0.36f)
                    }
                    drawPath(p, Forge.onTeal, style = Stroke(2.2.dp.toPx(), cap = StrokeCap.Round, join = androidx.compose.ui.graphics.StrokeJoin.Round))
                }
                StepState.NOW -> {
                    drawCircle(Forge.teal.copy(alpha = 0.6f), size.minDimension / 2 - 1.dp.toPx(), c, style = Stroke(2.dp.toPx()))
                    drawCircle(Forge.teal.copy(alpha = 0.7f), 5.dp.toPx(), c)
                }
                else -> drawCircle(Forge.hair2, size.minDimension / 2 - 1.dp.toPx(), c, style = Stroke(2.dp.toPx()))
            }
        }
        Spacer(Modifier.width(14.dp))
        Text(name, style = Kit.display(19f, if (st == StepState.NOW || st == StepState.DONE) Forge.ink0 else Forge.ink1, tracking = -0.01f)
            .copy(fontWeight = if (st == StepState.NOW) androidx.compose.ui.text.font.FontWeight.Bold else androidx.compose.ui.text.font.FontWeight.Medium),
            modifier = Modifier.weight(1f))
        Text(label, style = Kit.title(15f, if (st == StepState.NOW) Forge.teal else Forge.ink2).copy(
            fontWeight = if (st == StepState.NOW) androidx.compose.ui.text.font.FontWeight.SemiBold else androidx.compose.ui.text.font.FontWeight.Normal))
    }
}

/** "fine" under 40 °C (the same line the ready sentence uses), "warm" to 45, then "hot". */
private fun tempWord(c: Float) = when { c < 40f -> "fine"; c < 45f -> "warm"; else -> "hot" }
private fun tempColor(c: Float): Color = when { c < 40f -> Forge.teal; c < 45f -> Forge.amber; else -> Forge.emberText }
