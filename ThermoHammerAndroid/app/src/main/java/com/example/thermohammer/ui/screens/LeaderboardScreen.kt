package com.example.thermohammer.ui.screens

import com.example.thermohammer.data.fmt
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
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
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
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
import com.example.thermohammer.engine.ThermalState
import com.example.thermohammer.ui.components.*
import com.example.thermohammer.ui.overlays.*
import com.example.thermohammer.ui.share.RunCard
import com.example.thermohammer.ui.kit.softCard
import com.example.thermohammer.ui.share.ShareSheet
import com.example.thermohammer.ui.theme.*
import kotlinx.coroutines.launch

data class RankedEntry(val entry: HammerDto, val rank: Int, val stability: Double)

/** A run picked for comparing, with the rank it has on the board as shown. */
private data class PickedRun(val entry: BenchmarkDto, val rank: Int)

/** Platform tabs shared by both boards: 0 = every platform (default), otherwise the server's OsPlatform id. */
private val platformTabs = listOf(0 to "All", 4 to "Windows", 3 to "macOS", 2 to "Android", 1 to "iOS")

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

/** This phone's chip as uploads report it (Build.SOC_MODEL, Android 12+); null when the phone doesn't say. */
internal fun myChip(): String? =
    if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S) android.os.Build.SOC_MODEL.takeIf { it.isNotBlank() && it != "unknown" } else null

/** A board entry's chip matches this phone's ("Same chip as mine"). */
private fun sameChip(soc: String?, mine: String?): Boolean = mine != null && soc != null && soc.trim().equals(mine.trim(), ignoreCase = true)

/** What narrows a board: the platform, "same chip as mine", and whether the filter panel is open. */
private class BoardFilter(
    val platform: Int, val onPlatform: (Int) -> Unit,
    val chip: String?, val chipOnly: Boolean, val onChipOnly: (Boolean) -> Unit,
    val open: Boolean
) {
    /** Anything narrowing the list: then it is shown whole, not collapsed to the top and the user's own row. */
    val narrowing: Boolean get() = platform != 0 || chipOnly
}

/** The platform and chip choices, as one row of pills. */
@Composable
private fun PlatformPills(f: BoardFilter) {
    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        for ((os, label) in platformTabs) com.example.thermohammer.ui.kit.FilterPill(label, f.platform == os) { f.onPlatform(os) }
        if (f.chip != null) com.example.thermohammer.ui.kit.FilterPill("Same chip as mine", f.chipOnly) { f.onChipOnly(!f.chipOnly) }
    }
}

/**
 * Rankings (Rankings.dc.html): a two-way switch, Speed (each phone's best score, the benchmark board) or Stays fast (the heat
 * test board); the user's own place; the list with a score bar per row. The platform, chip and search choices wait behind
 * one quiet Filter button.
 */
@Composable
fun LeaderboardScreen(isNetworkConnected: Boolean, board: Int = 0, onBoardChange: (Int) -> Unit = {},
                      /** A run or a comparison is open over the whole tab: the floating tab bar must not cover its buttons. */
                      onPushed: (Boolean) -> Unit = {}) {
    var platform by remember { mutableIntStateOf(0) }
    var chipOnly by remember { mutableStateOf(false) }
    var howWeRank by remember { mutableStateOf(false) }
    var filterOpen by remember { mutableStateOf(false) }
    val chip = remember { myChip() }
    val filter = BoardFilter(platform, { platform = it }, chip, chipOnly, { chipOnly = it }, filterOpen)
    // the header is drawn by the board itself, so a run it opens covers the whole tab (a pushed screen)
    val header: @Composable () -> Unit = {
        Column(Modifier.padding(horizontal = 20.dp).padding(top = 8.dp, bottom = 2.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Column(Modifier.padding(start = 4.dp)) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    com.example.thermohammer.ui.kit.H1("Rankings", size = 34f, modifier = Modifier.weight(1f).semantics { heading() })
                    Box {
                        // ink while its panel is open; a green dot while something narrows the list
                        com.example.thermohammer.ui.kit.RoundAction(com.example.thermohammer.ui.kit.KitIcons.search,
                            if (filterOpen) "Hide search and filter" else "Search and filter", { filterOpen = !filterOpen },
                            tint = if (filterOpen) Forge.onInk else Forge.ink0, background = if (filterOpen) Forge.ink0 else Forge.surface)
                        if (filter.narrowing) Box(Modifier.align(Alignment.TopEnd).size(14.dp).clip(CircleShape).background(Forge.bg)
                            .padding(2.dp).clip(CircleShape).background(Forge.mint))
                    }
                    com.example.thermohammer.ui.kit.RoundAction(com.example.thermohammer.ui.kit.KitIcons.help, "How we rank", { howWeRank = true })
                }
                Text(if (board == 0) "The fastest phones, from real tests" else "Phones that keep their speed when hot",
                    style = com.example.thermohammer.ui.kit.Kit.body(16f), modifier = Modifier.padding(top = 2.dp))
            }
            com.example.thermohammer.ui.kit.Segmented(listOf("Speed", "Stays fast"), board, onBoardChange)
        }
    }
    Box(Modifier.fillMaxSize()) {
        if (board == 0) BenchmarkBoard(isNetworkConnected, filter, onPushed, header)
        else StressBoard(isNetworkConnected, filter, onPushed, header)
    }
    if (howWeRank) AlertDialog(
        onDismissRequest = { howWeRank = false },
        containerColor = Forge.raised,
        title = { Text("How we rank", style = com.example.thermohammer.ui.kit.Kit.title(18f)) },
        text = {
            Text("Speed: each phone's best result, highest score first. A result counts when the phone wasn't charging, battery " +
                "saver was off, nothing else was busy and it started cool.\n\nStays fast: every heat test, steadiest first. " +
                "Steadiness is the average speed over the test divided by the starting speed.",
                style = com.example.thermohammer.ui.kit.Kit.body(14f))
        },
        confirmButton = { TextButton(onClick = { howWeRank = false }) { Text("OK", style = com.example.thermohammer.ui.kit.Kit.title(15f, Forge.teal)) } }
    )
}

