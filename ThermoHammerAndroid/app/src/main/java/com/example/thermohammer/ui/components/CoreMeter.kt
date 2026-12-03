package com.example.thermohammer.ui.components

import androidx.compose.animation.core.*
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
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.example.thermohammer.engine.ClusterTopology
import com.example.thermohammer.engine.CpuCoreFreq
import com.example.thermohammer.ui.kit.Eyebrow
import com.example.thermohammer.ui.kit.Kit
import com.example.thermohammer.ui.theme.*
import kotlin.math.min

// ─────────────────────────────────────────────────────────────────────────────
// PROCESSOR CORES — each core's clock speed, grouped the way the chip groups them,
// and each worker thread's work against its own start.
//
//   · one card per cluster, named by its top clock: efficiency / middle / performance / fastest
//   · per-core rings show scaling_cur_freq ÷ the core's top clock (real readings), and a cap when one is imposed
//   · the worker threads' rings stay separate, with the honest note that Android moves them between cores
// ─────────────────────────────────────────────────────────────────────────────

@Composable
fun CoreStatusView(
    coreImpacts: List<Float>,
    cpuFrequencies: List<CpuCoreFreq> = emptyList(),
    topology: ClusterTopology? = null,
    modifier: Modifier = Modifier
) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .background(Forge.surface)
            .border(1.dp, Forge.hairline, RoundedCornerShape(18.dp))
            .padding(16.dp)
    ) {
        Eyebrow("Processor cores")
        Spacer(Modifier.height(4.dp))
        Text("How fast each core runs now, against its top speed, grouped as the chip groups them.", style = Kit.body(12f))
        Spacer(Modifier.height(12.dp))

        // ── One card per cluster ─────────────────────────────────────────────
        if (topology != null && cpuFrequencies.isNotEmpty()) {
            val order = topology.maxKHzPerCluster.indices.sortedBy { topology.maxKHzPerCluster[it] }
            order.forEachIndexed { rank, ci ->
                val cores = topology.clusters[ci]
                val maxGHz = topology.maxKHzPerCluster[ci] / 1_000_000.0
                val name = clusterName(rank, order.size, cores.size)
                ClusterCard(
                    name = name,
                    ghzLabel = "up to %.2f GHz".format(maxGHz),
                    cores = cores,
                    freqs = cpuFrequencies,
                    accent = clusterAccent(rank, order.size)
                )
                if (rank != order.lastIndex) Spacer(Modifier.height(10.dp))
            }
        }

        // ── The worker threads ───────────────────────────────────────────────
        if (coreImpacts.isNotEmpty()) {
            Spacer(Modifier.height(14.dp))
            Eyebrow("Each thread's work")
            Spacer(Modifier.height(8.dp))
            val rows = coreImpacts.chunked(4)
            rows.forEachIndexed { rowIdx, row ->
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
                    row.forEachIndexed { k, impact ->
                        WorkerGauge(
                            index = rowIdx * 4 + k + 1,
                            impact = impact,
                            modifier = Modifier.weight(1f)
                        )
                    }
                    repeat(4 - row.size) { Spacer(Modifier.weight(1f)) }
                }
                Spacer(Modifier.height(10.dp))
            }
            Text(
                "Against each thread's own starting speed. Android moves the threads between cores; they aren't tied to one.",
                style = Kit.body(12f, Forge.ink2)
            )
        }
    }
}

private fun clusterName(rank: Int, total: Int, cores: Int): String {
    val plural = cores != 1
    return when {
        total <= 1 -> "All cores"
        total == 2 -> if (rank == 0) "Efficiency " + (if (plural) "cores" else "core") else "Performance " + (if (plural) "cores" else "core")
        rank == 0 -> "Efficiency " + (if (plural) "cores" else "core")
        rank == total - 1 -> "Fastest " + (if (plural) "cores" else "core")
        else -> "Middle " + (if (plural) "cores" else "core")
    }
}

private fun clusterAccent(rank: Int, total: Int): Color = when {
    total <= 1 -> Forge.phaseMeasured
    rank == 0 -> Forge.phasePreFlight        // efficiency = cool blue
    rank == total - 1 -> Ramp.at(0.62f)      // fastest = ember
    else -> Forge.phaseCalibration           // middle = violet
}

@Composable
private fun ClusterCard(
    name: String,
    ghzLabel: String,
    cores: List<Int>,
    freqs: List<CpuCoreFreq>,
    accent: Color
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(Forge.raised)
            .border(1.dp, Forge.hairline, RoundedCornerShape(14.dp))
            .padding(horizontal = 12.dp, vertical = 10.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(8.dp).clip(RoundedCornerShape(50)).background(accent))
            Spacer(Modifier.width(8.dp))
            Text(name, style = Kit.title(13f, Forge.ink0))
            Text("  ×${cores.size}", style = Kit.mono(12f, Forge.ink1))
            Spacer(Modifier.weight(1f))
            Text(ghzLabel, style = Kit.mono(11f, Forge.ink2))
        }
        Spacer(Modifier.height(10.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
            cores.forEach { core ->
                val f = freqs.getOrNull(core)
                CoreFreqGauge(core = core, freq = f, accent = accent, modifier = Modifier.weight(1f))
            }
        }
    }
}

