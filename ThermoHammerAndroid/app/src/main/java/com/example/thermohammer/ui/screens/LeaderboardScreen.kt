package com.example.thermohammer.ui.screens

import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.*
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.thermohammer.data.PendingResultStore
import com.example.thermohammer.data.PendingTestResult
import com.example.thermohammer.data.BenchmarkHistoryStore
import com.example.thermohammer.data.BenchmarkRecord
import com.example.thermohammer.data.ChallengeOpponent
import com.example.thermohammer.data.Challenges
import com.example.thermohammer.network.ChallengeSync
import com.example.thermohammer.data.CsvExport
import com.example.thermohammer.data.MyRuns
import com.example.thermohammer.data.MyDeviceName
import com.example.thermohammer.data.RunHistoryStore
import com.example.thermohammer.data.ShareLinks
import com.example.thermohammer.data.deviceDisplayName
import com.example.thermohammer.network.submitHammer
import com.example.thermohammer.network.ApiClient
import com.example.thermohammer.network.BenchmarkDetailDto
import com.example.thermohammer.network.BenchmarkDto
import com.example.thermohammer.network.DeviceHammerStamp
import com.example.thermohammer.network.HammerDto
import com.example.thermohammer.network.HammerPayload
import com.example.thermohammer.network.ThermoHasher
import com.example.thermohammer.network.toWire
import com.example.thermohammer.ui.components.*
import com.example.thermohammer.ui.overlays.*
import com.example.thermohammer.ui.share.RunCard
import com.example.thermohammer.ui.share.ShareSheet
import com.example.thermohammer.ui.theme.*
import kotlinx.coroutines.launch

data class RankedEntry(val entry: HammerDto, val rank: Int, val stability: Double)

/** A run picked for comparing, with the rank it has on the board as shown. */
private data class PickedRun(val entry: BenchmarkDto, val rank: Int)

/** Platform tabs shared by both boards: 0 = every platform (default), otherwise the server's OsPlatform id. */
private val platformTabs = listOf(0 to "ALL", 4 to "WINDOWS", 3 to "MACOS", 2 to "ANDROID", 1 to "IOS")

private fun platformName(os: Int): String = when (os) { 1 -> "iOS"; 2 -> "Android"; 3 -> "macOS"; 4 -> "Windows"; else -> "" }

/** The name this phone reports (what every upload sends): the manufacturer, then Build.MODEL — "HONOR VKP-NX9". */
private fun reportedModel(): String {
    val maker = android.os.Build.MANUFACTURER.replaceFirstChar { it.uppercaseChar() }
    return if (android.os.Build.MODEL.startsWith(maker, ignoreCase = true)) android.os.Build.MODEL else "$maker ${android.os.Build.MODEL}"
}

/** The name the boards list this phone under ("HONOR 600 Pro"): the server turns the code into it. Null until it answers, or offline. */
@Composable
private fun rememberMyBoardName(online: Boolean): String? {
    val context = LocalContext.current
    return produceState<String?>(null, online) {
        if (online) value = runCatching { ApiClient.api.fetchModelStats(reportedModel(), 2).deviceModel }.getOrNull()
            ?.also { MyDeviceName.remember(context, it) }          // the name share cards and the certificate use
    }.value
}

/** Is this board entry this phone? By the server's name when it is known, and by the hardware code inside older names ("HONOR VKP-NX9"). */
private fun isMyPhone(boardName: String, myName: String?): Boolean =
    (myName != null && boardName.equals(myName, ignoreCase = true)) || boardName.contains(android.os.Build.MODEL, ignoreCase = true)

/** Leaderboard tab: the benchmark board (default) or the sustained stress board, filtered by platform. */
@Composable
fun LeaderboardScreen(isNetworkConnected: Boolean) {
    var board by remember { mutableIntStateOf(0) }       // 0 benchmark · 1 stress
    var platform by remember { mutableIntStateOf(0) }
    Column(Modifier.fillMaxSize()) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 14.dp)
                .clip(RoundedCornerShape(12.dp)).background(Forge.surface)
                .border(1.dp, Forge.hairline, RoundedCornerShape(12.dp)).padding(4.dp),
            horizontalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            for ((i, label) in listOf("BENCHMARK", "STRESS TEST").withIndex()) {
                Box(
                    Modifier.weight(1f).clip(RoundedCornerShape(9.dp))
                        .background(if (board == i) Forge.phaseMeasured else Color.Transparent)
                        .clickable { board = i }.padding(vertical = 8.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(label, style = TextStyle(color = if (board == i) Forge.bg else Forge.ink1, fontSize = 10.sp,
                        fontFamily = InstrumentMono, fontWeight = FontWeight.Black, letterSpacing = 1.sp))
                }
            }
        }
        PlatformTabs(platform) { platform = it }
        Box(Modifier.weight(1f)) {
            if (board == 0) BenchmarkBoard(isNetworkConnected, platform) else StressBoard(isNetworkConnected, platform)
        }
    }
}

/** ALL · WINDOWS · MACOS · ANDROID · IOS, a lighter strip than the board toggle above it. */
@Composable
internal fun PlatformTabs(selected: Int, onSelect: (Int) -> Unit) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 6.dp)) {
        for ((os, label) in platformTabs) {
            val on = selected == os
            Column(
                Modifier.weight(1f).clickable { onSelect(os) }.padding(top = 8.dp),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                Text(label, style = TextStyle(color = if (on) Forge.phaseMeasured else Forge.ink1, fontSize = 9.sp,
                    fontFamily = InstrumentMono, fontWeight = FontWeight.Black, letterSpacing = 0.5.sp), maxLines = 1)
                Spacer(Modifier.height(6.dp))
                Box(Modifier.fillMaxWidth().height(2.dp).background(if (on) Forge.phaseMeasured else Forge.hairline))
            }
        }
    }
}

