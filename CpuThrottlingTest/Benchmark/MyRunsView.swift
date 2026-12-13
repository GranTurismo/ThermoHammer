import SwiftUI

/**
 My phone (MyPhone.dc.html): this device (model, OS and chip, and its cores and RAM), its scores (a sparkline, the best,
 the latest runs, each tappable for its sections), and the switch that shares results with the rankings. Below them what
 the last OS update changed, the heat test before and after an update, the phone check, and the rest of the runs.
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
    @State private var showAllRuns = false
    @State private var submittingId: UUID?
    @State private var note: (id: UUID, text: String)?   // what a run's submit answered

    private var latestShown: Int { 3 }

    private var model: String { LeaderboardService.shared.getDeviceModelName() }
    private var history: MyRuns.History { MyRuns.build(store.records, deviceModel: model) }
    private var osName: String { LeaderboardService.isMac ? "macOS" : "iOS" }

    var body: some View {
        let h = history
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                ScreenTitle("My \(DS.deviceNoun)", size: 32)
                    .padding(.top, 8)
                deviceCard
                if h.rows.isEmpty { empty } else { scoresCard(h) }
                AutoSendSettingRow()
                if !h.rows.isEmpty { updateCard }
                stressUpdate()
                MoreRow(symbol: "checkmark.shield.fill", color: DS.ice, title: "Phone check",
                        sub: "A verified report for a buyer, with a QR code", action: onPhoneCheck)
                    .padding(.horizontal, 14)
                    .background(RoundedRectangle(cornerRadius: 20).fill(Forge.surface))
                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(DS.hair, lineWidth: 1))
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(MyRuns.footnotes(h, device: ShareService.noun), id: \.self) { Text($0).dsBody(12, color: Forge.ink2) }
                }
            }
            .padding(.horizontal, DS.pad).padding(.bottom, 24)
            .frame(maxWidth: Forge.columnWidth)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: the device

    /// The model, "iOS 26.4 · Apple A19 Pro", and the rows this device can give (cores, RAM).
    private var deviceCard: some View {
        let shown = DeviceTitle.shown(model)
        let os = LeaderboardService.osLabel(LeaderboardService.osPlatform, UIDevice.current.systemVersion)
        return VStack(alignment: .leading, spacing: 2) {
            Text(shown.title).font(ThermoFont.display(22, weight: .bold)).tracking(-0.2).foregroundColor(Forge.ink0)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text([shown.code, os, BenchmarkUpload.chipName()].compactMap { $0 }.joined(separator: " · "))
                .bodyFont(14).foregroundColor(Forge.ink1).fixedSize(horizontal: false, vertical: true)
            HardwareRows(rows: DeviceSpecs.current?.rows ?? []).padding(.top, 8)
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20).fill(Forge.surface))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(DS.hair, lineWidth: 1))
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("No scores yet").bodyFont(16, weight: .semibold).foregroundColor(Forge.ink0)
            Text("Run the speed test and every result lands here, so you can see how this \(DS.deviceNoun) changes over time and after updates.")
                .dsBody(14)
            Button("Start the speed test", action: onRunBenchmark).buttonStyle(PrimaryButtonStyle())
        }
        .dsCard()
    }

    // MARK: scores

    private func scoresCard(_ h: MyRuns.History) -> some View {
        let all = h.rows
        let rows = showAllRuns ? all : Array(all.prefix(latestShown))
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your scores").bodyFont(15, weight: .semibold).foregroundColor(Forge.ink0)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if let best = h.best { Text("Best \(DS.points(best.score))").bodyFont(14, weight: .bold).foregroundColor(DS.teal) }
            }
            if all.count >= 2 { ScoreSparkline(history: h).padding(.top, 4) }
            ForEach(rows) { runRow($0) }
            if all.count > latestShown {
                Rectangle().fill(DS.divider).frame(height: 1)
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showAllRuns.toggle() }
                } label: {
                    Text(showAllRuns ? "Show only the latest" : "All \(all.count) runs").bodyFont(14, weight: .semibold).foregroundColor(DS.teal)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20).fill(Forge.surface))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(DS.hair, lineWidth: 1))
    }

    /// One run: its date, its score and whether it is in the rankings; a tap shows its sections.
    private func runRow(_ row: MyRuns.Row) -> some View {
        let r = row.record
        let isOpen = open == r.id
        return VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(DS.divider).frame(height: 1)
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { open = isOpen ? nil : r.id }
            } label: {
                HStack(spacing: 8) {
                    Text(r.timestamp.formatted(.dateTime.month(.abbreviated).day())).bodyFont(14).foregroundColor(Forge.ink1)
                        .frame(width: 60, alignment: .leading)
                    Text(DS.points(r.score)).font(ThermoFont.display(17, weight: .bold)).foregroundColor(Forge.ink0)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    switch row.status {
                    case .submitted: ConditionChip(text: "In the rankings", kind: .good)
                    case .notSubmitted: ConditionChip(text: r.complete ? "Only on this \(DS.deviceNoun)" : "Incomplete")
                    case .unverified: ConditionChip(text: "Unverified", kind: .attention)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint(isOpen ? "Hides its sections" : "Shows its sections")
            if isOpen { details(row).padding(.bottom, 12) }
        }
    }

    @ViewBuilder private func details(_ row: MyRuns.Row) -> some View {
        let r = row.record
        VStack(alignment: .leading, spacing: 8) {
            ForEach(DS.sectionKeys, id: \.self) { key in
                if let p = r.sectionScores[key] { ReferenceRow(key: key, points: p) }
            }
            Text(["\(osName) \(r.osVersion ?? "")".trimmingCharacters(in: .whitespaces), r.osBuild, r.gpuName.isEmpty ? nil : r.gpuName]
                    .compactMap { $0 }.filter { !$0.isEmpty && $0 != osName }.joined(separator: " · "))
                .bodyFont(12).foregroundColor(Forge.ink2)
            if r.validityFlags & BenchFlag.envCapped != 0 { ConditionChip(text: "Low Power Mode", kind: .attention) }
            if r.validityFlags != 0 {
                Text(BenchmarkResultView.validityNote(r.validityFlags) + " Only verified runs go to the rankings.").dsBody(13, color: DS.amber)
            }
            if row.canSubmit && submittingId == r.id {
                ProgressView().tint(DS.teal)
            } else if row.canSubmit && network.isConnected {
                Button("Add to the rankings") { submit(r) }
                    .buttonStyle(SecondaryButtonStyle(height: 44, color: DS.teal, radius: 14, fontSize: 14))
            } else if row.canSubmit {
                Text("Not on the rankings yet. Go online to add it.").dsBody(13, color: DS.amber)
            } else if row.status == .notSubmitted {
                // iOS sends only complete runs (every section ran), as the result screen and the leaderboard do
                Text("Not every section finished, so this run can't go to the rankings.").dsBody(13)
            } else if r.submitted, let id = r.serverId, let url = URL(string: ShareLinks.run(id)) {
                Button("Open its page") { openURL(url) }
                    .buttonStyle(SecondaryButtonStyle(height: 44, color: DS.teal, radius: 14, fontSize: 14))
            }
            if let note, note.id == r.id { Text(note.text).dsBody(13) }
        }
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
                Text("Your last speed test: \(DS.points(p.last.score)) points · \(p.last.timestamp.formatted(.dateTime.day().month(.abbreviated))), on \(osName) \(p.last.osVersion ?? "?")"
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

/**
 Your scores as a line, oldest to newest, evenly spaced: the area under it faint mint, the latest run a dot. Low Power Mode
 runs are hollow amber points, and a dashed amber marker shows where the OS version changed, labelled with the new version.
 */
