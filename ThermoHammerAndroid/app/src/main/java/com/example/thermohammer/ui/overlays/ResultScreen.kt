package com.example.thermohammer.ui.overlays

import com.example.thermohammer.data.fmt
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.example.thermohammer.data.BenchmarkRecord
import com.example.thermohammer.data.HealthMemo
import com.example.thermohammer.data.HealthMemoStore
import com.example.thermohammer.data.MyDeviceName
import com.example.thermohammer.data.Verdict
import com.example.thermohammer.engine.BenchmarkResult
import com.example.thermohammer.engine.BenchmarkScore
import com.example.thermohammer.engine.PhoneHealth
import com.example.thermohammer.engine.ValidityFlag
import com.example.thermohammer.network.ApiClient
import com.example.thermohammer.network.DuelDto
import com.example.thermohammer.network.HighlightDto
import com.example.thermohammer.network.ModelStatsDto
import com.example.thermohammer.telemetry.AppTelemetry
import com.example.thermohammer.ui.kit.*
import com.example.thermohammer.ui.share.sectionColor
import com.example.thermohammer.ui.theme.Forge

// ─────────────────────────────────────────────────────────────────────────────
// RESULT (Result.dc.html / ResultBelow.dc.html) — verdict first. The pill and
// headline come from Verdict (data/Verdict.kt, the rules every platform
// shares) over the model's verified runs (GET benchmark/model); then the
// typical-range bar, the score with what the run recorded about itself, the
// server's highlights, the sections against a typical unit, the duel when the
// run answered a challenge, and the actions. A below-typical run says why from
// the app's own diagnosis (flags, Phone Health, the lost-speed check).
// ─────────────────────────────────────────────────────────────────────────────

/** The run on the result screen: a finished one (with its full [result]) or a saved one (its [record] only). */
data class ResultRun(
    val total: Int, val cpu: Int, val mem: Int, val gpu: Int, val ux: Int, val ai: Int,
    val validityFlags: Int, val osVersion: String?, val version: Int,
    val result: BenchmarkResult?, val record: BenchmarkRecord?
) {
    val verified: Boolean get() = validityFlags == 0
    val complete: Boolean get() = cpu > 0 && mem > 0 && gpu > 0 && ux > 0 && ai > 0

    companion object {
        fun of(result: BenchmarkResult, record: BenchmarkRecord?, osVersion: String) = ResultRun(
            result.total, result.cpuScore, result.memScore, result.gpuScore, result.uxScore, result.aiScore,
            result.validityFlags, record?.osVersion ?: osVersion, record?.version ?: BenchmarkScore.VERSION, result, record)

        fun of(record: BenchmarkRecord) = ResultRun(
            record.score, record.cpuScore, record.memScore, record.gpuScore, record.uxScore, record.aiScore,
            record.validityFlags, record.osVersion, record.version, null, record)
    }
}

