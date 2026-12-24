package com.example.thermohammer.ui.screens

import com.example.thermohammer.data.fmt
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Fill
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.example.thermohammer.data.AutoSend
import com.example.thermohammer.data.BenchmarkRecord
import com.example.thermohammer.data.BenchmarkUpdateImpact
import com.example.thermohammer.data.DeviceSpecs
import com.example.thermohammer.data.MyRuns
import com.example.thermohammer.engine.ValidityFlag
import com.example.thermohammer.ui.kit.*
import com.example.thermohammer.ui.theme.Forge
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

// ─────────────────────────────────────────────────────────────────────────────
// MY PHONE (Timeline.dc.html) — this phone's own benchmark history: the chart
// of its totals with the OS updates marked, what the last update changed (the
// existing update-impact comparison), the runs (tap one to open its result,
// send the ones not on the board yet), the update reminder and the phone check.
// ─────────────────────────────────────────────────────────────────────────────

@Composable
fun MyPhoneScreen(
    model: String,
    specs: DeviceSpecs?,                        // what the phone is made of; null while unread (or unreadable): no card then
    history: MyRuns.History,
    impact: BenchmarkUpdateImpact.Insight?,
    isNetworkConnected: Boolean,
    submittingId: String?,
    submitError: String?,
    notifyOn: Boolean?,                         // null: the reminder isn't offered (before Android 13 it needs no ask)
    onNotifyChange: (Boolean) -> Unit,
    onOpenRun: (BenchmarkRecord) -> Unit,
    onSubmitRun: (BenchmarkRecord) -> Unit,
    onRetest: () -> Unit,
    onDismissImpact: (() -> Unit)?,
    onPhoneCheck: () -> Unit,
    onRunBenchmark: () -> Unit,
    autoSend: Boolean,                          // finished runs go to the rankings by themselves (AutoSend)
    onAutoSendChange: (Boolean) -> Unit
) {
    val rows = history.rows
    var allRuns by remember { mutableStateOf(false) }
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = Kit.screenPadding),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        H1("My phone", size = 34f, modifier = Modifier.padding(top = 14.dp, start = 4.dp).semantics { heading() })

        // the phone itself: its name, Android and chip, then the cores, top clock and RAM (only what could be read)
        KitCard(gap = 2.dp) {
            Text(model, style = Kit.display(24f), maxLines = 2)
            val os = "Android ${android.os.Build.VERSION.RELEASE}"
            Text(listOfNotNull(os, myChip()).joinToString(" · "), style = Kit.body(15f, Forge.ink1))
            val facts = specs?.rows().orEmpty()
            if (facts.isNotEmpty()) {
                Spacer(Modifier.height(10.dp))
                facts.forEachIndexed { i, (label, value) ->
                    RowDivider(0.dp)
                    FactRow(label, value, Modifier.heightIn(min = 48.dp))
                }
            }
        }

        if (rows.isEmpty()) {
            KitCard {
                Text("No speed tests on this phone yet", style = Kit.title(17f))
                Text("Each test is kept here, so you can see how the phone changes over time and after system updates.",
                    style = Kit.body(14f))
                PrimaryAction("Start the speed test", onRunBenchmark)
            }
        } else {
            YourScoresCard(history, isNetworkConnected, submittingId, onOpenRun, onSubmitRun, allRuns) { allRuns = !allRuns }
            submitError?.let { Text("Couldn't send it: $it", style = Kit.body(13f, Forge.amber)) }
        }

        if (rows.isNotEmpty()) {
            if (allRuns) {
                if (rows.size >= 2) HistoryChart(history.chronological.map { it.record })
                KitCard(padding = 0.dp, gap = 0.dp) {
                    rows.forEachIndexed { i, row ->
                        if (i > 0) RowDivider()
                        RunRow(row, isNetworkConnected, submittingId == row.record.id, { onOpenRun(row.record) }, { onSubmitRun(row.record) })
                    }
                }
            }
            for (note in MyRuns.footnotes(history)) Text(note, style = Kit.body(14f, Forge.ink1), modifier = Modifier.padding(horizontal = 4.dp))
        }

        // what the last update changed
        impact?.let { ImpactCard(it, onRetest, onDismissImpact) }

        // the settings: sending by itself (on unless turned off here; turning it on sends no old run), the update reminder
        KitCard(padding = 20.dp, gap = 14.dp) {
            SettingRow(AutoSend.SETTING_LABEL, if (autoSend) AutoSend.SETTING_HELP else AutoSend.SETTING_HELP_OFF, autoSend, onAutoSendChange)
            if (notifyOn != null) {
                RowDivider(0.dp)
                SettingRow("Tell me after system updates", "One reminder to re-test, nothing else", notifyOn, onNotifyChange)
            }
        }

        KitCard(padding = 0.dp, gap = 0.dp) {
            ListRow(KitIcons.shield, Forge.ice, "Phone check", "A verified report for selling this phone", onPhoneCheck)
        }
        Spacer(Modifier.height(Kit.tabBarSpace - 4.dp))
    }
}

