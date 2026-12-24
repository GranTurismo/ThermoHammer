package com.example.thermohammer.ui.overlays

import android.content.Intent
import android.provider.Settings
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import com.example.thermohammer.data.PreflightCopy
import com.example.thermohammer.engine.BenchSection
import com.example.thermohammer.engine.PreflightReport
import com.example.thermohammer.engine.StressEngine
import com.example.thermohammer.ui.kit.*
import com.example.thermohammer.ui.theme.Forge

// ─────────────────────────────────────────────────────────────────────────────
// BEFORE WE START (Preflight.dc.html) — the engine's pre-flight checks as a
// checklist. Passed: a teal check, the words, one line of why. Warning: amber
// with a fix where the app can act. Blocking checks stay blocking. The checks
// re-run every 1.5 s while this is open (MainScreen), so a fix flips in place.
// ─────────────────────────────────────────────────────────────────────────────

@Composable
fun PreflightScreen(
    benchmark: Boolean,
    report: PreflightReport?,
    checking: Boolean,
    minutes: Int,
    /** Test builds' benchmark: the sections to run; null hides the picker. */
    sections: Set<BenchSection>?,
    onSectionsChange: (Set<BenchSection>) -> Unit,
    onCancel: () -> Unit,
    onProceed: () -> Unit
) {
    val context = LocalContext.current
    val rows = report?.gates?.map {
        PreflightCopy.row(it.id, it.passed, it.blocking, it.detail, StressEngine.GATE_TEMP_C.toInt())
    }?.let { PreflightCopy.order(it) }
    val enabled = !checking && report != null && report.canRun && (sections == null || sections.isNotEmpty())
    KitScreen(
        title = "", onClose = onCancel, closeIcon = KitIcons.back, closeLabel = "Back",
        bottom = {
            if (report != null && !report.canRun && !checking) {
                Text("Fix the rows marked “Needed” to start.", style = Kit.caption(15f, Forge.amber), textAlign = androidx.compose.ui.text.style.TextAlign.Center, modifier = Modifier.fillMaxWidth())
            }
            PrimaryAction(if (benchmark) "Start the speed test" else "Start the heat test", onProceed, enabled = enabled)
        }
    ) {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            H1("Before we start", size = 32f)
            Text("A fair result needs a cool phone.", style = Kit.body(16f),
                textAlign = androidx.compose.ui.text.style.TextAlign.Center)
        }
        KitCard(padding = 0.dp, gap = 0.dp) {
            if (rows == null) {
                repeat(5) { i -> SkeletonRow(i); if (i < 4) RowDivider() }
            } else rows.forEachIndexed { i, row ->
                CheckRow(row, onFix = when (row.fix) {
                    PreflightCopy.Fix.BATTERY_SAVER -> ({ openBatterySettings(context) })
                    PreflightCopy.Fix.NETWORK -> ({
                        try { context.startActivity(Intent(Settings.ACTION_WIRELESS_SETTINGS)) }
                        catch (_: Exception) { try { context.startActivity(Intent(Settings.ACTION_SETTINGS)) } catch (_: Exception) {} }
                    })
                    PreflightCopy.Fix.NONE -> null
                })
                if (i < rows.lastIndex) RowDivider()
            }
        }
        if (sections != null) SectionPicker(sections, onSectionsChange)
        // what the run costs: its time, and the two things the old advisory rows asked for
        Text("Takes about $minutes minutes. Keep the app open.\nIt's best without a case.", style = Kit.body(15f),
            textAlign = androidx.compose.ui.text.style.TextAlign.Center, modifier = Modifier.fillMaxWidth())
    }
}

@Composable
private fun CheckRow(row: PreflightCopy.Row, onFix: (() -> Unit)?) {
    val (color, icon) = when (row.status) {
        PreflightCopy.Status.PASSED -> Forge.teal to KitIcons.check
        PreflightCopy.Status.WARNING -> Forge.amber to KitIcons.alert
        PreflightCopy.Status.BLOCKING -> Forge.emberText to KitIcons.alert
    }
    Row(
        Modifier.fillMaxWidth().background(if (row.status == PreflightCopy.Status.PASSED) Color.Transparent else color.copy(alpha = 0.06f))
            .heightIn(min = 68.dp).padding(horizontal = 20.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        IconCircle(icon, color, 36.dp)
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(row.title, style = Kit.title(17f, if (row.status == PreflightCopy.Status.PASSED) Forge.ink0 else color),
                    modifier = Modifier.weight(1f, fill = false))
                if (row.status == PreflightCopy.Status.BLOCKING) {
                    Spacer(Modifier.width(8.dp))
                    Text("Needed", style = Kit.caption(13f, color), modifier = Modifier.clip(Kit.pill)
                        .background(tintOf(color)).padding(horizontal = 9.dp, vertical = 2.dp))
                }
            }
            Text(row.reason, style = Kit.body(15f))
            // under the words, so the words keep the row's width
            if (onFix != null) SmallAction(if (row.fix == PreflightCopy.Fix.BATTERY_SAVER) "Turn it off" else "Open settings", onFix, color,
                Modifier.padding(top = 8.dp, bottom = 2.dp))
        }
    }
}

@Composable
private fun SkeletonRow(i: Int) {
    val a by rememberInfiniteTransition(label = "sk$i").animateFloat(0.3f, 0.7f,
        infiniteRepeatable(tween(900, delayMillis = i * 120), RepeatMode.Reverse), label = "skf$i")
    Row(Modifier.fillMaxWidth().heightIn(min = 68.dp).padding(horizontal = 20.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(36.dp).clip(CircleShape).background(Forge.ink1.copy(alpha = a * 0.25f)))
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Box(Modifier.fillMaxWidth(0.5f).height(12.dp).clip(RoundedCornerShape(4.dp)).background(Forge.ink1.copy(alpha = a * 0.35f)))
            Spacer(Modifier.height(6.dp))
            Box(Modifier.fillMaxWidth(0.8f).height(10.dp).clip(RoundedCornerShape(4.dp)).background(Forge.ink1.copy(alpha = a * 0.2f)))
        }
    }
}

/** Test builds only: run some sections. A partial run is never verified. */
@Composable
private fun SectionPicker(sections: Set<BenchSection>, onChange: (Set<BenchSection>) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Eyebrow("Test build · run only")
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            for (s in BenchSection.entries) {
                val on = s in sections
                Box(
                    Modifier.weight(1f).heightIn(min = 44.dp).clip(RoundedCornerShape(12.dp))
                        .background(if (on) Forge.teal.copy(alpha = 0.18f) else Forge.surface)
                        .border(1.dp, if (on) Forge.teal.copy(alpha = 0.6f) else Forge.hair2, RoundedCornerShape(12.dp))
                        .clickable(role = Role.Checkbox) { onChange(if (on) sections - s else sections + s) },
                    contentAlignment = Alignment.Center
                ) { Text((if (on) "✓ " else "") + s.label, style = Kit.mono(12f, if (on) Forge.teal else Forge.ink1)) }
            }
        }
        if (sections.size < BenchSection.entries.size)
            Text("A partial run is never verified: the sections it skips score 0.", style = Kit.body(12f))
    }
}