/** Best benchmark score per device model, highest first; [platform] narrows it to one OS (0 = all) and ranks within it. */
@Composable
private fun BenchmarkBoard(isNetworkConnected: Boolean, platform: Int) {
    var entries by remember { mutableStateOf<List<BenchmarkDto>>(emptyList()) }
    var isLoading by remember { mutableStateOf(false) }
    var errorMsg by remember { mutableStateOf<String?>(null) }
    var searchText by remember { mutableStateOf("") }
    val coroutineScope = rememberCoroutineScope()
    val context = LocalContext.current
    val myName = rememberMyBoardName(isNetworkConnected)

    fun load() {
        if (!isNetworkConnected) { errorMsg = "Offline"; return }
        coroutineScope.launch {
            isLoading = true; errorMsg = null
            try {
                entries = ApiClient.api.fetchBenchmarkLeaderboard().sortedByDescending { it.totalScore }
            } catch (e: Exception) {
                errorMsg = e.message ?: "Failed to load leaderboard"
            }
            isLoading = false
        }
    }
    LaunchedEffect(isNetworkConnected) { load() }

    // the run opened from a row: its numbers come from the server when it is tapped
    var openRun by remember { mutableStateOf<BenchmarkDto?>(null) }
    var lastOpen by remember { mutableStateOf<BenchmarkDto?>(null) }
    var detail by remember { mutableStateOf<BenchmarkDetailDto?>(null) }
    var detailLoading by remember { mutableStateOf(false) }
    var detailError by remember { mutableStateOf<String?>(null) }
    fun loadDetail(run: BenchmarkDto) {
        coroutineScope.launch {
            detailLoading = true; detailError = null
            try {
                detail = ApiClient.api.fetchBenchmarkDetail(run.id)
            } catch (ex: retrofit2.HttpException) {
                detailError = if (ex.code() == 404) "This run is no longer on the board" else "Server error ${ex.code()}"
            } catch (ex: Exception) {
                detailError = if (!isNetworkConnected) "Offline" else ex.message ?: "Couldn't load this run"
            }
            detailLoading = false
        }
    }
    if (openRun != null) lastOpen = openRun
    BackHandler(enabled = openRun != null) { openRun = null }
    var presentCard by remember { mutableStateOf<RunCard?>(null) }     // PRESENT: full screen, its own window

    // comparing two runs: tap two rows (A, then B), or start from a run's details
    var picking by remember { mutableStateOf(false) }
    var picked by remember { mutableStateOf<List<PickedRun>>(emptyList()) }
    var comparePair by remember { mutableStateOf<Pair<PickedRun, PickedRun>?>(null) }
    var lastCompare by remember { mutableStateOf<Pair<PickedRun, PickedRun>?>(null) }
    fun stopComparing() { comparePair = null; picking = false; picked = emptyList() }
    fun pick(e: BenchmarkDto, rank: Int) {
        picked = if (picked.any { it.entry.id == e.id }) picked.filter { it.entry.id != e.id } else picked + PickedRun(e, rank)
        if (picked.size == 2) comparePair = picked[0] to picked[1]
    }
    if (comparePair != null) lastCompare = comparePair
    BackHandler(enabled = comparePair != null || picking) { stopComparing() }

    // MY RUNS: this phone's own runs, every one of them, not only the best that the board keeps
    var showMyRuns by remember { mutableStateOf(false) }
    var myRunsTick by remember { mutableIntStateOf(0) }
    val myRuns by produceState<MyRuns.History?>(null, myRunsTick) {
        value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            MyRuns.build(BenchmarkHistoryStore(context).all(), BenchmarkRecord.thisDeviceModel())
        }
    }
    BackHandler(enabled = showMyRuns) { showMyRuns = false }
    // this phone's own runs on the board: no challenging them
    val ownRunIds by produceState(emptySet<Int>(), myRunsTick) {
        value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            BenchmarkHistoryStore(context).all().mapNotNull { it.serverId }.toSet()
        }
    }

    val onPlatform = remember(entries, platform) { if (platform == 0) entries else entries.filter { it.os == platform } }
    val top = onPlatform.firstOrNull()?.totalScore?.coerceAtLeast(1) ?: 1
    val shown = remember(onPlatform, searchText) {
        onPlatform.withIndex().filter { (_, e) ->
            searchText.isEmpty() || e.deviceModel.contains(searchText, true) ||
                e.deviceManufacturer.contains(searchText, true) || (e.gpuName?.contains(searchText, true) == true)
        }
    }
    Box(Modifier.fillMaxSize()) {
    LazyColumn(
        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        item {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("PHONE BENCHMARK", style = TextStyle(color = Forge.ink0, fontSize = 18.sp, fontFamily = InstrumentMono,
                        fontWeight = FontWeight.Black, letterSpacing = 1.5.sp))
                    Text("All five sections · best verified run per phone",
                        style = TextStyle(color = Forge.ink0.copy(alpha = 0.4f), fontSize = 9.sp, fontFamily = InstrumentMono))
                }
                ComparePill(on = picking) { if (picking) stopComparing() else { picking = true; picked = emptyList() } }
                IconButton(onClick = { load() }, enabled = !isLoading) {
                    Text("↻", color = Forge.ink0, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                }
            }
        }
        if (picking) item {
            Row(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Forge.phaseMeasured.copy(alpha = 0.08f))
                    .border(1.dp, Forge.phaseMeasured.copy(alpha = 0.3f), RoundedCornerShape(12.dp)).padding(horizontal = 12.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(picked.firstOrNull()?.let { "Now tap the one to compare with ${deviceDisplayName(it.entry.deviceManufacturer, it.entry.deviceModel)}" }
                        ?: "Tap two devices to compare them",
                    style = TextStyle(color = Forge.ink0, fontSize = 10.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold),
                    modifier = Modifier.weight(1f))
                Text("${picked.size}/2", style = TextStyle(color = Forge.phaseMeasured, fontSize = 11.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black))
            }
        }
        item {
            BasicTextField(
                value = searchText,
                onValueChange = { searchText = it },
                textStyle = TextStyle(color = Forge.ink0, fontSize = 12.sp, fontFamily = InstrumentMono),
                singleLine = true,
                decorationBox = { inner ->
                    Row(
                        Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Forge.ink0.copy(alpha = 0.04f))
                            .border(1.dp, Forge.ink0.copy(alpha = 0.08f), RoundedCornerShape(12.dp))
                            .padding(horizontal = 12.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text("🔍 ", fontSize = 12.sp)
                        Box(Modifier.weight(1f)) {
                            if (searchText.isEmpty()) Text("Search phone or GPU…", style = TextStyle(
                                color = Forge.ink0.copy(alpha = 0.3f), fontSize = 11.sp, fontFamily = InstrumentMono))
                            inner()
                        }
                    }
                }
            )
        }
        myRuns?.takeIf { it.rows.isNotEmpty() }?.let { h -> item { MyRunsEntry(h) { showMyRuns = true } } }
        when {
            isLoading -> item {
                Box(Modifier.fillMaxWidth().padding(40.dp), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = Forge.phasePreFlight, strokeWidth = 3.dp)
                }
            }
            errorMsg != null -> item {
                Column(Modifier.fillMaxWidth().padding(30.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("⚠ $errorMsg", style = TextStyle(color = Ramp.at(0.85f), fontSize = 12.sp, fontFamily = InstrumentMono,
                        fontWeight = FontWeight.Bold))
                    Spacer(Modifier.height(8.dp))
                    Button(onClick = { load() }, colors = ButtonDefaults.buttonColors(containerColor = Forge.ink0.copy(alpha = 0.1f))) {
                        Text("RETRY", color = Forge.ink0, fontSize = 10.sp, fontFamily = InstrumentMono)
                    }
                }
            }
            shown.isEmpty() -> item {
                Box(Modifier.fillMaxWidth().padding(30.dp), contentAlignment = Alignment.Center) {
                    Text(when {
                            onPlatform.isNotEmpty() -> "No phones match."
                            platform == 0 -> "No benchmark runs yet — be the first."
                            else -> "No ${platformName(platform)} runs yet."
                        },
                        style = TextStyle(color = Forge.ink0.copy(alpha = 0.4f), fontSize = 11.sp, fontFamily = InstrumentMono))
                }
            }
            else -> items(shown, key = { it.value.id }) { (i, e) ->
                BenchmarkRow(rank = i + 1, entry = e, fraction = e.totalScore.toFloat() / top,
                    mine = isMyPhone(e.deviceModel, myName),
                    pick = if (picking) picked.indexOfFirst { it.entry.id == e.id } else null,
                    onClick = { if (picking) pick(e, i + 1) else { openRun = e; detail = null; loadDetail(e) } })
            }
        }
    }
    AnimatedVisibility(
        visible = openRun != null,
        enter = fadeIn(tween(240)) + slideInVertically(tween(320, easing = FastOutSlowInEasing)) { it / 18 },
        exit = fadeOut(tween(200)) + slideOutVertically(tween(200)) { it / 18 }
    ) {
        lastOpen?.let { run ->
            BenchmarkDetailOverlay(
                entry = run, rank = onPlatform.indexOfFirst { it.id == run.id } + 1,
                detail = detail?.takeIf { it.id == run.id }, isLoading = detailLoading, error = detailError,
                onDismiss = { openRun = null }, onRetry = { loadDetail(run) },
                onCompare = { val rank = onPlatform.indexOfFirst { it.id == run.id } + 1; openRun = null; picking = true; picked = listOf(PickedRun(run, rank)) },
                onShare = {
                    val card = RunCard.leaderboardBenchmark(run, detail?.takeIf { it.id == run.id })
                    coroutineScope.launch { ShareSheet.shareCard(context, card, "thermohammer-run-${run.id}.png") }
                },
                onPresent = { presentCard = RunCard.leaderboardBenchmark(run, detail?.takeIf { it.id == run.id }) },
                // the run becomes the pending challenge, with what the board already knows of it; the start screen comes
                // forward with its card (ChallengeSync.opened)
                onTakeChallenge = if (run.id in ownRunIds) null else ({
                    ChallengeSync.open(context, run.id, Challenges.SOURCE_BOARD, ChallengeOpponent(run.deviceModel.trim(), run.os,
                        detail?.takeIf { it.id == run.id }?.totalScore ?: run.totalScore,
                        run.cpuScore, run.memScore, run.score, run.uxScore, run.aiScore))
                    openRun = null
                })
            )
        }
    }
    presentCard?.let { PresentDialog(it) { presentCard = null } }
    AnimatedVisibility(
        visible = comparePair != null,
        enter = fadeIn(tween(240)) + slideInVertically(tween(320, easing = FastOutSlowInEasing)) { it / 18 },
        exit = fadeOut(tween(200)) + slideOutVertically(tween(200)) { it / 18 }
    ) {
        lastCompare?.let { (pa, pb) ->
            BenchmarkCompareOverlay(pa.entry, pa.rank, pb.entry, pb.rank, isNetworkConnected, onDismiss = { stopComparing() })
        }
    }
    AnimatedVisibility(
        visible = showMyRuns,
        enter = fadeIn(tween(240)) + slideInVertically(tween(320, easing = FastOutSlowInEasing)) { it / 18 },
        exit = fadeOut(tween(200)) + slideOutVertically(tween(200)) { it / 18 }
    ) {
        MyRunsOverlay(isNetworkConnected, onDismiss = { showMyRuns = false }, onChanged = { myRunsTick++; load() })
    }
    }
}