/** A setting: its name, one line about it, and the switch. */
@Composable
private fun SettingRow(title: String, help: String, on: Boolean, onChange: (Boolean) -> Unit) =
    Row(verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = Kit.title(17f))
            Text(help, style = Kit.body(15f))
        }
        Spacer(Modifier.width(12.dp))
        MintSwitch(on, onChange, title)
    }

/** The design's switch: green when on, a white thumb. */
@Composable
private fun MintSwitch(checked: Boolean, onChange: (Boolean) -> Unit, description: String) =
    Switch(checked, onChange, colors = SwitchDefaults.colors(
        checkedThumbColor = Forge.surface, checkedTrackColor = Forge.mint, checkedBorderColor = Forge.mint,
        uncheckedThumbColor = Forge.surface, uncheckedTrackColor = Color(0xFFAEB7BF), uncheckedBorderColor = Color(0xFFAEB7BF)),
        modifier = Modifier.semantics { contentDescription = description })

/**
 * "Your scores": a sparkline of this phone's scores over time, the best, and the last three runs (tap one to open it) with
 * where each went: "In the rankings" or "Only on this phone". A run that isn't in the rankings yet can be added here.
 */
@Composable
private fun YourScoresCard(history: MyRuns.History, online: Boolean, submittingId: String?, onOpen: (BenchmarkRecord) -> Unit, onSubmit: (BenchmarkRecord) -> Unit,
                           allShown: Boolean, onToggleAll: () -> Unit) {
    val rows = history.rows
    val large = largeText()
    KitCard(gap = 6.dp) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text("Your scores", style = Kit.title(17f), modifier = Modifier.weight(1f))
            history.best?.let { Text("Best ${"%,d".fmt(it.score)}", style = Kit.title(16f, Forge.teal)) }
        }
        if (rows.size >= 2) Sparkline(history.chronological.map { it.record })
        val shown = rows.take(3)
        shown.forEachIndexed { i, row ->
            RowDivider(0.dp)
            val r = row.record
            Row(
                Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = { onOpen(r) }).heightIn(min = 56.dp)
                    .semantics(mergeDescendants = true) {},
                verticalAlignment = Alignment.CenterVertically
            ) {
                val day = SimpleDateFormat("MMM d", Locale.getDefault()).format(Date(r.timestamp))
                if (large) Column(Modifier.weight(1f).padding(vertical = 8.dp)) {        // the date over the score, so neither is cut
                    Text(day, style = Kit.body(14f, Forge.ink1), maxLines = 1)
                    Text("%,d".fmt(r.score), style = Kit.title(17f), maxLines = 1)
                } else {
                    Text(day, style = Kit.body(15f, Forge.ink1), modifier = Modifier.widthIn(min = 64.dp))
                    Text("%,d".fmt(r.score), style = Kit.title(18f), maxLines = 1, modifier = Modifier.weight(1f))
                }
                when {
                    row.canSubmit && online && submittingId == r.id -> Text("Sending…", style = Kit.body(14f, Forge.ink1))
                    row.canSubmit && online -> SmallAction("Add to rankings", { onSubmit(r) })
                    row.status == MyRuns.Status.SUBMITTED -> RunChip("In the rankings", Forge.teal, tintOf(Forge.teal))
                    row.status == MyRuns.Status.UNVERIFIED -> RunChip("Not verified", Forge.amber, tintOf(Forge.amber))
                    else -> RunChip("Only on this phone", Forge.ink1, Forge.interact)
                }
            }
        }
        RowDivider(0.dp)
        Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).clip(RoundedCornerShape(14.dp)).clickable(role = Role.Button, onClick = onToggleAll),
            horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
            Text(if (allShown) "Hide the full history" else if (rows.size == 1) "More about this run" else "All ${rows.size} runs, with changes",
                style = Kit.title(16f, Forge.teal))
        }
    }
}

