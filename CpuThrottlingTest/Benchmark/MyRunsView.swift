import SwiftUI

/**
 My phone (Timeline.dc.html): this device's own benchmark totals over time (Low Power Mode runs hollow amber, a dashed
 marker where the OS changed), what the last OS update changed (the update-impact comparison as diverging bars), the
 stress test before and after an update, the phone check, and every run (MyRuns) with its sections, submit and page.
 On a Mac or an iPad the title says "My Mac" / "My iPad".
 */
struct MyPhoneScreen<StressUpdate: View>: View {
    let onRunBenchmark: () -> Void
    let onPhoneCheck: () -> Void
    @ViewBuilder var stressUpdate: () -> StressUpdate

    @ObservedObject private var store = BenchmarkHistoryStore.shared
    @ObservedObject private var network = NetworkMonitor.shared
    @Environment(\.openURL) private var openURL
    @State private var open: UUID?                  // the run whose sections are showing
    @State private var submittingId: UUID?
    @State private var note: (id: UUID, text: String)?   // what a run's submit answered

    private var model: String { LeaderboardService.shared.getDeviceModelName() }
    private var history: MyRuns.History { MyRuns.build(store.records, deviceModel: model) }
    private var osName: String { LeaderboardService.isMac ? "macOS" : "iOS" }

