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
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import com.example.thermohammer.ui.screens.mintPercent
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
// RESULT (look A) — verdict first. The score sits inside an arc that places it between the slower and the faster runs of the
// same model; under it the verdict and one line, from Verdict (data/Verdict.kt, the rules every platform shares) over the
// model's verified runs (GET benchmark/model). Then the sections against a typical unit, the server's other highlights, the
// duel when the run answered a challenge, what happened to the run, and the actions. A below-typical run says why from the
// app's own diagnosis (flags, Phone Health, the lost-speed check).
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
    onVerdict: ((Verdict.State) -> Unit)? = null,  // what the verdict on screen is, as it changes (the rating prompt asks on it)
    autoSend: Boolean = true,                 // finished runs go to the rankings by themselves (the status row says what will happen)
    onChangeSharing: (() -> Unit)? = null,    // the status row's "Change": the sharing setting on My phone
    modelStats: ModelStatsDto? = null         // the model's statistics when the caller has them already (render tests); null: asked from the server
) {
    val context = LocalContext.current
    val saved = record ?: history.firstOrNull { it.id == recordId }
    val run = remember(result, saved, osVersion) {
        if (result != null) ResultRun.of(result, saved, osVersion) else saved?.let { ResultRun.of(it) }
    } ?: return

    // the model's verified runs: asked again once the run is on the board (the stats then include it)
    val answer by produceState<Result<ModelStatsDto>?>(modelStats?.let { Result.success(it) }, deviceName, isNetworkConnected, onBoard) {
        if (modelStats == null && isNetworkConnected) value = runCatching { ApiClient.api.fetchModelStats(deviceName, 2) }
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

    // the one line under the verdict: the server's words or the median line; the longer sentence when there's no fair comparison
    val failed = isNetworkConnected && answer?.isFailure == true
    val line = when {
        failed -> "Couldn't reach our server to compare with other ${model}s."
        verdict.state in listOf(Verdict.State.NORMAL, Verdict.State.FASTEST, Verdict.State.BELOW) &&
            verdict.headline != com.example.thermohammer.data.Fmt.points(run.total) -> verdict.headline
        else -> resultSentence(verdict, model)
    }

    Column(Modifier.fillMaxSize().background(Forge.bg).clickable(remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, null) {}) {
        Box(Modifier.padding(horizontal = 14.dp, vertical = 4.dp)) {
            PushedHeader("Your result", onDismiss, KitIcons.back, "Back")
        }
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = Kit.screenPadding),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            // ── the verdict: the score inside its arc (where the run sits among the same model), the words, one line ──
            Column(Modifier.fillMaxWidth().mintGlow(250.dp, 130.dp, if (below) 0.07f else 0.20f), horizontalAlignment = Alignment.CenterHorizontally) {
                // the score never grows with the font scale: it is already the biggest thing on the screen
                val fs = LocalDensity.current.fontScale.coerceAtLeast(1f)
                val score: @Composable ColumnScope.() -> Unit = {
                    Text("%,d".fmt(run.total), style = Kit.display(62f / fs, tracking = -0.03f, lineHeight = 1.0f),
                        maxLines = 1, softWrap = false, textAlign = TextAlign.Center,
                        modifier = Modifier.semantics { heading(); contentDescription = "%,d points".fmt(run.total) })
                    Text("points", style = Kit.caption(16f, Forge.ink1))
                }
                val spread = stats?.total
                Spacer(Modifier.height(10.dp))
                if (spread != null && spread.median > 0 && verdict.others >= 1) {
                    val band = verdict.others >= Verdict.MIN_OTHERS
                    val scale = Verdict.scale(run.total, if (band) spread.p25 else spread.median, if (band) spread.best else maxOf(spread.median, run.total))
                    SpeedGauge(Verdict.position(run.total, scale), Verdict.position(spread.median, scale), below = below,
                        description = "This run %,d points; typical for this model %,d".fmt(run.total, spread.median), content = score)
                    Spacer(Modifier.height(16.dp))
                } else Column(Modifier.padding(top = 44.dp, bottom = 34.dp), horizontalAlignment = Alignment.CenterHorizontally, content = score)
                if (loading) Row(Modifier.heightIn(min = 40.dp), verticalAlignment = Alignment.CenterVertically) {
                    CircularProgressIndicator(Modifier.size(16.dp), color = Forge.mint, strokeWidth = 2.dp)
                    Spacer(Modifier.width(10.dp))
                    Text("Comparing with other ${model}s…", style = Kit.body(17f))
                } else {
                    if (verdict.pill != null) Text(resultPill(verdict), style = Kit.h1(30f), textAlign = TextAlign.Center)
                    Text(mintPercent(line, Forge.ink1, if (below) Forge.amber else Forge.teal), style = Kit.body(17f), textAlign = TextAlign.Center,
                        modifier = Modifier.padding(top = 5.dp, start = 4.dp, end = 4.dp))
                }
                // what the run recorded about itself is up here only when it hurt the score; else it is under "More about this run"
                if (conditionChips(run).any { it.second != ChipTone.PLAIN }) Text(conditionLine(run), style = Kit.body(15f, Forge.ink1),
                    textAlign = TextAlign.Center, modifier = Modifier.padding(top = 6.dp))
                Spacer(Modifier.height(10.dp))
            }

            // ── below typical: why ──
            if (below) WhySlower(run, health, onRetest, onFindLostSpeed)

            // ── the sections against a typical unit (or the 9,000 reference when nothing compares) ──
            Sections(run, stats, verdict, model)

            // ── the server's other highlights (one of them may already be the line above) ──
            val more = shownHighlights.filter { it.text?.trim() != line }.take(2)
            if (more.isNotEmpty()) KitCard(gap = 12.dp) {
                more.forEachIndexed { i, h ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        IconCircle(if (i == 0) KitIcons.star else KitIcons.arrow, Forge.teal)
                        Spacer(Modifier.width(14.dp))
                        Text(h.text.orEmpty(), style = Kit.caption(16f, Forge.ink0), modifier = Modifier.weight(1f))
                    }
                }
            }

            // ── the challenge it answered ──
            if (duel != null && onSendBack != null) com.example.thermohammer.ui.components.DuelBlock(duel, onSendBack)

            // ── what happened to the run, and everything else it offers ──
            KitCard(padding = 0.dp, gap = 0.dp) {
                RankStatus(run, isNetworkConnected, isSubmitting, onBoard, submitError, autoSend, onSubmit, onChangeSharing)
                RowDivider()
                ListRow(KitIcons.more, Forge.ink1, "More about this run", "Every test, report, phone check",
                    onClick = { showMore = !showMore }, chevron = if (showMore) KitIcons.up else KitIcons.down)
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
                        RowDivider()
                        Column(Modifier.padding(horizontal = 20.dp, vertical = 14.dp)) {
                            Text(conditionLine(run), style = Kit.body(14f))
                            Text("Scoring version ${run.version}", style = Kit.body(14f))
                        }
                    }
                }
            }
            if (showTests && result != null) BenchmarkTestDetails(result)
            if (onTurnOnUpdateNotice != null) KitCard(padding = 20.dp) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    IconCircle(KitIcons.update, Forge.ink1)
                    Spacer(Modifier.width(14.dp))
                    Text("Get a heads-up after system updates", style = Kit.title(16f), modifier = Modifier.weight(1f))
                    Spacer(Modifier.width(10.dp))
                    SmallAction("Turn on", onTurnOnUpdateNotice)
                }
            }

            // ── actions: one primary, See rankings; the second is the friend challenge (or the way to fix a slow run) ──
            Column(Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 20.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                PrimaryAction("See rankings", { onSeeRankings?.invoke() ?: onDismiss() })
                when {
                    below -> QuietAction("Fix and re-test", { onRetest?.invoke() ?: onDismiss() })
                    onShare != null -> QuietAction(if (onBoard && challengeable) "Challenge a friend" else "Share result",
                        { if (onBoard && challengeable) AppTelemetry.logChallengeSent("result"); onShare() })
                }
            }
        }
    }
}

