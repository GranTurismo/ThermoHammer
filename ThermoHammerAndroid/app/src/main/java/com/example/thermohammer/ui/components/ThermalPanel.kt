package com.example.thermohammer.ui.components

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.example.thermohammer.engine.StressState
import com.example.thermohammer.ui.kit.Eyebrow
import com.example.thermohammer.ui.kit.Kit
import com.example.thermohammer.ui.kit.KitIcon
import com.example.thermohammer.ui.kit.KitIcons
import com.example.thermohammer.ui.theme.*

// ─────────────────────────────────────────────────────────────────────────────
// TEMPERATURES (was "Thermal horizon")
//
//   · the chip's temperature as a number on the heat ramp + a sparkline of this screen's history
//   · every readable sensor as a small cell, hottest first
//   · battery, current, power and work per watt — power is estimated from the battery gauge, and
//     anything the phone doesn't report says so
// ─────────────────────────────────────────────────────────────────────────────

@Composable
fun ThermalMonitoringPanel(state: StressState, modifier: Modifier = Modifier) {
    var expanded by remember { mutableStateOf(false) }

    // UI-side temp history for the sparkline (per-second samples while panel lives)
    val tempHistory = remember { mutableStateListOf<Float>() }
    LaunchedEffect(state.cpuTemp) {
        if (state.cpuTemp > 0f) {
            tempHistory.add(state.cpuTemp)
            if (tempHistory.size > 120) tempHistory.removeAt(0)
        }
    }

    // Power telemetry from the newest stamp
    val lastStamp = state.recordedStamps.lastOrNull()
    val drawMw = lastStamp?.let {
        if (it.battCurrentUa != null && it.battVoltageMv > 0)
            it.battCurrentUa.toDouble() * it.battVoltageMv / 1_000_000.0 else null
    }
    val perfWatt = state.scorecard?.perfPerWatt

    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .background(Forge.surface)
            .border(1.dp, Forge.hairline, RoundedCornerShape(18.dp))
            .padding(16.dp)
    ) {
        // ── Header ────────────────────────────────────────────────────────────
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
            Eyebrow("Temperatures", Modifier.weight(1f))
            if (state.thermalSensors.isNotEmpty()) {
                Row(
                    Modifier.heightIn(min = 44.dp).clip(RoundedCornerShape(10.dp))
                        .clickable(role = Role.Button) { expanded = !expanded }.padding(horizontal = 6.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(if (expanded) "Fewer sensors" else "All sensors", style = Kit.title(13f, Forge.teal))
                    KitIcon(KitIcons.chevron, Forge.teal, 16.dp,
                        Modifier.graphicsLayer { rotationZ = if (expanded) -90f else 90f })
                }
            }
        }
        Spacer(Modifier.height(10.dp))

        // ── Hero row: the chip's temperature + sparkline ─────────────────────
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Column {
                Text("Chip", style = Kit.body(13f))
                Spacer(Modifier.height(2.dp))
                Row(verticalAlignment = Alignment.Bottom) {
                    Text(
                        if (state.cpuTemp > 0f) "%.1f".format(state.cpuTemp) else "—",
                        style = Kit.mono(32f, Forge.ink0, FontWeight.Bold)
                    )
                    Text(" °C", style = Kit.mono(14f, Forge.ink1), modifier = Modifier.padding(bottom = 4.dp))
                }
                if (state.cpuTemp > 0f) Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(8.dp).clip(RoundedCornerShape(50)).background(Ramp.forTemp(state.cpuTemp)))
                    Spacer(Modifier.width(6.dp))
                    Text(tempWord(state.cpuTemp), style = Kit.body(12f))
                } else Text("Not reported", style = Kit.body(12f, Forge.ink2))
            }
            Spacer(Modifier.weight(1f))
            // Sparkline
            val sparkDescription = if (tempHistory.size < 2) "Chip temperature history: not enough samples yet"
                else "Chip temperature over the last %d seconds, from %.0f to %.0f °C"
                    .format(tempHistory.size, tempHistory.min(), tempHistory.max())
            Box(
                modifier = Modifier
                    .width(130.dp)
                    .height(48.dp)
                    .semantics { contentDescription = sparkDescription }
            ) {
                Canvas(Modifier.fillMaxSize().padding(end = 22.dp)) {
                    if (tempHistory.size < 2) return@Canvas
                    val w = size.width; val h = size.height
                    val tMin = tempHistory.min()
                    val tMax = maxOf(tempHistory.max(), tMin + 1f)
                    fun px(i: Int) = i.toFloat() / (tempHistory.size - 1) * w
                    fun py(t: Float) = h - ((t - tMin) / (tMax - tMin)) * (h - 4f) - 2f

                    val path = Path()
                    path.moveTo(px(0), py(tempHistory[0]))
                    for (i in 1 until tempHistory.size) path.lineTo(px(i), py(tempHistory[i]))
                    drawPath(
                        path,
                        Brush.horizontalGradient(
                            listOf(Forge.ink2.copy(alpha = 0.6f), Ramp.forTemp(tempHistory.last()))
                        ),
                        style = Stroke(2.5f)
                    )
                    // latest point
                    drawCircle(Ramp.forTemp(tempHistory.last()), 3.5f, Offset(px(tempHistory.size - 1), py(tempHistory.last())))
                }
                if (tempHistory.size >= 2) {
                    Text("%.0f°".format(tempHistory.max()), style = Kit.mono(10f, Forge.ink2), modifier = Modifier.align(Alignment.TopEnd))
                    Text("%.0f°".format(tempHistory.min()), style = Kit.mono(10f, Forge.ink2), modifier = Modifier.align(Alignment.BottomEnd))
                }
            }
        }

        Spacer(Modifier.height(14.dp))

        // ── Every readable sensor, hottest first ─────────────────────────────
        if (state.thermalSensors.isNotEmpty()) {
            val zones = state.thermalSensors.sortedByDescending { it.second }
            val visible = if (expanded) zones else zones.take(8)
            visible.chunked(2).forEach { pair ->
                Row(
                    modifier = Modifier.fillMaxWidth().padding(bottom = 6.dp),
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    pair.forEach { (name, temp) ->
                        ZoneCell(name = name, tempC = temp, modifier = Modifier.weight(1f))
                    }
                    if (pair.size == 1) Spacer(Modifier.weight(1f))
                }
            }
            if (!expanded && zones.size > 8) {
                Text(
                    "${zones.size - 8} more ${if (zones.size - 8 == 1) "sensor" else "sensors"} under “All sensors”",
                    style = Kit.body(12f, Forge.ink2),
                    modifier = Modifier.padding(top = 2.dp)
                )
            }
            Spacer(Modifier.height(10.dp))
        }

        // ── Battery and power ─────────────────────────────────────────────────
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            TelemetryChip(
                label = "Battery",
                value = if (state.batteryTemp > 0f) "%.1f °C".format(state.batteryTemp) else "—",
                modifier = Modifier.weight(1f)
            )
            TelemetryChip(
                label = "Current",
                value = lastStamp?.battCurrentUa?.let { "%.0f mA".format(it / 1000.0) } ?: "n/a",
                modifier = Modifier.weight(1f)
            )
            TelemetryChip(
                label = "Power",
                value = drawMw?.let { "≈ %.2f W".format(it) } ?: "n/a",
                modifier = Modifier.weight(1f)
            )
            TelemetryChip(
                label = "Per watt",
                value = perfWatt?.let { "≈ %.1fk".format(it / 1000f) } ?: "n/a",
                modifier = Modifier.weight(1f)
            )
        }
        Spacer(Modifier.height(8.dp))
        Text(
            "Power is estimated from the phone's battery gauge, not measured with a meter. “n/a”: the phone doesn't report it.",
            style = Kit.body(12f, Forge.ink2)
        )

        // ── Full sensor list ──────────────────────────────────────────────────
        if (expanded && state.thermalSensors.isNotEmpty()) {
            Spacer(Modifier.height(12.dp))
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(max = 220.dp)
                    .verticalScroll(rememberScrollState())
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    state.thermalSensors.sortedByDescending { it.second }.forEach { (name, temp) ->
                        Row(
                            modifier = Modifier.fillMaxWidth().heightIn(min = 28.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                name.replace("-", " ").replace("_", " "),
                                style = Kit.mono(12f, Forge.ink1),
                                maxLines = 1, overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f)
                            )
                            Spacer(Modifier.width(8.dp))
                            Box(Modifier.size(6.dp).clip(RoundedCornerShape(50)).background(Ramp.forTemp(temp)))
                            Spacer(Modifier.width(6.dp))
                            Text("%.1f °C".format(temp), style = Kit.mono(12f, Forge.ink0, FontWeight.Bold))
                        }
                    }
                }
            }
        }
    }
}