@Composable
private fun RunChip(text: String, color: Color, fill: Color) =
    Text(text, style = Kit.title(14f, color), maxLines = 1,
        modifier = Modifier.clip(RoundedCornerShape(50)).background(fill).padding(horizontal = 12.dp, vertical = 6.dp))

/** The scores over time: a mint line over a faint area, the last point dotted, the start, middle and end dates under it. */
@Composable
private fun Sparkline(runs: List<BenchmarkRecord>) {
    val lo = runs.minOf { it.score }; val hi = runs.maxOf { it.score }
    val t0 = runs.first().timestamp; val t1 = runs.last().timestamp
    val byTime = t1 > t0
    val fmt = SimpleDateFormat(if (t1 - t0 > 40L * 24 * 3600 * 1000) "MMM" else "MMM d", Locale.getDefault())
    val description = "Your ${runs.size} scores from %,d to %,d points, ${fmt.format(Date(t0))} to ${fmt.format(Date(t1))}".fmt(lo, hi)
    val mint = Forge.mint
    Canvas(Modifier.fillMaxWidth().height(84.dp).padding(top = 6.dp).semantics { contentDescription = description }) {
        val padX = 8.dp.toPx(); val padY = 10.dp.toPx()
        val range = (hi - lo).coerceAtLeast(1).toFloat()
        fun x(i: Int) = padX + (size.width - 2 * padX) *
            (if (byTime) (runs[i].timestamp - t0).toFloat() / (t1 - t0) else i / (runs.size - 1f))
        fun y(v: Int) = padY + (size.height - 2 * padY) * (1f - (v - lo) / range)
        val line = Path().apply { runs.forEachIndexed { i, r -> if (i == 0) moveTo(x(i), y(r.score)) else lineTo(x(i), y(r.score)) } }
        val area = Path().apply {
            addPath(line); lineTo(x(runs.lastIndex), size.height); lineTo(x(0), size.height); close()
        }
        drawPath(area, mint.copy(alpha = 0.14f), style = Fill)
        drawPath(line, mint, style = Stroke(2.5.dp.toPx(), cap = StrokeCap.Round, join = androidx.compose.ui.graphics.StrokeJoin.Round))
        drawCircle(mint, 5.5.dp.toPx(), Offset(x(runs.lastIndex), y(runs.last().score)))
    }
    Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp)) {
        Text(fmt.format(Date(t0)), style = Kit.body(14f, Forge.ink1), modifier = Modifier.weight(1f))
        if (runs.size >= 3 && byTime) Text(fmt.format(Date(t0 + (t1 - t0) / 2)), style = Kit.body(14f, Forge.ink1))
        Text(fmt.format(Date(t1)), style = Kit.body(14f, Forge.ink1), textAlign = androidx.compose.ui.text.style.TextAlign.End,
            modifier = Modifier.weight(1f))
    }
}

