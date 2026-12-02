package com.example.thermohammer.ui.screens

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.lifecycle.repeatOnLifecycle
import com.example.thermohammer.engine.Attribution
import com.example.thermohammer.engine.RunKind
import com.example.thermohammer.engine.RunPhase
import com.example.thermohammer.engine.SpeedCheck
import com.example.thermohammer.engine.StressEngine
import com.example.thermohammer.engine.StressEngineFactory
import com.example.thermohammer.engine.StressMode
import com.example.thermohammer.engine.StressThreadingType
import com.example.thermohammer.engine.TestDuration
import com.example.thermohammer.data.BenchmarkHistoryStore
import com.example.thermohammer.data.BenchmarkRecord
import com.example.thermohammer.data.BenchmarkUpdateImpact
import com.example.thermohammer.data.RunHistoryStore
import com.example.thermohammer.network.BenchmarkUpload
import com.example.thermohammer.data.CsvExport
import com.example.thermohammer.data.HealthMemoStore
import com.example.thermohammer.data.MyDeviceName
import com.example.thermohammer.data.isComplete
import com.example.thermohammer.data.RunRecord
import com.example.thermohammer.data.StressCurve
import com.example.thermohammer.ui.review.ReviewPrompt
import com.example.thermohammer.ui.share.RunCard
import com.example.thermohammer.ui.share.ShareSheet
import com.example.thermohammer.data.UpdateImpact
import com.example.thermohammer.network.submitHammer
import com.example.thermohammer.ui.components.UpdateImpactCard
import com.example.thermohammer.network.toWire
import com.example.thermohammer.ui.components.CoreStatusView
import com.example.thermohammer.ui.components.PhaseRail
import com.example.thermohammer.ui.components.StabilityChart
import com.example.thermohammer.ui.components.ThermalMonitoringPanel
import com.example.thermohammer.ui.components.ThermalReactor
import com.example.thermohammer.ui.components.ThermalXRayCard
import com.example.thermohammer.ui.theme.*
import com.example.thermohammer.data.Challenges
import com.example.thermohammer.data.ShareLinks
import com.example.thermohammer.data.UpdateNoticeStore
import com.example.thermohammer.network.ChallengeSync
import com.example.thermohammer.network.DuelDto
import com.example.thermohammer.network.HighlightDto
import com.example.thermohammer.ui.components.ChallengeAnsweredCard
import com.example.thermohammer.ui.components.ChallengeCard
import kotlinx.coroutines.launch

/**
 * What submitting a run from the start screen's flow brought back, for the run with [recordId] — kept for the session
 * like the rank always was (nothing of it is stored): its leaderboard id, rank and server total, the server's
 * highlights, and the duel when it answered a challenge.
 */