/** A temperature in a word, so the heat colour never stands alone. */
private fun tempWord(c: Float): String = when {
    c < 40f -> "Cool"
    c < 50f -> "Warm"
    c < 65f -> "Hot"
    else -> "Very hot"
}

@Composable
private fun ZoneCell(name: String, tempC: Float, modifier: Modifier = Modifier) {
    val tint = Ramp.forTemp(tempC)
    Row(
        modifier = modifier
            .clip(RoundedCornerShape(10.dp))
            .background(Forge.raised)
            .border(1.dp, Forge.hairline, RoundedCornerShape(10.dp))
            .padding(horizontal = 10.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(Modifier.size(6.dp).clip(RoundedCornerShape(50)).background(tint))
        Spacer(Modifier.width(6.dp))
        Text(
            name.replace("-", " ").replace("_", " "),
            style = Kit.mono(11f, Forge.ink1),
            maxLines = 1, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f)
        )
        Spacer(Modifier.width(4.dp))
        Text("%.1f°".format(tempC), style = Kit.mono(12f, Forge.ink0, FontWeight.Bold))
    }
}

@Composable
private fun TelemetryChip(label: String, value: String, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .background(Forge.raised)
            .border(1.dp, Forge.hairline, RoundedCornerShape(12.dp))
            .padding(horizontal = 8.dp, vertical = 8.dp)
    ) {
        Text(label, style = Kit.body(11f, Forge.ink2), maxLines = 1, overflow = TextOverflow.Ellipsis)
        Spacer(Modifier.height(2.dp))
        Text(value, style = Kit.mono(12f, if (value == "n/a" || value == "—") Forge.ink2 else Forge.ink0, FontWeight.Bold), maxLines = 1)
    }
}