/** The board's search box. */
@Composable
private fun SearchField(value: String, onChange: (String) -> Unit, hint: String) {
    BasicTextField(
        value = value,
        onValueChange = onChange,
        textStyle = com.example.thermohammer.ui.kit.Kit.body(17f, Forge.ink0),
        cursorBrush = SolidColor(Forge.teal),
        singleLine = true,
        decorationBox = { inner ->
            Row(
                Modifier.fillMaxWidth().heightIn(min = 50.dp).clip(com.example.thermohammer.ui.kit.Kit.pill).background(Forge.interact).padding(start = 18.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(Modifier.weight(1f)) {
                    if (value.isEmpty()) Text(hint, style = com.example.thermohammer.ui.kit.Kit.body(17f, Forge.ink1), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    inner()
                }
                if (value.isNotEmpty()) com.example.thermohammer.ui.kit.IconAction(com.example.thermohammer.ui.kit.KitIcons.close,
                    "Clear search", { onChange("") }, tint = Forge.ink2)
            }
        }
    )
}

/** The board's honest one-liner, with its action on the right (Compare / Cancel). */
@Composable
private fun BoardNote(text: String, action: String?, onAction: () -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(text, style = com.example.thermohammer.ui.kit.Kit.title(15f), modifier = Modifier.weight(1f))
        if (action != null) com.example.thermohammer.ui.kit.SmallAction(action, onAction, Forge.ink0)
    }
}

/** Loading, an error with Retry, or nothing to show — in the board's words. */
@Composable
private fun BoardState(loading: Boolean, error: String?, empty: String?, onRetry: () -> Unit) {
    Column(Modifier.fillMaxWidth().padding(vertical = 32.dp), horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp)) {
        when {
            loading -> CircularProgressIndicator(color = Forge.mint, strokeWidth = 3.dp)
            error != null -> {
                Text(if (error == "Offline") "You're offline. Turn on Wi-Fi or mobile data to see the rankings." else "Couldn't load the rankings: $error",
                    style = com.example.thermohammer.ui.kit.Kit.body(14f), textAlign = TextAlign.Center)
                com.example.thermohammer.ui.kit.SmallAction("Retry", onRetry)
            }
            empty != null -> Text(empty, style = com.example.thermohammer.ui.kit.Kit.body(14f), textAlign = TextAlign.Center)
        }
    }
}

