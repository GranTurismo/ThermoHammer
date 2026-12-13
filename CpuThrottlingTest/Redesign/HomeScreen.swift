import SwiftUI
import UIKit

/** This model's statistics (GET /benchmark/model), loaded once per launch and again after a submit: Home's last check,
 *  the result's verdict, the phone check. */
@MainActor
final class ModelStatsStore: ObservableObject {
    static let shared = ModelStatsStore()
    @Published private(set) var stats: ModelStats?
    @Published private(set) var loading = false
    @Published private(set) var failed = false
    private var loadedAt: Date?
    private var pinned = false

    /// Fixed statistics instead of the server's (screenshot tests): later loads leave them alone; nil lets them load again.
    func pin(_ stats: ModelStats?) { self.stats = stats; pinned = stats != nil }

    func load(force: Bool = false) async {
        guard NetworkMonitor.shared.isConnected, !loading, !pinned else { return }
        if !force, let loadedAt, Date().timeIntervalSince(loadedAt) < 300, stats != nil { return }
        loading = true
        do {
            let fetched = try await BenchmarkUpload.fetchModelStats(model: LeaderboardService.shared.getDeviceModelName(),
                                                                    os: LeaderboardService.osPlatform)
            // a load that was already on its way when the statistics were pinned must not replace them
            if !pinned { stats = fetched }
            failed = false
            loadedAt = Date()
        } catch {
            failed = true
        }
        loading = false
    }
}

/** What the benchmark takes, from its real test plan: "About 8 min". */
enum RunPlan {
    static var benchmarkSeconds: Int {
        CpuTest.allCases.reduce(0) { $0 + $1.seconds } + MemTest.allCases.reduce(0) { $0 + $1.seconds }
            + GpuTest.allCases.reduce(0) { $0 + $1.seconds } + UxTest.allCases.reduce(0) { $0 + $1.seconds }
            + AiTest.allCases.reduce(0) { $0 + $1.seconds }
    }
    static var benchmarkMinutes: Int { max(1, Int((Double(benchmarkSeconds) / 60).rounded())) }

    /// "8 GB": the RAM iOS reports, rounded up to a whole marketed size.
    static var ramText: String? {
        let gb = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
        guard gb > 0.5 else { return nil }
        return "\(Int(gb.rounded(.up))) GB RAM"
    }
}

/**
 What Home says about whether this device is ready: ONE sentence, a mint dot when it is fine and an amber one when something
 is worth fixing. It is advice and never blocks Start ("Before we start" still holds the checks that do block). iOS shows
 apps no temperatures, only a heat level, so "cool" is that level; a Mac has no battery to speak of.
 */
enum Readiness {
    struct Line: Equatable {
        let text: String
        let fine: Bool
    }

    /// The first problem, worst first: charging, a low battery, Low Power Mode, a warm start; else "Ready to test".
    static func line(thermal: Int, charging: Bool, batteryPercent: Int?, lowPower: Bool, mac: Bool, noun: String) -> Line {
        if !mac, charging { return Line(text: "Unplug the charger first: charging heats the \(noun) and skews the result", fine: false) }
        if !mac, let b = batteryPercent, b < 20 { return Line(text: "Charge to at least 20% first (it is at \(b)%)", fine: false) }
        if lowPower { return Line(text: "Low Power Mode is on: turn it off for a result that counts", fine: false) }
        if thermal > 0 { return Line(text: "A little warm: the test cools the \(noun) first, so it takes a few minutes longer", fine: false) }
        return Line(text: mac ? "Ready to test: cool" : "Ready to test: cool and not charging", fine: true)
    }
}

/** Home's readiness line, live: it follows the heat level, the battery and Low Power Mode. */
@MainActor
final class ReadinessWatcher: ObservableObject {
    @Published private(set) var line: Readiness.Line

    private var tokens: [NSObjectProtocol] = []

    init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        line = Self.read()
        let names: [Notification.Name] = [UIDevice.batteryStateDidChangeNotification, UIDevice.batteryLevelDidChangeNotification,
                                          ProcessInfo.thermalStateDidChangeNotification, .NSProcessInfoPowerStateDidChange]
        tokens = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.line = Self.read() }
            }
        }
    }

    deinit { tokens.forEach { NotificationCenter.default.removeObserver($0) } }

    /// Re-read now (Home came back to the front).
    func refresh() { line = Self.read() }

    private static func read() -> Readiness.Line {
        let d = UIDevice.current
        let level = d.batteryLevel >= 0 ? Int((d.batteryLevel * 100).rounded()) : nil
        return Readiness.line(thermal: ProcessInfo.processInfo.thermalState.rawValue,
                              charging: d.batteryState == .charging || d.batteryState == .full,
                              batteryPercent: level, lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled,
                              mac: LeaderboardService.isMac, noun: DS.deviceNoun)
    }
}