/**
 * The benchmark result. [result] a finished run, or [record] a saved one (then the per-test cards and CSV aren't there).
 * The model's statistics load here, for [deviceName] as the phone reports it, and again once the run is on the board.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun BenchmarkResultOverlay(
    result: BenchmarkResult? = null,
    deviceName: String,
    history: List<BenchmarkRecord>,
    recordId: String?,
    osVersion: String,
    isNetworkConnected: Boolean,
    isSubmitting: Boolean,
    onBoard: Boolean,                         // on the leaderboard (submitted here, from its certificate or from My phone)
    rank: Int?,                               // its place there, when it was submitted this session
    submitError: String?,
    highlights: List<HighlightDto> = emptyList(),   // the submit's, best first
    challengeable: Boolean = false,           // it has its own page on the site: sharing it is a challenge
    duel: DuelDto? = null,                    // the challenge it just answered
    onSendBack: (() -> Unit)? = null,         // the duel's SEND IT BACK
    onTurnOnUpdateNotice: (() -> Unit)? = null,   // "Get a heads-up after system updates" — null hides it
    onSubmit: () -> Unit,
    onCopyReport: () -> Unit,
    onDismiss: () -> Unit,
    onShare: (() -> Unit)? = null,
    onFindLostSpeed: (() -> Unit)? = null,
    onPresent: (() -> Unit)? = null,
    onExportCsv: (() -> Unit)? = null,
    onCertificate: (() -> Unit)? = null,      // a verified, complete run: its phone check for selling the phone
    record: BenchmarkRecord? = null,
    onSeeRankings: (() -> Unit)? = null,
    onRetest: (() -> Unit)? = null,           // Fix and re-test → Before we start
    onOpenPage: (() -> Unit)? = null,         // its page on the site, once on the board
    shownName: String? = null,                // the name for people (MyDeviceName); [deviceName] when null
    onVerdict: ((Verdict.State) -> Unit)? = null   // what the verdict on screen is, as it changes (the rating prompt asks on it)
) {
    val context = LocalContext.current
    val saved = record ?: history.firstOrNull { it.id == recordId }
    val run = remember(result, saved, osVersion) {
        if (result != null) ResultRun.of(result, saved, osVersion) else saved?.let { ResultRun.of(it) }
    } ?: return

    // the model's verified runs: asked again once the run is on the board (the stats then include it)
    val answer by produceState<Result<ModelStatsDto>?>(null, deviceName, isNetworkConnected, onBoard) {
        if (isNetworkConnected) value = runCatching { ApiClient.api.fetchModelStats(deviceName, 2) }
    }
    val stats = answer?.getOrNull()
    val loading = isNetworkConnected && answer == null
    val model = stats?.deviceModel?.takeIf { it.isNotBlank() } ?: shownName ?: deviceName
    val vStats = stats?.let { Verdict.Stats(it.runs, it.total?.median, it.total?.p25, it.total?.p75, it.total?.best) }
    val shownHighlights = highlights.filter { !it.text.isNullOrBlank() }
    val verdict = Verdict.of(run.total, model, vStats, onBoard && run.verified, shownHighlights.firstOrNull()?.text)

    // Phone Health — a finished run's parts against the model's: the slowdown's causes, and the memo the lost-speed check
    // and the phone check read (as the old PHONE HEALTH card kept it)
    val health = remember(result, stats, history) {
        result?.let { PhoneHealth.assess(it, deviceName, stats, history, saved, run.osVersion ?: osVersion) }
    }
    LaunchedEffect(health, stats) {
        if (stats == null) return@LaunchedEffect
        MyDeviceName.remember(context, stats.deviceModel)
        if (health?.percent != null) HealthMemoStore.save(context, HealthMemo(recordId, health.verdict.name, health.percent,
            health.runs, stats.deviceModel.ifBlank { deviceName }, System.currentTimeMillis()))
    }

    LaunchedEffect(verdict.state) { onVerdict?.invoke(verdict.state) }

    val below = verdict.state == Verdict.State.BELOW
    var showMore by remember { mutableStateOf(false) }
    var showTests by remember { mutableStateOf(false) }

    Column(Modifier.fillMaxSize().background(Forge.bg).clickable(remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, null) {}) {
        Box(Modifier.padding(horizontal = 8.dp, vertical = 4.dp)) {
            PushedHeader(shownName ?: model, onDismiss, KitIcons.close, "Close") {
                if (onShare != null) IconAction(KitIcons.share, "Share result", onShare) else Spacer(Modifier.size(44.dp))
            }
        }
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = Kit.screenPadding),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            // ── the verdict ──
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                when {
                    loading -> Row(verticalAlignment = Alignment.CenterVertically) {
                        CircularProgressIndicator(Modifier.size(14.dp), color = Forge.ink2, strokeWidth = 2.dp)
                        Spacer(Modifier.width(8.dp))
                        Text("Comparing with other ${model}s…", style = Kit.body(13f))
                    }
                    verdict.pill != null -> VerdictPill(verdict.pill, verdict.tone)
                }
                Text(if (loading) "%,d points".fmt(run.total) else verdict.headline, style = Kit.h1(31f),
                    modifier = Modifier.semantics { heading() })
                verdict.note?.let { Text(if (isNetworkConnected && answer?.isFailure == true)
                    "Couldn't reach our server to compare with other ${model}s." else it, style = Kit.body(14f)) }
                val spread = stats?.total
                if (spread != null && spread.median > 0 && verdict.others >= 1) {
                    val band = verdict.others >= Verdict.MIN_OTHERS
                    Column(Modifier.padding(top = 6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        TypicalRangeBar(run.total, spread.median, spread.p25, spread.p75, spread.best, showBand = band)
                        Row(Modifier.fillMaxWidth()) {
                            Text(if (verdict.others == 1) "1 verified run" else "${verdict.others} verified runs",
                                style = Kit.mono(11f, Forge.ink2), modifier = Modifier.weight(1f))
                            Text(if (band) "typical %,d–%,d".fmt(spread.p25, spread.p75) else "median %,d".fmt(spread.median),
                                style = Kit.mono(11f, Forge.ink2))
                        }
                    }
                }
            }

            // ── below typical: why ──
            if (below) WhySlower(run, health, onRetest, onFindLostSpeed)

            // ── the score and what the run recorded about itself ──
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                // the headline already is the score (no comparison yet, no highlight): don't say it twice (as on iOS)
                if (loading || verdict.headline != com.example.thermohammer.data.Fmt.points(run.total))
                    Row(verticalAlignment = Alignment.Bottom) {
                        Text("%,d".fmt(run.total), style = Kit.mono(40f, Forge.ink0, androidx.compose.ui.text.font.FontWeight.Bold))
                        Spacer(Modifier.width(8.dp))
                        Text("points", style = Kit.body(14f), modifier = Modifier.padding(bottom = 6.dp))
                    }
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    for ((text, tone) in conditionChips(run)) ConditionChip(text, tone)
                }
                RankLine(run, below, isNetworkConnected, isSubmitting, onBoard, rank, submitError, onSubmit)
                if (onTurnOnUpdateNotice != null) Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("Get a heads-up after system updates", style = Kit.body(13f), modifier = Modifier.weight(1f))
                    SmallAction("Turn on", onTurnOnUpdateNotice)
                }
            }

            // ── the server's other highlights (the first is the headline) ──
            val more = if (below || verdict.headline != shownHighlights.firstOrNull()?.text) shownHighlights.take(2)
                else shownHighlights.drop(1).take(2)
            if (more.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                more.forEachIndexed { i, h ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        KitIcon(if (i == 0) KitIcons.star else KitIcons.arrow, Forge.teal, 18.dp)
                        Spacer(Modifier.width(10.dp))
                        Text(h.text.orEmpty(), style = Kit.body(14f, Forge.ink0))
                    }
                }
            }

            // ── sections against a typical unit (or against the 9,000 reference when nothing compares) ──
            Sections(run, stats, verdict, model)

            // ── the challenge it answered ──
            if (duel != null && onSendBack != null) com.example.thermohammer.ui.components.DuelBlock(duel, onSendBack)

            // ── everything else this run offers ──
            KitCard(padding = 0.dp, gap = 0.dp) {
                ListRow(KitIcons.list, Forge.ink1, "More about this run", if (showMore) null else "Every test, report, phone check",
                    onClick = { showMore = !showMore })
                AnimatedVisibility(showMore) {
                    Column {
                        if (result != null) {
                            RowDivider()
                            ListRow(KitIcons.list, Forge.ink1, if (showTests) "Hide the tests" else "Every test",
                                "What each test measured", onClick = { showTests = !showTests })
                        }
                        RowDivider()
                        ListRow(KitIcons.copy, Forge.ink1, "Copy report", "The full text report", onClick = onCopyReport)
                        if (onPresent != null) { RowDivider(); ListRow(KitIcons.present, Forge.ink1, "Present", "Full screen, for a camera or a reviewer", onClick = onPresent) }
                        if (onExportCsv != null && result != null) { RowDivider(); ListRow(KitIcons.download, Forge.ink1, "Export CSV", "Every number of every test", onClick = onExportCsv) }
                        if (onCertificate != null) { RowDivider(); ListRow(KitIcons.shield, Forge.ice, "Phone check", "A report for selling this phone", onClick = onCertificate) }
                        if (onFindLostSpeed != null) { RowDivider(); ListRow(KitIcons.bolt, Forge.amber, "Find my lost speed", "30-second check of what slows it down", onClick = onFindLostSpeed) }
                        if (onOpenPage != null) { RowDivider(); ListRow(KitIcons.arrow, Forge.ink1, "Open its page", "The run on thermohammer.gtgroup.dev", onClick = onOpenPage) }
                    }
                }
            }
            if (showTests && result != null) BenchmarkTestDetails(result)
        }

        // ── actions ──
        Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 10.dp, bottom = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            if (below) {
                SecondaryAction("Keep result", onDismiss, Modifier.weight(1f))
                PrimaryAction("Fix and re-test", { onRetest?.invoke() ?: onDismiss() }, Modifier.weight(1f), height = 56.dp)
            } else {
                // the primary half carries the longer labels, so they fit on one line at 360 dp
                SecondaryAction("See rankings", { onSeeRankings?.invoke() ?: onDismiss() }, Modifier.weight(1f))
                when {
                    onBoard && onShare != null -> PrimaryAction(if (challengeable) "Challenge a friend" else "Share result",
                        { if (challengeable) AppTelemetry.logChallengeSent("result"); onShare() },
                        Modifier.weight(1.45f), height = 56.dp)
                    isSubmitting -> PrimaryAction("Finding your rank…", {}, Modifier.weight(1.45f), enabled = false, height = 56.dp)
                    !onBoard && run.verified && isNetworkConnected && run.version == BenchmarkScore.VERSION ->
                        PrimaryAction("See where it ranks", onSubmit, Modifier.weight(1.45f), height = 56.dp)
                    onShare != null -> PrimaryAction("Share result", onShare, Modifier.weight(1.45f), height = 56.dp)
                    else -> PrimaryAction("Done", onDismiss, Modifier.weight(1.45f), height = 56.dp)
                }
            }
        }
    }
}

/** Only what the run recorded: its flags, the OS it ran on, the scoring version. Amber/ember when it hurt the score. */
private fun conditionChips(run: ResultRun): List<Pair<String, ChipTone>> = buildList {
    val f = run.validityFlags
    add(if (run.verified) "Verified" to ChipTone.PLAIN else "Not verified" to ChipTone.ATTENTION)
    // (no "started cool": the benchmark waits to cool as a courtesy and doesn't record whether it got there)
    if (f and (ValidityFlag.WARM_STARTED or ValidityFlag.COOLDOWN_TIMEOUT) != 0) add("Started warm" to ChipTone.HEAT)
    add(if (f and ValidityFlag.POWER_EVENT != 0) "Charger connected" to ChipTone.ATTENTION else "Not charging" to ChipTone.PLAIN)
    if (f and ValidityFlag.ENV_CAPPED != 0) add("Battery saver" to ChipTone.ATTENTION)
    if (f and ValidityFlag.INTERFERENCE != 0) add("Busy in the background" to ChipTone.ATTENTION)
    if (f and ValidityFlag.TEST_PROBES != 0) add("Test build" to ChipTone.ATTENTION)
    run.osVersion?.let { add("Android $it" to ChipTone.PLAIN) }
    add("Scoring v${run.version}" to ChipTone.PLAIN)
}

