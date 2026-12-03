package com.example.thermohammer.ui.overlays

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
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
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.example.thermohammer.data.PendingResultStore
import com.example.thermohammer.data.PendingTestResult
import com.example.thermohammer.data.RunFacts
import com.example.thermohammer.data.StressComparison
import com.example.thermohammer.data.StressSide
import com.example.thermohammer.data.deviceDisplayName
import com.example.thermohammer.engine.StampV2
import com.example.thermohammer.network.ApiClient
import com.example.thermohammer.network.HammerDto
import com.example.thermohammer.network.toStampV2
import com.example.thermohammer.ui.components.thermalColor
import com.example.thermohammer.ui.components.thermalName
import com.example.thermohammer.ui.kit.*
import com.example.thermohammer.ui.theme.Forge
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.roundToInt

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
    val failedStamps = remember { mutableStateListOf<Int>() }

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

    KitScreen(
        title = "Compare stress tests", onClose = onDismiss, closeIcon = KitIcons.close, closeLabel = "Close",
        action = if (allComparableRuns.size > 1) ({
            IconAction(KitIcons.compare, "Swap the two runs", { val t = selectedIndexA; selectedIndexA = selectedIndexB; selectedIndexB = t })
        }) else null
    ) {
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

            // a run from the rankings brings no samples: fetch them once (an empty answer or an error ends the wait too)
            for (raw in listOf(rawRunA, rawRunB)) LaunchedEffect(raw.sessionId) {
                if (raw.stamps.isEmpty() && raw.sessionId > 0 && raw.sessionId !in fetchedStampsMap && raw.sessionId !in failedStamps) {
                    try {
                        fetchedStampsMap[raw.sessionId] = ApiClient.api.fetchStamps(raw.sessionId).map { it.toStampV2() }
                    } catch (e: kotlinx.coroutines.CancellationException) {
                        throw e
                    } catch (_: Exception) {
                        failedStamps += raw.sessionId
                    }
                }
            }
            fun waiting(raw: PendingTestResult) =
                raw.stamps.isEmpty() && raw.sessionId > 0 && raw.sessionId !in fetchedStampsMap && raw.sessionId !in failedStamps

            val stampsA = fetchedStampsMap[rawRunA.sessionId] ?: rawRunA.stamps
            val stampsB = fetchedStampsMap[rawRunB.sessionId] ?: rawRunB.stamps
            val sideA = remember(rawRunA, stampsA) { StressComparison.side(rawRunA.copy(stamps = stampsA)) }
            val sideB = remember(rawRunB, stampsB) { StressComparison.side(rawRunB.copy(stamps = stampsB)) }
            val waitA = waiting(rawRunA)
            val waitB = waiting(rawRunB)

            Eyebrow("Stress test · " + if (targetThreadingType == 0) "one core" else "all cores")
            Text(StressComparison.headline(sideA, sideB), style = Kit.h1(26f), modifier = Modifier.semantics { heading() })

            // the two runs, each a menu of every comparable run: your own or any on the rankings
            RunPicker("Run A", CompareA, selectedIndexA, allComparableRuns, { selectedIndexA = it }, waitA)
            RunPicker("Run B", CompareB, selectedIndexB, allComparableRuns, { selectedIndexB = it }, waitB)

            if (!waitA && !waitB) {
                if (sideA.curve.size > 1 || sideB.curve.size > 1) TwoCurves(sideA, sideB)
                for ((side, raw) in listOf(sideA to rawRunA, sideB to rawRunB)) if (side.curve.size <= 1 && raw.sessionId > 0)
                    Text("No speed samples for ${side.name}" + (if (raw.sessionId in failedStamps) ": couldn't load them." else " on the server."),
                        style = Kit.body(13f, Forge.amber))
                if (StressComparison.lengthsDiffer(sideA, sideB)) Text(
                    "The runs lasted ${RunFacts.clock(sideA.lengthSec)} and ${RunFacts.clock(sideB.lengthSec)} (min:sec): each curve " +
                        "ends where its run ended.", style = Kit.body(13f)
                )
                Tiles(sideA, sideB)
            } else Row(verticalAlignment = Alignment.CenterVertically) {
                CircularProgressIndicator(Modifier.size(16.dp), color = Forge.teal, strokeWidth = 2.dp)
                Spacer(Modifier.width(10.dp))
                Text("Loading the runs…", style = Kit.body(14f))
            }
        }
    }
}

/** A run's length or a moment in it, as min:sec. */
private fun clockText(sec: Int): String = RunFacts.clock(sec.coerceAtLeast(0))