/** The way into MY RUNS from the board: how many runs this phone has kept, and its best. */
@Composable
private fun MyRunsEntry(h: MyRuns.History, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Forge.phaseMeasured.copy(alpha = 0.06f))
            .border(1.dp, Forge.phaseMeasured.copy(alpha = 0.3f), RoundedCornerShape(14.dp)).clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f)) {
            Text("MY RUNS", style = TextStyle(color = Forge.phaseMeasured, fontSize = 11.sp, fontFamily = InstrumentMono,
                fontWeight = FontWeight.Black, letterSpacing = 1.sp))
            val runs = if (h.rows.size == 1) "1 run on this phone" else "${h.rows.size} runs on this phone"
            Text(listOfNotNull(runs, h.best?.let { "best %,d".format(it.score) }).joinToString(" · "),
                style = TextStyle(color = Forge.ink0.copy(alpha = 0.5f), fontSize = 9.sp, fontFamily = InstrumentMono))
        }
        Text("›", color = Forge.phaseMeasured, fontSize = 18.sp)
    }
}

/** The board's switch into picking two runs to compare. */
@Composable
private fun ComparePill(on: Boolean, onClick: () -> Unit) {
    Text(if (on) "✕ CANCEL" else "⇄ COMPARE",
        style = TextStyle(color = if (on) Forge.bg else Forge.phaseMeasured, fontSize = 9.sp, fontFamily = InstrumentMono,
            fontWeight = FontWeight.Black, letterSpacing = 0.5.sp),
        modifier = Modifier.clip(RoundedCornerShape(8.dp)).background(if (on) Forge.phaseMeasured else Forge.phaseMeasured.copy(alpha = 0.1f))
            .border(1.dp, Forge.phaseMeasured.copy(alpha = 0.5f), RoundedCornerShape(8.dp)).clickable(onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 7.dp))
}

/** While picking: an empty ring, or the A / B the run was picked as. */
@Composable
private fun PickMark(slot: Int) {
    val color = when (slot) { 0 -> CompareA; 1 -> CompareB; else -> null }
    Box(
        Modifier.padding(start = 8.dp).size(22.dp).clip(CircleShape)
            .then(if (color != null) Modifier.background(color) else Modifier.border(1.5.dp, Forge.ink0.copy(alpha = 0.3f), CircleShape)),
        contentAlignment = Alignment.Center
    ) {
        if (color != null) Text(if (slot == 0) "A" else "B",
            style = TextStyle(color = Forge.bg, fontSize = 10.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black))
    }
}

@Composable
private fun BenchmarkRow(rank: Int, entry: BenchmarkDto, fraction: Float, mine: Boolean, pick: Int? = null, onClick: () -> Unit) {
    val pickColor = when (pick) { 0 -> CompareA; 1 -> CompareB; else -> null }
    val name = if (entry.deviceModel.startsWith(entry.deviceManufacturer, ignoreCase = true)) entry.deviceModel
        else "${entry.deviceManufacturer} ${entry.deviceModel}".trim()
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Forge.surface)
            .border(if (pickColor != null) 1.5.dp else 1.dp,
                pickColor ?: if (mine) Forge.phaseMeasured.copy(alpha = 0.6f) else Forge.ink0.copy(alpha = 0.06f), RoundedCornerShape(14.dp))
            .clickable(onClick = onClick)
            .padding(12.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("#$rank", style = TextStyle(color = if (rank <= 3) Ramp.at(1f - (rank - 1) * 0.2f) else Forge.ink2,
                fontSize = 11.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black), modifier = Modifier.width(38.dp))
            // the phone and its score share the line; the long list of section scores sits below it, so it can never push the name out
            Column(Modifier.weight(1f)) {
                Text(name, style = TextStyle(color = Forge.ink0, fontSize = 12.sp, fontFamily = InstrumentMono,
                    fontWeight = FontWeight.Bold), maxLines = 2, overflow = TextOverflow.Ellipsis)
                Text(listOfNotNull(entry.gpuName, osLabel(entry.os, entry.osVersion)).joinToString(" · "),
                    style = TextStyle(color = Forge.ink0.copy(alpha = 0.4f), fontSize = 8.sp, fontFamily = InstrumentMono),
                    maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            Text("%,d".format(entry.totalScore), style = TextStyle(color = Forge.ink0, fontSize = 15.sp, fontFamily = InstrumentMono,
                fontWeight = FontWeight.Black), modifier = Modifier.padding(start = 8.dp))
            if (pick != null) PickMark(pick) else Text("›", color = Forge.ink0.copy(alpha = 0.3f), fontSize = 18.sp, modifier = Modifier.padding(start = 8.dp))
        }
        Spacer(Modifier.height(6.dp))
        Text("CPU\u00A0%,d · MEM\u00A0%,d · GPU\u00A0%,d · UX\u00A0%,d · AI\u00A0%,d · %s".format(entry.cpuScore, entry.memScore, entry.score,
                entry.uxScore, entry.aiScore, if (entry.rayTracing) "RT\u00A0%.0f\u00A0FPS".format(entry.test3Fps) else "NO\u00A0RT"),
            style = TextStyle(color = Forge.ink0.copy(alpha = 0.4f), fontSize = 7.sp, fontFamily = InstrumentMono),
            maxLines = 2, overflow = TextOverflow.Ellipsis)
        Spacer(Modifier.height(8.dp))
        Box(Modifier.fillMaxWidth().height(4.dp).clip(RoundedCornerShape(2.dp)).background(Forge.ink0.copy(alpha = 0.06f))) {
            Box(Modifier.fillMaxWidth(fraction.coerceIn(0.02f, 1f)).fillMaxHeight().clip(RoundedCornerShape(2.dp))
                .background(Brush.horizontalGradient(listOf(Forge.phaseCalibration, Ramp.at(0.85f)))))
        }
    }
}