/** Where the run stands with the leaderboard, in one line (the primary button does the sending, except below typical). */
@Composable
private fun RankLine(run: ResultRun, below: Boolean, online: Boolean, submitting: Boolean, onBoard: Boolean, rank: Int?,
                     error: String?, onSubmit: () -> Unit) {
    when {
        onBoard -> Text(if (rank != null && rank > 0) "#$rank on the leaderboard" else "On the leaderboard",
            style = Kit.mono(13f, Forge.teal, androidx.compose.ui.text.font.FontWeight.Bold))
        !run.verified -> Text(validityNote(run.validityFlags) + " Only verified runs go to the leaderboard; this one is kept on your phone.",
            style = Kit.body(13f))
        run.version != BenchmarkScore.VERSION -> Text("An older version of the benchmark: it can't go to the leaderboard.", style = Kit.body(13f))
        submitting -> Row(verticalAlignment = Alignment.CenterVertically) {
            CircularProgressIndicator(Modifier.size(14.dp), color = Forge.teal, strokeWidth = 2.dp)
            Spacer(Modifier.width(8.dp))
            Text("Finding your rank…", style = Kit.body(13f))
        }
        !online -> Text("Turn Wi-Fi or mobile data back on to see where it ranks. The run is saved; you can also send it from My phone.",
            style = Kit.body(13f))
        below -> Row(verticalAlignment = Alignment.CenterVertically) {
            Text("Adds the model and its scores to the public leaderboard, nothing about you.", style = Kit.body(13f),
                modifier = Modifier.weight(1f))
            TextLink("See where it ranks", onSubmit)
        }
        else -> Text("“See where it ranks” adds the model and its scores to the public leaderboard, nothing about you.",
            style = Kit.body(13f))
    }
    if (error != null && !onBoard) Text("Couldn't send it: $error", style = Kit.body(13f, Forge.amber))
}

