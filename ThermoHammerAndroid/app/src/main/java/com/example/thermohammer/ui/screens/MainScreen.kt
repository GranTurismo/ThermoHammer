package com.example.thermohammer.ui.screens

import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.provider.Settings
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.lifecycle.repeatOnLifecycle
import com.example.thermohammer.UpdateNoticeReceiver
import com.example.thermohammer.engine.BenchmarkScore
import com.example.thermohammer.engine.BenchmarkTest
import com.example.thermohammer.engine.RunKind
import com.example.thermohammer.engine.SpeedCheck
import com.example.thermohammer.engine.StressEngine
import com.example.thermohammer.engine.StressEngineFactory
import com.example.thermohammer.engine.StressMode
import com.example.thermohammer.engine.StressThreadingType
import com.example.thermohammer.engine.TestDuration
import com.example.thermohammer.data.AutoSend
import com.example.thermohammer.data.AutoSendAction
import com.example.thermohammer.data.AutoSendState
import com.example.thermohammer.data.AutoSendStore
import com.example.thermohammer.data.BenchmarkHistoryStore
import com.example.thermohammer.data.BenchmarkRecord
import com.example.thermohammer.data.BenchmarkUpdateImpact
import com.example.thermohammer.data.RunHistoryStore
import com.example.thermohammer.network.BenchmarkUpload
import com.example.thermohammer.data.CsvExport
import com.example.thermohammer.data.HealthMemoStore
import com.example.thermohammer.data.MyDeviceName
import com.example.thermohammer.data.MyRuns
import com.example.thermohammer.data.ReadyLine
import com.example.thermohammer.data.isComplete
import com.example.thermohammer.data.ReviewPolicy
import com.example.thermohammer.data.RunFacts
import com.example.thermohammer.data.RunRecord
import com.example.thermohammer.data.StressCurve
import com.example.thermohammer.data.Verdict
import com.example.thermohammer.telemetry.AppTelemetry
import com.example.thermohammer.ui.review.ReviewPrompt
import com.example.thermohammer.ui.share.RunCard
import com.example.thermohammer.ui.share.ShareSheet
import com.example.thermohammer.data.UpdateImpact
import com.example.thermohammer.network.submitHammer
import com.example.thermohammer.network.toWire
import com.example.thermohammer.ui.components.ThermalMonitoringPanel
import com.example.thermohammer.ui.components.ThermalXRayCard
import com.example.thermohammer.ui.kit.*
import com.example.thermohammer.ui.overlays.PhoneCheckFacts
import com.example.thermohammer.ui.theme.*
import com.example.thermohammer.data.Challenges
import com.example.thermohammer.data.ShareLinks
import com.example.thermohammer.data.UpdateNoticeStore
import com.example.thermohammer.network.ApiClient
import com.example.thermohammer.network.ChallengeSync
import com.example.thermohammer.network.DuelDto
import com.example.thermohammer.network.HighlightDto
import com.example.thermohammer.network.ModelStatsDto
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * What submitting a run brought back, for the run with [recordId] — kept for the session like the rank always was
 * (nothing of it is stored): its leaderboard id, rank and server total, the server's highlights, and the duel when it
 * answered a challenge.
 */
private data class BenchOutcome(
    val recordId: String,
    val serverId: Int,
    val rank: Int,
    val score: Int,
    val highlights: List<HighlightDto>,
    val duel: DuelDto?
)

/** The app: three tabs (Home, Rankings, My phone) and the screens pushed over them. */
@Composable
fun MainScreen() {
    val context = LocalContext.current
    val engine: StressEngine = viewModel(factory = StressEngineFactory(context))
    val state by engine.state.collectAsState()

    val isNetworkConnected = remember { mutableStateOf(checkNetwork(context)) }
    LaunchedEffect(Unit) {
        while (true) {
            isNetworkConnected.value = checkNetwork(context)
            kotlinx.coroutines.delay(3000)
        }
    }

    // Thermal state polling supplements the listener (dedup inside engine)
    LaunchedEffect(state.isRunning) {
        if (state.isRunning) {
            while (state.isRunning) {
                engine.setThermalState(engine.getThermalStateFromSystem())
                kotlinx.coroutines.delay(5000)
            }
        }
    }

    // ── Challenges: a pending one's run is fetched as soon as there is a connection; each one opened (link, install,
    // board) brings Home forward, where its card is
    val pendingChallenge by ChallengeSync.pending.collectAsState()
    val challengeOpponentMissing = pendingChallenge != null && pendingChallenge?.opponent == null
    LaunchedEffect(pendingChallenge?.runId, challengeOpponentMissing, isNetworkConnected.value) {
        if (challengeOpponentMissing && isNetworkConnected.value) ChallengeSync.fetchOpponent(context)
    }
    val challengesOpened by ChallengeSync.opened.collectAsState()

    // the welcome: on first launch, and whenever Home's help button asks for it
    val welcomePrefs = remember { context.getSharedPreferences("welcome", Context.MODE_PRIVATE) }
    var showWelcome by remember { mutableStateOf(!welcomePrefs.getBoolean("seen", false)) }

    CompositionLocalProvider(LocalShowIntro provides { showWelcome = true }) {
        Box(Modifier.fillMaxSize().background(Forge.bg)) {
            AppHost(engine, isNetworkConnected.value, challengesOpened)
            AnimatedVisibility(showWelcome && !state.isRunning, enter = fadeIn(tween(400)),
                exit = fadeOut(tween(350)) + scaleOut(tween(350), targetScale = 1.04f)) {
                WelcomeScreen(onDone = {
                    welcomePrefs.edit().putBoolean("seen", true).apply()
                    showWelcome = false
                })
            }
        }
    }
}

