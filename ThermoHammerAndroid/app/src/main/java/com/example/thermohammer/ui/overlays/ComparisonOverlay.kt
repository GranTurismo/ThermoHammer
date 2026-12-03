package com.example.thermohammer.ui.overlays

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.example.thermohammer.data.ComparisonEngine
import com.example.thermohammer.data.PendingResultStore
import com.example.thermohammer.data.PendingTestResult
import com.example.thermohammer.data.deviceDisplayName
import com.example.thermohammer.engine.StabilityPoint
import com.example.thermohammer.engine.StampV2
import com.example.thermohammer.network.ApiClient
import com.example.thermohammer.network.HammerDto
import com.example.thermohammer.network.toStampV2
import com.example.thermohammer.ui.components.DualStabilityChart
import com.example.thermohammer.ui.kit.*
import com.example.thermohammer.ui.theme.Forge
import java.util.Locale

fun HammerDto.toPendingTestResult(): PendingTestResult {
    val durationSec = when (type) {
        0 -> 300
        1 -> 900
        else -> 1800
    }
    val stab = stabilityPercentage.toFloat()
    return PendingTestResult(
        id = "online_$id",
        timestamp = System.currentTimeMillis(),
        durationSeconds = durationSec,
        testDurationType = type,
        testThreadingType = testThreadingType ?: 1,
        minStability = stab,
        finalStability = stab,
        worstThermalState = 0,
        // Legacy wire stamps → minimal StampV2 (only throughput + time known)
        stamps = (stamps ?: emptyList()).map { s ->
            StampV2(
                tNs = s.elapsedMs * 1_000_000L,
                ipsTotal = s.score,
                thermalStatus = s.thermalState
            )
        },
        deviceModel = deviceModel,
        deviceManufacturer = deviceManufacturer,
        osVersion = osVersion,
        sessionId = id,
        encryptionKey = ""
    )
}