@Composable
private fun StressBoard(isNetworkConnected: Boolean, platform: Int) {
    val context = LocalContext.current
    val store = remember { PendingResultStore(context) }
    var pendingList by remember { mutableStateOf(store.getAllResults()) }

    var entries by remember { mutableStateOf<List<HammerDto>>(emptyList()) }
    var isLoading by remember { mutableStateOf(false) }
    var errorMsg by remember { mutableStateOf<String?>(null) }
    var searchText by remember { mutableStateOf("") }
    var selectedEntry by remember { mutableStateOf<HammerDto?>(null) }
    var presentCard by remember { mutableStateOf<RunCard?>(null) }     // PRESENT: full screen, its own window
    var detailedStamps by remember { mutableStateOf<List<DeviceHammerStamp>>(emptyList()) }
    var stampsLoading by remember { mutableStateOf(false) }
    var stampsError by remember { mutableStateOf<String?>(null) }

    // Client-side Filters
    var showOnlyMyDevice by remember { mutableStateOf(false) }
    var showOnlyMyOSVersion by remember { mutableStateOf(false) }
    var selectedDurationFilter by remember { mutableStateOf<Int?>(null) } // null = All, 0 = 5m, 1 = 15m, 2 = 30m

    // Current device attributes for filtering
    val myName = rememberMyBoardName(isNetworkConnected)
    val myOSVersion = android.os.Build.VERSION.RELEASE

    // Upload status for pending runs
    var uploadingId by remember { mutableStateOf<String?>(null) }
    var uploadError by remember { mutableStateOf<String?>(null) }

    // Multi-select comparison state
    var compareSelectedRuns by remember { mutableStateOf<List<PendingTestResult>>(emptyList()) }
    var showAutoCompareOverlay by remember { mutableStateOf(false) }

    fun toggleCompareRun(run: PendingTestResult) {
        if (compareSelectedRuns.any { (run.sessionId > 0 && it.sessionId == run.sessionId) || it.id == run.id }) {
            compareSelectedRuns = compareSelectedRuns.filter { !((run.sessionId > 0 && it.sessionId == run.sessionId) || it.id == run.id) }
        } else {
            if (compareSelectedRuns.isNotEmpty() && compareSelectedRuns.first().testThreadingType != run.testThreadingType) {
                val modeA = if (compareSelectedRuns.first().testThreadingType == 0) "Single Thread" else "Multi Thread"
                val modeB = if (run.testThreadingType == 0) "Single Thread" else "Multi Thread"
                Toast.makeText(context, "Cannot compare $modeA with $modeB test!", Toast.LENGTH_SHORT).show()
                return
            }
            val updated = compareSelectedRuns + run
            if (updated.size >= 2) {
                compareSelectedRuns = updated.take(2)
                showAutoCompareOverlay = true
            } else {
                compareSelectedRuns = updated
            }
        }
    }

    val coroutineScope = rememberCoroutineScope()

    fun loadData() {
        if (!isNetworkConnected) return
        coroutineScope.launch {
            isLoading = true; errorMsg = null
            try {
                entries = ApiClient.api.fetchLeaderboard()
            } catch (e: Exception) {
                errorMsg = e.message ?: "Failed to load leaderboard"
            }
            isLoading = false
        }
    }

    LaunchedEffect(isNetworkConnected) {
        loadData()
        pendingList = store.getAllResults()
    }

    val ranked: List<RankedEntry> = remember(entries, platform) {
        entries.filter { platform == 0 || it.os == platform }
            .sortedByDescending { it.stabilityPercentage }.mapIndexed { i, e -> RankedEntry(e, i + 1, e.stabilityPercentage) }
    }
    val filtered = remember(
        ranked, searchText, showOnlyMyDevice, showOnlyMyOSVersion,
        selectedDurationFilter, myName
    ) {
        ranked.filter { r ->
            val matchesSearch = if (searchText.isEmpty()) true
            else r.entry.deviceModel.contains(searchText, ignoreCase = true) ||
                 r.entry.deviceManufacturer.contains(searchText, ignoreCase = true) ||
                 r.entry.osVersion.contains(searchText, ignoreCase = true)
            
            val matchesDevice = if (!showOnlyMyDevice) true
            else isMyPhone(r.entry.deviceModel, myName)
            
            val matchesOS = if (!showOnlyMyOSVersion) true
            else r.entry.osVersion.contains(myOSVersion, ignoreCase = true)
            
            val matchesDuration = when (selectedDurationFilter) {
                0 -> r.entry.type == 0
                1 -> r.entry.type == 1
                2 -> r.entry.type == 2
                else -> true
            }
            
            matchesSearch && matchesDevice && matchesOS && matchesDuration
        }
    }

    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize()) {
            // Header
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 16.dp, bottom = 12.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(Modifier.weight(1f)) {
                    Text("GLOBAL LEADERBOARD", style = TextStyle(color = Forge.ink0, fontSize = 18.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black, letterSpacing = 1.5.sp))
                    Text("Select 2 Tests to Compare side-by-side", style = TextStyle(color = Forge.ink0.copy(alpha = 0.4f), fontSize = 10.sp, fontFamily = InstrumentMono))
                }
                IconButton(onClick = { loadData() }, enabled = !isLoading) {
                    Text("↻", color = Forge.ink0, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                }
            }

            LazyColumn(
                contentPadding = PaddingValues(horizontal = 16.dp, vertical = 4.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
                modifier = Modifier.weight(1f)
            ) {
                // Pending Results Section
                if (pendingList.isNotEmpty()) {
                    item {
                        Text(
                            "PENDING OFFLINE RUNS (${pendingList.size})",
                            style = TextStyle(color = Ramp.at(0.5f), fontSize = 11.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black),
                            modifier = Modifier.padding(vertical = 8.dp)
                        )
                    }
                    items(pendingList) { pending ->
                        val isSelected = compareSelectedRuns.any { it.id == pending.id }
                        PendingResultRow(
                            pending = pending,
                            isNetworkConnected = isNetworkConnected,
                            isUploading = uploadingId == pending.id,
                            uploadError = if (uploadingId == pending.id) uploadError else null,
                            isCompareSelected = isSelected,
                            onToggleCompare = { toggleCompareRun(pending) },
                            onSubmit = {
                                uploadingId = pending.id
                                uploadError = null
                                coroutineScope.launch {
                                    try {
                                        val session = ApiClient.api.createSession()
                                        val wireStamps = pending.stamps.toWire()
                                        val hash = ThermoHasher.computeHash(session.encryptionKey, wireStamps)
                                        val metaCanonical = "v2|${pending.testDurationType}|${pending.testThreadingType}|${pending.deviceManufacturer}|${pending.deviceModel}|${pending.osVersion}|${pending.baselineScore}|${"%.4f".format(java.util.Locale.US, pending.deliveredCapacity)}|${pending.validityFlags}"
                                        val payload = HammerPayload(
                                            stamps = wireStamps,
                                            type = pending.testDurationType,
                                            testThreadingType = pending.testThreadingType,
                                            deviceManufacturer = pending.deviceManufacturer,
                                            deviceModel = pending.deviceModel,
                                            os = 2,
                                            osVersion = pending.osVersion,
                                            osBuild = pending.osBuild?.ifBlank { null },
                                            securityPatch = pending.securityPatch?.ifBlank { null },
                                            sessionId = session.id,
                                            hash = hash,
                                            schemaVersion = 2,
                                            baselineScore = pending.baselineScore,
                                            deliveredCapacity = pending.deliveredCapacity.toDouble(),
                                            sustainedRatio = pending.sustainedRatio.toDouble(),
                                            throttleOnsetSec = pending.throttleOnsetSec.takeIf { it >= 0 },
                                            confidence = pending.confidence,
                                            validityFlags = pending.validityFlags,
                                            socModel = pending.socModel.ifEmpty { null },
                                            clusterTopology = pending.clusterTopology.ifEmpty { null },
                                            governor = pending.governor.ifEmpty { null },
                                            hashV2 = ThermoHasher.computeHashV2(session.encryptionKey, metaCanonical, wireStamps),
                                            stressMode = pending.stressMode,
                                            gpuBaselineFps = pending.gpuBaselineFps.takeIf { it > 0 },
                                            gpuDeliveredCapacity = pending.gpuDeliveredCapacity.toDouble().takeIf { it > 0 },
                                            gpuSustainedRatio = pending.gpuSustainedRatio.toDouble().takeIf { it > 0 },
                                            gpuName = pending.gpuName.ifEmpty { null }
                                        )
                                        val runId = ApiClient.api.submitHammer(payload)
                                        // the saved run (same id) learns its leaderboard id: SITE/stress/{id}/
                                        if (runId != null) RunHistoryStore(context).setServerId(pending.id, runId)
                                        store.deleteResult(pending.id)
                                        pendingList = store.getAllResults()
                                        uploadingId = null
                                        loadData()
                                    } catch (e: Exception) {
                                        uploadError = e.message ?: "Submission failed"
                                        uploadingId = null
                                    }
                                }
                            },
                            onDelete = {
                                store.deleteResult(pending.id)
                                pendingList = store.getAllResults()
                            }
                        )
                    }
                    item {
                        HorizontalDivider(color = Forge.ink0.copy(alpha = 0.08f), modifier = Modifier.padding(vertical = 12.dp))
                    }
                }

                // Search & Filters
                item {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        BasicTextField(
                            value = searchText,
                            onValueChange = { searchText = it },
                            textStyle = TextStyle(color = Forge.ink0, fontSize = 12.sp, fontFamily = InstrumentMono),
                            singleLine = true,
                            decorationBox = { innerTextField ->
                                Row(
                                    Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Forge.ink0.copy(alpha = 0.04f)).border(1.dp, Forge.ink0.copy(alpha = 0.08f), RoundedCornerShape(12.dp)).padding(horizontal = 12.dp, vertical = 10.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text("🔍 ", fontSize = 12.sp)
                                    Box(Modifier.weight(1f)) {
                                        if (searchText.isEmpty()) Text("Search by device model, manufacturer, or OS...", style = TextStyle(color = Forge.ink0.copy(alpha = 0.3f), fontSize = 11.sp, fontFamily = InstrumentMono))
                                        innerTextField()
                                    }
                                }
                            }
                        )

                        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            CustomFilterChip(selected = showOnlyMyDevice, label = "📱 My Model") { showOnlyMyDevice = !showOnlyMyDevice }
                            CustomFilterChip(selected = showOnlyMyOSVersion, label = "⚙ My OS") { showOnlyMyOSVersion = !showOnlyMyOSVersion }
                            CustomFilterChip(selected = selectedDurationFilter == 0, label = "⏱ 5 Min") { selectedDurationFilter = if (selectedDurationFilter == 0) null else 0 }
                            CustomFilterChip(selected = selectedDurationFilter == 1, label = "⏱ 15 Min") { selectedDurationFilter = if (selectedDurationFilter == 1) null else 1 }
                            CustomFilterChip(selected = selectedDurationFilter == 2, label = "⏱ 30 Min") { selectedDurationFilter = if (selectedDurationFilter == 2) null else 2 }
                        }
                    }
                }

                // Global Leaderboard Entries List
                if (isLoading) {
                    item {
                        Box(Modifier.fillMaxWidth().padding(40.dp), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator(color = Forge.phasePreFlight, strokeWidth = 3.dp)
                        }
                    }
                } else if (errorMsg != null) {
                    item {
                        Column(Modifier.fillMaxWidth().padding(30.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                            Text("⚠ $errorMsg", style = TextStyle(color = Ramp.at(0.85f), fontSize = 12.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold))
                            Spacer(Modifier.height(8.dp))
                            Button(onClick = { loadData() }, colors = ButtonDefaults.buttonColors(containerColor = Forge.ink0.copy(alpha = 0.1f))) {
                                Text("RETRY", color = Forge.ink0, fontSize = 10.sp, fontFamily = InstrumentMono)
                            }
                        }
                    }
                } else if (filtered.isEmpty()) {
                    item {
                        Box(Modifier.fillMaxWidth().padding(30.dp), contentAlignment = Alignment.Center) {
                            Text(if (ranked.isEmpty() && platform != 0) "No ${platformName(platform)} runs yet." else "No leaderboard entries match filters.", style = TextStyle(color = Forge.ink0.copy(alpha = 0.4f), fontSize = 11.sp, fontFamily = InstrumentMono))
                        }
                    }
                } else {
                    items(filtered, key = { it.entry.id }) { item ->
                        val itemRun = remember(item.entry) { item.entry.toPendingTestResult() }
                        val isSelected = compareSelectedRuns.any { (itemRun.sessionId > 0 && it.sessionId == itemRun.sessionId) || it.id == itemRun.id }
                        LeaderboardItemRow(
                            item = item,
                            isCompareSelected = isSelected,
                            onToggleCompare = { toggleCompareRun(itemRun) },
                            onClick = {
                                selectedEntry = item.entry
                                detailedStamps = emptyList()
                                stampsLoading = true
                                stampsError = null
                                coroutineScope.launch {
                                    try {
                                        detailedStamps = ApiClient.api.fetchStamps(item.entry.id)
                                    } catch (e: Exception) {
                                        stampsError = e.message ?: "Failed to load stamps"
                                    }
                                    stampsLoading = false
                                }
                            }
                        )
                    }
                }
            }
        }

        // Floating Sticky Selection Bar for Comparison at Bottom of Screen
        if (compareSelectedRuns.isNotEmpty()) {
            val reqMode = if (compareSelectedRuns.first().testThreadingType == 0) "1 THREAD" else "MULTI THREAD"
            Box(
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .padding(16.dp)
                    .clip(RoundedCornerShape(16.dp))
                    .background(Forge.phaseMeasured.copy(alpha = 0.95f))
                    .clickable {
                        if (compareSelectedRuns.size >= 2) {
                            showAutoCompareOverlay = true
                        }
                    }
                    .padding(horizontal = 16.dp, vertical = 12.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween, modifier = Modifier.fillMaxWidth()) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text("⚖️", fontSize = 16.sp)
                        Column {
                            Text(
                                "${compareSelectedRuns.size} / 2 TESTS SELECTED ($reqMode)",
                                style = TextStyle(color = Forge.bg, fontSize = 10.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black)
                            )
                            Text(
                                if (compareSelectedRuns.size == 1) "Tap 1 more $reqMode test to compare!" else "Tap to view detailed side-by-side analysis",
                                style = TextStyle(color = Forge.bg.copy(alpha = 0.7f), fontSize = 9.sp, fontFamily = InstrumentMono)
                            )
                        }
                    }
                    Box(
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(Forge.bg.copy(alpha = 0.2f))
                            .clickable { compareSelectedRuns = emptyList() }
                            .padding(horizontal = 8.dp, vertical = 4.dp)
                    ) {
                        Text("CLEAR", style = TextStyle(color = Forge.bg, fontSize = 9.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black))
                    }
                }
            }
        }

        // Detail Overlay — record card rises in with a soft settle.
        // lastDetailEntry keeps the card mounted through the exit animation —
        // selectedEntry goes null instantly on dismiss, which would otherwise
        // unmount the content before the exit transition can play.
        var lastDetailEntry by remember { mutableStateOf<HammerDto?>(null) }
        if (selectedEntry != null) lastDetailEntry = selectedEntry
        androidx.compose.animation.AnimatedVisibility(
            visible = selectedEntry != null,
            enter = fadeIn(tween(240)) +
                    slideInVertically(tween(320, easing = FastOutSlowInEasing)) { it / 18 } +
                    scaleIn(tween(320, easing = FastOutSlowInEasing), initialScale = 0.96f),
            exit = fadeOut(tween(200)) + slideOutVertically(tween(200)) { it / 18 } +
                   scaleOut(tween(200), targetScale = 0.96f)
        ) {
            lastDetailEntry?.let { entry ->
                DetailOverlay(
                    entry = entry,
                    stamps = detailedStamps,
                    isLoading = stampsLoading,
                    error = stampsError,
                    onDismiss = { selectedEntry = null },
                    onShare = {
                        val card = RunCard.leaderboardStress(entry, detailedStamps)
                        coroutineScope.launch { ShareSheet.shareCard(context, card, "thermohammer-stress-${entry.id}.png") }
                    },
                    onPresent = { presentCard = RunCard.leaderboardStress(entry, detailedStamps) },
                    onExportCsv = {
                        val stamps = detailedStamps
                        val name = CsvExport.fileName("stress", deviceDisplayName(entry.deviceManufacturer, entry.deviceModel),
                            ShareLinks.serverMillis(entry.createdAt) ?: System.currentTimeMillis())
                        coroutineScope.launch { ShareSheet.shareFile(context, CsvExport.leaderboardStress(stamps), name) }
                    },
                    onRetry = {
                        stampsLoading = true; stampsError = null
                        coroutineScope.launch {
                            try {
                                detailedStamps = ApiClient.api.fetchStamps(entry.id)
                            } catch (e: Exception) {
                                stampsError = e.message ?: "Failed to load stamps"
                            }
                            stampsLoading = false
                        }
                    }
                )
            }
        }

        presentCard?.let { PresentDialog(it) { presentCard = null } }

        // Auto Comparison Overlay — same retained-content fix for exit
        var lastCompareRuns by remember { mutableStateOf<List<PendingTestResult>>(emptyList()) }
        if (compareSelectedRuns.size >= 2) lastCompareRuns = compareSelectedRuns
        androidx.compose.animation.AnimatedVisibility(
            visible = showAutoCompareOverlay && compareSelectedRuns.size >= 2,
            enter = fadeIn(tween(240)) +
                    slideInVertically(tween(320, easing = FastOutSlowInEasing)) { it / 18 } +
                    scaleIn(tween(320, easing = FastOutSlowInEasing), initialScale = 0.96f),
            exit = fadeOut(tween(200)) + slideOutVertically(tween(200)) { it / 18 } +
                   scaleOut(tween(200), targetScale = 0.96f)
        ) {
            ComparisonOverlay(
                preselectedRunA = lastCompareRuns.getOrNull(0),
                preselectedRunB = lastCompareRuns.getOrNull(1),
                onDismiss = {
                    showAutoCompareOverlay = false
                    compareSelectedRuns = emptyList()
                }
            )
        }
    }
}