/** Best benchmark score per device model, highest first; [platform] narrows it to one OS (0 = all) and ranks within it. */
@Composable
private fun BenchmarkBoard(isNetworkConnected: Boolean, filter: BoardFilter, onPushed: (Boolean) -> Unit, header: @Composable () -> Unit = {}) {
    val platform = filter.platform
    val chip = filter.chip.takeIf { filter.chipOnly }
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
    TellPushed(openRun != null || comparePair != null, onPushed)

    // this phone's own runs on the board: no challenging them (My phone sends them; the board reloads with the tab)
    val ownRunIds by produceState(emptySet<Int>(), entries) {
        value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            BenchmarkHistoryStore(context).all().mapNotNull { it.serverId }.toSet()
        }
    }

    val onPlatform = remember(entries, platform, chip) {
        entries.filter { (platform == 0 || it.os == platform) && (chip == null || sameChip(it.socModel, chip)) }
    }
    val shown = remember(onPlatform, searchText) {
        onPlatform.withIndex().filter { (_, e) ->
            searchText.isEmpty() || e.deviceModel.contains(searchText, true) ||
                e.deviceManufacturer.contains(searchText, true) || (e.gpuName?.contains(searchText, true) == true) ||
                (e.socModel?.contains(searchText, true) == true)
        }
    }
    // this phone's place on the loaded board (within the platform shown); the top of the list, the gap and its own row
    val myIdx = remember(onPlatform, myName) { onPlatform.indexOfFirst { isMyPhone(it.deviceModel, myName) } }
    var showAll by remember { mutableStateOf(false) }
    val full = showAll || filter.open || filter.narrowing || searchText.isNotEmpty() || picking || shown.size <= COLLAPSED_ROWS + 2
    // collapsed: the first rows, then "···" and the user's own row with the one below it (as drawn)
    val visible: List<Int?> = remember(shown, myIdx, full) {
        if (full) shown.indices.toList()
        else if (myIdx in 0..COLLAPSED_ROWS + 1) (0 until minOf(shown.size, maxOf(COLLAPSED_ROWS, myIdx + 2))).toList()
        else if (myIdx >= 0) (0 until COLLAPSED_ROWS).toList() + listOf(null, myIdx) + listOfNotNull((myIdx + 1).takeIf { it < shown.size })
        else (0 until COLLAPSED_ROWS + 1).toList()
    }
    Box(Modifier.fillMaxSize()) {
    Column(Modifier.fillMaxSize()) {
    header()
    val list = rememberLazyListState()
    LaunchedEffect(filter.open) { if (filter.open) list.scrollToItem(0) }      // the panel opens at the top of the list
    LazyColumn(
        state = list,
        contentPadding = PaddingValues(start = 20.dp, end = 20.dp, top = 12.dp, bottom = com.example.thermohammer.ui.kit.Kit.tabBarSpace + 8.dp),
        modifier = Modifier.weight(1f)
    ) {
        if (filter.open) item(key = "filter") {
            Box(Modifier.padding(bottom = 12.dp)) {
                FilterPanel {
                    SearchField(searchText, { searchText = it }, "Search phone, chip or GPU")
                    PlatformPills(filter)
                    com.example.thermohammer.ui.kit.SecondaryAction(if (picking) "Stop comparing" else "Compare two phones",
                        { if (picking) stopComparing() else { picking = true; picked = emptyList() } }, height = 50.dp,
                        icon = com.example.thermohammer.ui.kit.KitIcons.compare)
                }
            }
        }
        if (picking) item(key = "picking") {
            Box(Modifier.padding(bottom = 12.dp)) {
                BoardNote(picked.firstOrNull()?.let { "Now tap the one to compare with ${deviceDisplayName(it.entry.deviceManufacturer, it.entry.deviceModel)}." }
                        ?: "Tap two phones to compare them.", "Cancel") { stopComparing() }
            }
        }
        if (!isLoading && errorMsg == null && entries.isNotEmpty() && (myIdx >= 0 || (platform == 0 && chip == null))) item(key = "you") {
            Box(Modifier.padding(bottom = 12.dp)) {
                YourRankCard(myName ?: deviceDisplayName("", reportedModel()), myIdx.takeIf { it >= 0 }?.plus(1), onPlatform.size, "phones",
                    "Not in the rankings yet. Run a speed test to add it.")
            }
        }
        when {
            isLoading -> item { BoardState(true, null, null) { load() } }
            errorMsg != null -> item { BoardState(false, errorMsg, null) { load() } }
            shown.isEmpty() -> item {
                BoardState(false, null, when {
                    onPlatform.isNotEmpty() -> "No phones match."
                    chip != null -> "No other phone with the ${chip} yet."
                    platform == 0 -> "No speed tests yet. Be the first."
                    else -> "No ${platformName(platform)} results yet."
                }) { load() }
            }
            else -> {
                itemsIndexed(visible, key = { _, v -> v?.let { shown[it].value.id } ?: "gap" }) { pos, v ->
                    val first = pos == 0; val last = pos == visible.lastIndex
                    if (v == null) GapRow(first, last)
                    else {
                        val (i, e) = shown[v]
                        BenchmarkRow(rank = i + 1, entry = e,
                            mine = isMyPhone(e.deviceModel, myName), first = first, last = last,
                            pick = if (picking) picked.indexOfFirst { it.entry.id == e.id } else null,
                            onClick = { if (picking) pick(e, i + 1) else { openRun = e; detail = null; loadDetail(e) } })
                    }
                }
                if (!full) item(key = "all") {
                    com.example.thermohammer.ui.kit.QuietAction("Show all ${"%,d".fmt(shown.size)} phones", { showAll = true },
                        Modifier.padding(top = 6.dp))
                }
                item(key = "note") {
                    Text("Each phone's best result. Open one to see its tests.", style = com.example.thermohammer.ui.kit.Kit.body(14f), textAlign = TextAlign.Center,
                        modifier = Modifier.fillMaxWidth().padding(top = 8.dp))
                }
            }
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
                entry = run, rank = onPlatform.indexOfFirst { it.id == run.id } + 1, mine = isMyPhone(run.deviceModel, myName),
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
    }
}

/** Reports [open] to the tabs, and "closed" when the board leaves (another tab, the other board). */
@Composable
private fun TellPushed(open: Boolean, onPushed: (Boolean) -> Unit) = DisposableEffect(open) {
    onPushed(open)
    onDispose { onPushed(false) }
}

/** While picking: an empty ring, or the A / B the run was picked as. */
@Composable
private fun PickMark(slot: Int) {
    val color = when (slot) { 0 -> CompareA; 1 -> CompareB; else -> null }
    Box(
        Modifier.padding(start = 10.dp).size(24.dp).clip(CircleShape)
            .then(if (color != null) Modifier.background(color) else Modifier.border(2.dp, Forge.hair2, CircleShape)),
        contentAlignment = Alignment.Center
    ) {
        if (color != null) Text(if (slot == 0) "A" else "B",
            style = com.example.thermohammer.ui.kit.Kit.title(13f, Forge.onTeal))
    }
}

/** The rows kept when the list is collapsed to the top and the user's own place. */
private const val COLLAPSED_ROWS = 5

@Composable
private fun BenchmarkRow(rank: Int, entry: BenchmarkDto, mine: Boolean, first: Boolean, last: Boolean, pick: Int? = null,
                         onClick: () -> Unit) {
    val name = if (entry.deviceModel.startsWith(entry.deviceManufacturer, ignoreCase = true)) entry.deviceModel
        else "${entry.deviceManufacturer} ${entry.deviceModel}".trim()
    RankingRow(rank, name, null, "%,d".fmt(entry.totalScore), mine, first, last, onClick,
        trailing = pick?.let { { PickMark(it) } })
}

@Composable
private fun StressBoard(isNetworkConnected: Boolean, filter: BoardFilter, onPushed: (Boolean) -> Unit, header: @Composable () -> Unit = {}) {
    val platform = filter.platform
    val chip = filter.chip.takeIf { filter.chipOnly }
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
    TellPushed(selectedEntry != null || (showAutoCompareOverlay && compareSelectedRuns.size >= 2), onPushed)
    // Back closes what is open here and stays in Rankings, as on the speed board
    BackHandler(enabled = showAutoCompareOverlay && compareSelectedRuns.size >= 2) {
        showAutoCompareOverlay = false
        compareSelectedRuns = emptyList()
    }
    BackHandler(enabled = selectedEntry != null) { selectedEntry = null }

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

    val ranked: List<RankedEntry> = remember(entries, platform, chip) {
        entries.filter { (platform == 0 || it.os == platform) && (chip == null || sameChip(it.socModel, chip)) }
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

    // this phone's best heat test on the loaded board, and the collapsed list (the top, "···", its own row)
    var comparing by remember { mutableStateOf(false) }
    var showAll by remember { mutableStateOf(false) }
    val narrowing = filter.narrowing || searchText.isNotEmpty() || showOnlyMyDevice || showOnlyMyOSVersion || selectedDurationFilter != null
    val myIdx = remember(filtered, myName) { filtered.indexOfFirst { isMyPhone(it.entry.deviceModel, myName) } }
    val full = showAll || filter.open || narrowing || comparing || compareSelectedRuns.isNotEmpty() || filtered.size <= COLLAPSED_ROWS + 2
    val visible: List<Int?> = remember(filtered, myIdx, full) {
        if (full) filtered.indices.toList()
        else if (myIdx in 0..COLLAPSED_ROWS + 1) (0 until minOf(filtered.size, maxOf(COLLAPSED_ROWS, myIdx + 2))).toList()
        else if (myIdx >= 0) (0 until COLLAPSED_ROWS).toList() + listOf(null, myIdx) + listOfNotNull((myIdx + 1).takeIf { it < filtered.size })
        else (0 until COLLAPSED_ROWS + 1).toList()
    }

    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize()) {
            header()
            val list = rememberLazyListState()
            LaunchedEffect(filter.open) { if (filter.open) list.scrollToItem(0) }      // the panel opens at the top of the list
            LazyColumn(
                state = list,
                contentPadding = PaddingValues(start = 20.dp, end = 20.dp, top = 12.dp, bottom = com.example.thermohammer.ui.kit.Kit.tabBarSpace + if (compareSelectedRuns.isEmpty()) 8.dp else 84.dp),
                modifier = Modifier.weight(1f)
            ) {
                if (filter.open) item(key = "filter") {
                    Box(Modifier.padding(bottom = 12.dp)) {
                        FilterPanel {
                            SearchField(searchText, { searchText = it }, "Search phone, maker or Android version")
                            PlatformPills(filter)
                            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                com.example.thermohammer.ui.kit.FilterPill("My model", showOnlyMyDevice) { showOnlyMyDevice = !showOnlyMyDevice }
                                com.example.thermohammer.ui.kit.FilterPill("My Android version", showOnlyMyOSVersion) { showOnlyMyOSVersion = !showOnlyMyOSVersion }
                                com.example.thermohammer.ui.kit.FilterPill("5 min", selectedDurationFilter == 0) { selectedDurationFilter = if (selectedDurationFilter == 0) null else 0 }
                                com.example.thermohammer.ui.kit.FilterPill("15 min", selectedDurationFilter == 1) { selectedDurationFilter = if (selectedDurationFilter == 1) null else 1 }
                                com.example.thermohammer.ui.kit.FilterPill("30 min", selectedDurationFilter == 2) { selectedDurationFilter = if (selectedDurationFilter == 2) null else 2 }
                            }
                            com.example.thermohammer.ui.kit.SecondaryAction(if (comparing) "Stop comparing" else "Compare two heat tests",
                                { comparing = !comparing; if (!comparing) compareSelectedRuns = emptyList() }, height = 50.dp,
                                icon = com.example.thermohammer.ui.kit.KitIcons.compare)
                        }
                    }
                }
                if (comparing || compareSelectedRuns.isNotEmpty()) item(key = "comparing") {
                    Box(Modifier.padding(bottom = 12.dp)) {
                        BoardNote("Tap two heat tests to compare them.", "Cancel") { comparing = false; compareSelectedRuns = emptyList() }
                    }
                }
                if (!isLoading && errorMsg == null && entries.isNotEmpty() && (myIdx >= 0 || (platform == 0 && chip == null && !narrowing))) item(key = "you") {
                    Box(Modifier.padding(bottom = 12.dp)) {
                        YourRankCard(myName ?: deviceDisplayName("", reportedModel()), myIdx.takeIf { it >= 0 }?.let { filtered[it].rank },
                            ranked.size, "heat tests", "No heat test of yours in the rankings yet.")
                    }
                }
                // Pending Results Section
                if (pendingList.isNotEmpty()) {
                    item {
                        com.example.thermohammer.ui.kit.Eyebrow(
                            if (pendingList.size == 1) "Saved on this phone · 1 heat test not sent" else "Saved on this phone · ${pendingList.size} heat tests not sent",
                            Modifier.padding(top = 8.dp, bottom = 8.dp), color = Forge.amber)
                    }
                    items(pendingList) { pending ->
                      Box(Modifier.padding(bottom = 6.dp)) {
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
                                            specs = pending.specs?.takeUnless { it.isEmpty },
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
                    }
                    item { Spacer(Modifier.height(10.dp)) }
                }

                // the board
                if (isLoading || errorMsg != null || filtered.isEmpty()) {
                    item {
                        BoardState(isLoading, errorMsg ?: if (!isNetworkConnected && entries.isEmpty()) "Offline" else null,
                            when {
                                ranked.isEmpty() && chip != null -> "No other phone with the $chip yet."
                                ranked.isEmpty() && platform != 0 -> "No ${platformName(platform)} heat tests yet."
                                else -> "No heat tests match these filters."
                            }) { loadData() }
                    }
                } else {
                    itemsIndexed(visible, key = { _, v -> v?.let { filtered[it].entry.id } ?: "gap" }) { pos, v ->
                        val first = pos == 0; val last = pos == visible.lastIndex
                        if (v == null) GapRow(first, last)
                        else {
                            val item = filtered[v]
                            val itemRun = remember(item.entry) { item.entry.toPendingTestResult() }
                            val isSelected = compareSelectedRuns.any { (itemRun.sessionId > 0 && it.sessionId == itemRun.sessionId) || it.id == itemRun.id }
                            LeaderboardItemRow(
                                item = item,
                                mine = isMyPhone(item.entry.deviceModel, myName),
                                first = first, last = last,
                                isCompareSelected = isSelected,
                                showCompare = comparing || compareSelectedRuns.isNotEmpty(),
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
                    if (!full) item(key = "all") {
                        com.example.thermohammer.ui.kit.QuietAction("Show all ${"%,d".fmt(filtered.size)} heat tests", { showAll = true },
                            Modifier.padding(top = 6.dp))
                    }
                    item(key = "note") {
                        Text("Every heat test sent in, steadiest first. Open one to see its speed over time.",
                            style = com.example.thermohammer.ui.kit.Kit.body(14f), textAlign = TextAlign.Center,
                            modifier = Modifier.fillMaxWidth().padding(top = 8.dp))
                    }
                }
            }
        }

        // Floating Sticky Selection Bar for Comparison at Bottom of Screen
        if (compareSelectedRuns.isNotEmpty()) {
            val reqMode = if (compareSelectedRuns.first().testThreadingType == 0) "one core" else "all cores"
            Box(
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .padding(start = 20.dp, end = 20.dp, bottom = com.example.thermohammer.ui.kit.Kit.tabBarSpace)
                    .clip(RoundedCornerShape(32.dp))
                    .background(Forge.teal)
                    .clickable {
                        if (compareSelectedRuns.size >= 2) {
                            showAutoCompareOverlay = true
                        }
                    }
                    .padding(start = 20.dp, end = 10.dp, top = 10.dp, bottom = 10.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween, modifier = Modifier.fillMaxWidth()) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        com.example.thermohammer.ui.kit.KitIcon(com.example.thermohammer.ui.kit.KitIcons.compare, Forge.onTeal, 20.dp)
                        Column {
                            Text("${compareSelectedRuns.size} of 2 picked · $reqMode",
                                style = com.example.thermohammer.ui.kit.Kit.title(15f, Forge.onTeal))
                            Text(if (compareSelectedRuns.size == 1) "Pick one more $reqMode run" else "Tap to compare them",
                                style = com.example.thermohammer.ui.kit.Kit.body(14f, Forge.onTeal))
                        }
                    }
                    Box(
                        modifier = Modifier
                            .heightIn(min = 44.dp)
                            .clip(RoundedCornerShape(24.dp))
                            .background(Forge.onTeal.copy(alpha = 0.16f))
                            .clickable { compareSelectedRuns = emptyList() }
                            .padding(horizontal = 14.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text("Clear", style = com.example.thermohammer.ui.kit.Kit.title(15f, Forge.onTeal))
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
            enter = fadeIn(tween(240)) + slideInVertically(tween(320, easing = FastOutSlowInEasing)) { it / 18 },
            exit = fadeOut(tween(200)) + slideOutVertically(tween(200)) { it / 18 }
        ) {
            lastDetailEntry?.let { entry ->
                StressRunDetail(
                    entry = entry,
                    rank = ranked.firstOrNull { it.entry.id == entry.id }?.rank ?: 0,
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

/** The compare toggle on a stress row: scales, or a check once picked. */
@Composable
private fun CompareToggle(selected: Boolean, onClick: () -> Unit) {
    Box(
        Modifier.size(40.dp).clip(CircleShape).background(if (selected) Forge.teal else Forge.interact).clickable(onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        com.example.thermohammer.ui.kit.KitIcon(if (selected) com.example.thermohammer.ui.kit.KitIcons.check
            else com.example.thermohammer.ui.kit.KitIcons.compare, if (selected) Forge.onTeal else Forge.ink1, 18.dp,
            Modifier.semantics { contentDescription = if (selected) "Picked to compare" else "Pick to compare" })
    }
}

private fun durationWords(type: Int) = when (type) { 0 -> "5 min"; 1 -> "15 min"; else -> "30 min" }
private fun coresWords(threading: Int?) = if ((threading ?: 1) == 0) "one core" else "all cores"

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
    Column(
        Modifier.fillMaxWidth().softCard(com.example.thermohammer.ui.kit.Kit.tileShape)
            .then(if (isCompareSelected) Modifier.border(2.dp, Forge.mint, com.example.thermohammer.ui.kit.Kit.tileShape) else Modifier).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            CompareToggle(isCompareSelected, onToggleCompare)
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Text(deviceDisplayName(pending.deviceManufacturer, pending.deviceModel), style = com.example.thermohammer.ui.kit.Kit.title(17f),
                    maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text("${durationWords(pending.testDurationType)} · ${coresWords(pending.testThreadingType)} · " +
                    ShareLinks.date(pending.timestamp), style = com.example.thermohammer.ui.kit.Kit.body(14f), maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            Column(horizontalAlignment = Alignment.End) {
                Text("%.1f%%".format(pending.finalStability), style = com.example.thermohammer.ui.kit.Kit.title(17f))
                Text("of its speed", style = com.example.thermohammer.ui.kit.Kit.body(14f))
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            when {
                !com.example.thermohammer.engine.ValidityFlag.submittable(pending.validityFlags) ->
                    Text("Not verified, so it can't be ranked", style = com.example.thermohammer.ui.kit.Kit.body(13f, Forge.amber))
                !isNetworkConnected -> Text("Send it when you're online", style = com.example.thermohammer.ui.kit.Kit.body(13f))
                isUploading -> Row(verticalAlignment = Alignment.CenterVertically) {
                    CircularProgressIndicator(Modifier.size(14.dp), color = Forge.teal, strokeWidth = 2.dp)
                    Spacer(Modifier.width(8.dp))
                    Text("Sending…", style = com.example.thermohammer.ui.kit.Kit.body(13f))
                }
                else -> com.example.thermohammer.ui.kit.SmallAction("Send to rankings", onSubmit)
            }
            Spacer(Modifier.weight(1f))
            com.example.thermohammer.ui.kit.SmallAction("Delete", onDelete, Forge.emberText)
        }
        uploadError?.let { Text("Couldn't send it: $it", style = com.example.thermohammer.ui.kit.Kit.body(13f, Forge.amber)) }
    }
}

@Composable
private fun LeaderboardItemRow(
    item: RankedEntry,
    mine: Boolean,
    first: Boolean,
    last: Boolean,
    isCompareSelected: Boolean,
    showCompare: Boolean,
    onToggleCompare: () -> Unit,
    onClick: () -> Unit
) {
    val entry = item.entry
    val name = if (entry.deviceModel.startsWith(entry.deviceManufacturer, ignoreCase = true)) entry.deviceModel
        else "${entry.deviceManufacturer} ${entry.deviceModel}".trim()
    val mode = when (entry.stressMode) { 1 -> "graphics"; 2 -> "CPU + graphics"; else -> null }
    // the length of the test (and a graphics or one-core load) beside the name: tests of different lengths are not alike
    RankingRow(item.rank, name, listOfNotNull(durationWords(entry.type), mode ?: if (coresWords(entry.testThreadingType) == "one core") "one core" else null)
        .joinToString(" · "),
        "%.0f%%".format(item.stability), mine, first, last, onClick,
        leading = if (showCompare) ({ CompareToggle(isCompareSelected, onToggleCompare) }) else null)
}

/**
 * One leaderboard run, in the result screen's layout without the verdict (it is another phone's run): its total and
 * place, the server's highlights, the five sections, then each section's groups and numbers.
 */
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
    onTakeChallenge: (() -> Unit)? = null,    // null on this phone's own runs
    mine: Boolean = false                     // this phone's model: the verdict against its other runs shows too
) {
    val name = if (entry.deviceModel.startsWith(entry.deviceManufacturer, ignoreCase = true)) entry.deviceModel
        else "${entry.deviceManufacturer} ${entry.deviceModel}".trim()
    var openSections by remember { mutableStateOf(setOf<String>()) }
    // the model's verified runs, for this phone's own model only (another phone's run gets no verdict)
    val stats by produceState<com.example.thermohammer.network.ModelStatsDto?>(null, mine, entry.id) {
        if (mine) value = runCatching { ApiClient.api.fetchModelStats(reportedModel(), 2) }.getOrNull()
    }
    val total = detail?.totalScore ?: entry.totalScore
    val verdict = stats?.let {
        com.example.thermohammer.data.Verdict.of(total, it.deviceModel.ifBlank { name },
            com.example.thermohammer.data.Verdict.Stats(it.runs, it.total?.median, it.total?.p25, it.total?.p75, it.total?.best),
            submittedAndVerified = true, firstHighlight = detail?.highlights?.firstOrNull()?.text)
    }
    val bottom: (@Composable ColumnScope.() -> Unit)? = if (onCompare == null && onTakeChallenge == null && onShare == null) null else ({
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            if (onCompare != null) com.example.thermohammer.ui.kit.SecondaryAction("Compare", onCompare, Modifier.weight(1f), height = 60.dp)
            when {
                // the longer label gets the wider half, so it fits on one line at 360 dp
                onTakeChallenge != null -> com.example.thermohammer.ui.kit.PrimaryAction("Take the challenge", onTakeChallenge,
                    Modifier.weight(1.45f))
                onShare != null -> com.example.thermohammer.ui.kit.PrimaryAction("Share", onShare, Modifier.weight(1f))
            }
        }
    })
    com.example.thermohammer.ui.kit.KitScreen(
        title = name, onClose = onDismiss, closeIcon = com.example.thermohammer.ui.kit.KitIcons.close, closeLabel = "Close",
        action = {
            if (onShare != null) com.example.thermohammer.ui.kit.RoundAction(com.example.thermohammer.ui.kit.KitIcons.share, "Share", onShare)
            else Spacer(Modifier.size(48.dp))
        },
        bottom = bottom
    ) {
        if (verdict?.pill != null) Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            com.example.thermohammer.ui.kit.VerdictPill(verdict.pill, verdict.tone)
            val spread = stats?.total
            if (spread != null && spread.median > 0 && verdict.others >= 1) {
                val band = verdict.others >= com.example.thermohammer.data.Verdict.MIN_OTHERS
                com.example.thermohammer.ui.kit.TypicalRangeBar(total, spread.median, spread.p25, spread.p75, spread.best, showBand = band)
                Row(Modifier.fillMaxWidth()) {
                    Text(if (verdict.others == 1) "1 other test" else "${verdict.others} other tests",
                        style = com.example.thermohammer.ui.kit.Kit.body(14f, Forge.ink1), modifier = Modifier.weight(1f))
                    Text(if (band) "typical %,d–%,d".fmt(spread.p25, spread.p75) else "typical %,d".fmt(spread.median),
                        style = com.example.thermohammer.ui.kit.Kit.body(14f, Forge.ink1))
                }
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            com.example.thermohammer.ui.kit.Eyebrow(listOfNotNull(if (rank > 0) "#$rank on the board" else "On the board",
                if (entry.runs > 1) "best of ${entry.runs} runs" else null).joinToString(" · "))
            Row(verticalAlignment = Alignment.Bottom) {
                Text("%,d".fmt(detail?.totalScore ?: entry.totalScore),
                    style = com.example.thermohammer.ui.kit.Kit.display(52f, tracking = -0.03f, lineHeight = 1.05f))
                Spacer(Modifier.width(8.dp))
                Text("points", style = com.example.thermohammer.ui.kit.Kit.caption(16f, Forge.ink1), modifier = Modifier.padding(bottom = 9.dp))
            }
            Text(listOfNotNull(entry.socModel?.takeIf { it.isNotBlank() }, entry.gpuName?.takeIf { it.isNotBlank() }).joinToString(" · "),
                style = com.example.thermohammer.ui.kit.Kit.body(15f))
            Text(listOfNotNull(osLabel(entry.os, entry.osVersion), detail?.osBuild, detail?.appVersion?.let { "app $it" },
                detail?.createdAt?.take(10)).joinToString(" · "), style = com.example.thermohammer.ui.kit.Kit.body(14f, Forge.ink2))
        }
        // what the server finds worth telling about the run (newer servers only)
        detail?.highlights?.takeIf { it.isNotEmpty() }?.let { HighlightLines(it, centered = false, firstSize = 13f) }

        val sections = listOf("CPU" to entry.cpuScore, "MEM" to entry.memScore, "GPU" to entry.score, "UX" to entry.uxScore, "AI" to entry.aiScore)
        val top = maxOf(com.example.thermohammer.engine.BenchmarkScore.REF_POINTS, sections.maxOf { it.second }).toFloat()
        com.example.thermohammer.ui.kit.KitCard(gap = 0.dp) {
            Row(Modifier.fillMaxWidth().padding(bottom = 4.dp)) {
                com.example.thermohammer.ui.kit.Eyebrow("Each part", Modifier.weight(1f), Forge.ink1)
                com.example.thermohammer.ui.kit.Eyebrow("Reference phone %,d".fmt(com.example.thermohammer.engine.BenchmarkScore.REF_POINTS), color = Forge.ink1)
            }
            for ((n, v) in sections) com.example.thermohammer.ui.kit.SectionBarRow(n, com.example.thermohammer.ui.share.sectionColor(n),
                v, null, plain = v / top)
        }
        // what the device is made of, as the server worded it (a run from an older app, or an older server, has none: no card)
        detail?.hardwareRows?.takeIf { it.isNotEmpty() }?.let { facts ->
            com.example.thermohammer.ui.kit.KitCard(padding = 20.dp, gap = 4.dp) {
                for (row in facts) com.example.thermohammer.ui.kit.FactRow(row.label, row.value)
            }
        }
        if (onPresent != null) com.example.thermohammer.ui.kit.KitCard(padding = 0.dp, gap = 0.dp) {
            com.example.thermohammer.ui.kit.ListRow(com.example.thermohammer.ui.kit.KitIcons.present, Forge.ink1, "Present",
                "Full screen, for a camera or a reviewer", onPresent)
        }

        // polish A4: the heading never stands alone. It is the card's own first line (so at the fold the card shows under
        // it), and there's no heading at all when there's nothing to put under it (an older run's detail with no sections)
        if (isLoading || error != null || detail?.shownSections?.isNotEmpty() == true)
            com.example.thermohammer.ui.kit.KitCard(padding = 0.dp, gap = 0.dp) {
            com.example.thermohammer.ui.kit.Eyebrow("Every number", Modifier.padding(start = 18.dp, end = 18.dp, top = 18.dp, bottom = 4.dp), Forge.ink1)
            when {
            isLoading -> Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                CircularProgressIndicator(Modifier.size(16.dp), color = Forge.teal, strokeWidth = 2.dp)
                Spacer(Modifier.width(10.dp))
                Text("Loading the run…", style = com.example.thermohammer.ui.kit.Kit.body(14f))
            }
            error != null -> Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(error, style = com.example.thermohammer.ui.kit.Kit.body(14f, Forge.amber), modifier = Modifier.weight(1f))
                com.example.thermohammer.ui.kit.SmallAction("Retry", onRetry)
            }
            detail != null -> {
                detail.shownSections.forEachIndexed { i, section ->
                    if (i > 0) com.example.thermohammer.ui.kit.RowDivider()
                    val isOpen = section.key in openSections
                    Row(
                        Modifier.fillMaxWidth().heightIn(min = 56.dp)
                            .clickable { openSections = if (isOpen) openSections - section.key else openSections + section.key }
                            .padding(horizontal = 20.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(section.key.uppercase().let { code -> com.example.thermohammer.ui.kit.sectionLabel(code).takeIf { it != code || code == "AI" } } ?: section.title,
                            modifier = Modifier.weight(1f),
                            style = com.example.thermohammer.ui.kit.Kit.title(17f))
                        Text("%,d".fmt(section.score), style = com.example.thermohammer.ui.kit.Kit.mono(16f, Forge.ink0, FontWeight.SemiBold))
                        Spacer(Modifier.width(8.dp))
                        com.example.thermohammer.ui.kit.KitIcon(com.example.thermohammer.ui.kit.KitIcons.chevron, Forge.ink2, 18.dp,
                            Modifier.graphicsLayer { rotationZ = if (isOpen) 90f else 0f })
                    }
                    if (isOpen) for (group in section.groups) {
                        Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(bottom = 14.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(group.title, modifier = Modifier.weight(1f), style = com.example.thermohammer.ui.kit.Kit.title(15f))
                                group.points?.let { Text("%,d pts".fmt(it), style = com.example.thermohammer.ui.kit.Kit.mono(12f, Forge.ink1)) }
                            }
                            for (row in group.rows) {
                                Row {
                                    Text(row.label, modifier = Modifier.weight(0.45f), style = com.example.thermohammer.ui.kit.Kit.body(14f, Forge.ink1))
                                    Text(row.value, modifier = Modifier.weight(0.55f),
                                        style = com.example.thermohammer.ui.kit.Kit.mono(14f, Forge.ink0).copy(textAlign = TextAlign.End))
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

/**
 * One stress run from the board, in the stress result's layout (Stress.dc.html) without a verdict: how much speed it kept,
 * its speed over time from the server's samples, the first slowdown, and share / present / CSV.
 */
@Composable
private fun StressRunDetail(
    entry: HammerDto,
    rank: Int,
    stamps: List<DeviceHammerStamp>,
    isLoading: Boolean,
    error: String?,
    onDismiss: () -> Unit,
    onRetry: () -> Unit,
    onShare: () -> Unit,
    onPresent: () -> Unit,
    onExportCsv: () -> Unit
) {
    val name = if (entry.deviceModel.startsWith(entry.deviceManufacturer, ignoreCase = true)) entry.deviceModel
        else "${entry.deviceManufacturer} ${entry.deviceModel}".trim()
    val minutes = when (entry.type) { 0 -> 5; 1 -> 15; else -> 30 }
    val mode = when (entry.stressMode) { 1 -> "graphics"; 2 -> "CPU + graphics"; else -> "CPU · " + coresWords(entry.testThreadingType) }
    val ready = !isLoading && error == null && stamps.isNotEmpty()
    // the speed as a share of the first minute's median: the same reference the first slowdown is measured against
    val ms = remember(stamps) { stamps.map { it.elapsedMs } }
    val speed = remember(stamps) { stamps.map { it.score.toDouble() } }
    val firstMinute = remember(stamps) {
        com.example.thermohammer.data.StressCurve.median(stamps.filter { it.elapsedMs - (ms.firstOrNull() ?: 0) < 60_000 }.map { it.score.toDouble() })
    }
    val curve = remember(speed, firstMinute) { if (firstMinute > 0) speed.map { it / firstMinute * 100.0 } else emptyList() }
    val slow = remember(ms, speed) { com.example.thermohammer.data.RunFacts.firstSlowdown(ms, speed) }
    com.example.thermohammer.ui.kit.KitScreen(
        title = name, onClose = onDismiss, closeIcon = com.example.thermohammer.ui.kit.KitIcons.close, closeLabel = "Close",
        action = {
            if (ready) com.example.thermohammer.ui.kit.RoundAction(com.example.thermohammer.ui.kit.KitIcons.share, "Share", onShare)
            else Spacer(Modifier.size(48.dp))
        },
        bottom = if (!ready) null else ({
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                com.example.thermohammer.ui.kit.SecondaryAction("Export CSV", onExportCsv, Modifier.weight(1f), height = 60.dp)
                com.example.thermohammer.ui.kit.PrimaryAction("Share", onShare, Modifier.weight(1f))
            }
        })
    ) {
        com.example.thermohammer.ui.kit.Eyebrow(listOfNotNull(if (rank > 0) "#$rank on the board" else null, "$minutes min", mode)
            .joinToString(" · "))
        com.example.thermohammer.ui.kit.H1("Keeps %.0f%% of its speed after %d minutes".format(entry.stabilityPercentage, minutes))
        Text(listOfNotNull(entry.socModel?.takeIf { it.isNotBlank() }, osLabel(entry.os, entry.osVersion),
            entry.createdAt?.let { ShareLinks.serverMillis(it) }?.let { ShareLinks.date(it) }).joinToString(" · "),
            style = com.example.thermohammer.ui.kit.Kit.body(15f))
        when {
            isLoading -> Row(verticalAlignment = Alignment.CenterVertically) {
                CircularProgressIndicator(Modifier.size(16.dp), color = Forge.teal, strokeWidth = 2.dp)
                Spacer(Modifier.width(10.dp))
                Text("Loading the run…", style = com.example.thermohammer.ui.kit.Kit.body(14f))
            }
            error != null -> Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Couldn't load this run: $error", style = com.example.thermohammer.ui.kit.Kit.body(14f, Forge.amber),
                    modifier = Modifier.weight(1f))
                com.example.thermohammer.ui.kit.SmallAction("Retry", onRetry)
            }
            stamps.isEmpty() -> Text("The server has no samples for this run.", style = com.example.thermohammer.ui.kit.Kit.body(14f))
            else -> {
                if (curve.size > 1) com.example.thermohammer.ui.kit.KitCard(padding = 20.dp, gap = 10.dp) {
                    SpeedChart(curve, null, minutes, slow?.sec, reference = "its first minute")
                }
                // the stress result's tiles, from what the board keeps: no first slowdown when the samples can't tell;
                // the heat level is the hottest thermal state the phone reported (the board has no temperatures)
                val hottest = stamps.maxOfOrNull { it.thermalState }?.coerceIn(0, ThermalState.entries.size - 1)
                    ?.let { ThermalState.entries[it] }
                val tiles = buildList<@Composable (Modifier) -> Unit> {
                    add { m -> com.example.thermohammer.ui.kit.StatTile("Stays at", "%.0f%%".format(entry.stabilityPercentage), m) }
                    if (slow != null) add { m -> com.example.thermohammer.ui.kit.StatTile("Slows from",
                        slow.sec?.let { com.example.thermohammer.data.HeatVerdict.startsAt(it) } ?: "Never", m) }
                    if (hottest != null) add { m -> com.example.thermohammer.ui.kit.StatTile("Hottest",
                        thermalName(hottest).substringBefore(" ·"), m, valueColor = thermalColor(hottest)) }
                }
                com.example.thermohammer.ui.kit.TileRow(tiles)
                val peak = speed.maxOrNull() ?: 0.0
                val low = speed.minOrNull() ?: 0.0
                com.example.thermohammer.ui.kit.KitCard(padding = 20.dp, gap = 10.dp) {
                    DetailLine("Fastest second", "%,d work units/s".fmt(peak.toLong()))
                    com.example.thermohammer.ui.kit.RowDivider(0.dp)
                    DetailLine("Slowest second", "%,d work units/s".fmt(low.toLong()))
                    com.example.thermohammer.ui.kit.RowDivider(0.dp)
                    DetailLine("Samples", "%,d".fmt(stamps.size))
                }
                com.example.thermohammer.ui.kit.KitCard(padding = 0.dp, gap = 0.dp) {
                    com.example.thermohammer.ui.kit.ListRow(com.example.thermohammer.ui.kit.KitIcons.present, Forge.ink1, "Present",
                        "Full screen, for a camera or a reviewer", onPresent)
                }
            }
        }
    }
}

@Composable
private fun DetailLine(label: String, value: String) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = com.example.thermohammer.ui.kit.Kit.body(15f), modifier = Modifier.weight(1f))
        Text(value, style = com.example.thermohammer.ui.kit.Kit.mono(15f, Forge.ink0))
    }
}

/** OsPlatform on the server: 1 iOS, 2 Android, 3 macOS (the iPhone app on an Apple-silicon Mac), 4 Windows. */
private fun osLabel(os: Int, version: String): String = "${when (os) { 2 -> "Android"; 3 -> "macOS"; 4 -> "Windows"; else -> "iOS" }} $version"