@Composable
fun ComparisonOverlay(
    preselectedRunA: PendingTestResult? = null,
    preselectedRunB: PendingTestResult? = null,
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val store = remember { PendingResultStore(context) }
    val localResults = remember { store.getAllResults() }

    var onlineResults by remember { mutableStateOf<List<PendingTestResult>>(emptyList()) }
    var isLoadingOnline by remember { mutableStateOf(false) }
    val fetchedStampsMap = remember { mutableStateMapOf<Int, List<StampV2>>() }

    LaunchedEffect(Unit) {
        try {
            isLoadingOnline = true
            val leaderboard = ApiClient.api.fetchLeaderboard()
            onlineResults = leaderboard.map { it.toPendingTestResult() }
        } catch (_: Exception) {
            // Ignore offline error
        } finally {
            isLoadingOnline = false
        }
    }

    val targetThreadingType = preselectedRunA?.testThreadingType ?: preselectedRunB?.testThreadingType ?: 1

    val allComparableRuns = remember(localResults, onlineResults, preselectedRunA, preselectedRunB, targetThreadingType) {
        val combined = (localResults + onlineResults).filter { it.testThreadingType == targetThreadingType }.toMutableList()
        preselectedRunA?.let { preA ->
            if (combined.none { (preA.sessionId > 0 && it.sessionId == preA.sessionId) || it.id == preA.id }) combined.add(0, preA)
        }
        preselectedRunB?.let { preB ->
            if (combined.none { (preB.sessionId > 0 && it.sessionId == preB.sessionId) || it.id == preB.id }) combined.add(0, preB)
        }
        combined
    }

    var selectedIndexA by remember {
        mutableIntStateOf(
            if (preselectedRunA != null) {
                allComparableRuns.indexOfFirst { (preselectedRunA.sessionId > 0 && it.sessionId == preselectedRunA.sessionId) || it.id == preselectedRunA.id }.coerceAtLeast(0)
            } else 0
        )
    }

    var selectedIndexB by remember {
        mutableIntStateOf(
            if (preselectedRunB != null) {
                allComparableRuns.indexOfFirst { (preselectedRunB.sessionId > 0 && it.sessionId == preselectedRunB.sessionId) || it.id == preselectedRunB.id }.coerceAtLeast(0)
            } else if (allComparableRuns.size > 1) 1 else 0
        )
    }

    LaunchedEffect(onlineResults) {
        if (onlineResults.isNotEmpty()) {
            preselectedRunA?.let { preA ->
                val idx = allComparableRuns.indexOfFirst { (preA.sessionId > 0 && it.sessionId == preA.sessionId) || it.id == preA.id }
                if (idx >= 0) selectedIndexA = idx
            }
            preselectedRunB?.let { preB ->
                val idx = allComparableRuns.indexOfFirst { (preB.sessionId > 0 && it.sessionId == preB.sessionId) || it.id == preB.id }
                if (idx >= 0) selectedIndexB = idx
            }
            // the rankings arrived after the first pick: don't open on one run compared with itself
            if (selectedIndexA == selectedIndexB && allComparableRuns.size > 1) selectedIndexB = if (selectedIndexA == 0) 1 else 0
        }
    }

    KitScreen(title = "Compare stress tests", onClose = onDismiss, closeIcon = KitIcons.close, closeLabel = "Close") {
        if (allComparableRuns.isEmpty()) {
            H1("Nothing to compare yet", size = 26f)
            Text(
                "There are no matching stress tests to compare. A one-core test compares only with one-core tests, and an " +
                    "all-core test with all-core tests.",
                style = Kit.body()
            )
            if (isLoadingOnline) Row(verticalAlignment = Alignment.CenterVertically) {
                CircularProgressIndicator(Modifier.size(14.dp), color = Forge.teal, strokeWidth = 2.dp)
                Spacer(Modifier.width(8.dp))
                Text("Loading the rankings…", style = Kit.body(13f))
            }
            SecondaryAction("Close", onDismiss)
        } else {
            val rawRunA = allComparableRuns.getOrNull(selectedIndexA) ?: allComparableRuns.first()
            val rawRunB = allComparableRuns.getOrNull(selectedIndexB) ?: allComparableRuns.first()

            // Fetch online stamps from API if missing for Run A
            LaunchedEffect(rawRunA.sessionId) {
                if (rawRunA.stamps.isEmpty() && rawRunA.sessionId > 0 && !fetchedStampsMap.containsKey(rawRunA.sessionId)) {
                    try {
                        val stamps = ApiClient.api.fetchStamps(rawRunA.sessionId)
                        fetchedStampsMap[rawRunA.sessionId] = stamps.map { it.toStampV2() }
                    } catch (_: Exception) {}
                }
            }

            // Fetch online stamps from API if missing for Run B
            LaunchedEffect(rawRunB.sessionId) {
                if (rawRunB.stamps.isEmpty() && rawRunB.sessionId > 0 && !fetchedStampsMap.containsKey(rawRunB.sessionId)) {
                    try {
                        val stamps = ApiClient.api.fetchStamps(rawRunB.sessionId)
                        fetchedStampsMap[rawRunB.sessionId] = stamps.map { it.toStampV2() }
                    } catch (_: Exception) {}
                }
            }

            val stampsA = fetchedStampsMap[rawRunA.sessionId] ?: rawRunA.stamps
            val stampsB = fetchedStampsMap[rawRunB.sessionId] ?: rawRunB.stamps

            val runA = remember(rawRunA, stampsA) { rawRunA.copy(stamps = stampsA) }
            val runB = remember(rawRunB, stampsB) { rawRunB.copy(stamps = stampsB) }

            val analysis = remember(runA, runB) { ComparisonEngine.analyze(runA, runB) }

            val pointsA = remember(runA, stampsA) {
                if (stampsA.isNotEmpty()) {
                    val maxVal = stampsA.maxOfOrNull { it.score.toDouble() } ?: 1.0
                    stampsA.map { StabilityPoint((it.elapsedMs / 1000).toFloat(), ((it.score.toDouble() / maxVal) * 100.0).toFloat()) }
                } else {
                    listOf(StabilityPoint(0f, runA.finalStability), StabilityPoint(runA.durationSeconds.toFloat(), runA.finalStability))
                }
            }
            val pointsB = remember(runB, stampsB) {
                if (stampsB.isNotEmpty()) {
                    val maxVal = stampsB.maxOfOrNull { it.score.toDouble() } ?: 1.0
                    stampsB.map { StabilityPoint((it.elapsedMs / 1000).toFloat(), ((it.score.toDouble() / maxVal) * 100.0).toFloat()) }
                } else {
                    listOf(StabilityPoint(0f, runB.finalStability), StabilityPoint(runB.durationSeconds.toFloat(), runB.finalStability))
                }
            }

            val nameA = deviceDisplayName(runA.deviceManufacturer, runA.deviceModel)
            val nameB = deviceDisplayName(runB.deviceManufacturer, runB.deviceModel)

            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Eyebrow("Stress test · " + if (targetThreadingType == 0) "one core" else "all cores")
                Text("Pick two runs: your own, or any on the rankings.", style = Kit.body(14f))
            }

            // the two runs (Run A, Run B), each a menu of every comparable run
            RunPicker(
                label = "Run A",
                accentColor = RunAColor,
                selectedIndex = selectedIndexA,
                runs = allComparableRuns,
                onSelectIndex = { selectedIndexA = it },
                isLoadingStamps = stampsA.isEmpty() && rawRunA.sessionId > 0
            )
            RunPicker(
                label = "Run B",
                accentColor = RunBColor,
                selectedIndex = selectedIndexB,
                runs = allComparableRuns,
                onSelectIndex = { selectedIndexB = it },
                isLoadingStamps = stampsB.isEmpty() && rawRunB.sessionId > 0
            )

            // speed over time, both runs on one chart
            DualStabilityChart(
                pointsA = pointsA,
                labelA = runA.deviceModel,
                pointsB = pointsB,
                labelB = runB.deviceModel,
                modifier = Modifier.semantics {
                    val endA = "%.0f%%".format(Locale.US, pointsA.lastOrNull()?.score ?: 0f)
                    val endB = "%.0f%%".format(Locale.US, pointsB.lastOrNull()?.score ?: 0f)
                    contentDescription = "Speed over time, as a share of each run's peak. Run A, $nameA, ends at $endA; " +
                        "run B, $nameB, ends at $endB."
                }
            )

            // the numbers side by side
            KitCard(padding = 16.dp, gap = 0.dp) {
                Row(Modifier.fillMaxWidth().padding(bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Spacer(Modifier.weight(1.1f))
                    SideLabel("Run A", RunAColor, Modifier.weight(1f))
                    SideLabel("Run B", RunBColor, Modifier.weight(1f))
                }
                MetricRow(
                    title = "Stability",
                    caption = "speed kept",
                    valA = "%.1f%%".format(Locale.US, runA.finalStability),
                    valB = "%.1f%%".format(Locale.US, runB.finalStability),
                    deltaPct = null
                )
                RowDivider()
                MetricRow(
                    title = "Peak speed",
                    caption = "work units/s",
                    valA = workUnits(analysis.peakScoreA.toDouble()),
                    valB = workUnits(analysis.peakScoreB.toDouble()),
                    deltaPct = analysis.peakScoreDeltaPct
                )
                RowDivider()
                MetricRow(
                    title = "Average speed",
                    caption = "work units/s",
                    valA = workUnits(analysis.avgScoreA.toDouble()),
                    valB = workUnits(analysis.avgScoreB.toDouble()),
                    deltaPct = analysis.avgScoreDeltaPct
                )
                RowDivider()
                MetricRow(
                    title = "First drop under 90%",
                    caption = "of its peak",
                    valA = analysis.throttleOnsetTimeA?.let { "$it s" } ?: "Never",
                    valB = analysis.throttleOnsetTimeB?.let { "$it s" } ?: "Never",
                    deltaPct = null
                )
            }

            // what the comparison finds, in words
            KitCard {
                Text("What we see", style = Kit.title(15f))
                Text(analysis.summaryText.trim(), style = Kit.body(14f))
            }
        }
    }
}