private val dayFormat get() = SimpleDateFormat("d MMM", Locale.getDefault())

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun RunRow(row: MyRuns.Row, online: Boolean, sending: Boolean, onOpen: () -> Unit, onSubmit: () -> Unit) {
    val r = row.record
    Row(
        Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onOpen).heightIn(min = 60.dp)
            .padding(horizontal = 20.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(SimpleDateFormat("d MMM yyyy, HH:mm", Locale.getDefault()).format(Date(r.timestamp)), style = Kit.title(15f))
                if (row.isBest) { Spacer(Modifier.width(6.dp)); KitIcon(KitIcons.star, Forge.teal, 14.dp) }
            }
            val chips = buildList {
                add(when (row.status) {
                    MyRuns.Status.SUBMITTED -> "In the rankings" to ChipTone.PLAIN
                    MyRuns.Status.NOT_SUBMITTED -> "Only on this phone" to ChipTone.PLAIN
                    MyRuns.Status.UNVERIFIED -> "Not verified" to ChipTone.ATTENTION
                })
                if (r.validityFlags and ValidityFlag.ENV_CAPPED != 0) add("Battery saver" to ChipTone.ATTENTION)
                if (!r.isComplete) add("Partial" to ChipTone.ATTENTION)
                r.osVersion?.let { add("Android $it" to ChipTone.PLAIN) }
            }
            // wraps: "Not verified · Battery saver · Android 15" doesn't fit one line beside the score
            FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                for ((t, tone) in chips) ConditionChip(t, tone)
            }
        }
        Spacer(Modifier.width(10.dp))
        Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text("%,d".fmt(r.score), style = Kit.mono(17f, Forge.ink0, FontWeight.SemiBold))
            row.changePct?.let { Text(MyRuns.changeText(it), style = Kit.mono(11f, if (it < -2) Forge.amber else Forge.ink1)) }
        }
        if (row.canSubmit && online) {
            Spacer(Modifier.width(8.dp))
            if (sending) Text("Sending…", style = Kit.mono(13f, Forge.ink1))
            else SmallAction("Send", onSubmit)
        }
    }
}

/** Totals, one point per run evenly spaced; hollow amber for battery-saver runs; dashed amber where the OS changed. */
@Composable
private fun HistoryChart(runs: List<BenchmarkRecord>) {
    val totals = runs.map { it.score }
    val lo = totals.min(); val hi = totals.max()
    val osChanges = remember(runs) {
        (1 until runs.size).filter { runs[it].osVersion != null && runs[it - 1].osVersion != null && runs[it].osVersion != runs[it - 1].osVersion }
    }
    val saver = runs.map { it.validityFlags and ValidityFlag.ENV_CAPPED != 0 }
    val description = "Your ${runs.size} runs from %,d to %,d points".fmt(lo, hi) +
        (if (osChanges.isNotEmpty()) "; Android updated to " + osChanges.joinToString(", ") { runs[it].osVersion!! } else "") +
        (if (saver.any { it }) "; ${saver.count { it }} with battery saver on" else "")
    KitCard(padding = 20.dp, gap = 8.dp) {
        Row(Modifier.fillMaxWidth()) {
            Text("%,d".fmt(hi), style = Kit.mono(13f, Forge.ink1), modifier = Modifier.weight(1f))
            Text("Total score", style = Kit.mono(13f, Forge.ink1))
        }
        Box(Modifier.fillMaxWidth().height(150.dp)) {
            Canvas(Modifier.fillMaxSize().semantics { contentDescription = description }) {
                val pad = 8.dp.toPx()
                val range = (hi - lo).coerceAtLeast(1).toFloat()
                fun x(i: Int) = pad + (size.width - 2 * pad) * (if (runs.size == 1) 0.5f else i / (runs.size - 1f))
                fun y(v: Int) = pad + (size.height - 2 * pad) * (1f - (v - lo) / range)
                for (i in osChanges) {
                    val mx = (x(i - 1) + x(i)) / 2
                    drawLine(Forge.amber, Offset(mx, 0f), Offset(mx, size.height), 1.dp.toPx(),
                        pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 4.dp.toPx())))
                }
                val normal = totals.indices.filter { !saver[it] }
                if (normal.size > 1) {
                    val p = Path()
                    normal.forEachIndexed { k, i -> if (k == 0) p.moveTo(x(i), y(totals[i])) else p.lineTo(x(i), y(totals[i])) }
                    drawPath(p, Forge.mint, style = Stroke(2.5.dp.toPx(), cap = StrokeCap.Round))
                }
                totals.forEachIndexed { i, v ->
                    if (saver[i]) {
                        drawCircle(Forge.surface, 4.5.dp.toPx(), Offset(x(i), y(v)), style = Fill)
                        drawCircle(Forge.amber, 4.5.dp.toPx(), Offset(x(i), y(v)), style = Stroke(2.dp.toPx()))
                    } else drawCircle(Forge.mint, 3.5.dp.toPx(), Offset(x(i), y(v)))
                }
            }
        }
        Row(Modifier.fillMaxWidth()) {
            Text(dayFormat.format(Date(runs.first().timestamp)), style = Kit.mono(13f, Forge.ink1), modifier = Modifier.weight(1f))
            if (osChanges.isNotEmpty()) Text("Android " + osChanges.joinToString(" · ") { runs[it].osVersion!! },
                style = Kit.mono(11f, Forge.amber), maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
            Text(dayFormat.format(Date(runs.last().timestamp)), style = Kit.mono(13f, Forge.ink1))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
            Legend(Forge.mint, "Run")
            if (saver.any { it }) Legend(Forge.amber, "Battery saver on", hollow = true)
            if (osChanges.isNotEmpty()) Legend(Forge.amber, "System update", dashed = true)
        }
    }
}

