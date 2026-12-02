import StoreKit
import SwiftUI
import UIKit

// ─────────────────────────────────────────────────────────────────────────────
// THERMOHAMMER FORGE — main diagnostics screen (iOS)
// ─────────────────────────────────────────────────────────────────────────────

struct ContentView: View {
    @StateObject private var engine = StressEngine.shared
    @StateObject private var networkMonitor = NetworkMonitor.shared
    @StateObject private var pendingStore = PendingResultStore.shared
    @StateObject private var runHistory = RunHistoryStore.shared
    @StateObject private var bench = BenchmarkEngine.shared
    @StateObject private var overlays = AppOverlays.shared   // speed check · presentation · certificate
    @StateObject private var benchHistory = BenchmarkHistoryStore.shared
    @StateObject private var benchDismissals = BenchmarkUpdateDismissals.shared
    @StateObject private var challenges = ChallengeStore.shared   // a pending challenge, answers to this device's own
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview   // the App Store's rating sheet (ReviewPrompt)
    @State private var runBenchmark = true             // the run kind picked: the benchmark (as on Android) or the stress test

    @State private var selectedDuration: TestDuration = .minutes5
    @State private var selectedThreadingType: StressThreadingType = .multi
    @State private var selectedTab = 0
    // the welcome: on first launch, and whenever the header's "?" asks for it (not for -autoBenchmark checks)
    @AppStorage("welcome.seen") private var welcomeSeen = false
    @State private var showWelcome = false

    // overlays
    @State private var showPreflight = false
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

    private var capacity: Double {
        guard engine.state.baselineIps > 0 else { return 100 }
        return min(110, engine.state.liveIps / engine.state.baselineIps * 100)
    }

    /// This phone vs. itself across an OS update — nil when there is nothing honest to say.
    private var currentUpdateInsight: UpdateImpact.Insight? {
        runHistory.insight(deviceModel: LeaderboardService.shared.getDeviceModelName(),
                           osVersion: UIDevice.current.systemVersion,
                           osBuild: StressEngine.osBuild())
    }

    /// The same for the benchmark: this phone's benchmark runs before and after an OS update.
    private var benchUpdateInsight: BenchmarkUpdateImpact.Insight? {
        guard let i = BenchmarkUpdateImpact.insight(history: benchHistory.records,
                                                    deviceModel: LeaderboardService.shared.getDeviceModelName(),
                                                    osVersion: UIDevice.current.systemVersion, osBuild: StressEngine.osBuild()),
              !benchDismissals.keys.contains(i.dismissKey) else { return nil }
        return i
    }

    private var phaseProgress: Double {
        switch engine.state.phase {
        case .cooldown:    return min(1, engine.state.cooldownElapsed / 120)
        case .warmup:      return min(1, Double(engine.state.preRunIps.count) / (12.0 * 4))
        case .calibration: return min(1, max(0, Double(engine.state.preRunIps.count) - 48) / (20.0 * 4))
        case .measured:    return engine.state.duration > 0 ? min(1, engine.state.elapsed / engine.state.duration) : 0
        case .idle:        return 0
        }
    }

    private var phaseProgressLabel: String {
        switch engine.state.phase {
        case .cooldown:    return "\(engine.state.thermalState.name) → NOMINAL · \(Int(engine.state.cooldownElapsed))s"
        case .warmup:      return "settling"
        case .calibration: return "locking baseline"
        case .measured:
            let r = max(0, Int(engine.state.duration - engine.state.elapsed))
            return String(format: "T-%02d:%02d", r / 60, r % 60)
        case .idle:        return ""
        }
    }