private struct ScoreSparkline: View {
    let history: MyRuns.History

    var body: some View {
        let runs = history.chronological.map(\.record)
        let scores = runs.map { Double($0.score) }
        let lo = (scores.min() ?? 0) * 0.92, hi = max((scores.max() ?? 1) * 1.04, lo + 1)
        VStack(spacing: 6) {
            Canvas { ctx, size in
                let n = runs.count
                let inset: CGFloat = 6
                func x(_ i: Int) -> CGFloat { n == 1 ? size.width / 2 : inset + CGFloat(i) / CGFloat(n - 1) * (size.width - inset * 2) }
                func y(_ v: Double) -> CGFloat { 14 + CGFloat((hi - v) / (hi - lo)) * (size.height - 20) }
                // where the OS changed
                for i in 1..<max(1, n) where runs[i].osVersion != nil && runs[i].osVersion != runs[i - 1].osVersion {
                    let mx = (x(i - 1) + x(i)) / 2
                    var p = Path(); p.move(to: CGPoint(x: mx, y: 10)); p.addLine(to: CGPoint(x: mx, y: size.height))
                    ctx.stroke(p, with: .color(DS.amber.opacity(0.8)), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    ctx.draw(Text(runs[i].osVersion ?? "").font(ThermoFont.mono(10)).foregroundColor(DS.amber), at: CGPoint(x: mx, y: 4))
                }
                var line = Path()
                for (i, v) in scores.enumerated() {
                    if i == 0 { line.move(to: CGPoint(x: x(i), y: y(v))) } else { line.addLine(to: CGPoint(x: x(i), y: y(v))) }
                }
                var area = line
                area.addLine(to: CGPoint(x: x(n - 1), y: size.height)); area.addLine(to: CGPoint(x: x(0), y: size.height)); area.closeSubpath()
                ctx.fill(area, with: .color(DS.teal.opacity(0.10)))
                ctx.stroke(line, with: .color(DS.teal), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                for (i, r) in runs.enumerated() {
                    let last = i == n - 1
                    let rad: CGFloat = last ? 5 : 4
                    let rect = CGRect(x: x(i) - rad, y: y(scores[i]) - rad, width: rad * 2, height: rad * 2)
                    if r.validityFlags & BenchFlag.envCapped != 0 {
                        ctx.fill(Path(ellipseIn: rect), with: .color(Forge.surface))
                        ctx.stroke(Path(ellipseIn: rect), with: .color(DS.amber), lineWidth: 1.5)
                    } else if last || r.validityFlags != 0 {
                        ctx.fill(Path(ellipseIn: rect), with: .color(r.validityFlags == 0 ? DS.teal : Forge.ink1))
                    }
                }
            }
            .frame(height: 64)
            .accessibilityElement()
            .accessibilityLabel("Scores of \(runs.count) runs, from \(runs.first?.score ?? 0) to \(runs.last?.score ?? 0); best \(history.best?.score ?? 0).")
            HStack {
                Text(runs.first?.timestamp.formatted(.dateTime.month(.abbreviated).day()) ?? "")
                Spacer()
                if runs.count >= 3 { Text(runs[runs.count / 2].timestamp.formatted(.dateTime.month(.abbreviated).day())); Spacer() }
                Text(runs.last?.timestamp.formatted(.dateTime.month(.abbreviated).day()) ?? "")
            }
            .bodyFont(12).foregroundColor(Forge.ink2)
            .accessibilityHidden(true)
        }
        .padding(.bottom, 8)
    }
}