/** The two sides' colours: the same pair the speed chart draws them in. */
private val RunAColor get() = Forge.phaseMeasured
private val RunBColor get() = Forge.phaseCalibration

/** "Run A" with its colour dot, so the colour never stands alone. */
@Composable
private fun SideLabel(text: String, color: Color, modifier: Modifier = Modifier) {
    Row(modifier, horizontalArrangement = Arrangement.End, verticalAlignment = Alignment.CenterVertically) {
        SectionDot(color)
        Spacer(Modifier.width(6.dp))
        Text(text, style = Kit.title(13f, Forge.ink1), maxLines = 1)
    }
}

/** One run picker: "Run A", the run's phone and where it comes from, and a menu of every comparable run. */
@Composable
private fun RunPicker(
    label: String,
    accentColor: Color,
    selectedIndex: Int,
    runs: List<PendingTestResult>,
    onSelectIndex: (Int) -> Unit,
    isLoadingStamps: Boolean
) {
    var expanded by remember { mutableStateOf(false) }
    val currentRun = runs.getOrNull(selectedIndex) ?: runs.firstOrNull()
    val shape = RoundedCornerShape(16.dp)

    Box(Modifier.fillMaxWidth()) {
        Row(
            Modifier.fillMaxWidth().heightIn(min = 64.dp).clip(shape).background(Forge.surface)
                .border(1.dp, accentColor.copy(alpha = 0.45f), shape)
                .clickable(role = Role.Button, onClickLabel = "Choose $label") { expanded = true }
                .padding(horizontal = 14.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            SectionDot(accentColor, 10.dp)
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Eyebrow(label)
                Text(
                    currentRun?.let { deviceDisplayName(it.deviceManufacturer, it.deviceModel) } ?: "Choose a run",
                    style = Kit.title(15f), maxLines = 1, overflow = TextOverflow.Ellipsis
                )
                currentRun?.let {
                    Text(runSource(it) + " · stability %.1f%%".format(Locale.US, it.finalStability), style = Kit.mono(11f, Forge.ink2),
                        maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
            if (isLoadingStamps) {
                CircularProgressIndicator(Modifier.size(14.dp).semantics { contentDescription = "Loading the run" },
                    color = accentColor, strokeWidth = 2.dp)
                Spacer(Modifier.width(10.dp))
            }
            KitIcon(KitIcons.chevron, Forge.ink2, 18.dp, Modifier.graphicsLayer { rotationZ = 90f })
        }

        DropdownMenu(
            expanded = expanded,
            onDismissRequest = { expanded = false },
            modifier = Modifier.background(Forge.raised)
        ) {
            runs.forEachIndexed { idx, item ->
                val selected = idx == selectedIndex
                DropdownMenuItem(
                    text = {
                        Column {
                            Text(
                                deviceDisplayName(item.deviceManufacturer, item.deviceModel),
                                style = Kit.title(14f, if (selected) accentColor else Forge.ink0)
                            )
                            Text(
                                runSource(item) + " · stability %.1f%%".format(Locale.US, item.finalStability) +
                                    if (selected) " · chosen" else "",
                                style = Kit.mono(11f, Forge.ink2)
                            )
                        }
                    },
                    onClick = {
                        onSelectIndex(idx)
                        expanded = false
                    },
                    modifier = Modifier.heightIn(min = 52.dp)
                )
            }
        }
    }
}

/** Work units per second, whole up to a million, then "1.74 M" / "1.74 B" so both columns fit (iPhones count in billions). */
private fun workUnits(v: Double): String = when {
    v >= 1e9 -> "%.2f B".format(Locale.US, v / 1e9)
    v >= 1e6 -> "%.2f M".format(Locale.US, v / 1e6)
    else -> "%,d".format(Locale.US, v.toLong())
}

/** Where a run comes from: this phone's own saved runs, or the rankings. */
private fun runSource(run: PendingTestResult): String =
    if (run.id.startsWith("online_")) "From the rankings" else "Saved on this phone"

/** One number for both runs; [deltaPct] (B against A, %) in words under B. */
@Composable
private fun MetricRow(title: String, caption: String, valA: String, valB: String, deltaPct: Float?) {
    Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1.1f)) {
            Text(title, style = Kit.title(14f))
            Text(caption, style = Kit.body(12f))
        }
        Text(valA, style = Kit.mono(14f, Forge.ink0, FontWeight.Bold), textAlign = TextAlign.End, maxLines = 1,
            modifier = Modifier.weight(1f))
        Column(Modifier.weight(1f), horizontalAlignment = Alignment.End) {
            Text(valB, style = Kit.mono(14f, Forge.ink0, FontWeight.Bold), textAlign = TextAlign.End, maxLines = 1)
            if (deltaPct != null) Text(
                when {
                    deltaPct > 0.05f -> "%.1f%% higher".format(Locale.US, deltaPct)
                    deltaPct < -0.05f -> "%.1f%% lower".format(Locale.US, -deltaPct)
                    else -> "same"
                },
                style = Kit.mono(11f, Forge.ink1), textAlign = TextAlign.End, maxLines = 1
            )
        }
    }
}