    var body: some View {
        ZStack {
            Forge.bg.forgeGrain().ignoresSafeArea()     // the grain on the background only, as on Android

            // a Mac window (or an iPad): a sidebar and the instrument laid out across the window; a phone: one column
            GeometryReader { geo in
                if geo.size.width >= Forge.desktopWidth { desktopLayout } else { phoneLayout }
            }

            // ── overlays (animated entrances) ──
            if showPreflight {
                PreflightOverlay(
                    engine: engine,
                    onProceed: {
                        withAnimation(.easeOut(duration: 0.2)) { showPreflight = false }
                        if runBenchmark { bench.start() }
                        else { engine.startTest(duration: selectedDuration, threadingType: selectedThreadingType) }
                    },
                    onCancel: { withAnimation(.easeOut(duration: 0.2)) { showPreflight = false } }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .zIndex(10)
            }

            if retainedScorecard != nil {
                VerdictOverlay(
                    scorecard: retainedScorecard!,
                    stamps: retainedStamps,
                    submitting: isSubmittingScore,
                    submitMsg: submitSuccessMessage,
                    submitError: submitErrorMessage,
                    canSubmit: retainedScorecard!.isVerified && submitSuccessMessage == nil,
                    online: networkMonitor.isConnected,
                    card: stressCard(retainedScorecard!),
                    lostWhileCool: SpeedCheck.slowedWhileCool(capacity: retainedScorecard!.deliveredCapacity,
                                                              onsetSec: retainedScorecard!.throttleOnsetSec,
                                                              stamps: retainedStamps.map { ($0.elapsedMs, $0.thermalState) }),
                    onSubmit: submitScore,
                    onDismiss: {
                        let verified = retainedScorecard?.isVerified ?? false
                        withAnimation(.easeOut(duration: 0.2)) { showVerdict = false }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                            retainedScorecard = nil; retainedStamps = []
                        }
                        askForRating(verified: verified, complete: true)   // a verdict is only shown for a run that finished
                    }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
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
        .overlay { benchmarkLayer }   // above the grain: the stage is clean black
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
        .preferredColorScheme(.dark)
        .onChange(of: engine.isRunning) { running in
            if !running { handleRunEnd() }
        }
        .onAppear {   // simulator checks: `simctl launch … -autoBenchmark` runs the benchmark without the launch checks
            if ProcessInfo.processInfo.arguments.contains("-autoBenchmark") { runBenchmark = true; bench.start() }
            // `-lostSpeed` opens FIND MY LOST SPEED; with `-lostSpeedStart` it runs the check (the second one if a first is saved)
            if ProcessInfo.processInfo.arguments.contains("-lostSpeed") {
                overlays.lostSpeed = true
                if ProcessInfo.processInfo.arguments.contains("-lostSpeedStart") { SpeedCheckRunner.shared.start(again: true) }
            }
            // `-askForRating` asks as if a verified, complete run's result was just closed (the limits still apply)
            if ProcessInfo.processInfo.arguments.contains("-askForRating") { askForRating(verified: true, complete: true) }
            // `-myRuns` opens MY RUNS (with `-benchmarkPicked`, on the benchmark pick, where its button is)
            if ProcessInfo.processInfo.arguments.contains("-benchmarkPicked") { runBenchmark = true }
            if ProcessInfo.processInfo.arguments.contains("-myRuns") { overlays.myRuns = true }
            challengeChecks()
        }
        // thermohammer://challenge/{id}: a run's page on the site opened in the app — the challenge is pending from now on
        .onOpenURL { url in
            if let id = ChallengeLink.parse(url) { challenges.receive(id, source: "link") }
        }
        // a challenge just came in (a link, or TAKE THE CHALLENGE on the board): to the start screen, where its card is
        .onChange(of: challenges.pending?.receivedAt) { received in
            if received != nil { withAnimation(.easeInOut(duration: 0.28)) { selectedTab = 0 } }
        }
        .onChange(of: networkMonitor.isConnected) { online in if online { challengeChecks() } }
        .onChange(of: scenePhase) { phase in if phase == .active { challengeChecks() } }
        .onChange(of: selectedTab) { tab in if tab == 0 { challengeChecks() } }
    }

    /**
     The pending challenge's run when it isn't known yet (it came in offline), and who took this device's challenges — the
     latter at most every 10 minutes (ChallengeStore): on start, and whenever the start screen comes back. Online only.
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
    private func askForRating(verified: Bool, complete: Bool) {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            ReviewPrompt.onResultClosed(verified: verified, complete: complete) { requestReview() }
        }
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
                BenchmarkResultView(result: result, record: bench.record) {
                    withAnimation(.easeOut(duration: 0.2)) { bench.dismissResult() }
                    askForRating(verified: result.isVerified, complete: result.isComplete)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .zIndex(21)
            }
            if bench.phase == .done, bench.result == nil, let error = bench.error {
                ForgeOverlayScrim {
                    ForgeCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("BENCHMARK STOPPED").font(ThermoFont.mono(12, weight: .black)).foregroundColor(Ramp.at(0.85))
                            Text(error).font(ThermoFont.mono(10)).foregroundColor(Forge.ink1)
                            Button("DISMISS") { bench.dismissResult() }.font(ThermoFont.mono(11, weight: .bold))
                        }
                    }
                    .padding(24)
                }
                .zIndex(21)
            }

        }
        .animation(.easeOut(duration: 0.25), value: bench.phase)
    }

    /** The layers any screen can open (AppOverlays): MY RUNS, find my lost speed, the health certificate, a run's presentation. */
    @ViewBuilder private var appLayer: some View {
        ZStack {
            if overlays.myRuns {
                MyRunsView { withAnimation(.easeOut(duration: 0.2)) { overlays.myRuns = false } }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(29)
            }
            if overlays.lostSpeed {
                LostSpeedView { withAnimation(.easeOut(duration: 0.2)) { overlays.lostSpeed = false } }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(30)
            }
            if let request = overlays.certificate {
                CertificateView(request: request) { withAnimation(.easeOut(duration: 0.2)) { overlays.certificate = nil } }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(30)
            }
            if let card = overlays.present {
                PresentView(card: card) { withAnimation(.easeOut(duration: 0.25)) { overlays.present = nil } }
                    .transition(.opacity)
                    .zIndex(31)
            }
        }
        .animation(.easeOut(duration: 0.25), value: overlays.myRuns)
        .animation(.easeOut(duration: 0.25), value: overlays.lostSpeed)
        .animation(.easeOut(duration: 0.25), value: overlays.certificate != nil)
        .animation(.easeOut(duration: 0.3), value: overlays.present != nil)
    }

    /** Always on the diagnostics screen (but not during a run): the 30-second speed check. */
    private var lostSpeedEntry: some View {
        Button {
            ThermoHaptics.tap()
            overlays.lostSpeed = true
        } label: {
            HStack(spacing: 10) {
                StatusLED(color: Forge.phaseMeasured)
                VStack(alignment: .leading, spacing: 3) {
                    Engraved(text: "FIND MY LOST SPEED", color: Forge.phaseMeasured, size: 10)
                    Text("A 30-second check of how fast your \(ShareService.noun) really runs, then what's slowing it down.")
                        .font(ThermoFont.mono(8)).foregroundColor(Forge.ink1).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 6)
                Text("›").font(ThermoFont.mono(18)).foregroundColor(Forge.ink2)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Forge.surface)
            .cornerRadius(12)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Forge.phaseMeasured.opacity(0.25), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: header

    private var headerSection: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("THERMOHAMMER")
                        .font(ThermoFont.display(22, weight: .bold))
                        .tracking(2)
                        .foregroundColor(Forge.ink0)
                        .lineLimit(1).minimumScaleFactor(0.7)          // one line, beside the chip and the "?"
                    HStack(spacing: 4) {
                        Circle().fill(networkMonitor.isConnected ? Ramp.at(0.05) : Ramp.at(0.5))
                            .frame(width: 5, height: 5)
                        Text(networkMonitor.isConnected ? "ONLINE" : "OFFLINE")
                            .font(ThermoFont.mono(8, weight: .bold))
                            .foregroundColor(networkMonitor.isConnected ? Ramp.at(0.05) : Ramp.at(0.5))
                    }
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(Color.white.opacity(0.04)).cornerRadius(6)
                    .overlay(RoundedRectangle(cornerRadius: 6)
                        .stroke(Forge.hairline, lineWidth: 1))
                    .fixedSize()                                         // the title gives way, not the chip
                    // the welcome again: what the app does and why its numbers hold
                    Button { showWelcome = true } label: {
                        Text("?").font(ThermoFont.mono(10, weight: .bold)).foregroundColor(Forge.ink1)
                            .frame(width: 20, height: 20)
                            .overlay(Circle().stroke(Forge.ink2.opacity(0.6), lineWidth: 1))
                    }
                }
                Text("\(LeaderboardService.isMac ? "MAC" : "PHONE") BENCHMARK · THERMAL STRESS")
                    .font(ThermoFont.mono(9, weight: .bold))
                    .tracking(1)
                    .foregroundColor(engine.isRunning ? Ramp.at(0.5) : Forge.ink2)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(engine.state.thermalState.name)
                    .font(ThermoFont.mono(11, weight: .bold))
                    .foregroundColor(thermalStateColor(engine.state.thermalState))
                Engraved(text: "THERMAL", size: 7)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Forge.surface.opacity(0.9))
        .overlay(Rectangle().fill(Forge.hairline).frame(height: 1), alignment: .bottom)
    }

    // MARK: layouts

    /** A phone: header, the instrument scrolling under the controls, the tab bar at the bottom. */
    private var phoneLayout: some View {
        VStack(spacing: 0) {
            headerSection

            if selectedTab == 0 {
                diagnosticsTab
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            } else {
                LeaderboardTab()
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .animation(.easeInOut(duration: 0.28), value: selectedTab)
        // between a phone and the desktop layout (an iPad in portrait): a phone-width column
        .frame(maxWidth: Forge.columnWidth)
        .frame(maxWidth: .infinity)
    }

    /** A Mac window: the header across the top, a sidebar (where to go, what to run), the instrument in two columns. */
    private var desktopLayout: some View {
        VStack(spacing: 0) {
            headerSection
            HStack(spacing: 0) {
                sidebar
                    .frame(width: 290)
                    .background(Forge.surface.opacity(0.55))
                    .overlay(Rectangle().fill(Forge.hairline).frame(width: 1), alignment: .trailing)
                ZStack {
                    if selectedTab == 0 {
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 16) {
                                challengeCards
                                updateCard
                                benchUpdateCard
                                if !engine.isRunning { lostSpeedEntry }
                                phaseRail
                                HStack(alignment: .top, spacing: 16) {
                                    VStack(spacing: 16) {
                                        VStack(spacing: 8) { reactor; liveChips }
                                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                                            .background(Forge.surface.opacity(0.5)).cornerRadius(12).cornerTicks()
                                        constellation
                                        horizon
                                    }
                                    .frame(maxWidth: .infinity)
                                    VStack(spacing: 16) {
                                        ribbon
                                        xray
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                            }
                            .padding(20)
                            .frame(maxWidth: 1080)
                            .frame(maxWidth: .infinity)
                        }
                        .transition(.opacity)
                    } else {
                        LeaderboardTab()
                            .frame(maxWidth: 760)
                            .frame(maxWidth: .infinity)
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(.easeInOut(duration: 0.22), value: selectedTab)
            }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(spacing: 4) {
                ForEach(0..<2, id: \.self) { i in
                    let item = [("DIAGNOSTICS", "speedometer"), ("LEADERBOARD", "trophy")][i]
                    Button {
                        selectedTab = i
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: item.1).font(.system(size: 13, weight: .semibold)).frame(width: 18)
                            Text(item.0).font(ThermoFont.mono(10, weight: .bold)).tracking(1)
                            Spacer()
                        }
                        .foregroundColor(selectedTab == i ? Forge.ink0 : Forge.ink2)
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(selectedTab == i ? Forge.interact : .clear)
                        .cornerRadius(8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            Rectangle().fill(Forge.hairline).frame(height: 1)
            Engraved(text: engine.isRunning ? "RUNNING" : "RUN", size: 8)
            runControls
            Spacer(minLength: 0)
        }
        .padding(16)
        .animation(.easeInOut(duration: 0.25), value: selectedTab)
        .animation(.easeInOut(duration: 0.3), value: engine.isRunning)
    }

    // MARK: diagnostics tab

    private var diagnosticsTab: some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    if !engine.isRunning && (challenges.active != nil || !challenges.answers.isEmpty) {
                        challengeCards
                            .padding(.horizontal, 4)
                            .padding(.top, 10)
                    }

                    if !engine.isRunning && currentUpdateInsight != nil {
                        updateCard
                            .padding(.horizontal, 4)
                            .padding(.top, 10)
                    }

                    if !engine.isRunning && benchUpdateInsight != nil {
                        benchUpdateCard
                            .padding(.horizontal, 4)
                            .padding(.top, 10)
                    }

                    if !engine.isRunning {
                        lostSpeedEntry
                            .padding(.horizontal, 4)
                            .padding(.top, 10)
                    }

                    phaseRail
                        .padding(.top, 10)

                    reactor
                        .padding(.top, 4)

                    liveChips

                    ribbon
                        .padding(.horizontal, 4)

                    constellation
                        .padding(.horizontal, 4)

                    xray
                        .padding(.horizontal, 4)

                    horizon
                        .padding(.horizontal, 4)

                    Spacer(minLength: 90)
                }
            }

            // bottom control area
            controlArea
        }
    }

    // MARK: the instrument's panels

    /** Someone took one of this device's challenges (the newest first), and the challenge this device has to answer. */
    @ViewBuilder private var challengeCards: some View {
        if !engine.isRunning, let answer = challenges.answers.first {
            ChallengeAnsweredCard(answer: answer, more: challenges.answers.count - 1) {
                withAnimation(.easeOut(duration: 0.2)) { challenges.markSeen(answer) }
            }
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
        if !engine.isRunning, let challenge = challenges.active {
            ChallengeCard(
                challenge: challenge,
                onTake: {
                    // exactly the RUN BENCHMARK button: the benchmark picked, then pre-flight
                    runBenchmark = true
                    ThermoHaptics.tap()
                    showPreflight = true
                },
                onDismiss: { withAnimation(.easeOut(duration: 0.2)) { challenges.dismiss() } }
            )
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    @ViewBuilder private var benchUpdateCard: some View {
        if !engine.isRunning, let insight = benchUpdateInsight {
            BenchmarkUpdateCard(
                insight: insight,
                onRun: {
                    // the normal benchmark flow: the benchmark picked, then pre-flight
                    runBenchmark = true
                    ThermoHaptics.tap()
                    showPreflight = true
                },
                onDismiss: { withAnimation(.easeOut(duration: 0.2)) { benchDismissals.dismiss(insight) } }
            )
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    @ViewBuilder private var updateCard: some View {
        if !engine.isRunning, let insight = currentUpdateInsight {
            UpdateImpactCard(
                insight: insight,
                onRetest: { rec in
                    // Repeat exactly the test the old result came from, then open pre-flight.
                    selectedDuration = rec.durationType == 1 ? .minutes15
                        : rec.durationType == 2 ? .minutes30 : .minutes5
                    selectedThreadingType = StressThreadingType(rawValue: rec.threadingType) ?? .multi
                    ThermoHaptics.tap()
                    showPreflight = true
                },
                onDismiss: { withAnimation(.easeOut(duration: 0.2)) { runHistory.dismiss(insight) } }
            )
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    private var phaseRail: some View {
        PhaseRail(phase: engine.state.phase,
                  preflightActive: showPreflight,
                  completed: engine.wasCompleted,
                  progress: phaseProgress,
                  progressLabel: phaseProgressLabel)
    }

    private var reactor: some View {
        ThermalReactor(state: engine.state, topology: engine.topology, completed: engine.wasCompleted)
    }

    /** The live chips under the reactor. */
    private var liveChips: some View {
        VStack(spacing: 6) {
            if engine.state.phase == .measured && engine.state.attribution != .none {
                attributionChip
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            if engine.state.phase == .cooldown {
                Text("❄ COOLING \(engine.state.thermalState.name) → NOMINAL · \(Int(engine.state.cooldownElapsed))s")
                    .font(ThermoFont.mono(9, weight: .bold))
                    .foregroundColor(Forge.phaseCooldown)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Forge.phaseCooldown.opacity(0.08))
                    .cornerRadius(8)
                    .overlay(RoundedRectangle(cornerRadius: 8)
                        .stroke(Forge.phaseCooldown.opacity(0.3), lineWidth: 1))
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeInOut(duration: 0.3), value: engine.state.phase)
        .animation(.easeInOut(duration: 0.3), value: engine.state.attribution)
    }

    private var ribbon: some View {
        ThroughputRibbon(stamps: engine.state.stamps,
                         preRun: engine.state.preRunIps,
                         baselineIps: engine.state.baselineIps,
                         duration: engine.state.duration)
            .padding(.horizontal, 14)
            .background(Forge.surface.opacity(0.5))
            .cornerRadius(12)
            .cornerTicks()
    }

    private var constellation: some View {
        CoreConstellation(topology: engine.topology,
                          workerRatios: engine.state.workerRatios,
                          activeWorkers: selectedThreadingType == .single ? 1 : engine.coreCount)
    }

    private var xray: some View {
        ThermalXRay(state: engine.state, topology: engine.topology,
                    activeWorkers: selectedThreadingType == .single ? 1 : engine.coreCount)
    }

    private var horizon: some View {
        ThermalHorizon(thermalState: engine.state.thermalState,
                       systemLoad: engine.state.systemLoad,
                       history: engine.state.stamps.map { $0.thermalState })
    }

    private var attributionChip: some View {
        Text("◈ \(attributionLabel(engine.state.attribution))")
            .font(ThermoFont.mono(9, weight: .bold))
            .foregroundColor(attributionColor(engine.state.attribution))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(attributionColor(engine.state.attribution).opacity(0.10))
            .cornerRadius(8)
            .overlay(RoundedRectangle(cornerRadius: 8)
                .stroke(attributionColor(engine.state.attribution).opacity(0.35), lineWidth: 1))
    }

    // MARK: controls

    /** The phone's bottom area: what to run, then the tab bar. */
    private var controlArea: some View {
        VStack(spacing: 10) {
            runControls
            tabBar
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(Forge.surface.opacity(0.92))
        .animation(.easeInOut(duration: 0.3), value: engine.isRunning)
    }

    /** MY RUNS · SCORE HISTORY, under the benchmark pick — once this device has a run of its own to list. */
    @ViewBuilder private var myRunsButton: some View {
        if !MyRuns.build(benchHistory.records, deviceModel: LeaderboardService.shared.getDeviceModelName()).rows.isEmpty {
            Button {
                ThermoHaptics.tap()
                withAnimation(.easeOut(duration: 0.25)) { overlays.myRuns = true }
            } label: {
                Text("MY RUNS · SCORE HISTORY  ›").font(ThermoFont.mono(9, weight: .black)).tracking(0.5).foregroundColor(Forge.phaseMeasured)
                    .frame(maxWidth: .infinity).padding(.vertical, 9)
                    .background(Forge.phaseMeasured.opacity(0.08)).cornerRadius(8)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Forge.phaseMeasured.opacity(0.35), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    /** Stress test or benchmark, its options, and the button — or, while a test runs, hold to abort. */
    @ViewBuilder private var runControls: some View {
        VStack(spacing: 10) {
            if !engine.isRunning {
                // run kind: the five-section benchmark (first, as on Android), or the sustained stress test
                HStack(spacing: 10) {
                    ForEach([true, false], id: \.self) { bench in
                        Button {
                            runBenchmark = bench
                            ThermoHaptics.tap()
                        } label: {
                            Text(bench ? "BENCHMARK" : "STRESS TEST")
                                .font(ThermoFont.mono(10, weight: .bold))
                                .foregroundColor(runBenchmark == bench ? Forge.bg : Forge.ink1)
                                .frame(maxWidth: .infinity).padding(.vertical, 9)
                                .background(runBenchmark == bench ? Forge.phasePreFlight : Forge.interact)
                                .cornerRadius(8)
                        }
                    }
                }
                if runBenchmark {
                    Text("WHOLE \(LeaderboardService.isMac ? "MAC" : "PHONE") · FIVE SECTIONS · SAME TESTS ON EVERY DEVICE")
                        .font(ThermoFont.mono(8)).foregroundColor(Forge.ink2)
                    myRunsButton
                }
                // pickers — animated away during run
                if !runBenchmark {
                HStack(spacing: 10) {
                    ForEach([TestDuration.minutes5, .minutes15, .minutes30], id: \.self) { d in
                        Button {
                            selectedDuration = d
                            ThermoHaptics.tap()
                        } label: {
                            Text(d.displayName.uppercased())
                                .font(ThermoFont.mono(10, weight: .bold))
                                .foregroundColor(selectedDuration == d ? Forge.bg : Forge.ink1)
                                .frame(maxWidth: .infinity).padding(.vertical, 9)
                                .background(selectedDuration == d ? Forge.phaseMeasured : Forge.interact)
                                .cornerRadius(8)
                        }
                    }
                }
                HStack(spacing: 10) {
                    ForEach(StressThreadingType.allCases, id: \.self) { t in
                        Button {
                            selectedThreadingType = t
                            ThermoHaptics.tap()
                        } label: {
                            Text(t.displayName.uppercased())
                                .font(ThermoFont.mono(10, weight: .bold))
                                .foregroundColor(selectedThreadingType == t ? Forge.bg : Forge.ink1)
                                .frame(maxWidth: .infinity).padding(.vertical, 9)
                                .background(selectedThreadingType == t ? Forge.phaseCalibration : Forge.interact)
                                .cornerRadius(8)
                        }
                    }
                }
                }

                Button {
                    showPreflight = true
                    ThermoHaptics.tap()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "bolt.fill")
                        Text(runBenchmark ? "RUN BENCHMARK" : "INITIATE STRESS")
                            .font(ThermoFont.mono(13, weight: .black)).tracking(1.5)
                    }
                    .foregroundColor(Forge.bg)
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(LinearGradient(colors: [Forge.phaseMeasured, Ramp.at(0.25)],
                                               startPoint: .leading, endPoint: .trailing))
                    .cornerRadius(12)
                    .shadow(color: Forge.phaseMeasured.opacity(0.35), radius: 12)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Engraved(text: engine.state.phase.rawValue, color: phaseColor(engine.state.phase), size: 9)
                        Text("HOLD ◉ TO ABORT")
                            .font(ThermoFont.mono(8)).foregroundColor(Forge.ink2)
                    }
                    Spacer()
                    HoldToAbort {
                        engine.abort()
                    }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(0..<2, id: \.self) { i in
                let titles = ["DIAGNOSTICS", "LEADERBOARD"]
                Button {
                    selectedTab = i
                    ThermoHaptics.tap()
                } label: {
                    VStack(spacing: 4) {
                        Text(titles[i])
                            .font(ThermoFont.mono(9, weight: .bold)).tracking(1)
                            .foregroundColor(selectedTab == i ? Forge.ink0 : Forge.ink2)
                        Capsule()
                            .fill(selectedTab == i ? Forge.phaseMeasured : .clear)
                            .frame(width: 24, height: 2)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: selectedTab)
    }

    // MARK: run end → persist + verdict

    /// The verdict's run as its share card and presentation show it.
    private func stressCard(_ sc: Scorecard) -> StressCard {
        StressCard(device: LeaderboardService.shared.getDeviceModelName(),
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
            deviceModel: LeaderboardService.shared.getDeviceModelName(),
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
            osBuild: StressEngine.osBuild()
        )
        PendingResultStore.shared.saveResult(pending)
        currentPendingResultId = pending.id
        stressServerId = nil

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

        retainedScorecard = sc
        retainedStamps = engine.state.stamps
        retainedCurve = StressCurve.downsample(StressCurve.percentOf(engine.state.stamps.map(\.ipsTotal), baseline: sc?.baselineIps ?? 0))
        retainedDate = Date(timeIntervalSince1970: pending.timestamp)
        if sc != nil {
            if sc!.isVerified { ThermoHaptics.confirmed() } else { ThermoHaptics.rejected() }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { showVerdict = true }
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
                    osBuild: StressEngine.osBuild()
                )
                let runId = try await LeaderboardService.shared.submitScore(payload: payload)
                await MainActor.run {
                    if let pid = currentPendingResultId {
                        PendingResultStore.shared.deleteResult(id: pid)
                        if let runId { runHistory.setServerId(pid, runId) }
                    }
                    stressServerId = runId
                    isSubmittingScore = false
                    submitSuccessMessage = "SUBMITTED TO LEADERBOARD"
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