    var body: some View {
        let h = history
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    ScreenTitle("My \(DS.deviceNoun)", size: 30)
                    Text(subtitle(h)).font(ThermoFont.mono(12)).foregroundColor(Forge.ink1)
                }
                .padding(.top, 12)
                HardwareCard(rows: DeviceSpecs.current?.rows ?? [])
                if h.rows.isEmpty {
                    empty
                } else {
                    if h.rows.count >= 2 { TimelineChart(history: h) }
                    updateCard
                }
                stressUpdate()
                MoreRow(symbol: "checkmark.shield.fill", color: DS.ice, title: "Phone check",
                        sub: "A verified report for a buyer, with a QR code", action: onPhoneCheck)
                    .padding(.horizontal, 14)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Forge.surface))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(DS.hair, lineWidth: 1))
                if !h.rows.isEmpty {
                    Text("My runs").font(ThermoFont.display(17, weight: .bold)).foregroundColor(Forge.ink0).padding(.top, 4)
                        .accessibilityAddTraits(.isHeader)
                    VStack(spacing: 8) { ForEach(h.rows) { row($0) } }
                }
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(MyRuns.footnotes(h, device: ShareService.noun), id: \.self) { Text($0).dsBody(12, color: Forge.ink2) }
                }
                AutoSendSettingRow()
            }
            .padding(.horizontal, DS.pad).padding(.bottom, 24)
            .frame(maxWidth: Forge.columnWidth)
            .frame(maxWidth: .infinity)
        }
    }

    private func subtitle(_ h: MyRuns.History) -> String {
        guard let first = h.chronological.first?.record else { return model }
        let n = h.rows.count
        return "\(model) · \(n) \(n == 1 ? "run" : "runs") since \(first.timestamp.formatted(.dateTime.month(.abbreviated).year()))"
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("No runs yet").font(ThermoFont.display(17, weight: .bold)).foregroundColor(Forge.ink0)
            Text("Run the benchmark and every result lands here, so you can see how this \(DS.deviceNoun) changes over time and after updates.")
                .dsBody(14)
            Button("Run benchmark", action: onRunBenchmark).buttonStyle(PrimaryButtonStyle(height: 52))
        }
        .dsCard()
    }

    /// "What iOS 26.4 changed": the update-impact comparison (before vs after the update), Overall then the sections;
    /// before there is a run on the new version, the update itself and Re-test. Home's update banner opens this.
    @ViewBuilder private var updateCard: some View {
        let insight = BenchmarkUpdateImpact.insight(history: store.records, deviceModel: model,
                                                    osVersion: UIDevice.current.systemVersion, osBuild: StressEngine.osBuild())
        if case .prompt(let p)? = insight {
            VStack(alignment: .leading, spacing: 8) {
                Text(p.last.osVersion == p.nowOsVersion
                     ? "\(osName) \(p.nowOsVersion) (\(p.nowOsBuild ?? "new build")) is new since your last test"
                     : "\(osName) \(p.nowOsVersion) is new since your last test")
                    .font(ThermoFont.display(17, weight: .bold)).foregroundColor(Forge.ink0)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text("Your last benchmark: \(DS.points(p.last.score)) points · \(p.last.timestamp.formatted(.dateTime.day().month(.abbreviated))), on \(osName) \(p.last.osVersion ?? "?")"
                     + (p.last.osVersion == p.nowOsVersion ? p.last.osBuild.map { " (\($0))" } ?? "" : "")
                     + ". Run it again to see what the update changed.")
                    .dsBody(13)
                Button("Re-test", action: onRunBenchmark)
                    .buttonStyle(SecondaryButtonStyle(height: 48, color: DS.amber, radius: 14, fontSize: 15))
            }
            .dsCard(padding: 18, fill: DS.amber.opacity(0.06), border: DS.amber.opacity(0.35))
        }
        if case .comparison(let c)? = insight {
            let rows: [(String, String?, Double)] = [("Overall", nil, c.delta)] + c.sections.map { (DS.sectionName($0.key), $0.key, $0.delta) }
            let scale = Int((rows.map { abs($0.2) }.max() ?? 0.1) * 100)
            VStack(alignment: .leading, spacing: 6) {
                Text("What \(osName) \(c.after.latest.osVersion ?? UIDevice.current.systemVersion) changed")
                    .font(ThermoFont.display(17, weight: .bold)).foregroundColor(Forge.ink0)
                    .accessibilityAddTraits(.isHeader)
                Text("Median of \(c.before.runs.count) \(c.before.runs.count == 1 ? "run" : "runs") before the update vs \(c.after.runs.count) after. Under 3% is noise.")
                    .dsBody(13, color: Forge.ink2).padding(.bottom, 4)
                ForEach(rows, id: \.0) { label, key, delta in
                    let pct = Int((delta * 100).rounded())
                    DivergingRow(label: label, dot: key.map(DS.sectionColor), percent: pct,
                                 text: pct > 0 ? "+\(pct)%" : pct < 0 ? "\u{2212}\(abs(pct))%" : "0%", scale: scale, bold: key == nil)
                }
            }
            .dsCard()
        }
    }

    // MARK: runs

    private func row(_ row: MyRuns.Row) -> some View {
        let r = row.record
        let isOpen = open == r.id
        return VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { open = isOpen ? nil : r.id }
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(r.timestamp.formatted(date: .abbreviated, time: .shortened)).font(ThermoFont.display(14, weight: .bold)).foregroundColor(Forge.ink0)
                        Spacer(minLength: 6)
                        if let c = row.changePct {
                            Text(MyRuns.changeText(c)).font(ThermoFont.mono(11)).foregroundColor(c < -3 ? DS.amber : Forge.ink2)
                        }
                        ThermoNumber.mono(r.score, size: 17).foregroundColor(Forge.ink0)
                        Image(systemName: isOpen ? "chevron.up" : "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundColor(Forge.ink2)
                    }
                    WrapLayout(spacing: 5, lineSpacing: 5) {
                        if row.isBest { ConditionChip(text: "Best", kind: .good) }
                        switch row.status {
                        case .submitted: ConditionChip(text: "On the rankings", kind: .good)
                        case .notSubmitted: ConditionChip(text: r.complete ? "Not on the rankings" : "Incomplete")
                        case .unverified: ConditionChip(text: "Unverified", kind: .attention)
                        }
                        if r.validityFlags & BenchFlag.envCapped != 0 { ConditionChip(text: "Low Power Mode", kind: .attention) }
                        if let v = r.osVersion { ConditionChip(text: "\(osName) \(v)") }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(isOpen ? "Hides its sections" : "Shows its sections")
            if isOpen { details(row) }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16).fill(Forge.surface))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(row.isBest ? DS.teal.opacity(0.35) : DS.hair, lineWidth: 1))
    }

    @ViewBuilder private func details(_ row: MyRuns.Row) -> some View {
        let r = row.record
        VStack(alignment: .leading, spacing: 8) {
            ForEach(DS.sectionKeys, id: \.self) { key in
                if let p = r.sectionScores[key] { ReferenceRow(key: key, points: p) }
            }
            Text([r.osBuild, r.gpuName.isEmpty ? nil : r.gpuName].compactMap { $0 }.joined(separator: " · "))
                .font(ThermoFont.mono(11)).foregroundColor(Forge.ink2)
            if r.validityFlags != 0 {
                Text(BenchmarkResultView.validityNote(r.validityFlags) + " Only verified runs go to the rankings.").dsBody(13, color: DS.amber)
            }
            if row.canSubmit && submittingId == r.id {
                ProgressView().tint(DS.teal)
            } else if row.canSubmit && network.isConnected {
                Button("Add to the rankings") { submit(r) }
                    .buttonStyle(SecondaryButtonStyle(height: 44, color: DS.teal, radius: 12, fontSize: 14))
            } else if row.canSubmit {
                Text("Not on the rankings yet. Go online to add it.").dsBody(13, color: DS.amber)
            } else if row.status == .notSubmitted {
                // iOS sends only complete runs (every section ran), as the result screen and the leaderboard do
                Text("Not every section finished, so this run can't go to the rankings.").dsBody(13)
            } else if r.submitted, let id = r.serverId, let url = URL(string: ShareLinks.run(id)) {
                Button("Open its page") { openURL(url) }
                    .buttonStyle(SecondaryButtonStyle(height: 44, color: DS.teal, radius: 12, fontSize: 14))
            }
            if let note, note.id == r.id { Text(note.text).dsBody(13) }
        }
    }

    private func submit(_ r: BenchmarkRecord) {
        submittingId = r.id
        note = nil
        Task { @MainActor in
            do {
                let res = try await BenchmarkUpload.submitAndRemember(r)
                // a run that answered a challenge: the duel's headline here, where there's no result screen to show the duel
                note = (r.id, "Added · rank #\(res.rank)" + (res.duel.map { " · \($0.headline)" } ?? ""))
            } catch {
                note = (r.id, "Couldn't add it: \(error.localizedDescription)")
            }
            submittingId = nil
        }
    }
}