@Composable
private fun PendingResultRow(
    pending: PendingTestResult,
    isNetworkConnected: Boolean,
    isUploading: Boolean,
    uploadError: String?,
    isCompareSelected: Boolean,
    onToggleCompare: () -> Unit,
    onSubmit: () -> Unit,
    onDelete: () -> Unit
) {
    val durationText = when (pending.testDurationType) {
        0 -> "5 MIN"
        1 -> "15 MIN"
        else -> "30 MIN"
    }
    val threadText = if (pending.testThreadingType == 0) "1 THREAD" else "MULTI"
    val threadColor = if (pending.testThreadingType == 0) Ramp.at(0.62f) else Forge.phaseMeasured

    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(Ramp.at(0.5f).copy(alpha = 0.06f))
            .border(1.dp, Ramp.at(0.5f).copy(alpha = 0.2f), RoundedCornerShape(16.dp))
            .padding(14.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("OFFLINE RUN", style = TextStyle(color = Ramp.at(0.5f), fontSize = 9.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black))
                    Text("•", color = Forge.ink0.copy(alpha = 0.3f), fontSize = 9.sp)
                    Text(durationText, style = TextStyle(color = Forge.ink0.copy(alpha = 0.6f), fontSize = 9.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold))
                    Text("•", color = Forge.ink0.copy(alpha = 0.3f), fontSize = 9.sp)
                    Text(threadText, style = TextStyle(color = threadColor, fontSize = 9.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold))
                }
                Spacer(Modifier.height(2.dp))
                Text(deviceDisplayName(pending.deviceManufacturer, pending.deviceModel), style = TextStyle(color = Forge.ink0, fontSize = 13.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold))
            }

            Column(horizontalAlignment = Alignment.End) {
                Text("%.1f%%".format(pending.finalStability), style = TextStyle(color = stabilityColor(pending.finalStability), fontSize = 14.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black))
                Text("STABILITY", style = TextStyle(color = Forge.ink0.copy(alpha = 0.35f), fontSize = 7.sp, fontFamily = InstrumentMono))
            }
        }

        Spacer(Modifier.height(10.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            // Compare button toggle (ICON ONLY, NO TEXT)
            Box(
                modifier = Modifier
                    .clip(RoundedCornerShape(8.dp))
                    .background(if (isCompareSelected) Forge.phaseMeasured else Forge.ink0.copy(alpha = 0.08f))
                    .border(1.dp, if (isCompareSelected) Forge.phaseMeasured else Forge.ink0.copy(alpha = 0.15f), RoundedCornerShape(8.dp))
                    .clickable(onClick = onToggleCompare)
                    .padding(horizontal = 10.dp, vertical = 6.dp)
            ) {
                Text(
                    if (isCompareSelected) "✓" else "⚖️",
                    style = TextStyle(color = if (isCompareSelected) Forge.bg else Forge.phaseMeasured, fontSize = 12.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold)
                )
            }

            if (!com.example.thermohammer.engine.ValidityFlag.submittable(pending.validityFlags)) {
                Text("NOT VERIFIED", style = TextStyle(color = Ramp.at(0.5f), fontSize = 9.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold))
            } else if (isNetworkConnected) {
                if (isUploading) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        CircularProgressIndicator(Modifier.size(14.dp), color = Forge.phasePreFlight, strokeWidth = 2.dp)
                        Spacer(Modifier.width(6.dp))
                        Text("UPLOADING...", style = TextStyle(color = Forge.phasePreFlight, fontSize = 9.sp, fontFamily = InstrumentMono))
                    }
                } else {
                    Button(onClick = onSubmit, shape = RoundedCornerShape(8.dp), colors = ButtonDefaults.buttonColors(containerColor = Forge.phasePreFlight)) {
                        Text("SUBMIT", style = TextStyle(color = Forge.ink0, fontSize = 9.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold))
                    }
                }
            }
            Spacer(Modifier.weight(1f))
            Text("DELETE", modifier = Modifier.clickable(onClick = onDelete).padding(4.dp), style = TextStyle(color = Ramp.at(0.85f), fontSize = 9.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold))
        }
    }
}