/**
 Home (Main.dc.html): the device and one readiness sentence, the big round Start, the heat test, the last result, the
 cards that apply (a challenge, an update's change), and one quiet "More" list (phone check, the speed check, live
 diagnostics, how it works).
 */
struct HomeScreen<Cards: View>: View {
    @ViewBuilder var cards: () -> Cards
    let onRunBenchmark: () -> Void
    let onStress: () -> Void
    let onPhoneCheck: () -> Void
    let onLostSpeed: () -> Void
    let onDiagnostics: () -> Void
    let onHelp: () -> Void
    let onDetails: () -> Void
    /// "iOS 26.4 is new. Test again to compare." — the last result's amber line, when an OS update makes a retest useful.
    var updateLine: String? = nil

    @ObservedObject private var history = BenchmarkHistoryStore.shared
    @ObservedObject private var statsStore = ModelStatsStore.shared
    @ObservedObject private var network = NetworkMonitor.shared
    @StateObject private var readiness = ReadinessWatcher()
    @State private var moreOpen = false

    private var model: String { LeaderboardService.shared.getDeviceModelName() }
    private var last: BenchmarkRecord? { MyRuns.build(history.records, deviceModel: model).latest }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                topBar
                deviceBlock
                startBlock
                heatRow
                if let last { LastResultCard(record: last, updateLine: updateLine, onDetails: onDetails) } else { introCard }
                cards()
                more
            }
            .padding(.horizontal, DS.pad).padding(.top, 8).padding(.bottom, 24)
            .frame(maxWidth: Forge.columnWidth)
            .frame(maxWidth: .infinity)
        }
        .task(id: network.isConnected) { await statsStore.load() }
        .onAppear { readiness.refresh() }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Image("HammerMark")
                .resizable().interpolation(.high).frame(width: 32, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)
            Text("ThermoHammer").font(ThermoFont.display(18, weight: .bold)).tracking(-0.18).foregroundColor(Forge.ink0)
            Spacer()
            if !network.isConnected {
                Text("Offline").bodyFont(12, weight: .semibold).foregroundColor(DS.amber)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Capsule().fill(DS.amber.opacity(0.12)))
            }
        }
        .frame(minHeight: 44)
    }

    /// The name Home shows (polish spec A2): a model the app can't name ("iPhone19,7") shows its family as the title and
    /// the code in the line under it. `-homeDeviceName "<name>"` shows another name (screenshots only; nothing else uses it).
    private var shown: DeviceTitle.Shown {
        DeviceTitle.shown(UserDefaults.standard.string(forKey: "homeDeviceName") ?? model)
    }

    private var deviceBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Your \(DS.deviceNoun)").bodyFont(13, weight: .medium).foregroundColor(Forge.ink2)
            FittingTitle(text: shown.title, maxSize: 32, minSize: 22)
            if let code = shown.code {
                Text(code).bodyFont(13).foregroundColor(Forge.ink2)
            }
            let r = readiness.line
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Circle().fill(r.fine ? DS.teal : DS.amber).frame(width: 8, height: 8)
                Text(r.text).bodyFont(14).foregroundColor(Forge.ink1).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 4)
            .accessibilityElement(children: .combine)
        }
    }

    /// The big round Start (148) in two faint rings (200 and 172), and what it starts.
    private var startBlock: some View {
        VStack(spacing: 12) {
            Button(action: onRunBenchmark) {
                ZStack {
                    Circle().stroke(DS.teal.opacity(0.16), lineWidth: 1).frame(width: 200, height: 200)
                    Circle().stroke(DS.teal.opacity(0.30), lineWidth: 1).frame(width: 172, height: 172)
                    Circle().fill(DS.teal).frame(width: 148, height: 148)
                    VStack(spacing: 4) {
                        Image(systemName: "play.fill").font(.system(size: 28, weight: .bold))
                        Text("Start").font(ThermoFont.display(24, weight: .bold)).tracking(-0.24)
                    }
                    .foregroundColor(DS.onMint)
                }
                .frame(width: 200, height: 200)
                .contentShape(Circle())
            }
            .buttonStyle(StartPressStyle())
            .accessibilityLabel("Start the speed test")
            .accessibilityHint("Checks the \(DS.deviceNoun) first, then runs the speed test")
            VStack(spacing: 2) {
                Text("Speed test").font(ThermoFont.display(20, weight: .bold)).foregroundColor(Forge.ink0)
                Text("About \(RunPlan.benchmarkMinutes) \(RunPlan.benchmarkMinutes == 1 ? "minute" : "minutes") · keep the app open")
                    .bodyFont(14).foregroundColor(Forge.ink1).multilineTextAlignment(.center)
            }
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    private var heatRow: some View {
        Button(action: onStress) {
            HStack(spacing: 14) {
                Image(systemName: "flame").font(.system(size: 21, weight: .medium)).foregroundColor(DS.ember)
                    .frame(width: 44, height: 44).background(Circle().fill(DS.emberTint))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Heat test").bodyFont(16, weight: .semibold).foregroundColor(Forge.ink0)
                    Text("5\u{2013}30 min · does it slow when hot?").bodyFont(13).foregroundColor(Forge.ink1)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundColor(Forge.ink2)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20).fill(Forge.surface))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(DS.hair, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Runs the processor flat out and shows whether it slows when hot")
        .padding(.top, 4)
    }

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("No result yet").bodyFont(16, weight: .semibold).foregroundColor(Forge.ink0)
            Text("Run the speed test to see how this \(DS.deviceNoun) compares with others of the same model.")
                .dsBody(14)
        }
        .dsCard(padding: 16)
    }

    /// "More": one quiet list, closed until it is asked for.
    private var more: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { moreOpen.toggle() }
            } label: {
                HStack {
                    Text("More").bodyFont(15, weight: .semibold).foregroundColor(Forge.ink1)
                    Spacer()
                    Image(systemName: moreOpen ? "chevron.up" : "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundColor(Forge.ink2)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(moreOpen ? "Hides the list" : "Shows the phone check, the speed check, live diagnostics and how it works")
            if moreOpen {
                VStack(spacing: 0) {
                    Rectangle().fill(DS.divider).frame(height: 1)
                    MoreRow(symbol: "checkmark.shield.fill", color: DS.ice, title: "Phone check",
                            sub: "A verified report for a buyer, with a QR code", action: onPhoneCheck)
                    Rectangle().fill(DS.divider).frame(height: 1)
                    MoreRow(symbol: "speedometer", color: DS.teal, title: "Find my lost speed",
                            sub: "A 30-second check of what's slowing this \(DS.deviceNoun) down", action: onLostSpeed)
                    Rectangle().fill(DS.divider).frame(height: 1)
                    MoreRow(symbol: "waveform.path.ecg", color: DS.ice, title: "Live diagnostics",
                            sub: "Heat level, processor cores and load, right now", action: onDiagnostics)
                    Rectangle().fill(DS.divider).frame(height: 1)
                    MoreRow(symbol: "questionmark.circle", color: Forge.ink1, title: "How ThermoHammer works",
                            sub: "Why the numbers can be trusted", action: onHelp)
                }
                .padding(.horizontal, 14)
                .transition(.opacity)
            }
        }
        .background(RoundedRectangle(cornerRadius: 20).fill(Forge.surface))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(DS.hair, lineWidth: 1))
    }
}

