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
            stats = try await BenchmarkUpload.fetchModelStats(model: LeaderboardService.shared.getDeviceModelName(),
                                                              os: LeaderboardService.osPlatform)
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
 Home (Main.dc.html): the device, its last check as a verdict, the cards that apply (an update, a challenge), Run
 benchmark, and two tiles — the stress test and the phone check. Under them, "More": the speed check, live
 diagnostics, how it works.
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

    @ObservedObject private var history = BenchmarkHistoryStore.shared
    @ObservedObject private var statsStore = ModelStatsStore.shared
    @ObservedObject private var network = NetworkMonitor.shared

    private var model: String { LeaderboardService.shared.getDeviceModelName() }
    private var last: BenchmarkRecord? { MyRuns.build(history.records, deviceModel: model).latest }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                topBar
                deviceBlock
                if let last { LastCheckCard(record: last, onDetails: onDetails) } else { introCard }
                cards()
                runButton
                HStack(spacing: 12) {
                    tile(symbol: "flame.fill", color: DS.ember, title: "Stress test", sub: "5–30 min · heat & throttling", action: onStress)
                    tile(symbol: "checkmark.shield.fill", color: DS.ice, title: "Phone check", sub: "Before you buy or sell", action: onPhoneCheck)
                }
                more
            }
            .padding(.horizontal, DS.pad).padding(.top, 8).padding(.bottom, 24)
            .frame(maxWidth: Forge.columnWidth)
            .frame(maxWidth: .infinity)
        }
        .task(id: network.isConnected) { await statsStore.load() }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Image("HammerMark")
                .resizable().interpolation(.high).frame(width: 28, height: 28)
                .clipShape(RoundedRectangle(cornerRadius: 7))
                .accessibilityHidden(true)
            Text("ThermoHammer").font(ThermoFont.display(17, weight: .bold)).foregroundColor(Forge.ink0)
            Spacer()
            if !network.isConnected {
                Text("Offline").font(ThermoFont.mono(11, weight: .medium)).foregroundColor(DS.amber)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .overlay(Capsule().stroke(DS.amber.opacity(0.5), lineWidth: 1))
            }
            IconButton(systemName: "questionmark", label: "How ThermoHammer works", action: onHelp)
        }
        .frame(minHeight: 44)
    }

    /// The name Home shows (polish spec A2): a model the app can't name ("iPhone19,7") shows its family as the title and
    /// the code in the line under it. `-homeDeviceName "<name>"` shows another name (screenshots only; nothing else uses it).
    private var shown: DeviceTitle.Shown {
        DeviceTitle.shown(UserDefaults.standard.string(forKey: "homeDeviceName") ?? model)
    }

    private var deviceBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Eyebrow("This \(DS.deviceNoun)")
            FittingTitle(text: shown.title, maxSize: 30, minSize: 22)
            Text([shown.code ?? BenchmarkUpload.chipName(),
                  LeaderboardService.osLabel(LeaderboardService.osPlatform, UIDevice.current.systemVersion),
                  RunPlan.ramText].compactMap { $0 }.joined(separator: " · "))
                .font(ThermoFont.mono(12)).foregroundColor(Forge.ink1)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 6)
    }

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Eyebrow("No check yet")
            Text("Find out how this \(DS.deviceNoun) compares with others of the same model.")
                .font(ThermoFont.display(17, weight: .bold)).foregroundColor(Forge.ink0)
                .fixedSize(horizontal: false, vertical: true)
            Text("Five sections — processor, memory, graphics, everyday apps and AI — scored on our server, the same test on every device.")
                .dsBody(14)
        }
        .dsCard()
    }

    private var runButton: some View {
        Button(action: onRunBenchmark) {
            VStack(spacing: 3) {
                Text("Run benchmark")
                Text("About \(RunPlan.benchmarkMinutes) min · keep the app open").font(ThermoFont.mono(12, weight: .medium)).opacity(0.72)
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(PrimaryButtonStyle(height: 68))
        .accessibilityHint("Checks the \(DS.deviceNoun) first, then runs all five sections")
    }

    private func tile(symbol: String, color: Color, title: String, sub: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                IconCircle(systemName: symbol, color: color, size: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(ThermoFont.display(16, weight: .bold)).foregroundColor(Forge.ink0)
                    Text(sub).font(ThermoFont.display(13)).foregroundColor(Forge.ink1)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 100, alignment: .topLeading)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 16).fill(Forge.surface))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(DS.hair, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var more: some View {
        VStack(alignment: .leading, spacing: 4) {
            Eyebrow("More").padding(.top, 8).padding(.bottom, 4)
            VStack(spacing: 0) {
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
            .background(RoundedRectangle(cornerRadius: 18).fill(Forge.surface))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(DS.hair, lineWidth: 1))
        }
    }
}

/** The last own run as a verdict: pill, headline, the typical-range bar, the score and how many runs it's compared with. */
struct LastCheckCard: View {
    let record: BenchmarkRecord
    let onDetails: () -> Void
    @ObservedObject private var statsStore = ModelStatsStore.shared

    private var model: String { LeaderboardService.shared.getDeviceModelName() }

    var body: some View {
        let stats = ResultVerdict.Stats(statsStore.stats)
        let onBoard = record.submitted && record.validityFlags == 0
        let scoreLine = "\(DS.points(record.score)) points"
        let v = ResultVerdict.make(total: record.score, model: model, stats: stats, submittedAndVerified: onBoard,
                                   highlight: nil, scoreLine: scoreLine)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Eyebrow("Last check · \(RelativeDateTimeFormatter().localizedString(for: record.timestamp, relativeTo: Date()))")
                Spacer()
                Button(action: onDetails) {
                    HStack(spacing: 3) {
                        Text("Details")
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                    }
                    .font(ThermoFont.display(14, weight: .bold)).foregroundColor(DS.teal)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Details of the last check")
            }
            .padding(.vertical, -10)
            if let pill = v.pill { VerdictPill(text: pill, tone: v.tone) }
            if v.headline != scoreLine {     // the score itself is right below
                Text(v.headline).font(ThermoFont.display(20, weight: .bold)).foregroundColor(Forge.ink0)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if v.showsBar, let s = stats {
                TypicalRangeBar(total: record.score, median: s.median, p25: s.p25, p75: s.p75, best: s.best, others: v.others)
            }
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                ThermoNumber.mono(record.score, size: 26).foregroundColor(Forge.ink0)
                Text("points").font(ThermoFont.display(13)).foregroundColor(Forge.ink1)
                Spacer()
                if record.validityFlags != 0 { ConditionChip(text: "Unverified", kind: .attention) }
            }
            if let note = v.note { Text(note).dsBody(13, color: Forge.ink2) }
        }
        .dsCard()
    }
}
