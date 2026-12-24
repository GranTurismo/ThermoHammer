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
 The Test tab: one job, to start the speed test. The device's name, one question, the big round Start and one line on whether
 the device is ready. Under it one white card: the heat test, the last result, and everything else under "More". What applies
 now (an update's change, a friend's challenge) sits between them.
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
    @State var moreOpen = false                  // not private: screenshot tests open it

    private var model: String { LeaderboardService.shared.getDeviceModelName() }
    private var last: BenchmarkRecord? { MyRuns.build(history.records, deviceModel: model).latest }

    var body: some View {
        GeometryReader { g in
            // a tall screen gets air above the question, a short one a smaller button, so the card's first rows still show
            let h = g.size.height
            let air = h > 1000 ? min(180, (h - 860) / 2.6) : min(44, max(0, (h - 740) / 3))
            let button: CGFloat = h < 640 ? 168 : h > 1000 ? 236 : 208
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    question.padding(.top, 14 + air)
                    StartButton(size: button, minutes: RunPlan.benchmarkMinutes, action: onRunBenchmark)
                    Text("Speed test, about \(RunPlan.benchmarkMinutes) \(RunPlan.benchmarkMinutes == 1 ? "minute" : "minutes")")
                        .dsTitle(17).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    readyLine.padding(.top, 6).padding(.horizontal, 8)
                    VStack(spacing: 12) {
                        cards()
                        VStack(spacing: 0) {
                            ListRow(symbol: "flame", color: DS.ember, title: "Heat test", sub: "Does it slow down when hot?", action: onStress)
                                .accessibilityHint("Runs the processor flat out and shows whether it slows when hot")
                            if let last {
                                RowDivider()
                                LastResultRow(record: last, updateLine: updateLine, onDetails: onDetails)
                            }
                            RowDivider()
                            more
                        }
                        .clipShape(RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous))
                        .softCard()
                    }
                    .frame(maxWidth: 560)
                    .padding(.top, 22 + air / 2)
                }
                .padding(.horizontal, DS.pad)
                .padding(.bottom, DS.tabBarSpace)
                .frame(maxWidth: .infinity)
            }
        }
        .task(id: network.isConnected) { await statsStore.load() }
        .onAppear { readiness.refresh() }
    }

    /// The name shown over the question (polish spec A2): a model the app can't name ("iPhone19,7") shows its family and the
    /// code. `-homeDeviceName "<name>"` shows another name (screenshots only; nothing else uses it).
    private var shown: DeviceTitle.Shown {
        DeviceTitle.shown(UserDefaults.standard.string(forKey: "homeDeviceName") ?? model)
    }

    private var question: some View {
        VStack(spacing: 8) {
            Text([shown.title, shown.code].compactMap { $0 }.joined(separator: " · "))
                .dsCaption(16, color: Forge.ink1).fixedSize(horizontal: false, vertical: true)
            if !network.isConnected { ConditionChip(text: "Offline", kind: .attention) }
            Text("How fast is\nyour \(DS.deviceNoun)?").dsH1(32)
                .accessibilityLabel("How fast is your \(DS.deviceNoun)?")
                .accessibilityAddTraits(.isHeader)
        }
        .multilineTextAlignment(.center)
    }

    /// The mark is part of the text, so it stays beside the first word when the sentence wraps.
    private var readyLine: some View {
        let r = readiness.line
        return (Text(Image(systemName: r.fine ? "checkmark.circle.fill" : "exclamationmark.circle.fill")) + Text(" \(r.text)"))
            .dsCaption(15, color: r.fine ? DS.teal : DS.amber)
            .multilineTextAlignment(.center).lineSpacing(1.5)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(r.text)
    }

    /// "More": everything else, one tap away, opening under its own row.
    @ViewBuilder private var more: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { moreOpen.toggle() }
        } label: {
            ListRowLabel(symbol: "ellipsis", color: Forge.ink1, title: "More", sub: "\(DS.checkName), sensors, help", turn: moreOpen ? -90 : 90)
        }
        .buttonStyle(RowPressStyle())
        .accessibilityHint(moreOpen ? "Hides the list" : "Shows the phone check, the speed check, live sensors and how it works")
        if moreOpen {
            VStack(spacing: 0) {
                RowDivider()
                ListRow(symbol: "checkmark.shield", color: DS.ice, title: DS.checkName,
                        sub: "A report for selling this \(DS.deviceNoun)", action: onPhoneCheck)
                RowDivider()
                ListRow(symbol: "bolt", color: DS.amber, title: "Find my lost speed",
                        sub: "30-second check of what slows it down", action: onLostSpeed)
                RowDivider()
                ListRow(symbol: "waveform.path.ecg", color: Forge.ink1, title: "Live sensors",
                        sub: "Heat level, processor cores and load now", action: onDiagnostics)
                RowDivider()
                ListRow(symbol: "questionmark", color: Forge.ink1, title: "How ThermoHammer works", action: onHelp)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)      // larger, the name no longer fits a line and breaks in two
            }
            .transition(.opacity)
        }
    }
}

/** The round green Start inside two soft rings, with a light glow behind it. */
private struct StartButton: View {
    let size: CGFloat
    let minutes: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            // the word never grows with the text size: it is already the biggest thing on the screen
            Text("Start").font(ThermoFont.fixed(size < 200 ? 36 : 42, weight: .semibold)).tracking(-1.2).foregroundColor(DS.onTeal)
                .frame(width: size, height: size)
                .background(
                    Circle()
                        .fill(LinearGradient(stops: [.init(color: Forge.startTop, location: 0), .init(color: Forge.startMid, location: 0.52),
                                                     .init(color: Forge.startBottom, location: 1)], startPoint: .top, endPoint: .bottom))
                        .shadow(color: Forge.placeBottom.opacity(0.28), radius: 27, y: 28)
                )
                .background(Circle().fill(DS.mint.opacity(0.13)).padding(-14))
                .background(Circle().fill(DS.mint.opacity(0.07)).padding(-32))
                .contentShape(Circle())
        }
        .buttonStyle(StartPressStyle())
        .accessibilityLabel("Start the speed test, about \(minutes) minutes")
        .accessibilityHint("Checks the \(DS.deviceNoun) first, then runs the speed test")
        .frame(maxWidth: .infinity, minHeight: size + 88, maxHeight: size + 88)
        .mintGlow(centerY: size / 2 + 44)
    }
}

/** The Start button's press: a small dip, like a real button. */
private struct StartPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

/**
 The last own run as a row of the Test tab's card: the score, how it compares with the same model (the verdict's own words, only
 when there is something to compare with) and when; in amber under it, why a retest is worth it. Tapping it opens My iPhone.
 */
struct LastResultRow: View {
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
        let note = updateLine ?? (record.validityFlags != 0 ? "Not in the rankings: the run wasn't verified." : nil)
        Button(action: onDetails) {
            VStack(alignment: .leading, spacing: 0) {
                // the score is in the title: the line under it doesn't say it again
                ListRowLabel(symbol: "clock", color: v.state == .below ? DS.amber : DS.teal, title: "Last result: \(DS.points(record.score))",
                             sub: v.headline == scoreLine ? when.prefix(1).uppercased() + when.dropFirst() : "\(v.headline), \(when)")
                if let note {
                    Text(note).dsCaption(15, color: DS.amber).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                        .padding(.leading, DS.pad + 54).padding(.trailing, DS.pad).padding(.bottom, 14)
                }
            }
        }
        .buttonStyle(RowPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens My \(DS.deviceNoun) with your results")
    }
}
