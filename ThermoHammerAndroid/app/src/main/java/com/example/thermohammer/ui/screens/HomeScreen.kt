package com.example.thermohammer.ui.screens

import com.example.thermohammer.data.fmt
import android.text.format.DateUtils
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.example.thermohammer.R
import com.example.thermohammer.data.BenchmarkRecord
import com.example.thermohammer.data.BenchmarkUpdateImpact
import com.example.thermohammer.data.RunRecord
import com.example.thermohammer.data.UpdateImpact
import com.example.thermohammer.data.Verdict
import com.example.thermohammer.network.ModelStatsDto
import com.example.thermohammer.ui.kit.*
import com.example.thermohammer.ui.theme.Forge

// ─────────────────────────────────────────────────────────────────────────────
// HOME (Main.dc.html) — this phone, how its last check went, what applies now
// (an OS update since the last run, a challenge), and the three ways in: the
// benchmark, the stress test and the phone check. The run-related tools that
// used to sit on the start screen are in the short "More" list below.
// ─────────────────────────────────────────────────────────────────────────────

/** One entry of Home's "More" list. */
data class MoreItem(val icon: ImageVector, val tint: Color, val title: String, val sub: String?, val trailing: String? = null,
                    val onClick: () -> Unit)

@Composable
fun HomeScreen(
    deviceName: String,
    deviceLine: String,
    lastCheck: @Composable () -> Unit,
    cards: @Composable ColumnScope.() -> Unit,
    benchmarkMinutes: Int,
    stressMinutes: String,
    onRunBenchmark: () -> Unit,
    onStressTest: () -> Unit,
    onPhoneCheck: () -> Unit,
    onHelp: () -> Unit,
    more: List<MoreItem>
) {
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = Kit.screenPadding),
        verticalArrangement = Arrangement.spacedBy(16.dp)
    ) {
        // top bar: the app's mark, its name, help
        Row(Modifier.fillMaxWidth().height(56.dp).padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(28.dp).clip(RoundedCornerShape(7.dp)).background(Color(0xFF0D0F14))) {
                Image(painterResource(R.mipmap.ic_launcher_foreground), contentDescription = null, contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize().graphicsLayer(scaleX = 1.5f, scaleY = 1.5f))
            }
            Spacer(Modifier.width(10.dp))
            Text("ThermoHammer", style = Kit.title(17f), modifier = Modifier.weight(1f))
            IconAction(KitIcons.help, "How ThermoHammer works", onHelp, tint = Forge.ink1)
        }

        // this phone
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Eyebrow("This phone")
            FittedH1(deviceName, modifier = Modifier.semantics { heading() })
            if (deviceLine.isNotBlank()) Text(deviceLine, style = Kit.mono(12f, Forge.ink1))
        }

        lastCheck()
        cards()

        PrimaryAction("Run benchmark", onRunBenchmark, sub = "About $benchmarkMinutes min")
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Tile(KitIcons.flame, Forge.ember, "Stress test", "$stressMinutes · heat & throttling", onStressTest, Modifier.weight(1f))
            Tile(KitIcons.shield, Forge.ice, "Phone check", "Before you buy or sell", onPhoneCheck, Modifier.weight(1f))
        }

        if (more.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Eyebrow("More")
            KitCard(padding = 0.dp, gap = 0.dp) {
                more.forEachIndexed { i, m ->
                    if (i > 0) RowDivider()
                    ListRow(m.icon, m.tint, m.title, m.sub, m.onClick, m.trailing)
                }
            }
        }
        Spacer(Modifier.height(12.dp))
    }
}

@Composable
private fun Tile(icon: ImageVector, tint: Color, title: String, sub: String, onClick: () -> Unit, modifier: Modifier) {
    Column(
        modifier.heightIn(min = 100.dp).clip(RoundedCornerShape(16.dp)).background(Forge.surface)
            .border(1.dp, Forge.hairline, RoundedCornerShape(16.dp)).clickable(role = Role.Button, onClick = onClick).padding(14.dp),
        verticalArrangement = Arrangement.SpaceBetween
    ) {
        KitIcon(icon, tint, 24.dp)
        Spacer(Modifier.height(10.dp))
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = Kit.title(15f))
            Text(sub, style = Kit.body(12f))
        }
    }
}