@Composable
private fun LeaderboardItemRow(
    item: RankedEntry,
    isCompareSelected: Boolean,
    onToggleCompare: () -> Unit,
    onClick: () -> Unit
) {
    val entry = item.entry
    val threadText = if ((entry.testThreadingType ?: 1) == 0) "1 THREAD" else "MULTI"
    val threadColor = if ((entry.testThreadingType ?: 1) == 0) Ramp.at(0.62f) else Forge.phaseMeasured

    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(Forge.surface)
            .border(1.dp, if (isCompareSelected) Forge.phaseMeasured else Forge.ink0.copy(alpha = 0.06f), RoundedCornerShape(16.dp))
            .clickable(onClick = onClick)
            .padding(12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        // Compare Checkbox / Toggle Button (ICON ONLY, NO TEXT)
        Box(
            modifier = Modifier
                .clip(RoundedCornerShape(8.dp))
                .background(if (isCompareSelected) Forge.phaseMeasured else Forge.ink0.copy(alpha = 0.05f))
                .border(1.dp, if (isCompareSelected) Forge.phaseMeasured else Forge.ink0.copy(alpha = 0.15f), RoundedCornerShape(8.dp))
                .clickable(onClick = onToggleCompare)
                .padding(horizontal = 10.dp, vertical = 6.dp)
        ) {
            Text(
                if (isCompareSelected) "✓" else "⚖️",
                style = TextStyle(color = if (isCompareSelected) Forge.bg else Forge.phaseMeasured, fontSize = 12.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold)
            )
        }

        // Rank badge
        Box(contentAlignment = Alignment.Center) {
            when (item.rank) {
                1 -> {
                    Box(Modifier.size(28.dp).clip(CircleShape).background(Brush.verticalGradient(listOf(Ramp.at(1f), Ramp.at(0.68f)))))
                    Text("1", style = TextStyle(color = Forge.bg, fontSize = 11.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black))
                }
                2 -> {
                    Box(Modifier.size(28.dp).clip(CircleShape).background(Brush.verticalGradient(listOf(Forge.ink1, Forge.ink2))))
                    Text("2", style = TextStyle(color = Forge.bg, fontSize = 11.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black))
                }
                3 -> {
                    Box(Modifier.size(28.dp).clip(CircleShape).background(Brush.verticalGradient(listOf(Ramp.at(0.62f), Ramp.at(0.85f)))))
                    Text("3", style = TextStyle(color = Forge.bg, fontSize = 11.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black))
                }
                else -> {
                    Box(Modifier.size(28.dp).clip(RoundedCornerShape(8.dp)).background(Forge.ink0.copy(alpha = 0.04f)), contentAlignment = Alignment.Center) {
                        Text("#${item.rank}", style = TextStyle(color = Forge.ink0.copy(alpha = 0.5f), fontSize = 9.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold))
                    }
                }
            }
        }

        // Device info & Threading Badge
        Column(Modifier.weight(1f)) {
            val fullModelName = if (entry.deviceModel.startsWith(entry.deviceManufacturer, ignoreCase = true)) {
                entry.deviceModel
            } else {
                "${entry.deviceManufacturer} ${entry.deviceModel}".trim()
            }
            Text(fullModelName, style = TextStyle(color = Forge.ink0, fontSize = 12.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold), maxLines = 1)
            Spacer(Modifier.height(2.dp))
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(entry.deviceManufacturer, style = TextStyle(color = Forge.ink0.copy(alpha = 0.4f), fontSize = 8.sp, fontFamily = InstrumentMono))
                Box(Modifier.size(2.dp).clip(CircleShape).background(Forge.ink0.copy(alpha = 0.15f)))
                Text(osLabel(entry.os, entry.osVersion), style = TextStyle(color = Forge.ink0.copy(alpha = 0.4f), fontSize = 8.sp, fontFamily = InstrumentMono))
                Box(Modifier.size(2.dp).clip(CircleShape).background(Forge.ink0.copy(alpha = 0.15f)))
                Text(threadText, style = TextStyle(color = threadColor, fontSize = 8.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold))
            }
        }

        // Stability score
        Column(horizontalAlignment = Alignment.End) {
            Text("%.1f%%".format(item.stability), style = TextStyle(color = stabilityColor(item.stability.toFloat()), fontSize = 13.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black))
            Text("STABILITY", style = TextStyle(color = Forge.ink0.copy(alpha = 0.35f), fontSize = 7.sp, fontFamily = InstrumentMono))
        }
    }
}

