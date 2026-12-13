import SwiftUI

/**
 "Before we start" (Preflight.dc.html): the launch checks the app already runs (StressEngine.runPreflight, every
 1.5 s), as a checklist. A passed check is a teal tick; one that needs attention is amber; a blocking one keeps
 Start disabled, exactly as before. Then what the run costs, and Start.
 */
struct PreflightScreen: View {
    let benchmark: Bool
    let stressMinutes: Int
    let onStart: () -> Void
    let onCancel: () -> Void

    @State private var report: PreflightReport?
    @State private var pollTask: Task<Void, Never>?

    private struct Row: Identifiable {
        let id: String
        let title: String
        let reason: String
        let state: State
        enum State { case ok, warning, blocking }
    }

    private var noun: String { DS.deviceNoun }

    private func row(_ g: GateResult) -> Row {
        let state: Row.State = g.passed ? .ok : g.blocking ? .blocking : .warning
        switch g.id {
        case "charger":
            if LeaderboardService.isMac { return Row(id: g.id, title: "Power", reason: "A Mac may run on its charger.", state: .ok) }
            return g.passed ? Row(id: g.id, title: "Not charging", reason: "On battery, so charging heat can't skew the run.", state: state)
                : Row(id: g.id, title: "Unplug the charger", reason: "Charging heats the \(noun) and skews the run.", state: state)
        case "battery":
            if LeaderboardService.isMac { return Row(id: g.id, title: "Battery", reason: "Not readable on a Mac, and not needed.", state: .ok) }
            let pct = g.detail.split(separator: "%").first.map(String.init)?.trimmingCharacters(in: .whitespaces)
            let level = pct.flatMap { Int($0) }
            if !g.passed { return Row(id: g.id, title: "Charge to at least 20%", reason: "A low battery slows the \(noun) down\(level.map { ": it's at \($0)%" } ?? "").", state: state) }
            return Row(id: g.id, title: level.map { "Battery \($0)%" } ?? "Battery", reason: level == nil ? "Level unknown." : "Enough for the whole run.", state: state)
        case "cellular":
            return g.passed ? Row(id: g.id, title: "Not on mobile data", reason: "A busy modem sits next to the chip and heats it.", state: state)
                : Row(id: g.id, title: "Switch to Wi-Fi or airplane mode", reason: "Mobile data heats the chip while the test runs.", state: state)
        case "thermal":
            let ts = ProcessInfo.processInfo.thermalState
            return ts == .nominal ? Row(id: g.id, title: "Cool", reason: "The \(noun) starts at a fair temperature.", state: .ok)
                : Row(id: g.id, title: "A little warm", reason: "We'll let it cool first; that adds a few minutes.", state: .warning)
        case "lowpower":
            return g.passed ? Row(id: g.id, title: "Low Power Mode is off", reason: "The \(noun) runs at its normal speed.", state: state)
                : Row(id: g.id, title: "Low Power Mode is on", reason: "It slows the run and marks it unverified. Turn it off in Settings › Battery, then come back.", state: state)
        case "bgload":
            let pct = g.detail.split(separator: "%").first.map(String.init).flatMap { Int($0) }
            return g.passed ? Row(id: g.id, title: "Nothing else running", reason: pct.map { "\($0)% background load." } ?? "Background load is low.", state: state)
                : Row(id: g.id, title: "Close other apps", reason: "\(pct.map { "\($0)%" } ?? "Too much") of the processor is busy with other work.", state: state)
        default:
            return Row(id: g.id, title: g.title.capitalized, reason: g.detail, state: state)
        }
    }

    var body: some View {
        ZStack {
            Forge.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        ScreenHeader(title: benchmark ? "Speed test" : "Heat test", onLeading: onCancel)
                        ScreenTitle("Before we start", size: 28)
                        Text("A fair result needs a cool \(noun) on its normal settings. Here is what we see.").dsBody()
                        checklist
                        HStack(spacing: 8) {
                            Image(systemName: "clock").font(.system(size: 12, weight: .semibold))
                            Text(benchmark ? "About \(RunPlan.benchmarkMinutes) min · Keep the app open"
                                 : "\(stressMinutes) min + warm-up · Keep the app open")
                        }
                        .font(ThermoFont.mono(12, weight: .medium)).foregroundColor(Forge.ink1)
                        .padding(.top, 2)
                    }
                    .padding(.horizontal, DS.pad).padding(.top, 8).padding(.bottom, 20)
                }
                VStack(spacing: 8) {
                    if let r = report, !r.canRun {
                        Text("Fix the amber items marked “Needed” to start.").font(ThermoFont.display(13)).foregroundColor(DS.amber)
                    }
                    Button(report == nil ? "Checking…" : benchmark ? "Start the speed test" : "Start the heat test", action: onStart)
                        .buttonStyle(PrimaryButtonStyle(height: 60))
                        .disabled(!(report?.canRun ?? false))
                }
                .padding(.horizontal, DS.pad).padding(.bottom, 12).padding(.top, 8)
                .background(Forge.bg)
            }
            .frame(maxWidth: Forge.columnWidth)
        }
        .onAppear {
            pollTask = Task {
                while !Task.isCancelled {
                    let r = await StressEngine.shared.runPreflight()
                    self.report = r
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                }
            }
        }
        .onDisappear { pollTask?.cancel() }
    }

    private var checklist: some View {
        VStack(spacing: 0) {
            if let r = report {
                ForEach(Array(r.gates.map(row).enumerated()), id: \.element.id) { i, row in
                    if i > 0 { Rectangle().fill(DS.divider).frame(height: 1) }
                    HStack(alignment: .top, spacing: 12) {
                        IconCircle(systemName: row.state == .ok ? "checkmark" : "exclamationmark",
                                   color: row.state == .ok ? DS.teal : DS.amber)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(row.title).font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0)
                                if row.state == .blocking {
                                    Text("Needed").font(ThermoFont.mono(10, weight: .bold)).foregroundColor(DS.amber)
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .overlay(Capsule().stroke(DS.amber.opacity(0.5), lineWidth: 1))
                                }
                            }
                            Text(row.reason).dsBody(13)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(row.state == .ok ? "OK" : row.state == .blocking ? "Needed" : "Attention"): \(row.title). \(row.reason)")
                }
            } else {
                HStack(spacing: 10) {
                    ProgressView().tint(DS.teal)
                    Text("Checking the \(noun)…").dsBody(14)
                }
                .frame(maxWidth: .infinity, minHeight: 80)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 18).fill(Forge.surface))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(DS.hair, lineWidth: 1))
    }
}