/** The pill in plain words: the shared verdict's states, said the way the design says them. */
private fun resultPill(v: Verdict.Answer): String = when (v.state) {
    Verdict.State.NORMAL -> "Running normally"
    Verdict.State.FASTEST -> "Faster than most"
    Verdict.State.BELOW -> "Slower than usual"
    else -> v.pill.orEmpty()
}

/** One sentence under the score: what the verdict means for this phone. Only what the comparison really found. */
private fun resultSentence(v: Verdict.Answer, model: String): String = when (v.state) {
    Verdict.State.NORMAL -> "Nothing is wrong. Your phone scores like most $model phones."
    Verdict.State.FASTEST -> "Your phone is faster than most $model phones."
    Verdict.State.BELOW -> "This is below what most $model phones score. See why below."
    Verdict.State.FIRST -> "No other $model has been tested yet, so there is nothing to compare with."
    Verdict.State.FEW -> if (v.others == 1) "Only 1 other $model has been tested so far: too few for a fair comparison."
        else "Only ${v.others} other $model phones have been tested so far: too few for a fair comparison."
    Verdict.State.NONE -> v.note ?: "Compare with other ${model}s when you're online."
}

/** "Not charging · Battery saver on · Android 16": only what the run recorded, the ones that hurt the score in colour. */
@Composable
private fun conditionLine(run: ResultRun): androidx.compose.ui.text.AnnotatedString {
    val parts = conditionChips(run)
    return androidx.compose.ui.text.buildAnnotatedString {
        parts.forEachIndexed { i, (text, tone) ->
            if (i > 0) append(" · ")
            val c = when (tone) { ChipTone.ATTENTION -> Forge.amber; ChipTone.HEAT -> Forge.emberText; else -> null }
            if (c != null) withStyle(androidx.compose.ui.text.SpanStyle(color = c)) { append(text) } else append(text)
        }
    }
}