/** One leaderboard run: the device, then each section's score that opens onto its groups and numbers. */
@Composable
internal fun BenchmarkDetailOverlay(
    entry: BenchmarkDto,
    rank: Int,
    detail: BenchmarkDetailDto?,
    isLoading: Boolean,
    error: String?,
    onDismiss: () -> Unit,
    onRetry: () -> Unit,
    onCompare: (() -> Unit)? = null,
    onShare: (() -> Unit)? = null,
    onPresent: (() -> Unit)? = null,
    onTakeChallenge: (() -> Unit)? = null     // null on this phone's own runs
) {
    val name = if (entry.deviceModel.startsWith(entry.deviceManufacturer, ignoreCase = true)) entry.deviceModel
        else "${entry.deviceManufacturer} ${entry.deviceModel}".trim()
    var openSections by remember { mutableStateOf(setOf<String>()) }
    Box(Modifier.fillMaxSize().background(Forge.bg.copy(alpha = 0.85f)).clickable(onClick = onDismiss), contentAlignment = Alignment.Center) {
        Column(
            Modifier
                .fillMaxWidth(0.92f)
                .fillMaxHeight(0.92f)
                .clip(RoundedCornerShape(24.dp))
                .background(Forge.raised)
                .border(1.dp, Forge.ink0.copy(alpha = 0.1f), RoundedCornerShape(24.dp))
                .clickable(enabled = false) {}
                .padding(24.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(name, style = TextStyle(color = Forge.ink0, fontSize = 16.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black))
                    Text(listOfNotNull(entry.socModel, entry.gpuName).joinToString(" • "),
                        style = TextStyle(color = Forge.ink0.copy(alpha = 0.4f), fontSize = 10.sp, fontFamily = InstrumentMono))
                    Text(listOfNotNull(osLabel(entry.os, entry.osVersion), detail?.osBuild, detail?.appVersion?.let { "app $it" },
                        detail?.createdAt?.take(10), if (entry.runs > 1) "best of ${entry.runs} runs" else null).joinToString(" • "),
                        style = TextStyle(color = Forge.ink0.copy(alpha = 0.4f), fontSize = 10.sp, fontFamily = InstrumentMono))
                }
                if (onCompare != null) {
                    Text("⇄ COMPARE", style = TextStyle(color = Forge.phaseMeasured, fontSize = 9.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black),
                        modifier = Modifier.padding(end = 8.dp).clip(RoundedCornerShape(8.dp)).background(Forge.phaseMeasured.copy(alpha = 0.1f))
                            .border(1.dp, Forge.phaseMeasured.copy(alpha = 0.5f), RoundedCornerShape(8.dp)).clickable(onClick = onCompare)
                            .padding(horizontal = 10.dp, vertical = 7.dp))
                }
                Box(
                    Modifier.size(32.dp).clip(CircleShape).background(Forge.ink0.copy(alpha = 0.08f)).clickable(onClick = onDismiss),
                    contentAlignment = Alignment.Center
                ) { Text("✕", color = Forge.ink0, fontSize = 12.sp, fontWeight = FontWeight.Black) }
            }
            // what the server finds worth telling about the run (newer servers only)
            detail?.highlights?.takeIf { it.isNotEmpty() }?.let {
                Spacer(Modifier.height(10.dp))
                HighlightLines(it, centered = false, firstSize = 12f)
            }
            if (onTakeChallenge != null) {
                Spacer(Modifier.height(12.dp))
                Text("TAKE THE CHALLENGE", textAlign = TextAlign.Center, maxLines = 1,
                    style = TextStyle(color = CompareB, fontSize = 10.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black,
                        letterSpacing = 1.sp),
                    modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(CompareB.copy(alpha = 0.1f))
                        .border(1.dp, CompareB.copy(alpha = 0.5f), RoundedCornerShape(10.dp)).clickable(onClick = onTakeChallenge)
                        .padding(vertical = 10.dp))
            }
            HorizontalDivider(Modifier.padding(vertical = 16.dp), color = Forge.ink0.copy(alpha = 0.1f))

            when {
                isLoading -> Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        CircularProgressIndicator(Modifier.size(32.dp), color = Forge.phasePreFlight, strokeWidth = 3.dp)
                        Spacer(Modifier.height(12.dp))
                        Text("LOADING RUN...", style = TextStyle(color = Forge.ink0.copy(alpha = 0.4f), fontSize = 10.sp, fontFamily = InstrumentMono))
                    }
                }
                error != null -> Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Text("⚠", fontSize = 32.sp, color = Ramp.at(0.5f))
                        Spacer(Modifier.height(8.dp))
                        Text(error, style = TextStyle(color = Forge.ink0, fontSize = 11.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold,
                            textAlign = TextAlign.Center))
                        Spacer(Modifier.height(12.dp))
                        Button(onClick = onRetry, shape = RoundedCornerShape(8.dp), colors = ButtonDefaults.buttonColors(containerColor = Forge.ink0)) {
                            Text("RETRY", style = TextStyle(color = Forge.bg, fontSize = 10.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold))
                        }
                    }
                }
                detail != null -> Column(Modifier.weight(1f).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(
                        Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(Forge.ink0.copy(alpha = 0.03f)).padding(14.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(Modifier.weight(1f)) {
                            Text("TOTAL SCORE", style = TextStyle(color = Forge.ink0.copy(alpha = 0.4f), fontSize = 10.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black))
                            Text("%,d".format(detail.totalScore), style = TextStyle(color = Forge.ink0, fontSize = 26.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black))
                        }
                        if (rank > 0) Text("#$rank", style = TextStyle(color = Ramp.at(1f), fontSize = 20.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black))
                    }
                    RunPills(onShare = onShare, onPresent = onPresent)
                    Text("TAP A SECTION FOR ITS NUMBERS", style = TextStyle(color = Forge.ink0.copy(alpha = 0.3f), fontSize = 8.sp, fontFamily = InstrumentMono),
                        modifier = Modifier.padding(start = 4.dp, top = 4.dp))
                    for (section in detail.shownSections) {
                        val isOpen = section.key in openSections
                        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Forge.ink0.copy(alpha = 0.03f))) {
                            Row(
                                Modifier.fillMaxWidth()
                                    .clickable { openSections = if (isOpen) openSections - section.key else openSections + section.key }
                                    .padding(14.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(section.title, modifier = Modifier.weight(1f), style = TextStyle(color = Forge.ink0, fontSize = 11.sp,
                                    fontFamily = InstrumentMono, fontWeight = FontWeight.Black, letterSpacing = 1.sp))
                                Text("%,d".format(section.score), style = TextStyle(color = Forge.ink0, fontSize = 13.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black))
                                Text(if (isOpen) "▾" else "▸", color = Forge.ink0.copy(alpha = 0.4f), fontSize = 12.sp, modifier = Modifier.padding(start = 10.dp))
                            }
                            if (isOpen) for (group in section.groups) {
                                Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp).padding(bottom = 12.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(group.title.uppercase(), modifier = Modifier.weight(1f), style = TextStyle(color = Forge.ink1, fontSize = 9.sp,
                                            fontFamily = InstrumentMono, fontWeight = FontWeight.Black, letterSpacing = 0.5.sp))
                                        group.points?.let { Text("%,d pts".format(it), style = TextStyle(color = Forge.ink1, fontSize = 9.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold)) }
                                    }
                                    for (row in group.rows) {
                                        Row {
                                            Text(row.label, modifier = Modifier.weight(0.45f), style = TextStyle(color = Forge.ink0.copy(alpha = 0.5f), fontSize = 10.sp, fontFamily = InstrumentMono))
                                            Text(row.value, modifier = Modifier.weight(0.55f), style = TextStyle(color = Forge.ink0, fontSize = 10.sp, fontFamily = InstrumentMono, textAlign = TextAlign.End))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun DetailOverlay(
    entry: HammerDto,
    stamps: List<DeviceHammerStamp>,
    isLoading: Boolean,
    error: String?,
    onDismiss: () -> Unit,
    onRetry: () -> Unit,
    onShare: (() -> Unit)? = null,
    onPresent: (() -> Unit)? = null,
    onExportCsv: (() -> Unit)? = null
) {
    Box(Modifier.fillMaxSize().background(Forge.bg.copy(alpha = 0.85f)).clickable(onClick = onDismiss), contentAlignment = Alignment.Center) {
        Column(
            Modifier
                .fillMaxWidth(0.92f)
                .fillMaxHeight(0.92f)
                .clip(RoundedCornerShape(24.dp))
                .background(Forge.raised)
                .border(1.dp, Forge.ink0.copy(alpha = 0.1f), RoundedCornerShape(24.dp))
                .clickable(enabled = false) {}
                .padding(24.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    val fullModelName = if (entry.deviceModel.startsWith(entry.deviceManufacturer, ignoreCase = true)) {
                        entry.deviceModel
                    } else {
                        "${entry.deviceManufacturer} ${entry.deviceModel}".trim()
                    }
                    Text(fullModelName, style = TextStyle(color = Forge.ink0, fontSize = 16.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black))
                    Text("${entry.deviceManufacturer} • ${osLabel(entry.os, entry.osVersion)}", style = TextStyle(color = Forge.ink0.copy(alpha = 0.4f), fontSize = 10.sp, fontFamily = InstrumentMono))
                }
                Box(
                    Modifier.size(32.dp).clip(CircleShape).background(Forge.ink0.copy(alpha = 0.08f)).clickable(onClick = onDismiss),
                    contentAlignment = Alignment.Center
                ) { Text("✕", color = Forge.ink0, fontSize = 12.sp, fontWeight = FontWeight.Black) }
            }
            HorizontalDivider(Modifier.padding(vertical = 16.dp), color = Forge.ink0.copy(alpha = 0.1f))

            when {
                isLoading -> Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        CircularProgressIndicator(Modifier.size(32.dp), color = Forge.phasePreFlight, strokeWidth = 3.dp)
                        Spacer(Modifier.height(12.dp))
                        Text("LOADING STAMP DATA...", style = TextStyle(color = Forge.ink0.copy(alpha = 0.4f), fontSize = 10.sp, fontFamily = InstrumentMono))
                    }
                }
                error != null -> Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Text("⚠", fontSize = 32.sp, color = Ramp.at(0.5f))
                        Spacer(Modifier.height(8.dp))
                        Text("FAILED TO LOAD STAMPS", style = TextStyle(color = Forge.ink0, fontSize = 11.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold))
                        Spacer(Modifier.height(4.dp))
                        Text(error, style = TextStyle(color = Forge.ink0.copy(alpha = 0.4f), fontSize = 9.sp, textAlign = TextAlign.Center))
                        Spacer(Modifier.height(12.dp))
                        Button(onClick = onRetry, shape = RoundedCornerShape(8.dp), colors = ButtonDefaults.buttonColors(containerColor = Forge.ink0)) {
                            Text("RETRY", style = TextStyle(color = Forge.bg, fontSize = 10.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Bold))
                        }
                    }
                }
                else -> {
                    val scores = stamps.map { it.score.toDouble() }
                    val maxScore = scores.maxOrNull() ?: 1.0
                    val minScore = scores.minOrNull() ?: 0.0
                    val stability = entry.stabilityPercentage
                    val chartPts = stamps.map { s -> com.example.thermohammer.engine.StabilityPoint(s.elapsedMs.toFloat() / 1000f, ((s.score.toDouble() / maxScore) * 100.0).toFloat()) }

                    Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
                        Column(
                            Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(Forge.ink0.copy(alpha = 0.03f)).padding(14.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            SummaryRow("TEST TYPE", when (entry.type) { 0 -> "5 MIN"; 1 -> "15 MIN"; else -> "30 MIN" })
                            SummaryRow("STABILITY", "%.1f%%".format(stability), stabilityColor(stability.toFloat()))
                            SummaryRow("PEAK SCORE (IPS)", "%,d".format(maxScore.toLong()))
                            SummaryRow("MIN SCORE (IPS)", "%,d".format(minScore.toLong()))
                            SummaryRow("SAMPLES RECORDED", stamps.size.toString())
                        }
                        if (stamps.isNotEmpty()) {
                            Spacer(Modifier.height(10.dp))
                            RunPills(onShare = onShare, onPresent = onPresent, onExportCsv = onExportCsv)
                        }
                        Spacer(Modifier.height(16.dp))
                        Text("PERFORMANCE CURVE", style = TextStyle(color = Forge.ink0.copy(alpha = 0.4f), fontSize = 10.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black))
                        Spacer(Modifier.height(8.dp))
                        StabilityChart(points = chartPts, events = emptyList())
                    }
                }
            }
        }
    }
}