/** The last benchmark on this phone: its verdict, the typical-range bar, its score. */
@Composable
fun LastCheckCard(record: BenchmarkRecord, stats: ModelStatsDto?, model: String, highlight: String?, onDetails: () -> Unit) {
    val vStats = stats?.let { Verdict.Stats(it.runs, it.total?.median, it.total?.p25, it.total?.p75, it.total?.best) }
    val verified = record.validityFlags == 0
    val verdict = Verdict.of(record.score, model, vStats, record.submitted && verified, highlight)
    val ago = DateUtils.getRelativeTimeSpanString(record.timestamp, System.currentTimeMillis(), DateUtils.MINUTE_IN_MILLIS).toString()
    KitCard {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Eyebrow("Last check · $ago", Modifier.weight(1f))
            TextLink("Details", onDetails)
        }
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            if (verdict.pill != null) VerdictLine(verdict.pill, verdict.tone)
            // the score itself is right below: don't say it twice (offline, or a first run without a highlight)
            if (verdict.headline != com.example.thermohammer.data.Fmt.points(record.score))
                Text(verdict.headline, style = Kit.h1(22f).copy(letterSpacing = androidx.compose.ui.unit.TextUnit.Unspecified))
            verdict.note?.let { Text(it, style = Kit.body(13f)) }
        }
        val spread = stats?.total
        if (spread != null && spread.median > 0 && verdict.others >= 1) {
            TypicalRangeBar(record.score, spread.median, spread.p25, spread.p75, spread.best,
                showBand = verdict.others >= Verdict.MIN_OTHERS, labelYou = false, height = 28.dp)
        }
        Row(verticalAlignment = Alignment.Bottom) {
            Text("%,d".fmt(record.score), style = Kit.mono(20f, Forge.ink0, FontWeight.Bold))
            Spacer(Modifier.width(6.dp))
            Text("points", style = Kit.body(13f), modifier = Modifier.weight(1f).padding(bottom = 2.dp))
            if (stats != null && verdict.others > 0) Text(if (verdict.others == 1) "1 verified run" else "%,d verified runs".fmt(verdict.others),
                style = Kit.mono(11f, Forge.ink2))
        }
    }
}

/** No benchmark on this phone yet. */
@Composable
fun IntroCard() {
    KitCard {
        Eyebrow("No check yet")
        Text("Find out how this phone compares with others of the same model.", style = Kit.title(17f))
        Text("The benchmark runs five sections: processor, memory and storage, graphics, everyday apps and AI.",
            style = Kit.body(14f))
    }
}

/**
 * A compact Home banner (Main.dc.html's update row, 64–76 dp): an icon, a one-line title, a one-line sub-line, the action,
 * and a small dismiss. Several can stand together and Run benchmark still shows without scrolling. Tapping the banner
 * opens the whole story: [onOpen] (e.g. My phone's update detail), else a dialog with [detail].
 */