@Composable
private fun AppHost(engine: StressEngine, isNetworkConnected: Boolean, challengesOpened: Int) {
    val state by engine.state.collectAsState()
    val context = LocalContext.current
    val coroutineScope = rememberCoroutineScope()
    val haptics = rememberThermoHaptics()
    val uriHandler = androidx.compose.ui.platform.LocalUriHandler.current
    val showIntro = LocalShowIntro.current

    // ── Where the app is: the tab, the Rankings board (0 benchmark · 1 stress), the run the next start is for ──
    var tab by remember { mutableIntStateOf(0) }
    var board by remember { mutableIntStateOf(0) }
    LaunchedEffect(challengesOpened) { if (challengesOpened > 0) tab = 0 }
    LaunchedEffect(state.isRunning) { if (state.isRunning) tab = 0 }
    var selectedDuration by remember { mutableStateOf(TestDuration.MINUTES_5) }
    var selectedThreadingType by remember { mutableStateOf(StressThreadingType.MULTI) }
    var selectedMode by remember { mutableStateOf(StressMode.CPU) }
    var selectedKind by remember { mutableStateOf(RunKind.BENCHMARK) }

    var showStressSetup by remember { mutableStateOf(false) }
    var showPreTest by remember { mutableStateOf(false) }
    // test builds: the benchmark sections to run (the checklist's picker); every section by default
    var benchSections by remember { mutableStateOf(com.example.thermohammer.engine.BenchSection.entries.toSet()) }
    var preflightReport by remember { mutableStateOf<com.example.thermohammer.engine.PreflightReport?>(null) }
    var preflightChecking by remember { mutableStateOf(false) }

    // Overlay states
    var showSummary by remember { mutableStateOf(false) }
    var showBackgroundAborted by remember { mutableStateOf(false) }
    var showManualCancelled by remember { mutableStateOf(false) }
    var showServerInit by remember { mutableStateOf(false) }
    var showServerError by remember { mutableStateOf(false) }
    var serverErrorMsg by remember { mutableStateOf("") }
    var isSubmitting by remember { mutableStateOf(false) }
    var submitSuccess by remember { mutableStateOf<String?>(null) }
    var submitError by remember { mutableStateOf<String?>(null) }
    var currentPendingResultId by remember { mutableStateOf<String?>(null) }
    var stressSaveJob by remember { mutableStateOf<Job?>(null) }    // the verdict's run being written (pending result + history)
    var stressSaved by remember { mutableStateOf(false) }           // …and it is written: safe to send by itself
    var stressServerId by remember { mutableStateOf<Int?>(null) }   // the verdict's run on the leaderboard (X-Run-Id)
    var showConnectionRequest by remember { mutableStateOf(false) }
    var showComparison by remember { mutableStateOf(false) }
    var showSpeedCheck by remember { mutableStateOf(false) }          // FIND MY LOST SPEED
    var presentCard by remember { mutableStateOf<RunCard?>(null) }    // PRESENT: full screen, its own window
    var showPhoneCheck by remember { mutableStateOf(false) }          // the phone check (verified health certificate)
    var phoneCheckId by remember { mutableStateOf<String?>(null) }    // …of this saved run; null: none qualifies yet
    var openRecordId by remember { mutableStateOf<String?>(null) }    // a saved run's result (Home's Details, My phone)
    var showTests by remember { mutableStateOf(false) }               // what the benchmark runs
    var showSensors by remember { mutableStateOf(false) }             // live sensors

    // ── Benchmark: result, local history, submission ──
    var showBenchResult by remember { mutableStateOf(false) }
    var benchErrorMsg by remember { mutableStateOf<String?>(null) }
    var benchSubmitting by remember { mutableStateOf(false) }
    var benchSubmittingId by remember { mutableStateOf<String?>(null) }
    var benchSubmitMsg by remember { mutableStateOf<String?>(null) }
    var benchSubmitErr by remember { mutableStateOf<String?>(null) }
    var benchErrId by remember { mutableStateOf<String?>(null) }              // the run benchSubmitErr is about
    var benchOutcome by remember { mutableStateOf<BenchOutcome?>(null) }       // the last submit's answer, this session
    var benchRecordId by remember { mutableStateOf<String?>(null) }
    var shownVerdict by remember { mutableStateOf(Verdict.State.NONE) }        // what the result on screen says about the run

    val store = remember { com.example.thermohammer.data.PendingResultStore(context) }
    var pendingCount by remember { mutableIntStateOf(0) }

    // ── Update impact: this phone compared with itself across an OS update ──
    val historyStore = remember { RunHistoryStore(context) }
    val benchStore = remember { BenchmarkHistoryStore(context) }
    // Test 3 needs Vulkan ray tracing — probed once off the main thread (creates a Vulkan instance)
    var rtProblem by remember { mutableStateOf<String?>(null) }
    var rtChecked by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        rtProblem = withContext(Dispatchers.Default) { engine.rayTracingSkipReason() }
        rtChecked = true
    }
    // every kept run (My phone's notes count the older versions); the current version's are the ones that compare
    var benchAll by remember { mutableStateOf<List<BenchmarkRecord>>(emptyList()) }
    val benchRecords = remember(benchAll) { benchAll.filter { it.version == BenchmarkScore.VERSION } }
    suspend fun reloadRecords() { benchAll = withContext(Dispatchers.IO) { benchStore.all() } }
    LaunchedEffect(Unit) { reloadRecords() }
    // this phone's cores, clock and RAM: read once off the main thread, early enough that a finished test already finds them
    var phoneSpecs by remember { mutableStateOf<com.example.thermohammer.data.DeviceSpecs?>(null) }
    LaunchedEffect(Unit) { phoneSpecs = com.example.thermohammer.data.DeviceSpecsReader.load(context) }
    val myHistory = remember(benchAll) { MyRuns.build(benchAll, BenchmarkRecord.thisDeviceModel()) }

    // ── The model's verified runs (Home's last check, the phone check): asked again after a submit ──
    var statsTick by remember { mutableIntStateOf(0) }
    var modelStats by remember { mutableStateOf<ModelStatsDto?>(null) }
    var statsAsked by remember { mutableStateOf(false) }
    LaunchedEffect(isNetworkConnected, statsTick) {
        if (!isNetworkConnected) return@LaunchedEffect
        runCatching { ApiClient.api.fetchModelStats(engine.getDeviceModel(), 2) }.getOrNull()?.let {
            modelStats = it
            MyDeviceName.remember(context, it.deviceModel)
        }
        statsAsked = true
    }
    val deviceName = remember(modelStats) { MyDeviceName.get(context) }
    // Home's title: never a raw code before the server has named the phone (the maker, and the code in the line under it)
    val homeTitle = remember(modelStats) { MyDeviceName.shown(context) }

    fun submitBenchmark(record: BenchmarkRecord) {
        benchSubmitting = true; benchSubmitErr = null; benchSubmittingId = record.id; benchErrId = record.id
        coroutineScope.launch {
            val onScreen = showBenchResult || openRecordId == record.id || showPhoneCheck
            try {
                // a pending challenge rides along (challengeOf) with a run made since it arrived; a failed submit leaves it pending
                val challengeOf = ChallengeSync.challengeOf(context, record.timestamp)
                val res = BenchmarkUpload.submit(context, record, engine.getSocModel(), challengeOf)
                // the server's id: the run's share link and certificate (SITE/run/{id}/, SITE/cert/{id}/)
                withContext(Dispatchers.IO) { benchStore.markSubmitted(record.id, res.id) }
                reloadRecords()
                benchSubmitMsg = "SUBMITTED · RANK #${res.rank}"
                benchOutcome = BenchOutcome(record.id, res.id, res.rank, res.score,
                    res.highlights.orEmpty().filter { !it.text.isNullOrBlank() }, res.duel)
                res.duel?.let { ChallengeSync.answered(context, it) }
                statsTick++
                if (!onScreen) Toast.makeText(context, "Added to the rankings: #${res.rank}" +
                    (res.duel?.headline?.let { ". $it" } ?: ""), Toast.LENGTH_SHORT).show()
            } catch (e: Exception) {
                benchSubmitErr = e.message ?: "Submission failed"
                if (!onScreen && tab != 2) Toast.makeText(context, "Submit failed: $benchSubmitErr", Toast.LENGTH_SHORT).show()
            }
            benchSubmitting = false; benchSubmittingId = null
        }
    }
    // ── Share / present: the finished run on screen as a card (ui/share) ──
    var stressRunAt by remember { mutableLongStateOf(0L) }                 // when the verdict's run ended
    fun benchRecordOnScreen(): BenchmarkRecord? = benchRecords.firstOrNull { it.id == benchRecordId }

    /** "Send it back" after answering a challenge: the duel as text for a friend, which hands the challenge on. */
    fun sendDuelBack(o: BenchOutcome, d: DuelDto) {
        AppTelemetry.logChallengeSent("duel")
        ShareSheet.shareText(context, ShareLinks.duelText(MyDeviceName.get(context), d.opponent?.deviceModel?.trim().orEmpty(),
            o.score, d.opponent?.totalScore ?: 0, d.won, ShareLinks.runUrl(o.serverId)))
    }

    // ── Auto-send: a finished run goes to the rankings by itself (AutoSend), unless My phone's switch was turned off. No
    // question: a phone that never touched the switch sends. Each run is decided once, so a failed send is never retried
    // in a loop — the button says "Try again", as with a manual send. ──
    val autoSendStore = remember { AutoSendStore(context) }
    var autoSend by remember { mutableStateOf(autoSendStore.state) }
    var autoSendDecided by remember { mutableStateOf<String?>(null) }          // the run auto-send already acted on
    fun setAutoSend(next: AutoSendState) { autoSendStore.state = next; autoSend = next }
    LaunchedEffect(showBenchResult, benchRecordId, benchAll, isNetworkConnected) {
        if (!showBenchResult) return@LaunchedEffect
        val rec = benchRecordOnScreen()
        if (rec == null || rec.id == autoSendDecided) return@LaunchedEffect
        val eligible = AutoSend.eligible(verified = rec.validityFlags == 0, complete = rec.isComplete,
            currentVersion = rec.version == BenchmarkScore.VERSION, online = isNetworkConnected)
        val alreadySent = rec.submitted || benchOutcome?.recordId == rec.id
        when (AutoSend.decide(autoSend, eligible, alreadySent, releaseBuild = com.example.thermohammer.TestBuild.AUTO_SEND)) {
            AutoSendAction.SEND -> { autoSendDecided = rec.id; submitBenchmark(rec) }
            AutoSendAction.NONE -> Unit
        }
    }

    // ── The stress verdict's run: the same submit as its button, and the same gate (AutoSend.decide). The pending result is
    // written on another thread while the verdict slides in, so the send waits for that save (and never starts before it
    // finished, stressSaved): a send that got ahead of it would leave a run that is already on the board in "Unsent stress
    // tests", to be sent a second time. Once per run (stressAutoSendDecided); a failed send shows "Try again". ──
    fun submitStress() {
        if (isSubmitting) return
        // what the verdict shows, read now: closing the result resets the engine while the send is still on its way
        val s = state
        val stamps = s.recordedStamps
        val card = s.scorecard
        val saving = stressSaveJob
        isSubmitting = true; submitError = null
        coroutineScope.launch {
            try {
                saving?.join()
                val pendingId = currentPendingResultId          // this run's, now that its save is done
                val durationType = when (s.testDuration) {
                    TestDuration.MINUTES_5 -> 0; TestDuration.MINUTES_15 -> 1; TestDuration.MINUTES_30 -> 2
                }
                val session = com.example.thermohammer.network.ApiClient.api.createSession()
                val specs = com.example.thermohammer.data.DeviceSpecsReader.load(context)
                val wireStamps = stamps.toWire()
                val hash = com.example.thermohammer.network.ThermoHasher.computeHash(session.encryptionKey, wireStamps)
                val metaCanonical = "v2|$durationType|${s.testThreadingType.value}|${android.os.Build.MANUFACTURER.replaceFirstChar { it.uppercaseChar() }}|${engine.getDeviceModel()}|${engine.getAndroidVersion()}|${card?.baselineIps?.toLong() ?: 0L}|${"%.4f".format(java.util.Locale.US, card?.deliveredCapacity ?: 0f)}|${card?.validityFlags ?: 0}"
                val hashV2 = com.example.thermohammer.network.ThermoHasher.computeHashV2(session.encryptionKey, metaCanonical, wireStamps)
                val payload = com.example.thermohammer.network.HammerPayload(
                    stamps = wireStamps, type = durationType,
                    testThreadingType = s.testThreadingType.value,
                    deviceManufacturer = android.os.Build.MANUFACTURER.replaceFirstChar { it.uppercaseChar() },
                    deviceModel = engine.getDeviceModel(), os = 2,
                    osVersion = engine.getAndroidVersion(),
                    osBuild = engine.getOsBuild().ifBlank { null },
                    securityPatch = engine.getSecurityPatch().ifBlank { null },
                    specs = specs,
                    sessionId = session.id, hash = hash,
                    schemaVersion = 2,
                    baselineScore = card?.baselineIps?.toLong(),
                    deliveredCapacity = card?.deliveredCapacity?.toDouble(),
                    sustainedRatio = card?.sustainedRatio?.toDouble(),
                    throttleOnsetSec = card?.throttleOnsetSec,
                    confidence = card?.confidence,
                    validityFlags = card?.validityFlags,
                    socModel = engine.getSocModel(),
                    clusterTopology = engine.topology.describe(),
                    governor = engine.governor,
                    hashV2 = hashV2,
                    stressMode = s.stressMode.value,
                    gpuBaselineFps = card?.gpuBaselineFps,
                    gpuDeliveredCapacity = card?.gpuDeliveredCapacity?.toDouble(),
                    gpuSustainedRatio = card?.gpuSustainedRatio?.toDouble(),
                    gpuName = card?.gpuName?.ifEmpty { null }
                )
                val runId = com.example.thermohammer.network.ApiClient.api.submitHammer(payload)
                stressServerId = runId

                pendingId?.let { pid ->
                    withContext(Dispatchers.IO) {
                        com.example.thermohammer.data.PendingResultStore(context).deleteResult(pid)
                        // the server's id: the run's share link (SITE/stress/{id}/)
                        if (runId != null) historyStore.setServerId(pid, runId)
                    }
                }
                isSubmitting = false; submitSuccess = "SUBMITTED TO LEADERBOARD!"
            } catch (e: Exception) {
                isSubmitting = false; submitError = e.message ?: "Submission failed"
            }
        }
    }
    var stressAutoSendDecided by remember { mutableStateOf<String?>(null) }   // the run auto-send already acted on
    LaunchedEffect(showSummary, stressSaved, isNetworkConnected) {
        if (!showSummary) return@LaunchedEffect
        val pid = currentPendingResultId
        if (pid == null || pid == stressAutoSendDecided) return@LaunchedEffect
        val eligible = AutoSend.eligibleStress(verified = state.scorecard?.isVerified == true, saved = stressSaved,
            online = isNetworkConnected)
        val alreadySent = submitSuccess != null || isSubmitting || stressServerId != null
        when (AutoSend.decide(autoSend, eligible, alreadySent, releaseBuild = com.example.thermohammer.TestBuild.AUTO_SEND)) {
            AutoSendAction.SEND -> { stressAutoSendDecided = pid; submitStress() }
            AutoSendAction.NONE -> Unit
        }
    }

    /** A finished run's full text report, dated with the run's own time (what COPY REPORT gives, and My phone keeps). */
    fun benchReportText(result: com.example.thermohammer.engine.BenchmarkResult, at: Long): String =
        com.example.thermohammer.engine.BenchmarkReport.text(
            result, engine.getDeviceModel(), "${engine.getAndroidVersion()} (${engine.getOsBuild()})",
            engine.getSocModel().ifBlank { "?" }, appBuildLabel(context),
            java.text.SimpleDateFormat("yyyy-MM-dd HH:mm", java.util.Locale.US).format(java.util.Date(at)))
    /** The verdict pill for the image and Present, as the result screen words it; none without the model's stats. */
    fun pillFor(total: Int, onBoard: Boolean): com.example.thermohammer.data.Verdict.Answer? = modelStats?.let {
        com.example.thermohammer.data.Verdict.of(total, it.deviceModel.ifBlank { deviceName },
            com.example.thermohammer.data.Verdict.Stats(it.runs, it.total?.median, it.total?.p25, it.total?.p75, it.total?.best), onBoard)
    }
    fun benchCard(result: com.example.thermohammer.engine.BenchmarkResult): RunCard.Benchmark {
        val rec = benchRecordOnScreen()
        val outcome = benchOutcome?.takeIf { it.recordId == rec?.id }
        val v = pillFor(result.total, rec?.serverId != null && result.isVerified)
        return RunCard.ownBenchmark(result, MyDeviceName.get(context), engine.getAndroidVersion(),
            engine.getSocModel().ifBlank { null }, rec?.timestamp ?: System.currentTimeMillis(), rec?.serverId,
            rank = outcome?.rank, highlight = outcome?.highlights?.firstOrNull()?.inlineText, pill = v?.pill, pillTone = v?.tone)
    }
    fun recordCard(rec: BenchmarkRecord): RunCard.Benchmark {
        val outcome = benchOutcome?.takeIf { it.recordId == rec.id }
        val v = pillFor(rec.score, rec.serverId != null && rec.validityFlags == 0)
        return RunCard.ownRecord(rec, MyDeviceName.get(context), engine.getAndroidVersion(), engine.getSocModel().ifBlank { null },
            rank = outcome?.rank, highlight = outcome?.highlights?.firstOrNull()?.inlineText, pill = v?.pill, pillTone = v?.tone)
    }
    fun stressCard(): RunCard.Stress? {
        val card = state.scorecard ?: return null
        return RunCard.ownStress(MyDeviceName.get(context), engine.getAndroidVersion(), engine.getSocModel().ifBlank { null },
            stressRunAt.takeIf { it > 0 } ?: System.currentTimeMillis(), stressServerId, card.isVerified,
            card.deliveredCapacity.toDouble(), durationTypeOf(state.testDuration), state.stressMode.value,
            state.testThreadingType.value, state.recordedStamps, card.baselineIps, card.throttleOnsetSec)
    }
    fun copyReport(text: String) {
        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
        cm.setPrimaryClip(android.content.ClipData.newPlainText("ThermoHammer speed test report", text))
        Toast.makeText(context, "Report copied — paste it anywhere", Toast.LENGTH_SHORT).show()
    }

    // ── Closing a finished run's result: the moment the app may ask for a store rating (ReviewPolicy has the limits) ──
    fun closeBenchResult() {
        val result = state.benchResult
        // asked only after good news on screen: a good place for the model, a "Faster than N%" line or a won duel
        val outcome = benchOutcome?.takeIf { it.recordId == benchRecordId }
        val pleased = ReviewPolicy.pleased(shownVerdict,
            ReviewPolicy.parseFasterThan(outcome?.highlights.orEmpty().map { it.text }), outcome?.duel?.won)
        showBenchResult = false; engine.resetTestResult()
        if (result != null) ReviewPrompt.onResultClosed(context as? android.app.Activity, result.isVerified, result.isComplete, pleased)
    }
    // a stress test has no verdict, no "faster than" line and no duel to be pleased with, so it never asks for a rating
    fun closeSummary() {
        showSummary = false; engine.resetTestResult()
    }

    var historyTick by remember { mutableIntStateOf(0) }
    var updateInsight by remember { mutableStateOf<UpdateImpact.Insight?>(null) }
    var latestStress by remember { mutableStateOf<RunRecord?>(null) }     // the phone check's sustained speed
    LaunchedEffect(historyTick) {
        val all = withContext(Dispatchers.IO) { historyStore.all() }
        updateInsight = withContext(Dispatchers.IO) {
            UpdateImpact.insight(
                history = all,
                deviceModel = engine.getDeviceModel(),
                osVersion = engine.getAndroidVersion(),
                osBuild = engine.getOsBuild().ifBlank { null },
                securityPatch = engine.getSecurityPatch().ifBlank { null }
            )?.takeUnless { historyStore.isDismissed(it) }
        }
        latestStress = all.filter { it.deviceModel == engine.getDeviceModel() && UpdateImpact.isComparable(it) }
            .maxByOrNull { it.timestamp }
    }

    // ── "Android updated" notifications (UpdateNoticeReceiver): Android 13+ asks first — offered once after an upload,
    // and any time from My phone's switch ──
    val noticeStore = remember { UpdateNoticeStore(context) }
    var noticeAsked by remember { mutableStateOf(noticeStore.permissionAsked) }
    var resumeTick by remember { mutableIntStateOf(0) }
    val noticePermission = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.RequestPermission()) { resumeTick++ }
    fun offerUpdateNotice(): Boolean = android.os.Build.VERSION.SDK_INT >= 33 && !noticeAsked &&
        androidx.core.content.ContextCompat.checkSelfPermission(context, android.Manifest.permission.POST_NOTIFICATIONS) !=
            android.content.pm.PackageManager.PERMISSION_GRANTED

    // ── Challenges on Home: the pending one, and who took this phone's — asked at start and whenever the app comes back
    // (ChallengeSync spaces the requests) ──
    val pendingChallenge by ChallengeSync.pending.collectAsState()
    val challengeAnswers by ChallengeSync.answers.collectAsState()
    val lifecycleOwner = androidx.lifecycle.compose.LocalLifecycleOwner.current
    LaunchedEffect(lifecycleOwner, isNetworkConnected) {
        if (!isNetworkConnected) return@LaunchedEffect
        lifecycleOwner.repeatOnLifecycle(androidx.lifecycle.Lifecycle.State.RESUMED) { ChallengeSync.checkAnswers(context) }
    }
    LaunchedEffect(lifecycleOwner) {
        lifecycleOwner.repeatOnLifecycle(androidx.lifecycle.Lifecycle.State.RESUMED) { resumeTick++ }
    }
    val notifyOn = remember(resumeTick, noticeAsked) { UpdateNoticeReceiver.canNotify(context) }

    // ── Update impact, benchmark side: this phone's benchmark runs across an OS update ──
    var benchUpdate by remember { mutableStateOf<BenchmarkUpdateImpact.Insight?>(null) }     // Home's notice (dismissable)
    var benchImpact by remember { mutableStateOf<BenchmarkUpdateImpact.Insight?>(null) }     // My phone's card (always)
    var benchUpdateTick by remember { mutableIntStateOf(0) }
    LaunchedEffect(benchRecords, benchUpdateTick) {
        benchImpact = withContext(Dispatchers.IO) {
            BenchmarkUpdateImpact.insight(benchRecords, BenchmarkRecord.thisDeviceModel(), engine.getAndroidVersion(),
                engine.getOsBuild().ifBlank { null })
        }
        benchUpdate = benchImpact?.takeUnless { benchStore.isDismissed(it.dismissKey) }
    }

    // ── The Test screen's one sentence: is the phone ready (read every few seconds while that screen is up) ──
    var ready by remember { mutableStateOf<ReadyLine.Line?>(null) }
    LaunchedEffect(tab, state.isRunning, resumeTick) {
        if (tab != 0 || state.isRunning) return@LaunchedEffect
        while (true) {
            ready = withContext(Dispatchers.IO) {
                val batt = com.example.thermohammer.engine.StressProbes.battery(context)
                val temp = com.example.thermohammer.engine.StressProbes.cpuAdjacentTemp(com.example.thermohammer.engine.StressProbes.readThermalZones())
                    ?: batt.tempC.takeIf { it > 0f }
                ReadyLine.of(temp, batt.charging, batt.level.takeIf { it > 0 }, engine.isBatterySaverOn(), engine.isCellularActive())
            }
            kotlinx.coroutines.delay(4000)
        }
    }

    // ── Live pre-flight verification — while the checklist is open, gates re-run continuously so a fix (unplug the
    // charger, wait for idle) flips the row in place. Keeps the last good report on error.
    LaunchedEffect(showPreTest) {
        while (showPreTest) {
            if (preflightReport == null) preflightChecking = true
            try {
                preflightReport = engine.runPreflight(benchmark = selectedKind == RunKind.BENCHMARK)
            } catch (_: Exception) { /* keep last good report */ }
            preflightChecking = false
            kotlinx.coroutines.delay(1500)
        }
    }
    fun openPreflight(kind: RunKind) {
        selectedKind = kind
        preflightReport = null
        showPreTest = true
    }
    fun startBenchmarkFlow() = openPreflight(RunKind.BENCHMARK)
    /** The phone check opens on the newest complete, verified run of this phone; without one it says what it needs. */
    fun openPhoneCheck(recordId: String? = null) {
        phoneCheckId = recordId ?: myHistory.rows.firstOrNull { it.record.validityFlags == 0 && it.record.isComplete }?.record?.id
        showPhoneCheck = true
    }

    // ── Back stack: overlays → another tab → run guard → double-tap exit. Registered before the tabs, so a tab's own
    // back (Rankings' run detail) comes first while it is open ──
    val anyOverlay = showPreTest || showSummary || showConnectionRequest || showComparison ||
            showBackgroundAborted || showManualCancelled || showServerInit || showServerError ||
            showBenchResult || benchErrorMsg != null || showSpeedCheck || showPhoneCheck || openRecordId != null ||
            showStressSetup || showTests || showSensors
    BackHandler(enabled = state.isRunning && !anyOverlay) {
        Toast.makeText(context, "Run in progress — tap Stop to end it", Toast.LENGTH_SHORT).show()
    }
    var lastBackAt by remember { mutableLongStateOf(0L) }
    BackHandler(enabled = !state.isRunning && !anyOverlay && tab == 0) {
        val now = System.currentTimeMillis()
        if (now - lastBackAt < 1800L) (context as? android.app.Activity)?.finish()
        else {
            lastBackAt = now
            Toast.makeText(context, "Press back again to exit", Toast.LENGTH_SHORT).show()
        }
    }
    BackHandler(enabled = !state.isRunning && !anyOverlay && tab != 0) { tab = 0 }
    BackHandler(enabled = anyOverlay) {
        when {
            showSpeedCheck -> showSpeedCheck = false          // on top of everything; closing stops a check
            showPhoneCheck -> showPhoneCheck = false
            showTests -> showTests = false
            showSensors -> showSensors = false
            openRecordId != null -> openRecordId = null
            showBenchResult -> closeBenchResult()
            benchErrorMsg != null -> { benchErrorMsg = null; engine.resetTestResult() }
            showSummary -> closeSummary()
            showConnectionRequest -> showConnectionRequest = false
            showComparison -> showComparison = false
            showBackgroundAborted -> { showBackgroundAborted = false; engine.resetTestResult() }
            showManualCancelled -> { showManualCancelled = false; engine.resetTestResult() }
            showServerError -> showServerError = false
            showPreTest -> showPreTest = false
            showStressSetup -> showStressSetup = false
            else -> Unit // server-init is transient — swallow
        }
    }

    DisposableEffect(Unit) {
        onDispose {
            if (state.wasCompleted || state.wasCancelledByBackground || state.elapsedSeconds > 0) {
                engine.resetTestResult()
            }
        }
    }

    LaunchedEffect(showSummary, state.isRunning, tab) {
        pendingCount = withContext(Dispatchers.IO) { store.getAllResults().size }
    }

    // ── Haptics: thud on confirmed onset, seal on verdict — no per-stamp tick ──
    var lastStampCount by remember { mutableIntStateOf(0) }
    var onsetFired by remember { mutableStateOf(false) }
    LaunchedEffect(state.recordedStamps.size) {
        if (state.recordedStamps.size > lastStampCount) {
            lastStampCount = state.recordedStamps.size
            // Onset detection — first stamp <90% of baseline (single-fire)
            val b = state.baselineIps
            val s = state.recordedStamps.lastOrNull()
            if (!onsetFired && b > 0 && s != null && s.ipsTotal < b * 0.9) {
                onsetFired = true
                haptics.onset()
            }
        }
    }
    LaunchedEffect(state.isRunning) {
        if (state.isRunning) { lastStampCount = 0; onsetFired = false }
    }
    LaunchedEffect(state.wasCompleted) {
        if (state.wasCompleted) {
            if (state.scorecard?.isVerified == true) haptics.confirmed() else haptics.rejected()
        }
    }

    LaunchedEffect(state.isRunning) {
        if (!state.isRunning && state.elapsedSeconds > 0 && state.runKind == RunKind.BENCHMARK) {
            val result = state.benchResult
            when {
                state.wasCompleted && result != null -> {
                    val record = BenchmarkRecord.of(result, java.util.UUID.randomUUID().toString(), System.currentTimeMillis())
                    val reportText = benchReportText(result, record.timestamp)
                    withContext(Dispatchers.IO) {
                        // a partial run (test builds) isn't a score of this phone: its report is kept, not its numbers
                        if (result.only == null) benchStore.add(record)
                        // its full report, for Copy report later (the history keeps only the numbers)
                        com.example.thermohammer.data.BenchmarkReportStore(context)
                            .save(record.id, reportText, benchStore.all().map { it.id }.toSet(), record.score, record.timestamp)
                    }
                    reloadRecords()
                    benchRecordId = record.id
                    benchSubmitting = false; benchSubmitMsg = null; benchSubmitErr = null; showPhoneCheck = false
                    openRecordId = null
                    shownVerdict = Verdict.State.NONE
                    showBenchResult = true
                }
                state.benchError != null -> benchErrorMsg = state.benchError
                state.wasCancelledByBackground -> showBackgroundAborted = true
                else -> showManualCancelled = true
            }
            return@LaunchedEffect
        }
        if (!state.isRunning && state.elapsedSeconds > 0) {
            isSubmitting = false; submitSuccess = null; submitError = null; stressServerId = null
            // the last run's save must not pass for this one's: the send (button or by itself) waits for stressSaveJob
            currentPendingResultId = null; stressSaved = false; stressSaveJob = null
            stressRunAt = System.currentTimeMillis()
            if (state.wasCompleted) {
                // Automatically save run to pending results in background thread!
                stressSaveJob = coroutineScope.launch(Dispatchers.IO) {
                    try {
                        val stamps = state.recordedStamps
                        val card = state.scorecard
                        val finalStab = card?.deliveredCapacity
                            ?: state.chartPoints.lastOrNull()?.score
                            ?: state.overallStability

                        val minStab = card?.minSustained
                            ?: state.chartPoints.minOfOrNull { it.score }
                            ?: state.overallStability
                        val worstThermal = state.thermalEvents.maxByOrNull { it.state.ordinal }?.state ?: com.example.thermohammer.engine.ThermalState.NOMINAL
                        val durationType = when (state.testDuration) {
                            TestDuration.MINUTES_5 -> 0; TestDuration.MINUTES_15 -> 1; TestDuration.MINUTES_30 -> 2
                        }
                        val pending = com.example.thermohammer.data.PendingTestResult(
                            id = java.util.UUID.randomUUID().toString(),
                            timestamp = System.currentTimeMillis(),
                            durationSeconds = state.elapsedSeconds,
                            testDurationType = durationType,
                            testThreadingType = state.testThreadingType.value,
                            minStability = minStab,
                            finalStability = finalStab,
                            worstThermalState = worstThermal.ordinal,
                            stamps = stamps,
                            deviceModel = engine.getDeviceModel(),
                            deviceManufacturer = android.os.Build.MANUFACTURER.replaceFirstChar { it.uppercaseChar() },
                            osVersion = engine.getAndroidVersion(),
                            osBuild = engine.getOsBuild().ifBlank { null },
                            securityPatch = engine.getSecurityPatch().ifBlank { null },
                            sessionId = 0,
                            encryptionKey = "",
                            initialBatteryLevel = state.initialBatteryLevel,
                            finalBatteryLevel = state.finalBatteryLevel,
                            initialBatteryTemp = state.initialBatteryTemp,
                            finalBatteryTemp = state.finalBatteryTemp,
                            schemaVersion = 2,
                            baselineScore = card?.baselineIps?.toLong() ?: 0L,
                            sustainedRatio = card?.sustainedRatio ?: 0f,
                            deliveredCapacity = card?.deliveredCapacity ?: 0f,
                            throttleOnsetSec = card?.throttleOnsetSec ?: -1,
                            timeInThrottlePct = card?.timeInThrottlePct ?: 0f,
                            perfPerWatt = card?.perfPerWatt ?: 0f,
                            thermalEfficiency = card?.thermalEfficiency ?: 0f,
                            confidence = card?.confidence ?: 0,
                            validityFlags = card?.validityFlags ?: 0,
                            socModel = engine.getSocModel(),
                            clusterTopology = engine.topology.describe(),
                            governor = engine.governor,
                            stressMode = state.stressMode.value,
                            gpuBaselineFps = card?.gpuBaselineFps ?: 0.0,
                            gpuDeliveredCapacity = card?.gpuDeliveredCapacity ?: 0f,
                            gpuSustainedRatio = card?.gpuSustainedRatio ?: 0f,
                            gpuName = card?.gpuName ?: "",
                            specs = com.example.thermohammer.data.DeviceSpecsReader.get(context)
                        )
                        com.example.thermohammer.data.PendingResultStore(context).saveResult(pending)
                        currentPendingResultId = pending.id

                        // Local history for the before/after-update comparison (never uploaded).
                        if (card != null) {
                            historyStore.add(RunRecord(
                                id = pending.id,
                                timestamp = pending.timestamp,
                                deviceModel = pending.deviceModel,
                                osVersion = pending.osVersion,
                                osBuild = pending.osBuild,
                                securityPatch = pending.securityPatch,
                                durationType = durationType,
                                threadingType = state.testThreadingType.value,
                                stressMode = state.stressMode.value,
                                capacity = card.deliveredCapacity.toDouble(),
                                onsetSec = card.throttleOnsetSec,
                                validityFlags = card.validityFlags,
                                confidence = card.confidence,
                                curve = StressCurve.downsample(StressCurve.percentOf(stamps.map { it.ipsTotal }, card.baselineIps))
                                    .ifEmpty { null }
                            ))
                            historyTick++
                        }
                        stressSaved = true      // both writes done: the run may go to the rankings by itself
                    } catch (e: Exception) {
                        // Ignore background errors (the run then stays a manual send)
                    }
                }

                // offline: ask for a connection first — unless the run is unverified and can't be submitted anyway
                if (isNetworkConnected || !com.example.thermohammer.engine.ValidityFlag.submittable(state.scorecard?.validityFlags ?: 0)) {
                    showSummary = true
                } else {
                    showConnectionRequest = true
                }
            } else if (state.wasCancelledByBackground) {
                showBackgroundAborted = true
            } else {
                showManualCancelled = true
            }
        }
    }

    val benchPlan = if (rtChecked && rtProblem != null) BenchmarkTest.entries.filterNot { it.rayTracing } else BenchmarkTest.entries
    val benchMinutes = RunFacts.minutes(RunFacts.benchmarkSeconds(benchPlan))

    // ─────────────────────────────── the tabs ───────────────────────────────
    var rankingsPushed by remember { mutableStateOf(false) }     // a run or a comparison is open inside Rankings
    Box(Modifier.fillMaxSize()) {
        Box(Modifier.fillMaxSize()) {
            when {
                state.isRunning && !state.gpuActive -> RunningScreen(state, engine.topology, benchMinutes, onStop = { engine.stopTest() })
                tab == 1 -> LeaderboardScreen(isNetworkConnected, board, onBoardChange = { board = it }, onPushed = { rankingsPushed = it })
                tab == 2 -> MyPhoneScreen(
                    model = deviceName,
                    specs = phoneSpecs,
                    history = myHistory,
                    impact = benchImpact,
                    isNetworkConnected = isNetworkConnected,
                    submittingId = benchSubmittingId.takeIf { benchSubmitting },
                    submitError = benchSubmitErr.takeIf { benchErrId != null && myHistory.rows.any { it.record.id == benchErrId } },
                    notifyOn = notifyOn,
                    onNotifyChange = { on ->
                        if (on && offerUpdateNotice()) {
                            noticeStore.permissionAsked = true; noticeAsked = true
                            noticePermission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
                        } else openNotificationSettings(context)
                    },
                    onOpenRun = { openRecordId = it.id },
                    onSubmitRun = { submitBenchmark(it) },
                    onRetest = { startBenchmarkFlow() },
                    onDismissImpact = null,
                    onPhoneCheck = { openPhoneCheck() },
                    onRunBenchmark = { startBenchmarkFlow() },
                    autoSend = autoSend == AutoSendState.ON,
                    onAutoSendChange = { on ->
                        // turning it on sends no old run: only the runs finished from now on
                        setAutoSend(if (on) AutoSendState.ON else AutoSendState.OFF)
                        AppTelemetry.logAutoSendSetting(on)
                    }
                )
                else -> {
                    val latest = myHistory.latest
                    // a new Android since the last run: the amber line on the last-result card (it replaces the old banner)
                    val updatePrompt = benchUpdate as? BenchmarkUpdateImpact.Insight.Prompt
                    HomeScreen(
                        deviceName = homeTitle.title,
                        deviceCode = homeTitle.code,
                        ready = ready,
                        lastCheck = if (latest == null) null else ({
                            LastCheckRow(latest, modelStats, modelStats?.deviceModel?.ifBlank { null } ?: deviceName,
                                benchOutcome?.takeIf { it.recordId == latest.id }?.highlights?.firstOrNull()?.text,
                                onDetails = { openRecordId = latest.id },
                                updateLine = updatePrompt?.let { "Android ${BenchmarkUpdateImpact.osLabel(it.now, it.before)} is new. Test again to compare." },
                                onDismissUpdate = updatePrompt?.let { p -> { benchStore.dismiss(p.dismissKey); benchUpdateTick++ } })
                        }),
                        cards = {
                            // what applies now: what a re-test after an OS update found, then a challenge (the spec's order)
                            benchUpdate?.takeIf { it is BenchmarkUpdateImpact.Insight.Result }?.let { insight ->
                                BenchmarkUpdateNotice(insight, onRetest = { startBenchmarkFlow() }, onSee = { tab = 2 },
                                    onDismiss = { benchStore.dismiss(insight.dismissKey); benchUpdateTick++ })
                            }
                            updateInsight?.let { insight ->
                                StressUpdateNotice(insight,
                                    onRetest = { rec ->
                                        // Repeat exactly the test the old result came from, then open pre-flight.
                                        selectedDuration = when (rec.durationType) {
                                            1 -> TestDuration.MINUTES_15
                                            2 -> TestDuration.MINUTES_30
                                            else -> TestDuration.MINUTES_5
                                        }
                                        selectedThreadingType = StressThreadingType.entries.firstOrNull { it.value == rec.threadingType }
                                            ?: StressThreadingType.MULTI
                                        selectedMode = StressMode.entries.firstOrNull { it.value == rec.stressMode } ?: StressMode.CPU
                                        openPreflight(RunKind.STRESS)
                                    },
                                    onDismiss = { historyStore.dismiss(insight); historyTick++ })
                            }
                            pendingChallenge?.let { challenge ->
                                // exactly the start button: the speed test, then the pre-flight checks
                                ChallengeBanner(challenge, onTake = { startBenchmarkFlow() }, onNotNow = { ChallengeSync.dismiss(context) })
                            }
                            challengeAnswers.firstOrNull()?.let { answer ->
                                ChallengeAnsweredBanner(answer, Challenges.moreText(challengeAnswers.size),
                                    onSeeDuel = {
                                        answer.answer?.id?.let { id ->
                                            try { uriHandler.openUri(ShareLinks.runUrl(id)) } catch (_: Exception) {
                                                Toast.makeText(context, "No browser to open it", Toast.LENGTH_SHORT).show()
                                            }
                                        }
                                    },
                                    onOk = { ChallengeSync.markSeen(context, answer) })
                            }
                        },
                        benchmarkMinutes = benchMinutes,
                        stressMinutes = "5–30 min",
                        onRunBenchmark = { startBenchmarkFlow() },
                        onStressTest = { showStressSetup = true },
                        more = buildList {
                            add(MoreItem(KitIcons.shield, Forge.ice, "Phone check", "A report for selling this phone") { openPhoneCheck() })
                            add(MoreItem(KitIcons.bolt, Forge.amber, "Find my lost speed", "30-second check of what slows it down") {
                                showSpeedCheck = true })
                            if (pendingCount > 0) add(MoreItem(KitIcons.cloud, Forge.amber, "Unsent heat tests",
                                "Saved on this phone: send them to the rankings", pendingCount.toString()) { board = 1; tab = 1 })
                            add(MoreItem(KitIcons.compare, Forge.ink1, "Compare heat tests", "Your own runs, side by side") {
                                showComparison = true })
                            add(MoreItem(KitIcons.list, Forge.ink1, "What the speed test runs", "Every test and how long it takes") {
                                showTests = true })
                            add(MoreItem(KitIcons.sensors, Forge.ink1, "Live sensors", "Temperatures, battery and clock speeds now") {
                                showSensors = true })
                            add(MoreItem(KitIcons.help, Forge.ink1, "How ThermoHammer works", null) { showIntro() })
                        }
                    )
                }
            }
        }
        // floats over the tab; away while a test runs or a pushed screen covers the tabs
        androidx.compose.animation.AnimatedVisibility(
            visible = !state.isRunning && !anyOverlay && !(tab == 1 && rankingsPushed),
            modifier = Modifier.align(androidx.compose.ui.Alignment.BottomCenter),
            enter = fadeIn(tween(260)) + slideInVertically(tween(300)) { it / 3 },
            exit = fadeOut(tween(160)) + slideOutVertically(tween(200)) { it / 3 }
        ) {
            KitTabBar(tab, { tab = it })
        }
    }

    // ─────────────────────────────── pushed screens ───────────────────────────────
    val overlayEnter = fadeIn(tween(220)) + slideInHorizontally(tween(260)) { it / 6 }
    val overlayExit = fadeOut(tween(160))

    AnimatedVisibility(showStressSetup, enter = overlayEnter, exit = overlayExit) {
        com.example.thermohammer.ui.overlays.StressSetupScreen(
            duration = selectedDuration, mode = selectedMode, threading = selectedThreadingType,
            onDuration = { selectedDuration = it }, onMode = { selectedMode = it }, onThreading = { selectedThreadingType = it },
            onStart = { openPreflight(RunKind.STRESS) },
            onClose = { showStressSetup = false }
        )
    }

    AnimatedVisibility(showPreTest, enter = overlayEnter, exit = overlayExit) {
        val bench = selectedKind == RunKind.BENCHMARK
        com.example.thermohammer.ui.overlays.PreflightScreen(
            benchmark = bench,
            report = preflightReport,
            checking = preflightChecking,
            minutes = if (bench) benchMinutes else (selectedDuration.seconds ?: 300) / 60 + 1,
            sections = benchSections.takeIf { com.example.thermohammer.TestBuild.PROBES && bench },
            onSectionsChange = { benchSections = it },
            onCancel = { showPreTest = false },
            onProceed = {
                showPreTest = false; showStressSetup = false
                engine.clearSession()
                if (selectedKind == RunKind.BENCHMARK)
                    engine.startBenchmark(only = benchSections.takeIf { com.example.thermohammer.TestBuild.PROBES })
                else engine.startTest(selectedDuration, selectedThreadingType, selectedMode)
            }
        )
    }

    AnimatedVisibility(showSummary, enter = overlayEnter, exit = overlayExit) {
        val stamps = state.recordedStamps
        val card = state.scorecard
        val finalStab = card?.deliveredCapacity
            ?: state.chartPoints.lastOrNull()?.score ?: state.overallStability
        com.example.thermohammer.ui.overlays.StressResultScreen(
            model = deviceName,
            testDuration = state.testDuration,
            stressMode = state.stressMode,
            threading = state.testThreadingType,
            card = card,
            finalStability = finalStab,
            stamps = stamps,
            baselineIps = card?.baselineIps ?: state.baselineIps,
            initialBatteryLevel = state.initialBatteryLevel,
            finalBatteryLevel = state.finalBatteryLevel,
            isNetworkConnected = isNetworkConnected,
            isSubmitting = isSubmitting,
            submitSuccess = submitSuccess,
            submitError = submitError,
            lostSpeedWhileCool = card != null &&
                SpeedCheck.lostSpeedWhileCool(card.deliveredCapacity.toDouble(), card.throttleOnsetSec, stamps),
            onSubmit = { submitStress() },
            onSavePending = { submitSuccess = "SAVED TO PENDING RESULTS!" },
            onDismiss = { closeSummary() },
            onShare = {
                stressCard()?.let { c ->
                    coroutineScope.launch { ShareSheet.shareCard(context, c, "thermohammer-stress-${stressServerId ?: stressRunAt}.png") }
                }
            },
            onFindLostSpeed = { showSpeedCheck = true },
            onPresent = { presentCard = stressCard() },
            onExportCsv = {
                val baseline = card?.baselineIps ?: state.baselineIps
                val at = stressRunAt.takeIf { it > 0 } ?: System.currentTimeMillis()
                coroutineScope.launch {
                    val csv = withContext(Dispatchers.Default) { CsvExport.stress(stamps, baseline) }
                    ShareSheet.shareFile(context, csv, CsvExport.fileName("stress", MyDeviceName.get(context), at))
                }
            },
            onCompare = { closeSummary(); board = 1; tab = 1 },
            onRunAgain = { closeSummary(); showStressSetup = true },
            elapsedSec = state.elapsedSeconds,
            batteryTempStart = state.initialBatteryTemp, batteryTempEnd = state.finalBatteryTemp,
            worstThermal = state.thermalEvents.maxByOrNull { it.state.ordinal }?.state
        )
    }

    AnimatedVisibility(showBenchResult, enter = overlayEnter, exit = overlayExit) {
        state.benchResult?.let { result ->
            val outcome = benchOutcome?.takeIf { it.recordId == benchRecordId }
            val rec = benchRecordOnScreen()
            com.example.thermohammer.ui.overlays.BenchmarkResultOverlay(
                result = result,
                deviceName = engine.getDeviceModel(),
                history = benchRecords,
                recordId = benchRecordId,
                osVersion = engine.getAndroidVersion(),
                isNetworkConnected = isNetworkConnected,
                isSubmitting = benchSubmitting,
                // submitted from here (this session), its phone check or My phone
                onBoard = rec?.submitted == true || outcome != null,
                rank = outcome?.rank,
                submitError = benchSubmitErr.takeIf { benchErrId == benchRecordId || benchErrId == null },
                highlights = outcome?.highlights.orEmpty(),
                challengeable = (outcome?.serverId ?: rec?.serverId) != null,
                duel = outcome?.duel,
                onSendBack = outcome?.let { o -> o.duel?.let { d -> { sendDuelBack(o, d) } } },
                onTurnOnUpdateNotice = if (outcome != null && offerUpdateNotice()) ({
                    noticeStore.permissionAsked = true; noticeAsked = true
                    noticePermission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
                }) else null,
                onSubmit = {
                    // the run on screen is what gets sent, even if its saved copy can't be read back — never a silent no-op
                    submitBenchmark(rec ?: BenchmarkRecord.of(result, benchRecordId ?: java.util.UUID.randomUUID().toString(),
                        System.currentTimeMillis()))
                },
                onCopyReport = {
                    copyReport(benchRecordId?.let { com.example.thermohammer.data.BenchmarkReportStore(context).load(it) }
                        ?: benchReportText(result, rec?.timestamp ?: System.currentTimeMillis()))
                },
                onDismiss = { closeBenchResult() },
                onShare = {
                    val c = benchCard(result)
                    coroutineScope.launch {
                        ShareSheet.shareCard(context, c, "thermohammer-run-${rec?.serverId ?: rec?.timestamp ?: System.currentTimeMillis()}.png")
                    }
                },
                onFindLostSpeed = { showSpeedCheck = true },
                onPresent = { presentCard = benchCard(result) },
                onCertificate = if (result.isVerified && result.isComplete && rec != null) ({ openPhoneCheck(rec.id) }) else null,
                onExportCsv = {
                    val at = rec?.timestamp ?: System.currentTimeMillis()
                    coroutineScope.launch {
                        val csv = withContext(Dispatchers.Default) { CsvExport.benchmark(result) }
                        ShareSheet.shareFile(context, csv, CsvExport.fileName("benchmark", MyDeviceName.get(context), at))
                    }
                },
                record = rec,
                onSeeRankings = { closeBenchResult(); board = 0; tab = 1 },
                onRetest = { closeBenchResult(); startBenchmarkFlow() },
                onOpenPage = rec?.serverId?.let { id -> { runCatching { uriHandler.openUri(ShareLinks.runUrl(id)) }; Unit } },
                shownName = deviceName,
                onVerdict = { shownVerdict = it },
                // only the Play build sends by itself: a test copy says "Not in the rankings" and offers the button
                autoSend = autoSend == AutoSendState.ON && com.example.thermohammer.TestBuild.AUTO_SEND,
                onChangeSharing = { closeBenchResult(); tab = 2 }
            )
        }
    }

    // a saved run's result: Home's Details, a row of My phone
    AnimatedVisibility(openRecordId != null, enter = overlayEnter, exit = overlayExit) {
        val rec = benchAll.firstOrNull { it.id == openRecordId }
        if (rec != null) {
            val outcome = benchOutcome?.takeIf { it.recordId == rec.id }
            val current = rec.version == BenchmarkScore.VERSION
            com.example.thermohammer.ui.overlays.BenchmarkResultOverlay(
                result = null,
                record = rec,
                deviceName = engine.getDeviceModel(),
                history = benchRecords,
                recordId = rec.id,
                osVersion = engine.getAndroidVersion(),
                isNetworkConnected = isNetworkConnected,
                isSubmitting = benchSubmitting && benchSubmittingId == rec.id,
                onBoard = rec.submitted,
                rank = outcome?.rank,
                submitError = benchSubmitErr.takeIf { benchErrId == rec.id },
                highlights = outcome?.highlights.orEmpty(),
                challengeable = rec.serverId != null,
                duel = outcome?.duel,
                onSendBack = outcome?.let { o -> o.duel?.let { d -> { sendDuelBack(o, d) } } },
                onSubmit = { if (current) submitBenchmark(rec) },
                onCopyReport = {
                    val text = com.example.thermohammer.data.BenchmarkReportStore(context).load(rec.id)
                    if (text != null) copyReport(text)
                    else Toast.makeText(context, "This run was saved before full reports were kept", Toast.LENGTH_SHORT).show()
                },
                onDismiss = { openRecordId = null },
                onShare = {
                    val c = recordCard(rec)
                    coroutineScope.launch { ShareSheet.shareCard(context, c, "thermohammer-run-${rec.serverId ?: rec.timestamp}.png") }
                },
                onFindLostSpeed = { showSpeedCheck = true },
                onPresent = { presentCard = recordCard(rec) },
                onCertificate = if (rec.validityFlags == 0 && rec.isComplete && current) ({ openPhoneCheck(rec.id) }) else null,
                onSeeRankings = { openRecordId = null; board = 0; tab = 1 },
                onRetest = { openRecordId = null; startBenchmarkFlow() },
                onOpenPage = rec.serverId?.let { id -> { runCatching { uriHandler.openUri(ShareLinks.runUrl(id)) }; Unit } },
                shownName = deviceName,
                autoSend = autoSend == AutoSendState.ON && com.example.thermohammer.TestBuild.AUTO_SEND,
                onChangeSharing = { openRecordId = null; tab = 2 }
            )
        }
    }
    AnimatedVisibility(benchErrorMsg != null, enter = overlayEnter, exit = overlayExit) {
        com.example.thermohammer.ui.overlays.BenchmarkErrorOverlay(benchErrorMsg ?: "") {
            benchErrorMsg = null; engine.resetTestResult()
        }
    }
    AnimatedVisibility(showConnectionRequest, enter = overlayEnter, exit = overlayExit) {
        com.example.thermohammer.ui.overlays.ConnectionRequestOverlay(
            onTurnedOn = {
                showConnectionRequest = false
                submitSuccess = null
                submitError = null
                showSummary = true
            },
            onSubmitLater = {
                showConnectionRequest = false
                showSummary = true
            }
        )
    }
    AnimatedVisibility(showComparison, enter = overlayEnter, exit = overlayExit) {
        com.example.thermohammer.ui.overlays.ComparisonOverlay(onDismiss = { showComparison = false })
    }
    AnimatedVisibility(showBackgroundAborted, enter = overlayEnter, exit = overlayExit) {
        com.example.thermohammer.ui.overlays.BackgroundAbortedOverlay { showBackgroundAborted = false; engine.resetTestResult() }
    }
    AnimatedVisibility(showManualCancelled, enter = overlayEnter, exit = overlayExit) {
        com.example.thermohammer.ui.overlays.ManualCancelledOverlay { showManualCancelled = false; engine.resetTestResult() }
    }
    AnimatedVisibility(showServerInit, enter = fadeIn(tween(200)), exit = overlayExit) {
        com.example.thermohammer.ui.overlays.ServerInitOverlay()
    }
    AnimatedVisibility(showServerError, enter = overlayEnter, exit = overlayExit) {
        com.example.thermohammer.ui.overlays.ServerErrorOverlay(
            errorMessage = serverErrorMsg,
            onCancel = { showServerError = false },
            onRunOffline = { showServerError = false; engine.clearSession(); engine.startTest(selectedDuration, selectedThreadingType, selectedMode) }
        )
    }

    AnimatedVisibility(showTests, enter = overlayEnter, exit = overlayExit) {
        KitScreen(title = "What the speed test runs", onClose = { showTests = false }) {
            Text("Five sections, one after the other: processor, memory and storage, graphics, everyday apps and AI. " +
                "About $benchMinutes minutes of tests, after the phone has cooled down.", style = Kit.body())
            KitCard(gap = 14.dp) { BenchmarkTestRows(rtProblem, rtChecked) }
        }
    }
    AnimatedVisibility(showSensors, enter = overlayEnter, exit = overlayExit) {
        KitScreen(title = "Live sensors", onClose = { showSensors = false }) {
            Text("What the phone reports right now. The tests read the same sensors.", style = Kit.body())
            ThermalXRayCard(state)
            ThermalMonitoringPanel(state)
        }
    }

    AnimatedVisibility(showPhoneCheck, enter = overlayEnter, exit = overlayExit) {
        val rec = benchRecords.firstOrNull { it.id == phoneCheckId }
        if (rec == null) {
            com.example.thermohammer.ui.overlays.PhoneCheckEmpty("phone", hasRuns = myHistory.rows.isNotEmpty(),
                onRunBenchmark = { showPhoneCheck = false; startBenchmarkFlow() }, onDismiss = { showPhoneCheck = false })
        } else {
            val health = remember(rec.id) {
                HealthMemoStore.load(context)?.takeIf { it.recordId != null && it.recordId == rec.id && it.percent != null }
                    ?.let { "${it.percent}% of a typical ${it.model} (${it.runs} tests)" }
            }
            val device = MyDeviceName.get(context)
            com.example.thermohammer.ui.overlays.HealthCertificateOverlay(
                device = device,
                osVersion = rec.osVersion ?: engine.getAndroidVersion(),
                date = ShareLinks.date(rec.timestamp),
                total = rec.score,
                healthLine = health,
                serverId = rec.serverId,
                isNetworkConnected = isNetworkConnected,
                isSubmitting = benchSubmitting && benchSubmittingId == rec.id,
                submitError = benchSubmitErr.takeIf { benchErrId == rec.id },
                onSubmit = { submitBenchmark(rec) },
                onShareLink = { url ->
                    com.example.thermohammer.telemetry.AppTelemetry.logResultShared("certificate", onBoard = true)
                    ShareSheet.shareText(context, ShareLinks.certificateText(device, url))
                },
                onDismiss = { showPhoneCheck = false },
                facts = PhoneCheckFacts(
                    sections = listOf("CPU" to rec.cpuScore, "MEM" to rec.memScore, "GPU" to rec.gpuScore, "UX" to rec.uxScore,
                        "AI" to rec.aiScore),
                    storageReadMbs = rec.storageSeqRead.takeIf { it > 0 }, storageWriteMbs = rec.storageSeqWrite.takeIf { it > 0 },
                    sustained = latestStress?.let { it.capacity to when (it.durationType) { 1 -> 15; 2 -> 30; else -> 5 } }
                ),
                stats = modelStats,
                statsLoading = isNetworkConnected && !statsAsked
            )
        }
    }

    // ── Find my lost speed — above the result screens it can be opened from ──
    AnimatedVisibility(showSpeedCheck, enter = overlayEnter, exit = overlayExit) {
        val health = remember(showSpeedCheck, benchRecords) {
            HealthMemoStore.noteFor(HealthMemoStore.load(context), benchRecords.lastOrNull()?.id)
        }
        com.example.thermohammer.ui.overlays.SpeedCheckOverlay(busy = state.isRunning, health = health,
            onClose = { showSpeedCheck = false })
    }

    presentCard?.let { com.example.thermohammer.ui.overlays.PresentDialog(it) { presentCard = null } }

    // ── Live tests — full screen while a test draws (every benchmark section, the GPU stress modes) ──
    AnimatedVisibility(
        state.isRunning && state.gpuActive,
        enter = fadeIn(tween(350)), exit = fadeOut(tween(250))
    ) {
        com.example.thermohammer.ui.components.GpuStage(
            state = state,
            onSurfaceReady = { engine.gpuAttachSurface(it) },
            onSurfaceGone = { engine.gpuDetachSurface() },
            onStop = { engine.stopTest() },
            onWebProgress = engine::webProgress,
            onWebDone = engine::webDone,
            onWebFailed = engine::webFailed
        )
    }
}