/**
 * Both runs' speed over time on one chart (polish B2): each against its own start (the median of its first minute) =
 * 100 %, over minutes, each drawn for its whole run and ended with a dot, A teal and B ice, with a legend. Drag to read
 * both at one moment.
 */
@Composable
private fun TwoCurves(a: StressSide, b: StressSide) {
    // the time axis: the longer of the runs that have a curve (a run without samples doesn't stretch it)
    val totalSec = listOf(a, b).filter { it.curve.isNotEmpty() }.maxOfOrNull { it.lengthSec }?.coerceAtLeast(1) ?: 1
    val totalMin = totalSec / 60f
    val top = (a.curve + b.curve).maxOfOrNull { it.pct } ?: 100f
    val yMax = top.coerceIn(110f, 150f)
    var touch by remember(a, b) { mutableStateOf<Float?>(null) }       // 0…1 across the chart
    val chartH = 180.dp
    val description = "Speed over time, each run against its own start. " + listOf("A" to a, "B" to b).joinToString(" ") { (l, s) ->
        "Run $l, ${s.name}: ${clockText(s.lengthSec)} long, ends at ${s.curve.lastOrNull()?.pct?.roundToInt() ?: 0}%."
    }
    KitCard(padding = 16.dp, gap = 10.dp) {
        Text("Speed over time", style = Kit.title(15f))
        Text("Each run against its own start = 100%", style = Kit.body(13f))
        Row(Modifier.fillMaxWidth()) {
            Canvas(
                Modifier.weight(1f).height(chartH).semantics { contentDescription = description }
                    .pointerInput(a, b) {
                        detectDragGestures(
                            onDragStart = { touch = (it.x / size.width).coerceIn(0f, 1f) },
                            onDrag = { change, _ -> touch = (change.position.x / size.width).coerceIn(0f, 1f) },
                            onDragEnd = { touch = null }, onDragCancel = { touch = null }
                        )
                    }
                    .pointerInput(a, b) {
                        detectTapGestures(onPress = { touch = (it.x / size.width).coerceIn(0f, 1f); tryAwaitRelease(); touch = null })
                    }
            ) {
                fun x(min: Float) = size.width * (min / totalMin).coerceIn(0f, 1f)
                fun y(pct: Float) = size.height * (1 - pct.coerceIn(0f, yMax) / yMax)
                for (g in listOf(100f, 75f, 50f)) drawLine(Forge.divider, Offset(0f, y(g)), Offset(size.width, y(g)), 1.dp.toPx())
                drawLine(Forge.ink1.copy(alpha = 0.35f), Offset(0f, y(100f)), Offset(size.width, y(100f)), 1.dp.toPx(),
                    pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 5.dp.toPx())))
                for ((side, color) in listOf(b to CompareB, a to CompareA)) {
                    val pts = side.curve
                    if (pts.isEmpty()) continue
                    val path = Path()
                    pts.forEachIndexed { i, p -> if (i == 0) path.moveTo(x(p.min), y(p.pct)) else path.lineTo(x(p.min), y(p.pct)) }
                    drawPath(path, color, style = Stroke(2.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
                    val end = pts.last()
                    drawCircle(color, 3.5.dp.toPx(), Offset(x(end.min), y(end.pct)))      // where this run ended
                }
                touch?.let { f ->
                    val cx = size.width * f
                    drawLine(Forge.ink1.copy(alpha = 0.6f), Offset(cx, 0f), Offset(cx, size.height), 1.dp.toPx())
                    for ((side, color) in listOf(a to CompareA, b to CompareB)) nearest(side, f * totalMin)?.let { p ->
                        drawCircle(color, 5.dp.toPx(), Offset(x(p.min), y(p.pct)))
                        drawCircle(Forge.bg, 2.dp.toPx(), Offset(x(p.min), y(p.pct)))
                    }
                }
            }
            // the scale, level with its gridlines
            Box(Modifier.height(chartH).width(40.dp)) {
                for (g in listOf(100, 50)) Text("$g%", style = Kit.mono(10f, Forge.ink2),
                    modifier = Modifier.offset(y = chartH * (1 - g / yMax) - 7.dp).padding(start = 6.dp))
            }
        }
        Row(Modifier.fillMaxWidth().padding(end = 40.dp)) {
            Text("0", style = Kit.mono(10f, Forge.ink2), modifier = Modifier.weight(1f))
            Text(if (totalSec < 120) "$totalSec s" else "${ceil(totalMin).toInt()} min", style = Kit.mono(10f, Forge.ink2))
        }
        val f = touch
        if (f != null) Row(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Forge.raised).padding(horizontal = 12.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Text(clockText((f * totalSec).roundToInt()), style = Kit.mono(12f, Forge.ink1), modifier = Modifier.weight(1f))
            for ((side, color) in listOf(a to CompareA, b to CompareB)) Row(verticalAlignment = Alignment.CenterVertically) {
                SectionDot(color)
                Spacer(Modifier.width(6.dp))
                Text(nearest(side, f * totalMin)?.let { "${it.pct.roundToInt()}%" } ?: "ended", style = Kit.mono(12f, Forge.ink0, FontWeight.Bold))
            }
        } else Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            for ((side, color) in listOf(a to CompareA, b to CompareB)) Row(verticalAlignment = Alignment.CenterVertically) {
                SectionDot(color)
                Spacer(Modifier.width(8.dp))
                Text(side.name, style = Kit.title(13f), maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                Text(" · ${clockText(side.lengthSec)}", style = Kit.mono(12f, Forge.ink2), maxLines = 1)
            }
        }
    }
}