@Composable
fun HomeBanner(
    icon: ImageVector, title: String, sub: String, action: String, onAction: () -> Unit,
    onDismiss: (() -> Unit)?, dismissLabel: String = "Not now", tint: Color = Forge.amber,
    onOpen: (() -> Unit)? = null, detail: String? = null
) {
    var showDetail by remember { mutableStateOf(false) }
    val open: (() -> Unit)? = onOpen ?: detail?.let { { showDetail = true } }
    Row(
        Modifier.fillMaxWidth().heightIn(min = 64.dp).clip(RoundedCornerShape(16.dp)).background(tint.copy(alpha = 0.06f))
            .border(1.dp, tint.copy(alpha = 0.35f), RoundedCornerShape(16.dp))
            .then(if (open != null) Modifier.clickable(role = Role.Button, onClickLabel = "Show more", onClick = open) else Modifier)
            .padding(start = 14.dp, end = 6.dp, top = 10.dp, bottom = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        KitIcon(icon, tint, 22.dp)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = Kit.title(14f, Forge.ink0), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(sub, style = Kit.body(13f), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Spacer(Modifier.width(8.dp))
        // the action at the trailing edge, then a small × (iOS's HomeBanner: 24 × 44, read out as the dismiss label)
        Box(Modifier.heightIn(min = 44.dp).clip(RoundedCornerShape(12.dp)).background(tint.copy(alpha = 0.14f))
            .clickable(role = Role.Button, onClick = onAction).padding(horizontal = 14.dp), contentAlignment = Alignment.Center) {
            Text(action, style = Kit.title(14f, tint), maxLines = 1)
        }
        if (onDismiss != null) Box(
            Modifier.size(width = 32.dp, height = 44.dp).clip(RoundedCornerShape(10.dp))
                .clickable(role = Role.Button, onClickLabel = dismissLabel, onClick = onDismiss)
                .semantics { contentDescription = dismissLabel },
            contentAlignment = Alignment.Center
        ) { KitIcon(KitIcons.close, Forge.ink2, 14.dp) }
    }
    if (showDetail && detail != null) AlertDialog(
        onDismissRequest = { showDetail = false },
        containerColor = Forge.raised,
        title = { Text(title, style = Kit.title(18f)) },
        text = { Text(detail, style = Kit.body(14f)) },
        confirmButton = { TextButton(onClick = { showDetail = false; onAction() }) { Text(action, style = Kit.title(15f, Forge.teal)) } },
        dismissButton = {
            TextButton(onClick = { showDetail = false; onDismiss?.invoke() }) {
                Text(if (onDismiss != null) dismissLabel else "Close", style = Kit.title(15f, Forge.ink1))
            }
        }
    )
}

/** The benchmark's update banner: a new OS since the last run (re-test), or what the re-test found. Tap: My phone's detail. */
@Composable
fun BenchmarkUpdateNotice(insight: BenchmarkUpdateImpact.Insight, onRetest: () -> Unit, onSee: () -> Unit, onDismiss: () -> Unit) {
    when (insight) {
        is BenchmarkUpdateImpact.Insight.Prompt -> HomeBanner(KitIcons.update,
            "Android ${BenchmarkUpdateImpact.osLabel(insight.now, insight.before)} is new", "See what it changed",
            "Re-test", onRetest, onDismiss, onOpen = onSee)
        is BenchmarkUpdateImpact.Insight.Result -> HomeBanner(KitIcons.update,
            "Since Android ${BenchmarkUpdateImpact.osLabel(insight.after.os, insight.before.os)}",
            // short enough for one line; the full sentence is on My phone
            BenchmarkUpdateImpact.resultText(insight)?.removeSuffix(" the update")?.replaceFirstChar { it.uppercase() }
                ?: "No clear change",
            "See", onSee, onDismiss, onOpen = onSee,
            tint = if (insight.verdict == BenchmarkUpdateImpact.Verdict.SLOWER) Forge.amber else Forge.teal)
    }
}

/** The stress test's update banner (its own history); tap for the whole sentence. */
@Composable
fun StressUpdateNotice(insight: UpdateImpact.Insight, onRetest: (RunRecord) -> Unit, onDismiss: () -> Unit) {
    when (insight) {
        is UpdateImpact.Insight.Prompt -> HomeBanner(KitIcons.update, "Android ${insight.nowOsVersion} is new",
            "Repeat your stress test to compare", "Re-test", { onRetest(insight.last) }, onDismiss,
            detail = "Android ${insight.nowOsVersion} is new since your last stress test. Repeat the same test to see what changed.")
        is UpdateImpact.Insight.Result -> {
            val pts = kotlin.math.abs(insight.deltaPts)
            val line = when (insight.verdict) {
                UpdateImpact.Verdict.SLOWER -> "Keeps %.0f points less speed".format(pts)
                UpdateImpact.Verdict.FASTER -> "Keeps %.0f points more speed".format(pts)
                UpdateImpact.Verdict.NO_CLEAR_CHANGE -> "No clear change"
            }
            HomeBanner(KitIcons.update, "Stress test since Android ${insight.after.latest.osVersion}", line,
                "Re-test", { onRetest(insight.after.latest) }, onDismiss,
                tint = if (insight.verdict == UpdateImpact.Verdict.SLOWER) Forge.amber else Forge.teal,
                detail = "$line since the update: your stress test on Android ${insight.after.latest.osVersion} against the runs " +
                    "before it" + if (insight.weak) " (one run a side, so a weak comparison)." else ".")
        }
    }
}

/** A challenge waiting for the next benchmark, as a banner; tap for the whole challenge. */
@Composable
fun ChallengeBanner(challenge: com.example.thermohammer.data.PendingChallenge, onTake: () -> Unit, onNotNow: () -> Unit) {
    val o = challenge.opponent
    HomeBanner(KitIcons.compare, "A friend challenged you",
        o?.let { "${it.deviceModel} · ${com.example.thermohammer.data.Fmt.int(it.totalScore)} points" } ?: "Run the benchmark to answer",
        "Take it", onTake, onNotNow, tint = Forge.teal, detail = com.example.thermohammer.data.Challenges.cardText(o))
}

/** Someone took one of this phone's challenges, as a banner; tap for the whole answer. */
@Composable
fun ChallengeAnsweredBanner(answer: com.example.thermohammer.network.ChallengeAnswerDto, more: String?, onSeeDuel: () -> Unit,
                            onOk: () -> Unit) {
    val text = answer.text.orEmpty()
    HomeBanner(KitIcons.compare, "Challenge answered" + (more?.let { " · $it" } ?: ""), text.ifBlank { "See how it went" },
        "See", onSeeDuel, onOk, dismissLabel = "OK", tint = Forge.teal, detail = text.ifBlank { null })
}

/**
 * Running.dc.html — what Home shows while a run is on but no live test covers the screen: the benchmark's cooldown
 * before its first test, or a CPU stress test (its live chart, cores and sensors, as before).
 */
@Composable
fun RunningScreen(
    state: com.example.thermohammer.engine.StressState,
    topology: com.example.thermohammer.engine.ClusterTopology,
    benchmarkMinutes: Int,
    onStop: () -> Unit
) {
    val bench = state.runKind == com.example.thermohammer.engine.RunKind.BENCHMARK
    Column(Modifier.fillMaxSize()) {
        com.example.thermohammer.ui.components.TestingStrip(state, onStop)
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = Kit.screenPadding),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            Spacer(Modifier.height(4.dp))
            val temp = state.cpuTemp.takeIf { it > 0f }
            if (bench) {
                val pos = com.example.thermohammer.ui.components.benchPosition(state)
                Eyebrow(pos.index?.let { "Benchmark · section $it of 5" } ?: "Benchmark · before the tests")
                H1(when {
                    state.phase == com.example.thermohammer.engine.RunPhase.COOLDOWN && state.busyWait -> "Waiting for the phone to settle"
                    state.phase == com.example.thermohammer.engine.RunPhase.COOLDOWN -> "Cooling down"
                    else -> "Getting ready"
                })
                Text(when {
                    state.busyWait -> "Android is busy in the background. The tests start by themselves when it's quiet."
                    state.phase == com.example.thermohammer.engine.RunPhase.COOLDOWN && temp != null ->
                        "From %.0f °C to %.0f °C, so every run starts the same. The tests start by themselves.".format(temp, state.cooldownTargetC)
                    else -> "The tests start by themselves."
                }, style = Kit.body())
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    StatTile("Time", com.example.thermohammer.data.RunFacts.clock(state.cooldownElapsedSec), Modifier.weight(1f),
                        "then about $benchmarkMinutes min of tests")
                    StatTile("Phone", temp?.let { "%.0f °C".format(it) } ?: "—", Modifier.weight(1f),
                        if (temp != null) "warmest CPU sensor" else "not reported",
                        marker = temp?.let { com.example.thermohammer.ui.theme.Ramp.forTemp(it) })
                }
                KitCard(padding = 0.dp, gap = 0.dp) {
                    val counts = listOf(com.example.thermohammer.engine.cpu.CpuTest.entries.size,
                        com.example.thermohammer.engine.MemTest.entries.size,
                        (state.benchPlan.ifEmpty { com.example.thermohammer.engine.BenchmarkTest.entries }).size,
                        com.example.thermohammer.engine.UxTest.entries.size, com.example.thermohammer.engine.AiTest.entries.size)
                    val names = listOf("Processor", "Memory and storage", "Graphics", "Everyday apps", "AI")
                    com.example.thermohammer.data.RunFacts.SECTIONS.forEachIndexed { i, s ->
                        if (i > 0) RowDivider()
                        Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                            SectionDot(com.example.thermohammer.ui.share.sectionColor(s))
                            Spacer(Modifier.width(10.dp))
                            Text("$s · ${names[i]}", style = Kit.title(14f), modifier = Modifier.weight(1f))
                            val idx = pos.index
                            Text(when {
                                idx == null || i + 1 > idx -> "${counts[i]} tests · waiting"
                                i + 1 == idx -> "running"
                                else -> "done"
                            }, style = Kit.mono(12f, if (idx != null && i + 1 == idx) Forge.teal else Forge.ink2))
                        }
                    }
                }
            } else {
                val (fill, left) = com.example.thermohammer.ui.components.stressProgress(state)
                Eyebrow("Stress test · ${(state.testDuration.seconds ?: 300) / 60} min · " +
                    com.example.thermohammer.ui.overlays.stressChannel(state.stressMode.value, state.testThreadingType.value))
                H1(com.example.thermohammer.ui.components.stressPhaseWords(state))
                Text(when (state.phase) {
                    com.example.thermohammer.engine.RunPhase.COOLDOWN -> if (temp != null)
                        "From %.0f °C to %.0f °C first, so every run starts the same.".format(temp, state.cooldownTargetC)
                        else "It starts by itself when the phone is ready."
                    com.example.thermohammer.engine.RunPhase.WARMUP -> "The first seconds aren't counted."
                    com.example.thermohammer.engine.RunPhase.CALIBRATION -> "The rest of the run is compared with this starting speed."
                    else -> state.chartPoints.lastOrNull()?.let { "Speed now: %.0f%% of the start.".format(it.score) }
                        ?: "Recording every second."
                }, style = Kit.body())
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    StatTile("Time left", if (fill > 0f) com.example.thermohammer.data.RunFacts.clock(left) else "—", Modifier.weight(1f))
                    StatTile("Phone", temp?.let { "%.0f °C".format(it) } ?: "—", Modifier.weight(1f),
                        marker = temp?.let { com.example.thermohammer.ui.theme.Ramp.forTemp(it) })
                }
                com.example.thermohammer.ui.components.StabilityChart(
                    points = state.chartPoints, events = state.thermalEvents, stamps = state.recordedStamps,
                    baselineIps = state.baselineIps, preRunIps = state.preRunIps, preRunMarkIdx = state.calibrationMarkIdx,
                    gpuBaselineFps = if (state.stressMode == com.example.thermohammer.engine.StressMode.COMBINED) state.gpuBaselineFps else 0.0,
                    preRunGpuFps = state.preRunGpuFps)
                if (state.coreImpacts.isNotEmpty()) com.example.thermohammer.ui.components.CoreStatusView(
                    coreImpacts = state.coreImpacts, cpuFrequencies = state.cpuFrequencies, topology = topology)
                com.example.thermohammer.ui.components.ThermalMonitoringPanel(state)
            }
            Spacer(Modifier.height(12.dp))
        }
    }
}