/**
 * What became of the run, as one row: in the rankings (with the way to change that), being added, waiting for a
 * connection, or not added, with a button to add this one run.
 */
@Composable
private fun RankStatus(run: ResultRun, online: Boolean, submitting: Boolean, onBoard: Boolean, error: String?,
                       autoSend: Boolean, onSubmit: () -> Unit, onChange: (() -> Unit)?) {
    val eligible = run.verified && run.version == BenchmarkScore.VERSION
    // why a run isn't going to the rankings
    val note = when {
        onBoard -> null
        !run.verified -> validityNote(run.validityFlags) + " Only tests run under normal conditions go to the rankings; this one stays on your phone."
        run.version != BenchmarkScore.VERSION -> "An older version of the speed test: it can't go to the rankings."
        else -> null
    }
    if (onBoard && onChange != null) {
        ListRow(KitIcons.check, Forge.teal, "Added to the rankings", "Tap to change", onChange)
        return
    }
    @Composable
    fun Line(icon: ImageVector?, tint: androidx.compose.ui.graphics.Color, title: String, sub: String? = null, end: (@Composable () -> Unit)? = null) =
        Row(Modifier.fillMaxWidth().heightIn(min = 68.dp).padding(horizontal = 20.dp, vertical = 11.dp), verticalAlignment = Alignment.CenterVertically) {
            if (icon != null) IconCircle(icon, tint)
            else Box(Modifier.size(40.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator(Modifier.size(24.dp), color = Forge.mint, strokeWidth = 2.5.dp) }
            Spacer(Modifier.width(14.dp))
            Column(Modifier.weight(1f)) {
                Text(title, style = Kit.title(17f))
                if (sub != null) Text(sub, style = Kit.body(15f))
            }
            if (end != null) { Spacer(Modifier.width(10.dp)); end() }
        }
    when {
        onBoard -> Line(KitIcons.check, Forge.teal, "Added to the rankings")
        submitting -> Line(null, Forge.teal, "Adding to the rankings…")
        !eligible -> Line(KitIcons.alert, Forge.amber, "Only on this phone", note)
        !online -> Line(KitIcons.cloud, Forge.ink1, if (autoSend) "Will be added when you are online" else "Not in the rankings: you are offline")
        else -> Line(KitIcons.rankings, Forge.ink1, "Not in the rankings", error?.let { "Couldn't add it: $it" }) {
            SmallAction(if (error != null) "Try again" else "Add it", onSubmit)
        }
    }
}

/** Only what the run recorded: its flags, the OS it ran on, the scoring version. Amber/ember when it hurt the score. */
private fun conditionChips(run: ResultRun): List<Pair<String, ChipTone>> = buildList {
    val f = run.validityFlags
    if (!run.verified) add("Not verified" to ChipTone.ATTENTION)
    // (no "started cool": the benchmark waits to cool as a courtesy and doesn't record whether it got there)
    if (f and (ValidityFlag.WARM_STARTED or ValidityFlag.COOLDOWN_TIMEOUT) != 0) add("Started warm" to ChipTone.HEAT)
    add(if (f and ValidityFlag.POWER_EVENT != 0) "Charger connected" to ChipTone.ATTENTION else "Not charging" to ChipTone.PLAIN)
    if (f and ValidityFlag.ENV_CAPPED != 0) add("Battery saver on" to ChipTone.ATTENTION)
    if (f and ValidityFlag.INTERFERENCE != 0) add("Busy in the background" to ChipTone.ATTENTION)
    if (f and ValidityFlag.TEST_PROBES != 0) add("Test build" to ChipTone.ATTENTION)
    run.osVersion?.let { add("Android $it" to ChipTone.PLAIN) }
}

@Composable
private fun Sections(run: ResultRun, stats: ModelStatsDto?, verdict: Verdict.Answer, model: String) {
    val names = listOf("CPU" to run.cpu, "MEM" to run.mem, "GPU" to run.gpu, "UX" to run.ux, "AI" to run.ai)
    val medians = stats?.sections.orEmpty()
    val compare = verdict.state != Verdict.State.FIRST && verdict.state != Verdict.State.NONE && medians.isNotEmpty()
    val top = maxOf(BenchmarkScore.REF_POINTS, names.maxOf { it.second })
    KitCard(padding = 20.dp, gap = 0.dp) {
        Row(Modifier.fillMaxWidth().padding(bottom = 2.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(if (compare) "Next to a typical $model" else "Each part", style = Kit.caption(15f, Forge.ink1), modifier = Modifier.weight(1f))
            if (!compare) Text("Full bar %,d".fmt(top), style = Kit.caption(15f, Forge.ink1))
        }
        names.forEachIndexed { i, (name, score) ->
            if (i > 0) RowDivider(0.dp)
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
    KitCard(padding = 20.dp) {
        Text("Why it's slower", style = Kit.caption(15f, Forge.ink1))
        if (causes.isEmpty()) {
            CauseRow(Cause(KitIcons.alert, "We couldn't spot a cause.", "Heat, a busy background app or wear can all slow a phone.",
                "Re-test", onRetest))
        } else causes.forEachIndexed { i, c -> if (i > 0) RowDivider(0.dp); CauseRow(c) }
        if (onFindLostSpeed != null && f and ValidityFlag.ENV_CAPPED == 0) {
            RowDivider(0.dp)
            CauseRow(Cause(KitIcons.bolt, "Check the power settings", "A 30-second check finds what holds the processor back.",
                "Check", onFindLostSpeed))
        }
    }
}

@Composable
private fun CauseRow(c: Cause) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        IconCircle(c.icon, Forge.amber)
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(c.title, style = Kit.title(16f))
            if (c.detail.isNotBlank()) Text(c.detail, style = Kit.body(15f))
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