/** Per-core ring — arc = scaling_cur ÷ the core's top clock; empty when the core is switched off. */
@Composable
private fun CoreFreqGauge(core: Int, freq: CpuCoreFreq?, accent: Color, modifier: Modifier = Modifier) {
    val ratio = ((freq?.percentOfMax ?: 0) / 100f).coerceIn(0f, 1f)
    val cap = freq?.capPercentOfMax
    val online = freq?.isOnline == true

    val animRatio by animateFloatAsState(ratio, tween(400, easing = FastOutSlowInEasing), label = "core_freq_$core")
    val description = when {
        !online -> "Core $core: switched off"
        cap != null && cap < 100 -> "Core $core: ${(ratio * 100).toInt()}% of its top speed, capped at $cap%"
        else -> "Core $core: ${(ratio * 100).toInt()}% of its top speed"
    }

    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = modifier.semantics { contentDescription = description }) {
        Box(Modifier.size(46.dp), contentAlignment = Alignment.Center) {
            Canvas(Modifier.size(46.dp)) {
                val stroke = 4.dp.toPx()
                val r = (min(size.width, size.height) - stroke) / 2f
                val c = Offset(size.width / 2, size.height / 2)
                val tl = Offset(c.x - r, c.y - r)
                val sz = Size(r * 2, r * 2)

                // track
                drawArc(Forge.hairline, -90f, 360f, false, tl, sz, style = Stroke(stroke))

                if (online) {
                    // the imposed ceiling, when there is one (a sign of throttling)
                    if (cap != null && cap < 100) {
                        drawArc(
                            Ramp.at(0.85f).copy(alpha = 0.5f), -90f, 360f * cap / 100f, false,
                            tl, sz, style = Stroke(stroke + 2f)
                        )
                    }
                    // current clock
                    drawArc(
                        Ramp.at(1f - animRatio), -90f, 360f * animRatio, false,
                        tl, sz, style = Stroke(stroke, cap = StrokeCap.Round)
                    )
                }
            }
            Text(
                if (online) "%d%%".format((animRatio * 100).toInt()) else "Off",
                style = Kit.mono(10f, if (online) Forge.ink0 else Forge.ink2, FontWeight.Bold)
            )
        }
        Spacer(Modifier.height(3.dp))
        Text("Core $core", style = Kit.mono(10f, Forge.ink1), maxLines = 1, overflow = TextOverflow.Clip)
        if (cap != null && cap < 100 && online) {
            Text("Max $cap%", style = Kit.mono(10f, Forge.emberText, FontWeight.Bold), maxLines = 1, overflow = TextOverflow.Clip)
        }
    }
}

/** A worker thread's ring — its work against its own starting speed. */
@Composable
fun WorkerGauge(index: Int, impact: Float, modifier: Modifier = Modifier) {
    val anim by animateFloatAsState(impact, tween(500, easing = FastOutSlowInEasing), label = "worker_$index")
    val isIdle = anim <= 0.5f
    val ringColor = if (isIdle) Forge.ink2.copy(alpha = 0.4f) else Ramp.forCapacity(anim)
    val valueText = when {
        isIdle -> "Idle"
        anim >= 99.5f -> "100%"
        else -> "−${(100f - anim).toInt()}%"
    }
    val description = when {
        isIdle -> "Thread $index: idle"
        anim >= 99.5f -> "Thread $index: at its starting speed"
        else -> "Thread $index: ${(100f - anim).toInt()}% below its starting speed"
    }

    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = modifier
            .clip(RoundedCornerShape(14.dp))
            .background(Forge.raised)
            .border(1.dp, Forge.hairline, RoundedCornerShape(14.dp))
            .padding(vertical = 10.dp)
            .semantics { contentDescription = description }
    ) {
        Box(contentAlignment = Alignment.Center, modifier = Modifier.size(56.dp)) {
            Canvas(Modifier.size(56.dp)) {
                val stroke = 5.dp.toPx()
                val r = (min(size.width, size.height) - stroke) / 2f
                val c = Offset(size.width / 2, size.height / 2)
                val tl = Offset(c.x - r, c.y - r)
                val sz = Size(r * 2, r * 2)
                drawArc(Forge.hairline, -90f, 360f, false, tl, sz, style = Stroke(stroke))
                if (!isIdle) {
                    drawArc(
                        ringColor, -90f, maxOf(0.05f, anim / 100f) * 360f, false,
                        tl, sz, style = Stroke(stroke, cap = StrokeCap.Round)
                    )
                }
            }
            Text(valueText, style = Kit.mono(12f, if (isIdle) Forge.ink2 else Forge.ink0, FontWeight.Bold))
        }
        Spacer(Modifier.height(4.dp))
        Text("Thread $index", style = Kit.mono(10f, Forge.ink1), maxLines = 1)
    }
}