/** SHARE · PRESENT · EXPORT CSV for a leaderboard run — the ones given. */
@Composable
private fun RunPills(onShare: (() -> Unit)? = null, onPresent: (() -> Unit)? = null, onExportCsv: (() -> Unit)? = null) {
    val actions = listOfNotNull(onShare?.let { "↗ SHARE" to it }, onPresent?.let { "▣ PRESENT" to it },
        onExportCsv?.let { "⤓ EXPORT CSV" to it })
    if (actions.isEmpty()) return
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        for ((label, action) in actions) {
            Text(label, textAlign = TextAlign.Center, maxLines = 1,
                style = TextStyle(color = Forge.phaseMeasured, fontSize = 9.sp, fontFamily = InstrumentMono, fontWeight = FontWeight.Black,
                    letterSpacing = 0.5.sp),
                modifier = Modifier.weight(1f).clip(RoundedCornerShape(8.dp)).background(Forge.phaseMeasured.copy(alpha = 0.1f))
                    .border(1.dp, Forge.phaseMeasured.copy(alpha = 0.5f), RoundedCornerShape(8.dp)).clickable(onClick = action)
                    .padding(vertical = 9.dp))
        }
    }
}

@Composable
fun CustomFilterChip(selected: Boolean, label: String, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(8.dp))
            .background(if (selected) Ramp.at(0.5f).copy(alpha = 0.2f) else Forge.ink0.copy(alpha = 0.04f))
            .border(1.dp, if (selected) Ramp.at(0.5f) else Forge.ink0.copy(alpha = 0.08f), RoundedCornerShape(8.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 6.dp)
    ) {
        Text(
            label,
            style = TextStyle(
                color = if (selected) Ramp.at(0.5f) else Forge.ink0.copy(alpha = 0.6f),
                fontSize = 9.sp,
                fontFamily = InstrumentMono,
                fontWeight = FontWeight.Bold
            )
        )
    }
}

/** OsPlatform on the server: 1 iOS, 2 Android, 3 macOS (the iPhone app on an Apple-silicon Mac), 4 Windows. */
private fun osLabel(os: Int, version: String): String = "${when (os) { 2 -> "Android"; 3 -> "macOS"; 4 -> "Windows"; else -> "iOS" }} $version"