/** The run's point nearest [min] minutes in; null once the run had already ended there (or has no curve). */
private fun nearest(side: StressSide, min: Float): com.example.thermohammer.data.CurvePoint? {
    val pts = side.curve
    if (pts.isEmpty() || min > side.lengthSec / 60f + 1f / 60f) return null
    return pts.minByOrNull { abs(it.min - min) }
}

/**
 * The tiles side by side, A left and B right: stability, first slowdown, the hottest (only when both runs have the same
 * kind of reading) and the length. Nothing in work units.
 */
@Composable
private fun Tiles(a: StressSide, b: StressSide) {
    @Composable
    fun pair(label: String, va: String, vb: String, ca: String? = null, cb: String? = null,
             colorA: Color = Forge.ink0, colorB: Color = Forge.ink0) =
        Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            StatTile(label, va, Modifier.weight(1f).fillMaxHeight(), ca, colorA, CompareA)
            StatTile(label, vb, Modifier.weight(1f).fillMaxHeight(), cb, colorB, CompareB)
        }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        pair("Stability", "${a.stability.roundToInt()}%", "${b.stability.roundToInt()}%", "speed kept", "speed kept")
        fun slow(s: StressSide) = s.slowdown?.let { it.sec?.let(::clockText) ?: "None" } ?: "—"
        fun slowCaption(s: StressSide) = when {
            s.slowdown == null -> "too short to tell"
            s.slowdown.sec == null -> "stayed above 90%"
            else -> "min:sec in"
        }
        pair("First slowdown", slow(a), slow(b), slowCaption(a), slowCaption(b))
        val ha = a.hottestC
        val hb = b.hottestC
        val sa = a.heat
        val sb = b.heat
        if (ha != null && hb != null) pair("Hottest", "${ha.roundToInt()} °C", "${hb.roundToInt()} °C", "battery sensor", "battery sensor",
            Forge.emberText, Forge.emberText)
        else if (sa != null && sb != null) pair("Hottest", thermalName(sa).substringBefore(" ·"), thermalName(sb).substringBefore(" ·"),
            "heat level", "heat level", thermalColor(sa), thermalColor(sb))
        pair("Length", clockText(a.lengthSec), clockText(b.lengthSec), "min:sec", "min:sec")
    }
}

/** One run picker: "Run A" with its colour, the run's phone, where it comes from and what it kept; a menu of every run. */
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
            Modifier.fillMaxWidth().heightIn(min = 60.dp).clip(shape).background(Forge.surface)
                .border(1.dp, accentColor.copy(alpha = 0.35f), shape)
                .clickable(role = Role.Button, onClickLabel = "Choose $label") { expanded = true }
                .padding(horizontal = 14.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            SectionDot(accentColor, 10.dp)
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    currentRun?.let { deviceDisplayName(it.deviceManufacturer, it.deviceModel) } ?: "Choose a run",
                    style = Kit.title(15f), maxLines = 1, overflow = TextOverflow.Ellipsis
                )
                currentRun?.let {
                    Text("$label · ${runSource(it)} · kept ${it.finalStability.roundToInt()}%", style = Kit.mono(11f, Forge.ink2),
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
                                runSource(item) + " · kept ${item.finalStability.roundToInt()}%" + if (selected) " · chosen" else "",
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

/** Where a run comes from: this phone's own saved runs, or the rankings. */
private fun runSource(run: PendingTestResult): String =
    if (run.id.startsWith("online_")) "From the rankings" else "Saved on this phone"