/** The Start button's press: a small dip, like a real button. */
private struct StartPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
    }
}

/**
 The last own run, one card: when, the score, how it compares with the same model (the verdict's own words, only when
 there is something to compare with) and, in amber, why a retest is worth it. Tapping it opens My phone.
 */
struct LastResultCard: View {
    let record: BenchmarkRecord
    var updateLine: String? = nil
    let onDetails: () -> Void
    @ObservedObject private var statsStore = ModelStatsStore.shared

    private var model: String { LeaderboardService.shared.getDeviceModelName() }

    var body: some View {
        let stats = ResultVerdict.Stats(statsStore.stats)
        let onBoard = record.submitted && record.validityFlags == 0
        let scoreLine = "\(DS.points(record.score)) points"
        let v = ResultVerdict.make(total: record.score, model: model, stats: stats, submittedAndVerified: onBoard,
                                   highlight: nil, scoreLine: scoreLine)
        let when = RelativeDateTimeFormatter().localizedString(for: record.timestamp, relativeTo: Date())
        Button(action: onDetails) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Last result · \(when)").bodyFont(12, weight: .medium).foregroundColor(Forge.ink2)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(DS.points(record.score)).font(ThermoFont.display(22, weight: .bold)).foregroundColor(Forge.ink0)
                        if v.headline != scoreLine { Text(v.headline).bodyFont(14).foregroundColor(Forge.ink1) }
                    }
                    if let note = v.note, stats == nil, v.headline == scoreLine { Text(note).bodyFont(13).foregroundColor(Forge.ink2) }
                    if let updateLine {
                        Text(updateLine).bodyFont(13, weight: .semibold).foregroundColor(DS.amber)
                    } else if record.validityFlags != 0 {
                        Text("Not counted in the rankings: the run wasn't verified.").bodyFont(13, weight: .semibold).foregroundColor(DS.amber)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundColor(Forge.ink2)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20).fill(Forge.surface))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(DS.hair, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens My \(DS.deviceNoun) with your results")
    }
}