@Composable
private fun Sections(run: ResultRun, stats: ModelStatsDto?, verdict: Verdict.Answer, model: String) {
    val names = listOf("CPU" to run.cpu, "MEM" to run.mem, "GPU" to run.gpu, "UX" to run.ux, "AI" to run.ai)
    val medians = stats?.sections.orEmpty()
    val compare = verdict.state != Verdict.State.FIRST && verdict.state != Verdict.State.NONE && medians.isNotEmpty()
    val top = maxOf(BenchmarkScore.REF_POINTS, names.maxOf { it.second })
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Row(Modifier.fillMaxWidth().padding(bottom = 6.dp)) {
            Eyebrow(if (compare) "Vs a typical $model" else "Sections", Modifier.weight(1f))
            Eyebrow(if (compare) "Score" else "Reference phone %,d".fmt(com.example.thermohammer.engine.BenchmarkScore.REF_POINTS))
        }
        for ((name, score) in names) {
            val diff = if (compare) Verdict.sectionDiff(score, medians[name.lowercase()]) else null
            SectionBarRow(name, sectionColor(name), score, diff, plain = if (diff == null) score.toFloat() / top else null)
        }
    }
}

/** One cause the app found, with its fix when it has one. */
private data class Cause(val icon: ImageVector, val title: String, val detail: String, val fix: String?, val onFix: (() -> Unit)?)

