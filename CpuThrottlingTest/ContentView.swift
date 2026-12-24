import StoreKit
import SwiftUI
import UIKit

// ─────────────────────────────────────────────────────────────────────────────
// THERMOHAMMER — the app's frame: three tabs (Test · Rankings · My iPhone), and
// everything that opens over them: the benchmark's stage and result, the stress
// test's setup, live view and result, "Before we start", the phone check, the
// speed check and the presentation.
// ─────────────────────────────────────────────────────────────────────────────

enum AppTab: Int, CaseIterable { case home, rankings, myPhone }

struct ContentView: View {
    @StateObject private var engine = StressEngine.shared
    @StateObject private var networkMonitor = NetworkMonitor.shared
    @StateObject private var pendingStore = PendingResultStore.shared
    @StateObject private var runHistory = RunHistoryStore.shared
    @StateObject private var bench = BenchmarkEngine.shared
    @StateObject private var overlays = AppOverlays.shared   // speed check · presentation · certificate · my runs
    @StateObject private var benchHistory = BenchmarkHistoryStore.shared
    @StateObject private var benchDismissals = BenchmarkUpdateDismissals.shared
    @StateObject private var challenges = ChallengeStore.shared   // a pending challenge, answers to this device's own
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview   // the App Store's rating sheet (ReviewPrompt)
    @State private var runBenchmark = true             // what "Before we start" starts: the benchmark or the stress test

    @State private var selectedDuration: TestDuration = .minutes5
    @State private var selectedThreadingType: StressThreadingType = .multi
    @State private var selectedTab: AppTab = .home
    @State private var rankingsBoard = 0                // 0 the benchmark board · 1 the stress board
    @State private var rankingsCovered = false          // a run's details or a comparison fill Rankings: no tab bar then
    // the welcome: on first launch, and whenever the header's "?" asks for it (not for -autoBenchmark checks)
    @AppStorage("welcome.seen") private var welcomeSeen = false
    @State private var showWelcome = false

    // screens over the tabs
    @State private var showPreflight = false
    @State private var showStressSetup = false
    @State private var showDiagnostics = false
    @State private var showPhoneCheckIntro = false
    @State private var showVerdict = false
    @State private var showAbort = false
    @State private var showConnectionRequest = false
    @State private var retainedScorecard: Scorecard? = nil   // kept mounted through exit animation
    @State private var retainedStamps: [StampV2] = []
    @State private var retainedCurve: [Double] = []             // the verdict's run as % of baseline (StressCurve)
    @State private var retainedDate = Date()

    // submission
    @State private var isSubmittingScore = false
    @State private var submitSuccessMessage: String? = nil
    @State private var submitErrorMessage: String? = nil
    @State private var currentPendingResultId: UUID? = nil
    @State private var stressServerId: Int? = nil          // the verdict's run once on the leaderboard (X-Run-Id)
    // AutoSend for the stress result (the benchmark's is in BenchmarkResultView): whether this verdict already sent its run
    @State private var stressAutoSendHandled = false

    private var capacity: Double {
        guard engine.state.baselineIps > 0 else { return 100 }
        return min(110, engine.state.liveIps / engine.state.baselineIps * 100)
    }

    private var model: String { LeaderboardService.shared.getDeviceModelName() }

    /// This phone vs. itself across an OS update — nil when there is nothing honest to say.
    private var currentUpdateInsight: UpdateImpact.Insight? {
        runHistory.insight(deviceModel: model, osVersion: UIDevice.current.systemVersion, osBuild: StressEngine.osBuild())
    }

    /// The same for the benchmark: this phone's benchmark runs before and after an OS update.
    private var benchUpdateInsight: BenchmarkUpdateImpact.Insight? {
        guard let i = BenchmarkUpdateImpact.insight(history: benchHistory.records, deviceModel: model,
                                                    osVersion: UIDevice.current.systemVersion, osBuild: StressEngine.osBuild()),
              !benchDismissals.keys.contains(i.dismissKey) else { return nil }
        return i
    }