private data class BenchOutcome(
    val recordId: String,
    val serverId: Int,
    val rank: Int,
    val score: Int,
    val highlights: List<HighlightDto>,
    val duel: DuelDto?
)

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
    // board) brings the start screen forward, where its card is
    val pendingChallenge by ChallengeSync.pending.collectAsState()
    val challengeOpponentMissing = pendingChallenge != null && pendingChallenge?.opponent == null
    LaunchedEffect(pendingChallenge?.runId, challengeOpponentMissing, isNetworkConnected.value) {
        if (challengeOpponentMissing && isNetworkConnected.value) ChallengeSync.fetchOpponent(context)
    }
    val challengesOpened by ChallengeSync.opened.collectAsState()

    // the welcome: on first launch, and whenever the header's "?" asks for it
    val welcomePrefs = remember { context.getSharedPreferences("welcome", Context.MODE_PRIVATE) }
    var showWelcome by remember { mutableStateOf(!welcomePrefs.getBoolean("seen", false)) }

    var selectedTab by remember { mutableIntStateOf(0) }
    LaunchedEffect(challengesOpened) { if (challengesOpened > 0) selectedTab = 0 }
    var selectedDuration by remember { mutableStateOf(TestDuration.MINUTES_5) }
    var selectedThreadingType by remember { mutableStateOf(com.example.thermohammer.engine.StressThreadingType.MULTI) }
    var selectedMode by remember { mutableStateOf(com.example.thermohammer.engine.StressMode.CPU) }
    var selectedKind by remember { mutableStateOf(RunKind.BENCHMARK) }

    CompositionLocalProvider(LocalShowIntro provides { showWelcome = true }) {
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Forge.bg)
            .forgeGrain()
    ) {
        Column(Modifier.fillMaxSize()) {
            Box(Modifier.weight(1f)) {
                Crossfade(targetState = selectedTab, animationSpec = tween(280), label = "tab_fade") { tab ->
                    when (tab) {
                        0 -> DiagnosticsScreenWrapper(
                            engine = engine,
                            isNetworkConnected = isNetworkConnected.value,
                            selectedDuration = selectedDuration,
                            selectedThreadingType = selectedThreadingType,
                            selectedMode = selectedMode,
                            selectedKind = selectedKind,
                            onKindChange = { selectedKind = it },
                            onDurationChange = { selectedDuration = it },
                            onThreadingChange = { selectedThreadingType = it },
                            onModeChange = { selectedMode = it },
                            onNavigateToLeaderboard = { selectedTab = 1 }
                        )
                        1 -> LeaderboardScreen(isNetworkConnected.value)
                    }
                }
            }
            AnimatedVisibility(
                visible = !state.isRunning,
                enter = fadeIn(tween(300)) + expandVertically(tween(300)),
                exit = fadeOut(tween(200)) + shrinkVertically(tween(200))
            ) {
                BottomTabBar(selectedTab = selectedTab, onTabSelected = { selectedTab = it })
            }
        }

        // Back on leaderboard tab → return to diagnostics (wrapper handles tab 0)
        BackHandler(enabled = selectedTab == 1) { selectedTab = 0 }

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
private fun DiagnosticsScreenWrapper(
    engine: StressEngine,
    isNetworkConnected: Boolean,
    selectedDuration: TestDuration,
    selectedThreadingType: com.example.thermohammer.engine.StressThreadingType,
    selectedMode: com.example.thermohammer.engine.StressMode,
    selectedKind: RunKind,
    onKindChange: (RunKind) -> Unit,
    onDurationChange: (TestDuration) -> Unit,
    onThreadingChange: (com.example.thermohammer.engine.StressThreadingType) -> Unit,
    onModeChange: (com.example.thermohammer.engine.StressMode) -> Unit,
    onNavigateToLeaderboard: () -> Unit
) {
    val state by engine.state.collectAsState()
    var showPreTest by remember { mutableStateOf(false) }
    // test builds: the benchmark sections to run (the checklist's picker); every section by default
    var benchSections by remember { mutableStateOf(com.example.thermohammer.engine.BenchSection.entries.toSet()) }
    var preflightReport by remember { mutableStateOf<com.example.thermohammer.engine.PreflightReport?>(null) }
    var preflightChecking by remember { mutableStateOf(false) }
    val coroutineScope = rememberCoroutineScope()
    val haptics = rememberThermoHaptics()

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
    var stressServerId by remember { mutableStateOf<Int?>(null) }   // the verdict's run on the leaderboard (X-Run-Id)
    var showConnectionRequest by remember { mutableStateOf(false) }
    var showComparison by remember { mutableStateOf(false) }
    var showSpeedCheck by remember { mutableStateOf(false) }          // FIND MY LOST SPEED
    var presentCard by remember { mutableStateOf<RunCard?>(null) }    // PRESENT: full screen, its own window
    var showCertificate by remember { mutableStateOf(false) }         // the result's VERIFIED HEALTH CERTIFICATE
    var showMyRuns by remember { mutableStateOf(false) }              // MY RUNS: this phone's benchmark history

    // ── GPU benchmark: result card, local history, submission ──
    var showBenchResult by remember { mutableStateOf(false) }
    var benchErrorMsg by remember { mutableStateOf<String?>(null) }
    var benchSubmitting by remember { mutableStateOf(false) }
    var benchSubmitMsg by remember { mutableStateOf<String?>(null) }
    var benchSubmitErr by remember { mutableStateOf<String?>(null) }
    var benchOutcome by remember { mutableStateOf<BenchOutcome?>(null) }       // the last submit's answer, this session
    var benchRecordId by remember { mutableStateOf<String?>(null) }

    val context = LocalContext.current
    val store = remember { com.example.thermohammer.data.PendingResultStore(context) }
    var pendingCount by remember { mutableIntStateOf(0) }

    // ── Update impact: this phone compared with itself across an OS update ──
    val historyStore = remember { RunHistoryStore(context) }
    val benchStore = remember { BenchmarkHistoryStore(context) }
    // Test 3 needs Vulkan ray tracing — probed once off the main thread (creates a Vulkan instance)
    var rtProblem by remember { mutableStateOf<String?>(null) }
    var rtChecked by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        rtProblem = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Default) { engine.rayTracingSkipReason() }
        rtChecked = true
    }
    var benchRecords by remember { mutableStateOf<List<BenchmarkRecord>>(emptyList()) }
    LaunchedEffect(Unit) {
        benchRecords = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { benchStore.current() }
    }
    fun submitBenchmark(record: BenchmarkRecord) {
        benchSubmitting = true; benchSubmitErr = null
        coroutineScope.launch {
            try {
                // a pending challenge rides along (challengeOf) with a run made since it arrived; a failed submit leaves it pending
                val challengeOf = ChallengeSync.challengeOf(context, record.timestamp)
                val res = BenchmarkUpload.submit(context, record, engine.getSocModel(), challengeOf)
                // the server's id: the run's share link and certificate (SITE/run/{id}/, SITE/cert/{id}/)
                kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { benchStore.markSubmitted(record.id, res.id) }
                benchRecords = benchStore.current()
                benchSubmitMsg = "SUBMITTED · RANK #${res.rank}"
                benchOutcome = BenchOutcome(record.id, res.id, res.rank, res.score,
                    res.highlights.orEmpty().filter { !it.text.isNullOrBlank() }, res.duel)
                res.duel?.let { ChallengeSync.answered(context, it) }
                if (!showBenchResult) Toast.makeText(context, "Benchmark submitted — rank #${res.rank}" +
                    (res.duel?.headline?.let { ". $it" } ?: ""), Toast.LENGTH_SHORT).show()
            } catch (e: Exception) {
                benchSubmitErr = e.message ?: "Submission failed"
                if (!showBenchResult) Toast.makeText(context, "Submit failed: $benchSubmitErr", Toast.LENGTH_SHORT).show()
            }
            benchSubmitting = false
        }
    }
    // ── Share / present: the finished run on screen as a card (ui/share) ──
    var stressRunAt by remember { mutableLongStateOf(0L) }                 // when the verdict's run ended
    fun benchRecordOnScreen(): BenchmarkRecord? = benchRecords.firstOrNull { it.id == benchRecordId }

    /** A finished run's full text report, dated with the run's own time (what COPY REPORT gives, and MY RUNS keeps). */
    fun benchReportText(result: com.example.thermohammer.engine.BenchmarkResult, at: Long): String =
        com.example.thermohammer.engine.BenchmarkReport.text(
            result, engine.getDeviceModel(), "${engine.getAndroidVersion()} (${engine.getOsBuild()})",
            engine.getSocModel().ifBlank { "?" }, appBuildLabel(context),
            java.text.SimpleDateFormat("yyyy-MM-dd HH:mm", java.util.Locale.US).format(java.util.Date(at)))
    fun benchCard(result: com.example.thermohammer.engine.BenchmarkResult): RunCard.Benchmark {
        val rec = benchRecordOnScreen()
        val outcome = benchOutcome?.takeIf { it.recordId == rec?.id }
        return RunCard.ownBenchmark(result, MyDeviceName.get(context), engine.getAndroidVersion(),
            engine.getSocModel().ifBlank { null }, rec?.timestamp ?: System.currentTimeMillis(), rec?.serverId,
            rank = outcome?.rank, highlight = outcome?.highlights?.firstOrNull()?.inlineText)
    }
    fun stressCard(): RunCard.Stress? {
        val card = state.scorecard ?: return null
        return RunCard.ownStress(MyDeviceName.get(context), engine.getAndroidVersion(), engine.getSocModel().ifBlank { null },
            stressRunAt.takeIf { it > 0 } ?: System.currentTimeMillis(), stressServerId, card.isVerified,
            card.deliveredCapacity.toDouble(), durationTypeOf(state.testDuration), state.stressMode.value,
            state.testThreadingType.value, state.recordedStamps, card.baselineIps, card.throttleOnsetSec)
    }

    // ── Closing a finished run's result: the moment the app may ask for a store rating (ReviewPolicy has the limits) ──
    fun closeBenchResult() {
        val result = state.benchResult
        showBenchResult = false; engine.resetTestResult()
        if (result != null) ReviewPrompt.onResultClosed(context as? android.app.Activity, result.isVerified, result.isComplete)
    }
    fun closeSummary() {
        val card = state.scorecard
        val completed = state.wasCompleted
        showSummary = false; engine.resetTestResult()
        if (card != null) ReviewPrompt.onResultClosed(context as? android.app.Activity, card.isVerified, completed)
    }

    var historyTick by remember { mutableIntStateOf(0) }
    var updateInsight by remember { mutableStateOf<UpdateImpact.Insight?>(null) }
    LaunchedEffect(historyTick) {
        updateInsight = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            UpdateImpact.insight(
                history = historyStore.all(),
                deviceModel = engine.getDeviceModel(),
                osVersion = engine.getAndroidVersion(),
                osBuild = engine.getOsBuild().ifBlank { null },
                securityPatch = engine.getSecurityPatch().ifBlank { null }
            )?.takeUnless { historyStore.isDismissed(it) }
        }
    }

    // ── "Android updated" notifications (UpdateNoticeReceiver): Android 13+ asks first — offered once, after an upload ──
    val noticeStore = remember { UpdateNoticeStore(context) }
    var noticeAsked by remember { mutableStateOf(noticeStore.permissionAsked) }
    val noticePermission = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.RequestPermission()) { }
    fun offerUpdateNotice(): Boolean = android.os.Build.VERSION.SDK_INT >= 33 && !noticeAsked &&
        androidx.core.content.ContextCompat.checkSelfPermission(context, android.Manifest.permission.POST_NOTIFICATIONS) !=
            android.content.pm.PackageManager.PERMISSION_GRANTED

    // ── Challenges on the start screen: the pending one, and who took this phone's — asked at start and whenever the
    // start screen comes back (ChallengeSync spaces the requests) ──
    val pendingChallenge by ChallengeSync.pending.collectAsState()
    val challengeAnswers by ChallengeSync.answers.collectAsState()
    val lifecycleOwner = androidx.lifecycle.compose.LocalLifecycleOwner.current
    LaunchedEffect(lifecycleOwner, isNetworkConnected) {
        if (!isNetworkConnected) return@LaunchedEffect
        lifecycleOwner.repeatOnLifecycle(androidx.lifecycle.Lifecycle.State.RESUMED) { ChallengeSync.checkAnswers(context) }
    }
    val uriHandler = androidx.compose.ui.platform.LocalUriHandler.current

    // ── Update impact, benchmark side: this phone's benchmark runs across an OS update ──
    var benchUpdate by remember { mutableStateOf<BenchmarkUpdateImpact.Insight?>(null) }
    var benchUpdateTick by remember { mutableIntStateOf(0) }
    LaunchedEffect(benchRecords, benchUpdateTick) {
        benchUpdate = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            BenchmarkUpdateImpact.insight(benchRecords, BenchmarkRecord.thisDeviceModel(), engine.getAndroidVersion(),
                engine.getOsBuild().ifBlank { null })?.takeUnless { benchStore.isDismissed(it.dismissKey) }
        }
    }

    // ── Live pre-flight verification — while the checklist is open, gates
    // re-run continuously so a fix (unplug charger, wait for idle) flips the
    // LED green without closing the dialog. Keeps last good report on error.
    LaunchedEffect(showPreTest) {
        while (showPreTest) {
            // Skeleton/scanline only on the first check — re-verification runs
            // silently so fixed gates flip green in place without flicker.
            if (preflightReport == null) preflightChecking = true
            try {
                preflightReport = engine.runPreflight(benchmark = selectedKind == RunKind.BENCHMARK)
            } catch (_: Exception) { /* keep last good report */ }
            preflightChecking = false
            kotlinx.coroutines.delay(1500)
        }
    }

    // ── Back stack: overlays → run-guard → double-tap exit ─────────────────────
    val anyOverlay = showPreTest || showSummary || showConnectionRequest || showComparison ||
            showBackgroundAborted || showManualCancelled || showServerInit || showServerError ||
            showBenchResult || benchErrorMsg != null || showSpeedCheck || showCertificate || showMyRuns

    BackHandler(enabled = anyOverlay) {
        when {
            showSpeedCheck -> showSpeedCheck = false          // on top of everything; closing stops a check
            showCertificate -> showCertificate = false
            showMyRuns -> showMyRuns = false
            showBenchResult -> closeBenchResult()
            benchErrorMsg != null -> { benchErrorMsg = null; engine.resetTestResult() }
            showSummary -> closeSummary()
            showConnectionRequest -> showConnectionRequest = false
            showComparison -> showComparison = false
            showBackgroundAborted -> { showBackgroundAborted = false; engine.resetTestResult() }
            showManualCancelled -> { showManualCancelled = false; engine.resetTestResult() }
            showServerError -> showServerError = false
            showPreTest -> showPreTest = false
            else -> Unit // server-init is transient — swallow
        }
    }
    // Back during a run — don't let it silently kill the session
    BackHandler(enabled = state.isRunning && !anyOverlay) {
        Toast.makeText(context, "Run in progress — use HOLD TO ABORT", Toast.LENGTH_SHORT).show()
    }
    // Back while idle — press twice to exit
    var lastBackAt by remember { mutableLongStateOf(0L) }
    BackHandler(enabled = !state.isRunning && !anyOverlay) {
        val now = System.currentTimeMillis()
        if (now - lastBackAt < 1800L) (context as? android.app.Activity)?.finish()
        else {
            lastBackAt = now
            Toast.makeText(context, "Press back again to exit", Toast.LENGTH_SHORT).show()
        }
    }

    DisposableEffect(Unit) {
        onDispose {
            if (state.wasCompleted || state.wasCancelledByBackground || state.elapsedSeconds > 0) {
                engine.resetTestResult()
            }
        }
    }

    LaunchedEffect(showSummary, state.isRunning) {
        pendingCount = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { store.getAllResults().size }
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
                    kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                        // a partial run (test builds) isn't a score of this phone: its report is kept, not its numbers
                        if (result.only == null) benchStore.add(record)
                        // its full report, for COPY REPORT in MY RUNS later (the history keeps only the numbers)
                        com.example.thermohammer.data.BenchmarkReportStore(context)
                            .save(record.id, reportText, benchStore.all().map { it.id }.toSet(), record.score, record.timestamp)
                    }
                    benchRecords = benchStore.current()
                    benchRecordId = record.id
                    benchSubmitting = false; benchSubmitMsg = null; benchSubmitErr = null; showCertificate = false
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
            stressRunAt = System.currentTimeMillis()
            if (state.wasCompleted) {
                // Automatically save run to pending results in background thread!
                coroutineScope.launch(kotlinx.coroutines.Dispatchers.IO) {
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
                            gpuName = card?.gpuName ?: ""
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
                    } catch (e: Exception) {
                        // Ignore background errors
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

    Box(Modifier.fillMaxSize()) {
        // Scrollable content
        Column(
            Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Spacer(Modifier.height(4.dp))
            AppHeader(state, isNetworkConnected)

            // Per-phase progress: cooldown vs its cap, warm-up/calibration from
            // the pre-run sample counter (250ms each), measured vs duration.
            val durationSec = state.testDuration.seconds ?: 300
            val railProgress: Float
            val railLabel: String
            when {
                state.wasCompleted -> { railProgress = 1f; railLabel = "DONE" }
                state.phase == RunPhase.COOLDOWN && state.busyWait -> {
                    railProgress = (state.cooldownElapsedSec /
                            ((StressEngine.COOLDOWN_MAX_MS + StressEngine.QUIET_MAX_MS) / 1000f)).coerceIn(0f, 1f)
                    railLabel = "getting ready"
                }
                state.phase == RunPhase.COOLDOWN -> {
                    railProgress = (state.cooldownElapsedSec /
                            (StressEngine.COOLDOWN_MAX_MS / 1000f)).coerceIn(0f, 1f)
                    railLabel = "%s° → %.0f°".format(
                        if (state.cpuTemp > 0f) "%.1f".format(state.cpuTemp) else "--",
                        state.cooldownTargetC
                    )
                }
                state.phase == RunPhase.WARMUP -> {
                    railProgress = (state.preRunIps.size * 0.25f /
                            (StressEngine.WARMUP_MS / 1000f)).coerceIn(0f, 1f)
                    railLabel = "settling"
                }
                state.phase == RunPhase.CALIBRATION -> {
                    railProgress = ((state.preRunIps.size - state.calibrationMarkIdx)
                            .coerceAtLeast(0) * 0.25f /
                            (StressEngine.CALIBRATION_MS / 1000f)).coerceIn(0f, 1f)
                    railLabel = "locking baseline"
                }
                state.phase == RunPhase.MEASURED -> {
                    val remaining = (durationSec - state.elapsedSeconds).coerceAtLeast(0)
                    railProgress = (state.elapsedSeconds.toFloat() / durationSec).coerceIn(0f, 1f)
                    railLabel = "T-%02d:%02d".format(remaining / 60, remaining % 60)
                }
                else -> { railProgress = 0f; railLabel = "" }
            }
            PhaseRail(
                phase = state.phase,
                preflightActive = showPreTest,
                completed = state.wasCompleted,
                progress = railProgress,
                progressLabel = railLabel
            )

            // ── The Thermal Reactor — hero instrument ─────────────────────────
            ThermalReactor(state = state, topology = engine.topology)

            // Attribution chip — the honest verdict-in-progress
            androidx.compose.animation.AnimatedVisibility(
                visible = state.isRunning && state.phase == RunPhase.MEASURED,
                enter = androidx.compose.animation.fadeIn(tween(300)) +
                        androidx.compose.animation.expandVertically(tween(300)),
                exit = androidx.compose.animation.fadeOut(tween(200)) +
                       androidx.compose.animation.shrinkVertically(tween(200))
            ) {
                AttributionChip(state.currentAttribution)
            }
            // Cooldown chip — live descent toward the target temp
            androidx.compose.animation.AnimatedVisibility(
                visible = state.isRunning && state.phase == RunPhase.COOLDOWN,
                enter = androidx.compose.animation.fadeIn(tween(300)) +
                        androidx.compose.animation.expandVertically(tween(300)),
                exit = androidx.compose.animation.fadeOut(tween(200)) +
                       androidx.compose.animation.shrinkVertically(tween(200))
            ) {
                CooldownChip(state)
            }

            AnimatedVisibility(
                visible = pendingChallenge != null && !state.isRunning,
                enter = fadeIn(tween(300)) + expandVertically(tween(300)),
                exit = fadeOut(tween(200)) + shrinkVertically(tween(200))
            ) {
                pendingChallenge?.let { challenge ->
                    ChallengeCard(
                        challenge = challenge,
                        onTake = {
                            // exactly the start button: the benchmark, then the pre-flight checks
                            onKindChange(RunKind.BENCHMARK)
                            showPreTest = true
                            preflightReport = null
                        },
                        onNotNow = { ChallengeSync.dismiss(context) }
                    )
                }
            }
            AnimatedVisibility(
                visible = challengeAnswers.isNotEmpty() && !state.isRunning,
                enter = fadeIn(tween(300)) + expandVertically(tween(300)),
                exit = fadeOut(tween(200)) + shrinkVertically(tween(200))
            ) {
                challengeAnswers.firstOrNull()?.let { answer ->
                    ChallengeAnsweredCard(
                        answer = answer,
                        more = Challenges.moreText(challengeAnswers.size),
                        onSeeDuel = {
                            answer.answer?.id?.let { id ->
                                try { uriHandler.openUri(ShareLinks.runUrl(id)) } catch (_: Exception) {
                                    Toast.makeText(context, "No browser to open it", Toast.LENGTH_SHORT).show()
                                }
                            }
                        },
                        onOk = { ChallengeSync.markSeen(context, answer) }
                    )
                }
            }
            AnimatedVisibility(
                visible = updateInsight != null && !state.isRunning,
                enter = fadeIn(tween(300)) + expandVertically(tween(300)),
                exit = fadeOut(tween(200)) + shrinkVertically(tween(200))
            ) {
                updateInsight?.let { insight ->
                    UpdateImpactCard(
                        insight = insight,
                        onRetest = { rec ->
                            // Repeat exactly the test the old result came from, then open pre-flight.
                            onKindChange(RunKind.STRESS)
                            onDurationChange(when (rec.durationType) {
                                1 -> TestDuration.MINUTES_15
                                2 -> TestDuration.MINUTES_30
                                else -> TestDuration.MINUTES_5
                            })
                            onThreadingChange(StressThreadingType.entries.firstOrNull { it.value == rec.threadingType }
                                ?: StressThreadingType.MULTI)
                            onModeChange(StressMode.entries.firstOrNull { it.value == rec.stressMode }
                                ?: StressMode.CPU)
                            showPreTest = true
                            preflightReport = null
                        },
                        onDismiss = { historyStore.dismiss(insight); historyTick++ }
                    )
                }
            }
            AnimatedVisibility(
                visible = benchUpdate != null && !state.isRunning,
                enter = fadeIn(tween(300)) + expandVertically(tween(300)),
                exit = fadeOut(tween(200)) + shrinkVertically(tween(200))
            ) {
                benchUpdate?.let { insight ->
                    com.example.thermohammer.ui.components.BenchmarkUpdateCard(
                        insight = insight,
                        onRunBenchmark = {
                            // the normal benchmark flow: pick it, then the pre-flight checks
                            onKindChange(RunKind.BENCHMARK)
                            showPreTest = true
                            preflightReport = null
                        },
                        onDismiss = { benchStore.dismiss(insight.dismissKey); benchUpdateTick++ }
                    )
                }
            }
            AnimatedVisibility(
                visible = pendingCount > 0 && !state.isRunning,
                enter = fadeIn(tween(300)) + expandVertically(tween(300)),
                exit = fadeOut(tween(200)) + shrinkVertically(tween(200))
            ) {
                PendingRunsBanner(pendingCount, onNavigateToLeaderboard)
            }
            AnimatedVisibility(
                visible = !state.isRunning,
                enter = fadeIn(tween(300)) + expandVertically(tween(300)),
                exit = fadeOut(tween(200)) + shrinkVertically(tween(200))
            ) {
                LostSpeedCard { showSpeedCheck = true }
            }
            AnimatedVisibility(
                visible = !state.isRunning,
                enter = fadeIn(tween(300)) + expandVertically(tween(300)),
                exit = fadeOut(tween(200)) + shrinkVertically(tween(200))
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    RunKindPicker(selected = selectedKind, onSelect = onKindChange)
                    // the stress test's options come before its button; the benchmark has none, so its button sits right
                    // under the picker, in reach, and what it runs follows below
                    if (selectedKind == RunKind.STRESS) {
                        DurationPicker(selected = selectedDuration, onSelect = onDurationChange)
                        ModePicker(selected = selectedMode, onSelect = onModeChange)
                        if (selectedMode.usesCpu) {
                            ThreadingPicker(selected = selectedThreadingType, onSelect = onThreadingChange)
                        }
                    }
                }
            }
            ControlButton(
                state,
                onStart = {
                    showPreTest = true
                    preflightReport = null
                },
                onStop = { engine.stopTest() },
                startLabel = if (selectedKind == RunKind.BENCHMARK) "RUN BENCHMARK" else "INITIATE STRESS TEST"
            )
            AnimatedVisibility(
                visible = !state.isRunning && selectedKind == RunKind.BENCHMARK,
                enter = fadeIn(tween(300)) + expandVertically(tween(300)),
                exit = fadeOut(tween(200)) + shrinkVertically(tween(200))
            ) {
                Column {
                    // this phone's runs only (MyRuns' rules): a backup restored from another phone is neither
                    // its best nor sent under its name
                    val mine = remember(benchRecords) {
                        com.example.thermohammer.data.MyRuns.build(benchRecords, BenchmarkRecord.thisDeviceModel())
                    }
                    val best = mine.best
                    val last = mine.latest
                    BenchmarkInfoCard(
                        rayTracingProblem = rtProblem,
                        rayTracingChecked = rtChecked,
                        best = best,
                        last = last,
                        canSubmitLast = last != null && !last.submitted && last.validityFlags == 0 && isNetworkConnected,
                        lastNeedsConnection = last != null && !last.submitted && last.validityFlags == 0 && !isNetworkConnected,
                        submitting = benchSubmitting && !showBenchResult,
                        onSubmitLast = { last?.let { submitBenchmark(it) } },
                        onMyRuns = { showMyRuns = true }
                    )
                }
            }
            if (selectedKind == RunKind.STRESS) StabilityChart(
                points = state.chartPoints,
                events = state.thermalEvents,
                stamps = state.recordedStamps,
                baselineIps = state.baselineIps,
                preRunIps = state.preRunIps,
                preRunMarkIdx = state.calibrationMarkIdx,
                gpuBaselineFps = if (state.stressMode == com.example.thermohammer.engine.StressMode.COMBINED) state.gpuBaselineFps else 0.0,
                preRunGpuFps = state.preRunGpuFps
            )
            AnimatedVisibility(
                visible = state.coreImpacts.isNotEmpty() && selectedKind == RunKind.STRESS,
                enter = fadeIn(tween(400)) + expandVertically(tween(400)),
                exit = fadeOut(tween(200)) + shrinkVertically(tween(200))
            ) {
                CoreStatusView(
                    coreImpacts = state.coreImpacts,
                    cpuFrequencies = state.cpuFrequencies,
                    topology = engine.topology
                )
            }
            ThermalXRayCard(state)
            ThermalMonitoringPanel(state)
            Spacer(Modifier.height(16.dp))
        }

        // ── Overlays — animated entrances (fade + gentle scale-in) ────────────
        val overlayEnter = fadeIn(tween(280)) + scaleIn(tween(280), initialScale = 0.94f)
        val overlayExit = fadeOut(tween(160))

        AnimatedVisibility(showPreTest, enter = overlayEnter, exit = overlayExit) {
            com.example.thermohammer.ui.overlays.PreTestOverlay(
                report = preflightReport,
                checking = preflightChecking,
                sections = benchSections.takeIf { com.example.thermohammer.TestBuild.PROBES && selectedKind == RunKind.BENCHMARK },
                onSectionsChange = { benchSections = it },
                onCancel = { showPreTest = false },
                onProceed = {
                    showPreTest = false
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

            val minStab = card?.minSustained ?: -1f
            val worstThermal = state.thermalEvents.maxByOrNull { it.state.ordinal }?.state ?: com.example.thermohammer.engine.ThermalState.NOMINAL
            com.example.thermohammer.ui.overlays.SummaryOverlay(
                duration = state.elapsedSeconds,
                minStability = minStab,
                finalStability = finalStab,
                worstThermal = worstThermal,
                initialBatteryLevel = state.initialBatteryLevel,
                finalBatteryLevel = state.finalBatteryLevel,
                initialBatteryTemp = state.initialBatteryTemp,
                finalBatteryTemp = state.finalBatteryTemp,
                hasSession = isNetworkConnected,
                isNetworkConnected = isNetworkConnected,
                isSubmitting = isSubmitting,
                submitSuccess = submitSuccess,
                submitError = submitError,
                deliveredCapacity = card?.deliveredCapacity,
                sustainedRatio = card?.sustainedRatio,
                throttleOnsetSec = card?.throttleOnsetSec,
                confidence = card?.confidence,
                validityFlags = card?.validityFlags ?: 0,
                isVerified = card?.isVerified ?: false,
                gpuBaselineFps = card?.gpuBaselineFps ?: 0.0,
                gpuDeliveredCapacity = card?.gpuDeliveredCapacity,
                gpuSustainedRatio = card?.gpuSustainedRatio,
                gpuName = card?.gpuName ?: "",
                onSubmit = {
                    isSubmitting = true
                    coroutineScope.launch {
                        try {
                            val durationType = when (state.testDuration) {
                                TestDuration.MINUTES_5 -> 0; TestDuration.MINUTES_15 -> 1; TestDuration.MINUTES_30 -> 2
                            }
                            val session = com.example.thermohammer.network.ApiClient.api.createSession()
                            val wireStamps = stamps.toWire()
                            val hash = com.example.thermohammer.network.ThermoHasher.computeHash(session.encryptionKey, wireStamps)
                            val metaCanonical = "v2|$durationType|${state.testThreadingType.value}|${android.os.Build.MANUFACTURER.replaceFirstChar { it.uppercaseChar() }}|${engine.getDeviceModel()}|${engine.getAndroidVersion()}|${card?.baselineIps?.toLong() ?: 0L}|${"%.4f".format(java.util.Locale.US, card?.deliveredCapacity ?: 0f)}|${card?.validityFlags ?: 0}"
                            val hashV2 = com.example.thermohammer.network.ThermoHasher.computeHashV2(session.encryptionKey, metaCanonical, wireStamps)
                            val payload = com.example.thermohammer.network.HammerPayload(
                                stamps = wireStamps, type = durationType,
                                testThreadingType = state.testThreadingType.value,
                                deviceManufacturer = android.os.Build.MANUFACTURER.replaceFirstChar { it.uppercaseChar() },
                                deviceModel = engine.getDeviceModel(), os = 2,
                                osVersion = engine.getAndroidVersion(),
                                osBuild = engine.getOsBuild().ifBlank { null },
                                securityPatch = engine.getSecurityPatch().ifBlank { null },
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
                                stressMode = state.stressMode.value,
                                gpuBaselineFps = card?.gpuBaselineFps,
                                gpuDeliveredCapacity = card?.gpuDeliveredCapacity?.toDouble(),
                                gpuSustainedRatio = card?.gpuSustainedRatio?.toDouble(),
                                gpuName = card?.gpuName?.ifEmpty { null }
                            )
                            val runId = com.example.thermohammer.network.ApiClient.api.submitHammer(payload)
                            stressServerId = runId

                            currentPendingResultId?.let { pid ->
                                kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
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
                },
                onSavePending = {
                    submitSuccess = "SAVED TO PENDING RESULTS!"
                },
                onDismiss = { closeSummary() },
                onShare = {
                    stressCard()?.let { c ->
                        coroutineScope.launch { ShareSheet.shareCard(context, c, "thermohammer-stress-${stressServerId ?: stressRunAt}.png") }
                    }
                },
                lostSpeedWhileCool = card != null &&
                    SpeedCheck.lostSpeedWhileCool(card.deliveredCapacity.toDouble(), card.throttleOnsetSec, stamps),
                onFindLostSpeed = { showSpeedCheck = true },
                onPresent = { presentCard = stressCard() },
                onExportCsv = {
                    val baseline = card?.baselineIps ?: state.baselineIps
                    val at = stressRunAt.takeIf { it > 0 } ?: System.currentTimeMillis()
                    coroutineScope.launch {
                        val csv = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Default) { CsvExport.stress(stamps, baseline) }
                        ShareSheet.shareFile(context, csv, CsvExport.fileName("stress", MyDeviceName.get(context), at))
                    }
                }
            )
        }
        AnimatedVisibility(showBenchResult, enter = overlayEnter, exit = overlayExit) {
            state.benchResult?.let { result ->
                val outcome = benchOutcome?.takeIf { it.recordId == benchRecordId }
                com.example.thermohammer.ui.overlays.BenchmarkResultOverlay(
                    result = result,
                    deviceName = engine.getDeviceModel(),
                    history = benchRecords,
                    recordId = benchRecordId,
                    osVersion = engine.getAndroidVersion(),
                    isNetworkConnected = isNetworkConnected,
                    isSubmitting = benchSubmitting,
                    // submitted from here (this session), its certificate or MY RUNS
                    onBoard = benchRecordOnScreen()?.submitted == true || benchSubmitMsg != null,
                    rank = outcome?.rank,
                    submitError = benchSubmitErr,
                    highlights = outcome?.highlights.orEmpty(),
                    challengeable = (outcome?.serverId ?: benchRecordOnScreen()?.serverId) != null,
                    duel = outcome?.duel,
                    onSendBack = outcome?.let { o -> o.duel?.let { d -> {
                        val text = ShareLinks.duelText(MyDeviceName.get(context), d.opponent?.deviceModel?.trim().orEmpty(),
                            o.score, d.opponent?.totalScore ?: 0, d.won, ShareLinks.runUrl(o.serverId))
                        ShareSheet.shareText(context, text)
                    } } },
                    onTurnOnUpdateNotice = if (outcome != null && offerUpdateNotice()) ({
                        noticeStore.permissionAsked = true; noticeAsked = true
                        noticePermission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
                    }) else null,
                    onSubmit = {
                        // the run on screen is what gets sent, even if its saved copy can't be read back — never a silent no-op
                        val saved = benchRecords.firstOrNull { it.id == benchRecordId }
                        submitBenchmark(saved ?: BenchmarkRecord.of(result, benchRecordId ?: java.util.UUID.randomUUID().toString(),
                            System.currentTimeMillis()))
                    },
                    onCopyReport = {
                        val text = benchRecordId?.let { com.example.thermohammer.data.BenchmarkReportStore(context).load(it) }
                            ?: benchReportText(result, benchRecordOnScreen()?.timestamp ?: System.currentTimeMillis())
                        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
                        cm.setPrimaryClip(android.content.ClipData.newPlainText("ThermoHammer benchmark report", text))
                        Toast.makeText(context, "Report copied — paste it anywhere", Toast.LENGTH_SHORT).show()
                    },
                    onDismiss = { closeBenchResult() },
                    onShare = {
                        val c = benchCard(result)
                        val rec = benchRecordOnScreen()
                        coroutineScope.launch {
                            ShareSheet.shareCard(context, c, "thermohammer-run-${rec?.serverId ?: rec?.timestamp ?: System.currentTimeMillis()}.png")
                        }
                    },
                    onFindLostSpeed = { showSpeedCheck = true },
                    onPresent = { presentCard = benchCard(result) },
                    onCertificate = if (result.isVerified && result.isComplete) ({ showCertificate = true }) else null,
                    onExportCsv = {
                        val at = benchRecordOnScreen()?.timestamp ?: System.currentTimeMillis()
                        coroutineScope.launch {
                            val csv = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Default) { CsvExport.benchmark(result) }
                            ShareSheet.shareFile(context, csv, CsvExport.fileName("benchmark", MyDeviceName.get(context), at))
                        }
                    }
                )
            }
        }
        AnimatedVisibility(showMyRuns, enter = overlayEnter, exit = overlayExit) {
            com.example.thermohammer.ui.overlays.MyRunsOverlay(
                isNetworkConnected = isNetworkConnected,
                onDismiss = { showMyRuns = false },
                onChanged = {
                    coroutineScope.launch {
                        benchRecords = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { benchStore.current() }
                    }
                }
            )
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

        AnimatedVisibility(showCertificate && showBenchResult, enter = overlayEnter, exit = overlayExit) {
            state.benchResult?.let { result ->
                val rec = benchRecordOnScreen()
                val health = remember(rec?.id) {
                    HealthMemoStore.load(context)?.takeIf { it.recordId != null && it.recordId == rec?.id && it.percent != null }
                        ?.let { "${it.percent}% of the median ${it.model} (${it.runs} runs)" }
                }
                val device = MyDeviceName.get(context)
                com.example.thermohammer.ui.overlays.HealthCertificateOverlay(
                    device = device,
                    osVersion = rec?.osVersion ?: engine.getAndroidVersion(),
                    date = com.example.thermohammer.data.ShareLinks.date(rec?.timestamp ?: System.currentTimeMillis()),
                    total = result.total,
                    healthLine = health,
                    serverId = rec?.serverId,
                    isNetworkConnected = isNetworkConnected,
                    isSubmitting = benchSubmitting,
                    submitError = benchSubmitErr,
                    onSubmit = {
                        submitBenchmark(rec ?: BenchmarkRecord.of(result, benchRecordId ?: java.util.UUID.randomUUID().toString(),
                            System.currentTimeMillis()))
                    },
                    onShareLink = { url ->
                        com.example.thermohammer.telemetry.AppTelemetry.logResultShared("certificate", onBoard = true)
                        ShareSheet.shareText(context, com.example.thermohammer.data.ShareLinks.certificateText(device, url))
                    },
                    onDismiss = { showCertificate = false }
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

        // ── GPU stage — full-screen live render while a GPU mode is active ──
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
}

// ── Cooldown chip — live descent toward the fair-start target ─────────────────

@Composable
private fun CooldownChip(state: com.example.thermohammer.engine.StressState) {
    val color = Forge.phaseCooldown
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier
            .clip(RoundedCornerShape(8.dp))
            .background(color.copy(alpha = 0.10f))
            .border(1.dp, color.copy(alpha = 0.3f), RoundedCornerShape(8.dp))
            .padding(horizontal = 10.dp, vertical = 5.dp)
    ) {
        Text("❄", color = color, fontSize = 9.sp)
        Text(
            // Busy: Android is still at work in the background (e.g. optimizing a just-installed
            // app) — part of the cooldown; the benchmark starts by itself once the phone is quiet.
            if (state.busyWait) "GETTING READY  ·  %ds".format(state.cooldownElapsedSec)
            else "COOLING %s° → %.0f°  ·  %ds".format(
                if (state.cpuTemp > 0f) "%.1f".format(state.cpuTemp) else "--",
                state.cooldownTargetC,
                state.cooldownElapsedSec
            ),
            style = TextStyle(
                color = color, fontSize = 9.sp, fontFamily = InstrumentMono,
                fontWeight = FontWeight.Black, letterSpacing = 1.sp
            )
        )
    }
}

// ── Attribution chip — the live "why" under the reactor ───────────────────────

@Composable
private fun AttributionChip(attribution: Attribution) {
    val color = attributionColor(attribution)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(7.dp),
        modifier = Modifier
            .clip(RoundedCornerShape(8.dp))
            .background(color.copy(alpha = 0.10f))
            .border(1.dp, color.copy(alpha = 0.3f), RoundedCornerShape(8.dp))
            .padding(horizontal = 10.dp, vertical = 5.dp)
    ) {
        Box(Modifier.size(6.dp).clip(RoundedCornerShape(3.dp)).background(color))
        Text(
            attributionLabel(attribution),
            style = TextStyle(
                color = color, fontSize = 9.sp, fontFamily = InstrumentMono,
                fontWeight = FontWeight.Black, letterSpacing = 1.sp
            )
        )
    }
}

// ── Tab bar ────────────────────────────────────────────────────────────────────

@Composable
fun BottomTabBar(selectedTab: Int, onTabSelected: (Int) -> Unit) {
    val tabs = listOf("⬤  DIAGNOSTICS" to 0, "♛  LEADERBOARD" to 1)
    Row(
        Modifier
            .fillMaxWidth()
            .background(Forge.surface.copy(alpha = 0.95f))
            .border(width = 1.dp, color = Forge.hairline)
            .padding(vertical = 10.dp),
        horizontalArrangement = Arrangement.SpaceEvenly
    ) {
        tabs.forEach { (label, idx) ->
            val isSelected = selectedTab == idx
            val color by animateColorAsState(
                if (isSelected) Forge.ink0 else Forge.ink2,
                animationSpec = tween(300), label = "tab_color_$idx"
            )
            Column(
                Modifier
                    .clip(RoundedCornerShape(12.dp))
                    .clickable { onTabSelected(idx) }
                    .padding(horizontal = 24.dp, vertical = 6.dp),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                Text(
                    label,
                    style = TextStyle(
                        color = color, fontSize = 10.sp, fontFamily = InstrumentMono,
                        fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Normal,
                        letterSpacing = 1.sp
                    )
                )
                // sliding underline indicator
                val underlineW by animateDpAsState(
                    if (isSelected) 18.dp else 0.dp,
                    animationSpec = tween(300, easing = FastOutSlowInEasing), label = "tab_ul_$idx"
                )
                if (underlineW > 0.dp) {
                    Spacer(Modifier.height(4.dp))
                    Box(
                        Modifier
                            .width(underlineW)
                            .height(2.dp)
                            .clip(RoundedCornerShape(1.dp))
                            .background(Forge.phaseMeasured)
                    )
                }
            }
        }
    }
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

/** Home: the way into FIND MY LOST SPEED, always there when nothing is running. */
@Composable
private fun LostSpeedCard(onClick: () -> Unit) {
    val accent = Forge.phaseMeasured
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(Forge.surface)
            .border(1.dp, accent.copy(alpha = 0.25f), RoundedCornerShape(14.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            Modifier.size(22.dp).clip(RoundedCornerShape(6.dp)).background(accent.copy(alpha = 0.15f)),
            contentAlignment = Alignment.Center
        ) {
            Text("⚡", color = accent, fontSize = 11.sp, fontWeight = FontWeight.Black)
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text("FIND MY LOST SPEED", style = ThermoType.data(10f, Forge.ink0, FontWeight.Bold))
            Spacer(Modifier.height(2.dp))
            Text("30-second check of what's slowing your phone down", style = ThermoType.annotation(8f, Forge.ink1))
        }
        Text("→", color = Forge.ink2, fontSize = 14.sp, fontWeight = FontWeight.Bold)
    }
}

@Composable
fun PendingRunsBanner(count: Int, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(Forge.raised)
            .border(1.dp, Ramp.at(0.5f).copy(alpha = 0.3f), RoundedCornerShape(14.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            Modifier.size(22.dp).clip(RoundedCornerShape(6.dp)).background(Ramp.at(0.5f).copy(alpha = 0.15f)),
            contentAlignment = Alignment.Center
        ) {
            Text("⚠", color = Ramp.at(0.5f), fontSize = 11.sp, fontWeight = FontWeight.Black)
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(
                "UNSUBMITTED RESULTS",
                style = ThermoType.data(10f, Forge.ink0, FontWeight.Bold)
            )
            Spacer(Modifier.height(2.dp))
            Text(
                "$count locally saved run${if (count > 1) "s" else ""} — tap to submit",
                style = ThermoType.annotation(8f, Forge.ink1)
            )
        }
        Text("→", color = Forge.ink2, fontSize = 14.sp, fontWeight = FontWeight.Bold)
    }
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
