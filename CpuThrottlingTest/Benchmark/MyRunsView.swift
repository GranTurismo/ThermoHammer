import SwiftUI

/**
 My iPhone: this device (model, OS and chip, and its cores and RAM), its scores (a line over time, the best, the latest runs,
 each tappable for its sections), what the last OS update changed, the heat test before and after an update, the switch that
 shares results with the rankings and the phone check. On a Mac or an iPad the title says "My Mac" / "My iPad".
 */
struct MyPhoneScreen<StressUpdate: View>: View {
    let onRunBenchmark: () -> Void
    let onPhoneCheck: () -> Void
    @ViewBuilder var stressUpdate: () -> StressUpdate

    @ObservedObject private var store = BenchmarkHistoryStore.shared
    @ObservedObject private var network = NetworkMonitor.shared
    @Environment(\.openURL) private var openURL
    @State private var open: UUID?                  // the run whose sections are showing
    @State var showAllRuns = false               // not private: screenshot tests open it
    @State private var submittingId: UUID?
    @State private var note: (id: UUID, text: String)?   // what a run's submit answered

    private var latestShown: Int { 3 }

    private var model: String { LeaderboardService.shared.getDeviceModelName() }
    private var history: MyRuns.History { MyRuns.build(store.records, deviceModel: model) }
    private var osName: String { LeaderboardService.isMac ? "macOS" : "iOS" }