/** Total score per run, oldest to newest, evenly spaced: a line through the runs, Low Power Mode runs as hollow amber
 *  points, a dashed amber marker where the OS version changed, labelled with the new version. */
private struct TimelineChart: View {
    let history: MyRuns.History

    var body: some View {
        let runs = history.chronological.map(\.record)
        let scores = runs.map { Double($0.score) }
        let lo = (scores.min() ?? 0) * 0.92, hi = max((scores.max() ?? 1) * 1.04, lo + 1)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Score over time").font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0)
                Spacer()
                if runs.contains(where: { $0.validityFlags & BenchFlag.envCapped != 0 }) {
                    HStack(spacing: 5) {
                        Circle().stroke(DS.amber, lineWidth: 1.5).frame(width: 8, height: 8)
                        Text("Low Power Mode").font(ThermoFont.mono(11)).foregroundColor(Forge.ink1)
                    }
                }
            }
            Canvas { ctx, size in
                let n = runs.count
                let inset: CGFloat = 8
                func x(_ i: Int) -> CGFloat { n == 1 ? size.width / 2 : inset + CGFloat(i) / CGFloat(n - 1) * (size.width - inset * 2) }
                func y(_ v: Double) -> CGFloat { 16 + CGFloat((hi - v) / (hi - lo)) * (size.height - 24) }
                // where the OS changed
                for i in 1..<max(1, n) where runs[i].osVersion != nil && runs[i].osVersion != runs[i - 1].osVersion {
                    let mx = (x(i - 1) + x(i)) / 2
                    var p = Path(); p.move(to: CGPoint(x: mx, y: 12)); p.addLine(to: CGPoint(x: mx, y: size.height))
                    ctx.stroke(p, with: .color(DS.amber.opacity(0.8)), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    ctx.draw(Text(runs[i].osVersion ?? "").font(ThermoFont.mono(10)).foregroundColor(DS.amber), at: CGPoint(x: mx, y: 5))
                }
                var line = Path()
                for (i, v) in scores.enumerated() {
                    if i == 0 { line.move(to: CGPoint(x: x(i), y: y(v))) } else { line.addLine(to: CGPoint(x: x(i), y: y(v))) }
                }
                ctx.stroke(line, with: .color(DS.teal.opacity(0.7)), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                for (i, r) in runs.enumerated() {
                    let rect = CGRect(x: x(i) - 4.5, y: y(scores[i]) - 4.5, width: 9, height: 9)
                    if r.validityFlags & BenchFlag.envCapped != 0 {
                        ctx.fill(Path(ellipseIn: rect), with: .color(Forge.surface))
                        ctx.stroke(Path(ellipseIn: rect), with: .color(DS.amber), lineWidth: 1.5)
                    } else {
                        ctx.fill(Path(ellipseIn: rect), with: .color(r.validityFlags == 0 ? DS.teal : Forge.ink1))
                    }
                }
            }
            .frame(height: 150)
            .accessibilityElement()
            .accessibilityLabel("Scores of \(runs.count) runs, from \(runs.first?.score ?? 0) to \(runs.last?.score ?? 0); best \(history.best?.score ?? 0).")
            HStack {
                Text(runs.first?.timestamp.formatted(.dateTime.day().month(.abbreviated)) ?? "")
                Spacer()
                Text(runs.last?.timestamp.formatted(.dateTime.day().month(.abbreviated)) ?? "")
            }
            .font(ThermoFont.mono(10)).foregroundColor(Forge.ink2)
        }
        .dsCard(padding: 16)
    }
}