@Composable
private fun Legend(color: androidx.compose.ui.graphics.Color, text: String, hollow: Boolean = false, dashed: Boolean = false) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Canvas(Modifier.size(if (dashed) 4.dp else 10.dp, 10.dp)) {
            when {
                dashed -> drawLine(color, Offset(size.width / 2, 0f), Offset(size.width / 2, size.height), 1.5.dp.toPx(),
                    pathEffect = PathEffect.dashPathEffect(floatArrayOf(2.dp.toPx(), 2.dp.toPx())))
                hollow -> drawCircle(color, size.minDimension / 2 - 1.dp.toPx(), style = Stroke(1.5.dp.toPx()))
                else -> drawCircle(color, size.minDimension / 2)
            }
        }
        Spacer(Modifier.width(6.dp))
        Text(text, style = Kit.body(12f))
    }
}

/** "What Android {version} changed": the update-impact comparison as diverging bars, or the offer to re-test. */
@Composable
private fun ImpactCard(insight: BenchmarkUpdateImpact.Insight, onRetest: () -> Unit, onDismiss: (() -> Unit)?) {
    when (insight) {
        is BenchmarkUpdateImpact.Insight.Prompt -> KitCard {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Android ${BenchmarkUpdateImpact.osLabel(insight.now, insight.before)} is new", style = Kit.title(17f),
                    modifier = Modifier.weight(1f))
                if (onDismiss != null) IconAction(KitIcons.close, "Dismiss", onDismiss, tint = Forge.ink2)
            }
            Text(BenchmarkUpdateImpact.promptText(insight), style = Kit.body(14f))
            SmallAction("Re-test", onRetest, Forge.amber)
        }
        is BenchmarkUpdateImpact.Insight.Result -> KitCard {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("What Android ${BenchmarkUpdateImpact.osLabel(insight.after.os, insight.before.os)} changed",
                    style = Kit.title(17f), modifier = Modifier.weight(1f))
                if (onDismiss != null) IconAction(KitIcons.close, "Dismiss", onDismiss, tint = Forge.ink2)
            }
            Text((BenchmarkUpdateImpact.resultText(insight)?.replaceFirstChar { it.uppercase() } ?: "No clear change since the update") +
                ". Based on ${insight.after.runs.size} ${if (insight.after.runs.size == 1) "run" else "runs"} after, " +
                "${insight.before.runs.size} before." + if (insight.weak) " One run on a side is a weak comparison." else "",
                style = Kit.body(13f))
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                SectionBarRow("Overall", Forge.ink0, insight.after.median.toInt(), pct(insight.delta), bold = true)
                for (s in insight.sections) SectionBarRow(s.name, com.example.thermohammer.ui.share.sectionColor(s.name),
                    s.after.toInt(), pct(s.delta))
            }
        }
    }
}

private fun pct(delta: Double): Int = Math.round(delta * 100).toInt()