/** The app's notification settings (to turn the update reminder on after Android's own ask, or off). */
private fun openNotificationSettings(context: Context) {
    val intent = if (android.os.Build.VERSION.SDK_INT >= 26)
        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
    else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, android.net.Uri.parse("package:${context.packageName}"))
    runCatching { context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
}

/** The duration type every store and the server use: 0 = 5 min, 1 = 15 min, 2 = 30 min. */
private fun durationTypeOf(d: TestDuration): Int = when (d) {
    TestDuration.MINUTES_5 -> 0; TestDuration.MINUTES_15 -> 1; TestDuration.MINUTES_30 -> 2
}

private fun checkNetwork(context: Context): Boolean {
    val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
    val network = cm.activeNetwork ?: return false
    val caps = cm.getNetworkCapabilities(network) ?: return false
    return caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
}

/** "2.0 (13) · Play", "2.0 (13) · bench" or "… · sideloaded" — which build a report came from. */
fun appBuildLabel(context: Context): String = try {
    val pm = context.packageManager
    val info = pm.getPackageInfo(context.packageName, 0)
    val code = androidx.core.content.pm.PackageInfoCompat.getLongVersionCode(info)
    val installer = if (android.os.Build.VERSION.SDK_INT >= 30) pm.getInstallSourceInfo(context.packageName).installingPackageName
        else @Suppress("DEPRECATION") pm.getInstallerPackageName(context.packageName)
    val source = when {
        context.packageName.endsWith(".bench") -> "bench"
        installer == "com.android.vending" -> "Play"
        else -> "sideloaded"
    }
    "${info.versionName ?: "?"} ($code) · $source"
} catch (_: Exception) { "?" }