/** "Why it's slower" — from what the run recorded and the app's existing diagnosis; never a guess presented as fact. */
@Composable
private fun WhySlower(run: ResultRun, health: PhoneHealth.Report?, onRetest: (() -> Unit)?, onFindLostSpeed: (() -> Unit)?) {
    val context = LocalContext.current
    val f = run.validityFlags
    val causes = buildList {
        if (f and ValidityFlag.ENV_CAPPED != 0) add(Cause(KitIcons.battery, "Battery saver was on", "It caps the processor's speed.",
            "Turn off") { openBatterySettings(context) })
        if (f and (ValidityFlag.WARM_STARTED or ValidityFlag.COOLDOWN_TIMEOUT) != 0) add(Cause(KitIcons.thermometer, "Started warm",
            "The phone held back to cool down. The next run waits for it to cool first.", "Re-test", onRetest))
        if (f and ValidityFlag.POWER_EVENT != 0) add(Cause(KitIcons.battery, "A charger was connected",
            "Charging warms the phone and changes the score.", "Re-test", onRetest))
        if (f and ValidityFlag.INTERFERENCE != 0) add(Cause(KitIcons.sensors, "Something else was running",
            "Background work took processor time.", "Re-test", onRetest))
        // Phone Health's findings: parts short of other units, or below this phone's own best (its flag line is above)
        health?.findings?.filter { it.severity >= 1 && !it.text.startsWith("Not a verified run") }?.forEach {
            val (title, detail) = splitFinding(it.text)
            add(Cause(KitIcons.alert, title, detail, null, null))
        }
    }
    KitCard(border = Forge.amber.copy(alpha = 0.35f), background = Forge.amber.copy(alpha = 0.05f)) {
        Text("Why it's slower", style = Kit.title(15f))
        if (causes.isEmpty()) {
            CauseRow(Cause(KitIcons.alert, "We couldn't spot a cause.", "Heat, a busy background app or wear can all slow a phone.",
                "Re-test", onRetest))
        } else causes.forEachIndexed { i, c -> if (i > 0) RowDivider(); CauseRow(c) }
        if (onFindLostSpeed != null && f and ValidityFlag.ENV_CAPPED == 0) {
            RowDivider()
            CauseRow(Cause(KitIcons.bolt, "Check the power settings", "A 30-second check finds what holds the processor back.",
                "Check", onFindLostSpeed))
        }
    }
}

@Composable
private fun CauseRow(c: Cause) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        KitIcon(c.icon, Forge.amber, 22.dp)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(c.title, style = Kit.title(14f))
            if (c.detail.isNotBlank()) Text(c.detail, style = Kit.body(13f))
        }
        if (c.fix != null && c.onFix != null) { Spacer(Modifier.width(10.dp)); SmallAction(c.fix, c.onFix, Forge.amber) }
    }
}

/** A finding's sentence as a title and its explanation ("… units — it throttled. Let …"). */
private fun splitFinding(text: String): Pair<String, String> {
    val i = text.indexOf(" — ")
    if (i > 0) return text.substring(0, i) to text.substring(i + 3).replaceFirstChar { it.uppercase() }
    val j = text.indexOf(". ")
    if (j > 0) return text.substring(0, j) to text.substring(j + 2)
    return text.trimEnd('.') to ""
}