    var body: some View {
        let h = history
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                ScreenTitle("My \(DS.deviceNoun)", size: 34)
                    .padding(.top, 14).padding(.leading, 4)
                deviceCard
                if h.rows.isEmpty { empty } else { scoresCard(h) }
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(MyRuns.footnotes(h, device: DS.deviceNoun), id: \.self) { Text($0).dsBody(14) }
                }
                .padding(.horizontal, 4)
                if !h.rows.isEmpty { updateCard }
                stressUpdate()
                VStack(spacing: 0) {
                    AutoSendSettingRow()
                    RowDivider()
                    ListRow(symbol: "checkmark.shield", color: DS.ice, title: DS.checkName,
                            sub: "A verified report for selling this \(DS.deviceNoun)", action: onPhoneCheck)
                }
                .clipShape(RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous))
                .softCard()
            }
            .padding(.horizontal, DS.pad).padding(.bottom, DS.tabBarSpace)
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
            Text(shown.title).dsH1(24).accessibilityAddTraits(.isHeader)
            Text([shown.code, os, BenchmarkUpload.chipName()].compactMap { $0 }.joined(separator: " · ")).dsBody(15)
            HardwareRows(rows: DeviceSpecs.current?.rows ?? []).padding(.top, 10)
        }
        .padding(.horizontal, DS.pad).padding(.top, DS.pad).padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .softCard()
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("No speed tests on this \(DS.deviceNoun) yet").dsTitle(17).fixedSize(horizontal: false, vertical: true)
            Text("Each test is kept here, so you can see how the \(DS.deviceNoun) changes over time and after system updates.").dsBody(15)
            Button("Start the speed test", action: onRunBenchmark).buttonStyle(PrimaryButtonStyle()).padding(.top, 4)
        }
        .dsCard()
    }

    // MARK: scores

    private func scoresCard(_ h: MyRuns.History) -> some View {
        let all = h.rows
        let rows = showAllRuns ? all : Array(all.prefix(latestShown))
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your scores").dsTitle(17).accessibilityAddTraits(.isHeader)
                Spacer()
                if let best = h.best { Text("Best \(DS.points(best.score))").dsTitle(16, color: DS.teal) }
            }
            .padding(.bottom, 8)
            if all.count >= 2 { ScoreSparkline(history: h) }
            ForEach(rows) { runRow($0) }
            if all.count > latestShown {
                RowDivider(inset: 0)
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showAllRuns.toggle() }
                } label: {
                    Text(showAllRuns ? "Show only the latest" : "All \(all.count) runs").dsTitle(16, color: DS.teal)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, DS.pad).padding(.top, DS.pad).padding(.bottom, all.count > latestShown ? 4 : 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .softCard()
    }

    /// One run: its date, its score and whether it is in the rankings (or the button that adds it); a tap shows its sections.
    private func runRow(_ row: MyRuns.Row) -> some View {
        let r = row.record
        let isOpen = open == r.id
        let day = Text(r.timestamp.formatted(.dateTime.month(.abbreviated).day()))
        let score = Text(DS.points(r.score)).font(ThermoFont.number(18, weight: .semibold)).foregroundColor(Forge.ink0).lineLimit(1).fixedSize()
        return VStack(alignment: .leading, spacing: 0) {
            RowDivider(inset: 0)
            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { open = isOpen ? nil : r.id }
                } label: {
                    ViewThatFits(in: .horizontal) {       // the date over the score when a line is too short for both
                        HStack(spacing: 8) { day.dsBody(15).lineLimit(1).frame(minWidth: 64, alignment: .leading); score }
                        VStack(alignment: .leading, spacing: 2) { day.dsBody(15); score }.padding(.vertical, 8)
                    }
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint(isOpen ? "Hides its sections" : "Shows its sections")
                if row.canSubmit && submittingId == r.id {
                    ProgressView().tint(DS.mint).padding(.horizontal, 12)
                } else if row.canSubmit && network.isConnected {
                    Button("Add to rankings") { submit(r) }.buttonStyle(SmallButtonStyle())
                } else {
                    status(row)
                }
            }
            if isOpen { details(row).padding(.bottom, 14) }
            else if let note, note.id == r.id { Text(note.text).dsBody(14).padding(.bottom, 12) }
        }
    }

    @ViewBuilder private func status(_ row: MyRuns.Row) -> some View {
        switch row.status {
        case .submitted: ConditionChip(text: "In the rankings", kind: .good)
        case .notSubmitted: ConditionChip(text: row.record.complete ? "Only on this \(DS.deviceNoun)" : "Incomplete")
        case .unverified: ConditionChip(text: "Not verified", kind: .attention)
        }
    }

    @ViewBuilder private func details(_ row: MyRuns.Row) -> some View {
        let r = row.record
        let top = max(BenchmarkScore.refPoints * 1.5, Double(r.sectionScores.values.max() ?? 0))
        VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: 0) {
                ForEach(DS.sectionKeys, id: \.self) { key in
                    if let p = r.sectionScores[key] { SectionBarRow(key: key, points: p, plain: Double(p) / top) }
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Forge.inset))
            Text(["\(osName) \(r.osVersion ?? "")".trimmingCharacters(in: .whitespaces), r.osBuild, r.gpuName.isEmpty ? nil : r.gpuName]
                    .compactMap { $0 }.filter { !$0.isEmpty && $0 != osName }.joined(separator: " · "))
                .dsBody(14)
            if r.validityFlags & BenchFlag.envCapped != 0 { ConditionChip(text: "Low Power Mode", kind: .attention) }
            if r.validityFlags != 0 {
                Text(BenchmarkResultView.validityNote(r.validityFlags) + " Only verified runs go to the rankings.").dsBody(14, color: DS.amber)
            }
            if row.canSubmit && !network.isConnected {
                Text("Not in the rankings yet. Go online to add it.").dsBody(14, color: DS.amber)
            } else if row.status == .notSubmitted && !row.canSubmit {
                // iOS sends only complete runs (every section ran), as the result screen and the leaderboard do
                Text("Not every section finished, so this run can't go to the rankings.").dsBody(14)
            } else if r.submitted, let id = r.serverId, let url = URL(string: ShareLinks.run(id)) {
                Button("Open its page") { openURL(url) }.buttonStyle(SmallButtonStyle())
            }
            if let note, note.id == r.id { Text(note.text).dsBody(14) }
        }
    }

    /// "What iOS 26.4 changed": the update-impact comparison (before vs after the update), Overall then the sections;
    /// before there is a run on the new version, the update itself and Re-test. The Test tab's update banner opens this.
    @ViewBuilder private var updateCard: some View {
        let insight = BenchmarkUpdateImpact.insight(history: store.records, deviceModel: model,
                                                    osVersion: UIDevice.current.systemVersion, osBuild: StressEngine.osBuild())
        if case .prompt(let p)? = insight {
            VStack(alignment: .leading, spacing: 10) {
                Text(p.last.osVersion == p.nowOsVersion
                     ? "\(osName) \(p.nowOsVersion) (\(p.nowOsBuild ?? "new build")) is new since your last test"
                     : "\(osName) \(p.nowOsVersion) is new since your last test")
                    .dsTitle(17).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text("Your last speed test: \(DS.points(p.last.score)) points · \(p.last.timestamp.formatted(.dateTime.day().month(.abbreviated))), on \(osName) \(p.last.osVersion ?? "?")"
                     + (p.last.osVersion == p.nowOsVersion ? p.last.osBuild.map { " (\($0))" } ?? "" : "")
                     + ". Run it again to see what the update changed.")
                    .dsBody(15)
                Button("Re-test", action: onRunBenchmark).buttonStyle(SmallButtonStyle(color: DS.amber)).padding(.top, 2)
            }
            .dsCard()
        }
        if case .comparison(let c)? = insight {
            VStack(alignment: .leading, spacing: 6) {
                Text("What \(osName) \(c.after.latest.osVersion ?? UIDevice.current.systemVersion) changed")
                    .dsTitle(17).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text("Based on \(c.before.runs.count) \(c.before.runs.count == 1 ? "run" : "runs") before the update and \(c.after.runs.count) after. Under 3% is normal variation.")
                    .dsBody(15).padding(.bottom, 4)
                VStack(spacing: 0) {
                    SectionBarRow(key: "", points: Int(c.after.median.rounded()), label: "Overall", diff: Int((c.delta * 100).rounded()))
                    ForEach(c.sections, id: \.key) { s in
                        SectionBarRow(key: s.key, points: Int(s.after.rounded()), diff: Int((s.delta * 100).rounded()))
                    }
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
                func y(_ v: Double) -> CGFloat { 20 + CGFloat((hi - v) / (hi - lo)) * (size.height - 28) }
                // where the OS changed
                for i in 1..<max(1, n) where runs[i].osVersion != nil && runs[i].osVersion != runs[i - 1].osVersion {
                    let mx = (x(i - 1) + x(i)) / 2
                    var p = Path(); p.move(to: CGPoint(x: mx, y: 16)); p.addLine(to: CGPoint(x: mx, y: size.height))
                    ctx.stroke(p, with: .color(DS.amber.opacity(0.8)), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    ctx.draw(Text(runs[i].osVersion ?? "").font(ThermoFont.fixed(13)).foregroundColor(DS.amber), at: CGPoint(x: min(max(mx, 18), size.width - 18), y: 6))
                }
                var line = Path()
                for (i, v) in scores.enumerated() {
                    if i == 0 { line.move(to: CGPoint(x: x(i), y: y(v))) } else { line.addLine(to: CGPoint(x: x(i), y: y(v))) }
                }
                var area = line
                area.addLine(to: CGPoint(x: x(n - 1), y: size.height)); area.addLine(to: CGPoint(x: x(0), y: size.height)); area.closeSubpath()
                ctx.fill(area, with: .color(DS.mint.opacity(0.14)))
                ctx.stroke(line, with: .color(DS.mint), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                for (i, r) in runs.enumerated() {
                    let last = i == n - 1
                    let rad: CGFloat = last ? 5 : 4
                    let rect = CGRect(x: x(i) - rad, y: y(scores[i]) - rad, width: rad * 2, height: rad * 2)
                    if r.validityFlags & BenchFlag.envCapped != 0 {
                        ctx.fill(Path(ellipseIn: rect), with: .color(Forge.surface))
                        ctx.stroke(Path(ellipseIn: rect), with: .color(DS.amber), lineWidth: 1.5)
                    } else if last || r.validityFlags != 0 {
                        ctx.fill(Path(ellipseIn: rect), with: .color(r.validityFlags == 0 ? DS.mint : Forge.ink1))
                    }
                }
            }
            .frame(height: 84)
            .accessibilityElement()
            .accessibilityLabel("Scores of \(runs.count) runs, from \(runs.first?.score ?? 0) to \(runs.last?.score ?? 0); best \(history.best?.score ?? 0).")
            HStack {
                Text(runs.first?.timestamp.formatted(.dateTime.month(.abbreviated).day()) ?? "")
                Spacer()
                if runs.count >= 3 { Text(runs[runs.count / 2].timestamp.formatted(.dateTime.month(.abbreviated).day())); Spacer() }
                Text(runs.last?.timestamp.formatted(.dateTime.month(.abbreviated).day()) ?? "")
            }
            .dsBody(14)
            .accessibilityHidden(true)
        }
        .padding(.bottom, 8)
    }
}