    private var tabBarHidden: Bool { selectedTab == .rankings && rankingsCovered }

    /// A running test's stage and the presentation are dark: the status bar and the system's own controls follow them.
    private var onStage: Bool { bench.phase == .running || overlays.present != nil }

    var body: some View {
        ZStack {
            Forge.bg.ignoresSafeArea()

            tabContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    if !tabBarHidden {
                        AppTabBar(selected: $selectedTab)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.easeOut(duration: 0.22), value: tabBarHidden)

            // ── screens over the tabs ──
            if showStressSetup {
                StressSetupScreen(duration: $selectedDuration, threading: $selectedThreadingType,
                                  onStart: { runBenchmark = false; ThermoHaptics.tap(); showPreflight = true },
                                  onClose: { withAnimation(.easeOut(duration: 0.2)) { showStressSetup = false } })
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                    .zIndex(5)
            }

            if showDiagnostics {
                DiagnosticsScreen(engine: engine, threading: selectedThreadingType) {
                    withAnimation(.easeOut(duration: 0.2)) { showDiagnostics = false }
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
                .zIndex(6)
            }

            if showPhoneCheckIntro {
                PhoneCheckIntro(onRun: {
                    showPhoneCheckIntro = false
                    startBenchmarkFlow()
                }, onClose: { withAnimation(.easeOut(duration: 0.2)) { showPhoneCheckIntro = false } })
                .transition(.move(edge: .trailing).combined(with: .opacity))
                .zIndex(7)
            }

            if engine.isRunning {
                StressLiveScreen(engine: engine, threading: selectedThreadingType)
                    .transition(.opacity)
                    .zIndex(9)
            }

            if showPreflight {
                PreflightScreen(
                    benchmark: runBenchmark,
                    stressMinutes: Int((selectedDuration.timeInterval ?? 300) / 60),
                    onStart: {
                        withAnimation(.easeOut(duration: 0.2)) { showPreflight = false; showStressSetup = false }
                        if runBenchmark { bench.start() }
                        else { engine.startTest(duration: selectedDuration, threadingType: selectedThreadingType) }
                    },
                    onCancel: { withAnimation(.easeOut(duration: 0.2)) { showPreflight = false } }
                )
                .transition(.move(edge: .trailing).combined(with: .opacity))
                .zIndex(10)
            }

            if let sc = retainedScorecard {
                StressResultScreen(
                    scorecard: sc,
                    stamps: retainedStamps,
                    card: stressCard(sc),
                    submitting: isSubmittingScore,
                    submitMsg: submitSuccessMessage,
                    submitError: submitErrorMessage,
                    canSubmit: sc.isVerified && submitSuccessMessage == nil,
                    online: networkMonitor.isConnected,
                    lostWhileCool: SpeedCheck.slowedWhileCool(capacity: sc.deliveredCapacity, onsetSec: sc.throttleOnsetSec,
                                                              stamps: retainedStamps.map { ($0.elapsedMs, $0.thermalState) }),
                    onSubmit: submitScore,
                    onCompare: {
                        closeStressResult()
                        rankingsBoard = 1
                        withAnimation(.easeInOut(duration: 0.25)) { selectedTab = .rankings }
                    },
                    onRunAgain: {
                        // the same test again (its length and threads are still what the run used), then "Before we start"
                        closeStressResult()
                        runBenchmark = false
                        ThermoHaptics.tap()
                        showPreflight = true
                    },
                    onDismiss: closeStressResult
                )
                .task(id: networkMonitor.isConnected) { await stressAutoSend() }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                .zIndex(11)
            }

            if showAbort {
                AbortOverlay(elapsed: engine.state.elapsed) {
                    withAnimation(.easeOut(duration: 0.2)) { showAbort = false }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
                .zIndex(12)
            }

            if showConnectionRequest {
                ConnectionOverlay(
                    onRetry: {
                        withAnimation(.easeOut(duration: 0.2)) { showConnectionRequest = false }
                        submitScore()
                    },
                    onDismiss: { withAnimation(.easeOut(duration: 0.2)) { showConnectionRequest = false } }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
                .zIndex(13)
            }
        }
        .animation(.easeOut(duration: 0.25), value: showStressSetup)
        .animation(.easeOut(duration: 0.25), value: showPreflight)
        .animation(.easeOut(duration: 0.25), value: showDiagnostics)
        .animation(.easeOut(duration: 0.25), value: showPhoneCheckIntro)
        .animation(.easeOut(duration: 0.25), value: engine.isRunning)
        .overlay { benchmarkLayer }   // the running test's stage is dark
        .overlay { appLayer }         // above the benchmark's result, which opens some of them
        .overlay {
            if (!welcomeSeen || showWelcome || ProcessInfo.processInfo.arguments.contains("-welcomePage") || ProcessInfo.processInfo.arguments.contains("-welcomeTour")) && !bench.isRunning && !engine.isRunning
                && !ProcessInfo.processInfo.arguments.contains("-autoBenchmark") {
                WelcomeView {
                    withAnimation(.easeOut(duration: 0.35)) { welcomeSeen = true; showWelcome = false }
                }
                .transition(.opacity.combined(with: .scale(scale: 1.04)))
            }
        }
        .animation(.easeOut(duration: 0.35), value: showWelcome)
        .preferredColorScheme(onStage ? .dark : .light)
        .tint(DS.teal)
        .onChange(of: engine.isRunning) { running in
            if !running { handleRunEnd() }
        }
        .onAppear {   // simulator checks: `simctl launch … -autoBenchmark` runs the benchmark without the launch checks
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-autoBenchmark") { runBenchmark = true; bench.start() }
            // `-lostSpeed` opens FIND MY LOST SPEED; with `-lostSpeedStart` it runs the check (the second one if a first is saved)
            if args.contains("-lostSpeed") {
                overlays.lostSpeed = true
                if args.contains("-lostSpeedStart") { SpeedCheckRunner.shared.start(again: true) }
            }
            // `-askForRating` asks as if a verified, complete run's result was just closed (the limits still apply)
            if args.contains("-askForRating") { askForRating(verified: true, complete: true, pleased: true) }
            // `-myRuns` opens My phone, where the runs are (`-benchmarkPicked` is kept for older check scripts)
            if args.contains("-benchmarkPicked") { runBenchmark = true }
            if args.contains("-myRuns") { overlays.myRuns = true }
            // screenshot checks: `-tab rankings|rankingsStress|myPhone`, `-screen preflight|stressSetup|diagnostics|phoneCheck`
            if let i = args.firstIndex(of: "-tab"), i + 1 < args.count {
                selectedTab = args[i + 1].hasPrefix("rankings") ? .rankings : args[i + 1] == "myPhone" ? .myPhone : .home
                if args[i + 1] == "rankingsStress" { rankingsBoard = 1 }
            }
            if let i = args.firstIndex(of: "-screen"), i + 1 < args.count {
                switch args[i + 1] {
                case "preflight": runBenchmark = true; showPreflight = true
                case "stressSetup": showStressSetup = true
                case "diagnostics": showDiagnostics = true
                case "phoneCheck": openPhoneCheck()
                default: break
                }
            }
            if overlays.myRuns { overlays.myRuns = false; selectedTab = .myPhone }
            challengeChecks()
        }
        // thermohammer://challenge/{id}: a run's page on the site opened in the app — the challenge is pending from now on
        .onOpenURL { url in
            if let id = ChallengeLink.parse(url) { challenges.receive(id, source: "link") }
        }
        // a challenge just came in (a link, or TAKE THE CHALLENGE on the board): to Home, where its card is
        .onChange(of: challenges.pending?.receivedAt) { received in
            if received != nil { withAnimation(.easeInOut(duration: 0.28)) { selectedTab = .home } }
        }
        // "my runs" asked for from anywhere (the result, a check): they live on My phone
        .onChange(of: overlays.myRuns) { open in
            if open { overlays.myRuns = false; withAnimation(.easeInOut(duration: 0.25)) { selectedTab = .myPhone } }
        }
        .onChange(of: networkMonitor.isConnected) { online in if online { challengeChecks() } }
        .onChange(of: scenePhase) { phase in if phase == .active { challengeChecks() } }
        .onChange(of: selectedTab) { tab in if tab == .home { challengeChecks() } }
    }

    // MARK: tabs

    @ViewBuilder private var tabContent: some View {
        switch selectedTab {
        case .home:
            HomeScreen(
                cards: { homeCards },
                onRunBenchmark: startBenchmarkFlow,
                onStress: { ThermoHaptics.tap(); withAnimation(.easeOut(duration: 0.25)) { showStressSetup = true } },
                onPhoneCheck: openPhoneCheck,
                onLostSpeed: { ThermoHaptics.tap(); overlays.lostSpeed = true },
                onDiagnostics: { ThermoHaptics.tap(); withAnimation(.easeOut(duration: 0.25)) { showDiagnostics = true } },
                onHelp: { showWelcome = true },
                onDetails: { withAnimation(.easeInOut(duration: 0.25)) { selectedTab = .myPhone } },
                updateLine: updatePromptLine
            )
            .transition(.opacity)
        case .rankings:
            RankingsScreen(board: $rankingsBoard, covered: $rankingsCovered)
                .transition(.opacity)
        case .myPhone:
            MyPhoneScreen(
                onRunBenchmark: startBenchmarkFlow,
                onPhoneCheck: openPhoneCheck,
                stressUpdate: { stressUpdateCard }
            )
            .transition(.opacity)
        }
    }

    /// "iOS 26.4 is new. Test again to compare.": the amber line in Home's last-result card while the OS is newer than the
    /// last test (the update's change, once there is a run on it, is the banner below).
    private var updatePromptLine: String? {
        guard !engine.isRunning, case .prompt(let p)? = benchUpdateInsight else { return nil }
        return "\(LeaderboardService.isMac ? "macOS" : "iOS") \(p.nowOsVersion) is new. Test again to compare."
    }

    /// Home's banners, in the spec's order: what an update changed, then the challenges — only when they apply. Each is a
    /// compact row so Start stays on the first screen; the full story is a tap away.
    @ViewBuilder private var homeCards: some View {
        if !engine.isRunning, let insight = benchUpdateInsight, updatePromptLine == nil {
            BenchmarkUpdateCard(
                insight: insight,
                onRun: startBenchmarkFlow,
                onDismiss: { withAnimation(.easeOut(duration: 0.2)) { benchDismissals.dismiss(insight) } },
                onOpen: { withAnimation(.easeInOut(duration: 0.25)) { selectedTab = .myPhone } }   // the full update details
            )
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
        if !engine.isRunning, let answer = challenges.answers.first {
            ChallengeAnsweredCard(answer: answer, more: challenges.answers.count - 1) {
                withAnimation(.easeOut(duration: 0.2)) { challenges.markSeen(answer) }
            }
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
        if !engine.isRunning, let challenge = challenges.active {
            ChallengeCard(
                challenge: challenge,
                onTake: startBenchmarkFlow,     // exactly the Run benchmark button: "Before we start", then the run
                onDismiss: { withAnimation(.easeOut(duration: 0.2)) { challenges.dismiss() } }
            )
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    /// The stress test before and after an OS update (My phone).
    @ViewBuilder private var stressUpdateCard: some View {
        if !engine.isRunning, let insight = currentUpdateInsight {
            UpdateImpactCard(
                insight: insight,
                onRetest: { rec in
                    // Repeat exactly the test the old result came from, then "Before we start".
                    selectedDuration = rec.durationType == 1 ? .minutes15 : rec.durationType == 2 ? .minutes30 : .minutes5
                    selectedThreadingType = StressThreadingType(rawValue: rec.threadingType) ?? .multi
                    runBenchmark = false
                    ThermoHaptics.tap()
                    showPreflight = true
                },
                onDismiss: { withAnimation(.easeOut(duration: 0.2)) { runHistory.dismiss(insight) } }
            )
        }
    }

    // MARK: flows

    /// Run benchmark: "Before we start", then the run.
    private func startBenchmarkFlow() {
        runBenchmark = true
        ThermoHaptics.tap()
        withAnimation(.easeOut(duration: 0.25)) { showPreflight = true }
    }

    /// The phone check is the health certificate of this device's latest verified, complete run; without one, how to get it.
    private func openPhoneCheck() {
        ThermoHaptics.tap()
        let rows = MyRuns.build(benchHistory.records, deviceModel: model).rows
        if let r = rows.first(where: { $0.record.validityFlags == 0 && $0.record.complete })?.record {
            overlays.certificate = CertificateRequest(record: r, device: model,
                                                      os: LeaderboardService.osLabel(LeaderboardService.osPlatform, r.osVersion ?? UIDevice.current.systemVersion),
                                                      total: r.score)
        } else {
            withAnimation(.easeOut(duration: 0.25)) { showPhoneCheckIntro = true }
        }
    }

    private func closeStressResult() {
        let verified = retainedScorecard?.isVerified ?? false
        withAnimation(.easeOut(duration: 0.2)) { showVerdict = false; retainedScorecard = nil }
        retainedStamps = []
        // a verdict is only shown for a run that finished. A stress result has no verdict among other units of its model, no
        // "faster than" line and no duel, so nothing on it counts as good news for ReviewPolicy.pleased: no ask
        askForRating(verified: verified, complete: true, pleased: false)
    }

    /**
     The pending challenge's run when it isn't known yet (it came in offline), and who took this device's challenges — the
     latter at most every 10 minutes (ChallengeStore): on start, and whenever Home comes back. Online only.
     */
    private func challengeChecks() {
        guard networkMonitor.isConnected else { return }
        Task {
            await challenges.loadOpponent()
            await challenges.checkAnswers(ownIds: benchHistory.records.compactMap(\.serverId))
        }
    }

    /**
     A finished run's result was closed: the moment the app may ask for an App Store rating, once the card has left the
     screen. `ReviewPolicy` decides whether it does.
     */
    private func askForRating(verified: Bool, complete: Bool, pleased: Bool) {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            ReviewPrompt.onResultClosed(verified: verified, complete: complete, pleased: pleased) { requestReview() }
        }
    }

    /**
     AutoSend for the stress result, as BenchmarkResultView does for the benchmark: send the verdict's run on its own through
     the same submit as its button (unless the switch on My phone was turned off). Once per verdict, so a failed send isn't
     tried again by itself.
     */
    private func stressAutoSend() async {
        guard !stressAutoSendHandled, let sc = retainedScorecard else { return }
        let action = AutoSend.decide(state: AutoSendStore.shared.state, eligible: sc.isVerified && networkMonitor.isConnected,
                                     alreadySent: submitSuccessMessage != nil || isSubmittingScore, releaseBuild: AutoSend.releaseBuild)
        guard action == .send else { return }
        stressAutoSendHandled = true
        submitScore()
    }

    /** The benchmark: the stage while it runs, then the result. */
    @ViewBuilder private var benchmarkLayer: some View {
        ZStack {
            if bench.isRunning {
                BenchmarkStageView(engine: bench)
                    .transition(.opacity)
                    .zIndex(20)
            }
            if bench.phase == .done, let result = bench.result {
                BenchmarkResultView(
                    result: result, record: bench.record,
                    onSeeRankings: { pleased in
                        withAnimation(.easeOut(duration: 0.2)) { bench.dismissResult() }
                        rankingsBoard = 0
                        selectedTab = .rankings
                        askForRating(verified: result.isVerified, complete: result.isComplete, pleased: pleased)
                    },
                    onRetest: {
                        withAnimation(.easeOut(duration: 0.2)) { bench.dismissResult() }
                        startBenchmarkFlow()
                    },
                    onDismiss: { pleased in
                        withAnimation(.easeOut(duration: 0.2)) { bench.dismissResult() }
                        askForRating(verified: result.isVerified, complete: result.isComplete, pleased: pleased)
                    })
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                .zIndex(21)
            }
            if bench.phase == .done, bench.result == nil, let error = bench.error {
                BenchmarkStoppedScreen(error: error, onRetry: {
                    bench.dismissResult()
                    startBenchmarkFlow()
                }, onClose: { bench.dismissResult() })
                .zIndex(21)
            }
        }
        .animation(.easeOut(duration: 0.25), value: bench.phase)
    }

    /** The layers any screen can open (AppOverlays): find my lost speed, the phone check, a run's presentation. */
    @ViewBuilder private var appLayer: some View {
        ZStack {
            if overlays.lostSpeed {
                LostSpeedView { withAnimation(.easeOut(duration: 0.2)) { overlays.lostSpeed = false } }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(30)
            }
            if let request = overlays.certificate {
                CertificateView(request: request) { withAnimation(.easeOut(duration: 0.2)) { overlays.certificate = nil } }
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                    .zIndex(30)
            }
            if let card = overlays.present {
                PresentView(card: card) { withAnimation(.easeOut(duration: 0.25)) { overlays.present = nil } }
                    .transition(.opacity)
                    .zIndex(31)
            }
        }
        .animation(.easeOut(duration: 0.25), value: overlays.lostSpeed)
        .animation(.easeOut(duration: 0.25), value: overlays.certificate != nil)
        .animation(.easeOut(duration: 0.3), value: overlays.present != nil)
    }

    // MARK: run end → persist + verdict

    /// The verdict's run as its share card and presentation show it.
    private func stressCard(_ sc: Scorecard) -> StressCard {
        StressCard(device: model,
                   os: LeaderboardService.osLabel(LeaderboardService.osPlatform, UIDevice.current.systemVersion),
                   date: retainedDate, chip: BenchmarkUpload.chipName(), capacity: sc.deliveredCapacity,
                   minutes: Int((engine.testDuration.timeInterval ?? 300) / 60), load: "CPU",
                   threads: engine.testThreadingType == .single ? "1 THREAD" : "MULTI THREAD",
                   curve: retainedCurve, durationS: Double(retainedStamps.last?.elapsedMs ?? 0) / 1000,
                   onsetSec: sc.throttleOnsetSec, verified: sc.isVerified, serverId: stressServerId, mine: true)
    }

    private func handleRunEnd() {
        guard engine.state.stamps.count > 0 else {
            if engine.wasCancelledDueToBackground || engine.abortedByUser {
                withAnimation(.easeOut(duration: 0.2)) { showAbort = true }
            }
            return
        }
        let sc = engine.state.scorecard
        let wireStamps = engine.state.stamps.map {
            DeviceHammerStamp(elapsedMs: $0.elapsedMs, score: Int($0.ipsTotal), thermalState: $0.thermalState)
        }
        let minStability = engine.state.stamps.map { Double($0.ipsTotal) / max(1, engine.state.baselineIps) * 100 }.min() ?? 100
        let worst = engine.state.stamps.map { $0.thermalState }.max() ?? 0

        let pending = PendingTestResult(
            id: UUID(),
            timestamp: Date().timeIntervalSince1970,
            durationSeconds: Int(engine.state.elapsed),
            testDurationType: { switch engine.testDuration { case .minutes5: return 0; case .minutes15: return 1; case .minutes30: return 2 } }(),
            testThreadingType: engine.testThreadingType.rawValue,
            minStability: minStability,
            finalStability: capacity,
            worstThermalState: worst,
            stamps: wireStamps,
            deviceModel: model,
            deviceManufacturer: "Apple",
            osVersion: UIDevice.current.systemVersion,
            sessionId: 0,
            encryptionKey: "",
            baselineScore: Int(sc?.baselineIps ?? 0),
            deliveredCapacity: sc?.deliveredCapacity,
            sustainedRatio: sc?.sustainedRatio,
            throttleOnsetSec: sc?.throttleOnsetSec,
            confidence: sc?.confidence,
            validityFlags: sc?.validityFlags,
            socModel: StressEngine.socModel(),
            clusterTopology: engine.topology.describe(),
            osBuild: StressEngine.osBuild(),
            specs: DeviceSpecs.current
        )
        PendingResultStore.shared.saveResult(pending)
        currentPendingResultId = pending.id
        stressServerId = nil
        submitSuccessMessage = nil
        submitErrorMessage = nil
        stressAutoSendHandled = false

        // Local history for the before/after-update comparison (never uploaded), with the run's curve for sharing later.
        if engine.wasCompleted, let sc {
            runHistory.add(RunRecord(
                id: pending.id, timestamp: pending.timestamp,
                deviceModel: pending.deviceModel, osVersion: pending.osVersion, osBuild: pending.osBuild,
                durationType: pending.testDurationType, threadingType: engine.testThreadingType.rawValue,
                capacity: sc.deliveredCapacity, onsetSec: sc.throttleOnsetSec,
                validityFlags: sc.validityFlags, confidence: sc.confidence,
                curve: StressCurve.downsample(StressCurve.percentOf(engine.state.stamps.map(\.ipsTotal), baseline: sc.baselineIps))))
        }

        retainedStamps = engine.state.stamps
        retainedCurve = StressCurve.downsample(StressCurve.percentOf(engine.state.stamps.map(\.ipsTotal), baseline: sc?.baselineIps ?? 0))
        retainedDate = Date(timeIntervalSince1970: pending.timestamp)
        if let sc {
            if sc.isVerified { ThermoHaptics.confirmed() } else { ThermoHaptics.rejected() }
            showStressSetup = false
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { retainedScorecard = sc; showVerdict = true }
        } else if engine.wasCancelledDueToBackground || engine.abortedByUser {
            withAnimation(.easeOut(duration: 0.2)) { showAbort = true }
        }
        // offline: ask for a connection — unless the run is unverified and can't be submitted anyway
        if !networkMonitor.isConnected && sc?.isVerified == true {
            withAnimation(.easeOut(duration: 0.2)) { showConnectionRequest = true }
        }
    }

    private func submitScore() {
        isSubmittingScore = true
        submitSuccessMessage = nil
        submitErrorMessage = nil
        let wireStamps = retainedStamps.map {
            DeviceHammerStamp(elapsedMs: $0.elapsedMs, score: Int($0.ipsTotal), thermalState: $0.thermalState)
        }
        let sc = retainedScorecard
        Task {
            do {
                let session = try await LeaderboardService.shared.createSession()
                let hash = ThermoHasher.computeHash(encryptionKey: session.encryptionKey, stamps: wireStamps)

                let type: Int = { switch engine.testDuration { case .minutes5: return 0; case .minutes15: return 1; case .minutes30: return 2 } }()
                let model = LeaderboardService.shared.getDeviceModelName()
                let osv = UIDevice.current.systemVersion
                let metaCanonical = "v2|\(type)|\(engine.testThreadingType.rawValue)|Apple|\(model)|\(osv)|\(Int(sc?.baselineIps ?? 0))|\(String(format: "%.4f", sc?.deliveredCapacity ?? 0))|\(sc?.validityFlags ?? 0)"
                let hashV2 = ThermoHasher.computeHashV2(encryptionKey: session.encryptionKey,
                                                        metaCanonical: metaCanonical,
                                                        stamps: wireStamps)
                let payload = HammerPayload(
                    stamps: wireStamps, type: type,
                    testThreadingType: engine.testThreadingType.rawValue,
                    deviceManufacturer: "Apple", deviceModel: model,
                    os: LeaderboardService.osPlatform, osVersion: osv,
                    sessionId: session.id, hash: hash,
                    schemaVersion: 2,
                    baselineScore: Int(sc?.baselineIps ?? 0),
                    deliveredCapacity: sc?.deliveredCapacity,
                    sustainedRatio: sc?.sustainedRatio,
                    throttleOnsetSec: sc?.throttleOnsetSec,
                    confidence: sc?.confidence,
                    validityFlags: sc?.validityFlags,
                    socModel: StressEngine.socModel(),
                    clusterTopology: engine.topology.describe(),
                    governor: nil,
                    hashV2: hashV2,
                    osBuild: StressEngine.osBuild(),
                    specs: DeviceSpecs.current
                )
                let runId = try await LeaderboardService.shared.submitScore(payload: payload)
                await MainActor.run {
                    if let pid = currentPendingResultId {
                        PendingResultStore.shared.deleteResult(id: pid)
                        if let runId { runHistory.setServerId(pid, runId) }
                    }
                    stressServerId = runId
                    isSubmittingScore = false
                    submitSuccessMessage = "On the rankings"
                }
            } catch {
                await MainActor.run {
                    isSubmittingScore = false
                    submitErrorMessage = error.localizedDescription
                }
            }
        }
    }
}

// MARK: - Tab bar

/** Test · Rankings · My iPhone: a floating white pill, the chosen one on grey. The page scrolls away under a fade of the ground. */
struct AppTabBar: View {
    @Binding var selected: AppTab

    private func item(_ t: AppTab) -> (String, String) {
        switch t {
        case .home: return ("Test", "speedometer")
        case .rankings: return ("Rankings", "chart.bar")
        case .myPhone: return ("My \(DS.deviceNoun)", LeaderboardService.isMac ? "laptopcomputer" : UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone")
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases, id: \.self) { t in
                let (label, symbol) = item(t)
                let on = selected == t
                Button {
                    ThermoHaptics.tap()
                    withAnimation(.easeInOut(duration: 0.22)) { selected = t }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: symbol)
                            .font(.system(size: 20, weight: on ? .medium : .regular))
                            .frame(height: 24)
                        Text(label).font(ThermoFont.display(14, weight: on ? .semibold : .medium)).tracking(-0.14)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundColor(on ? Forge.ink0 : Forge.ink1)
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .background(RoundedRectangle(cornerRadius: 29, style: .continuous).fill(on ? Forge.interact : .clear))
                    .contentShape(RoundedRectangle(cornerRadius: 29, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)       // three names share one line
        .padding(6)
        .softCard(radius: 35, lift: true)
        .frame(maxWidth: 460)
        .padding(.horizontal, DS.pad).padding(.top, 14).padding(.bottom, LeaderboardService.isMac ? 16 : 6)   // a Mac window has no safe area below
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(stops: [.init(color: Forge.bg.opacity(0), location: 0), .init(color: Forge.bg.opacity(0.85), location: 0.45),
                                   .init(color: Forge.bg, location: 1)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        )
    }
}

/** The benchmark ended without a result: a section failed. */
struct BenchmarkStoppedScreen: View {
    let error: String
    let onRetry: () -> Void
    let onClose: () -> Void
    var body: some View {
        MessageScreen(symbol: "exclamationmark", color: DS.amber, title: "The speed test stopped",
                      text: "A part of it couldn't finish on this \(DS.deviceNoun), so there's no score this time.\n\n\(error)") {
            ButtonPair {
                Button("Close", action: onClose).buttonStyle(SecondaryButtonStyle(height: 60, fills: true))
            } second: {
                Button("Try again", action: onRetry).buttonStyle(PrimaryButtonStyle(fills: true))
            }
        }
    }
}
