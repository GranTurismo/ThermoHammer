import SwiftUI
import UIKit

/**
 The finished speed test, one question on the first screen, "is my device fine?": the score inside an arc from slower to
 faster devices of the same model, the answer in words, how it compares, and, only when something hurt the score, what. Then
 what may be slowing it, each part against a typical device, the duel if it answered a challenge, where the run stands with
 the rankings, and "More about this run" with every test, the report, the presentation, the export and the phone check. See
 rankings and Challenge a friend stay in reach at the bottom.
 */
struct BenchmarkResultView: View {
    let result: BenchmarkResult
    let record: BenchmarkRecord?
    /// Leaving the result: `pleased` is whether it was good news (ReviewPolicy.pleased), for the store-rating ask.
    var onSeeRankings: (_ pleased: Bool) -> Void = { _ in }
    var onRetest: () -> Void = {}
    let onDismiss: (_ pleased: Bool) -> Void

    @State private var submitting = false
    @StateObject private var network = NetworkMonitor.shared
    @State private var submitMessage: String?
    // the submit's answer, once submitted from here: its rank, the server's lines about it, the duel if it answered a
    // challenge — for this screen only, like the rank always was
    @State private var submitAnswer: BenchmarkSubmitResponse?
    @State private var copied = false
    @State var moreOpen = false                  // these two not private: screenshot tests open them
    @State var showDetails = false
    // AutoSend: whether this screen already sent the run (once, so a failed send is never tried again on its own — the
    // button is still there)
    @State private var autoSendHandled = false
    @ObservedObject private var history = BenchmarkHistoryStore.shared
    @ObservedObject private var statsStore = ModelStatsStore.shared

    private var model: String { LeaderboardService.shared.getDeviceModelName() }
    /// The run's leaderboard id once submitted (here or from its certificate): its link, its certificate.
    private var serverId: Int? { record.flatMap { history.record($0.id)?.serverId } }
    /// Already on the leaderboard (here, from its certificate or from My phone): no second submit button.
    private var submitted: Bool { record.flatMap { history.record($0.id)?.submitted } ?? false }
    /// Its place on the leaderboard, once submitted from here.
    private var rank: Int? { submitAnswer?.rank }
    /// What the Send button needs (rankBlock): a verified run with every section scored, and a connection.
    private var sendable: Bool { record?.complete == true && result.isVerified && network.isConnected }
    /// The result is good news, so a store rating is welcome (ReviewPolicy.pleased): the verdict, the server's
    /// "Faster than N%" line, a duel won.
    private var pleased: Bool {
        ReviewPolicy.pleased(verdict: verdict.state,
                             fasterThanPercent: ReviewPolicy.fasterThanPercent(in: (submitAnswer?.highlights ?? []).map(\.text)),
                             duelWon: submitAnswer?.duel?.won)
    }

    /// The run as the share card and the presentation show it.
    private var card: BenchmarkCard {
        BenchmarkCard(device: model,
                      os: LeaderboardService.osLabel(LeaderboardService.osPlatform, record?.osVersion ?? UIDevice.current.systemVersion),
                      date: record?.timestamp ?? Date(), chip: BenchmarkUpload.chipName(), total: result.total,
                      sections: SectionScore.of(result), verified: result.isVerified && result.isComplete,
                      serverId: serverId, mine: true, rank: rank, highlight: submitAnswer?.highlights.first?.inline,
                      pill: verdict.pill, pillTone: verdict.tone, headline: submitAnswer?.highlights.first?.text)
    }

    private var scoreLine: String { "\(DS.points(result.total)) points" }

    private var verdict: ResultVerdict.Verdict {
        ResultVerdict.make(total: result.total, model: model, stats: ResultVerdict.Stats(statsStore.stats),
                           submittedAndVerified: submitted && result.isVerified,
                           highlight: submitAnswer?.highlights.first?.text, scoreLine: scoreLine)
    }

    private var sectionPoints: [(String, Int, Bool)] {
        [("cpu", result.cpuScore, result.cpu != nil), ("mem", result.memScore, result.mem != nil), ("gpu", result.gpuScore, !result.gpu.isEmpty),
         ("ux", result.uxScore, result.ux != nil), ("ai", result.aiScore, result.ai != nil)]
    }

    var body: some View {
        let v = verdict
        KitScreen(title: "Your result", onClose: { onDismiss(pleased) }) {
            Button("See rankings") { onSeeRankings(pleased) }.buttonStyle(PrimaryButtonStyle())
            if v.state == .below {
                // slower than usual: the way forward is to fix what slows it and test again
                Button("Fix and test again", action: onRetest).buttonStyle(QuietButtonStyle(height: 48))
            } else {
                // its link is its page on the site, which is where a friend takes the challenge
                AnchoredButton(action: {
                    if serverId != nil { AppTelemetry.logChallengeSent(place: "result") }
                    ShareService.share(.benchmark(card), from: $0)
                }) { Text(serverId != nil ? "Challenge a friend" : "Share result") }
                    .buttonStyle(QuietButtonStyle(height: 48))
            }
        } content: {
            hero(v)
            // ── below the first screen ──
            if v.state == .below { whySlower }
            versusTypical(v)
            highlights(v)
            if let duel = submitAnswer?.duel { duelBlock(duel) }
            aboutCard
            if moreOpen && showDetails { details }
        }
        .task(id: network.isConnected) {
            await statsStore.load(force: true)
            remember()
            await autoSend()
        }
    }

    // MARK: the first screen

    /// The score (inside the arc when there are others of its model to compare with), the answer, and how it compares.
    private func hero(_ v: ResultVerdict.Verdict) -> some View {
        VStack(spacing: 8) {
            if v.showsBar, let s = ResultVerdict.Stats(statsStore.stats) {
                SpeedGauge(you: SpeedPosition.at(total: result.total, median: s.median, p25: s.p25, best: s.best),
                           below: v.state == .below, spoken: "\(DS.points(result.total)) points. " + spokenPosition(v)) { score(62) }
                    .modifier(ResultGlow(on: v.state != .below, centerY: 130))
            } else {
                VStack(spacing: 0) { score(84) }
                    .accessibilityElement(children: .combine)
                    .padding(.top, 20).padding(.bottom, 8)
                    .modifier(ResultGlow(on: true, centerY: 80))
            }
            if let pill = ResultVerdict.screenPill(v) { ScreenTitle(pill, size: 30) }
            if v.headline != scoreLine {
                DS.mintPercent(v.headline).font(ThermoFont.body(17)).foregroundColor(Forge.ink1).lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            } else if statsStore.loading && statsStore.stats == nil {
                Text("Comparing with other \(DS.peers(model))…").dsBody(17)
            } else if let note = v.note {
                Text(note).dsBody(17)
            }
            if let line = ResultVerdict.sentence(v.state, noun: DS.deviceNoun, model: model) { Text(line).dsBody(17) }
            if hurt {
                VStack(spacing: 6) {
                    Text(conditionsLine).dsTitle(15, color: DS.amber).fixedSize(horizontal: false, vertical: true)
                    if !result.isVerified { Text(Self.validityNote(result.validityFlags)).dsBody(15, color: DS.amber) }
                }
                .padding(.top, 6)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 4).padding(.bottom, 6)
        .frame(maxWidth: .infinity)
    }

    private func score(_ size: CGFloat) -> some View {
        Group {
            Text(DS.points(result.total)).font(ThermoFont.display(size, weight: .semibold)).tracking(-size * 0.035)
                .foregroundColor(Forge.ink0).lineLimit(1).minimumScaleFactor(0.45)
            Text("points").dsBody(17)
        }
    }

    private func spokenPosition(_ v: ResultVerdict.Verdict) -> String {
        let where_ = v.state == .below ? "below the typical score" : v.state == .fastest ? "above the typical score" : "near the typical score"
        return "Your score is \(where_) for the same \(DS.deviceNoun) model. The typical score is at the middle of the scale."
    }

    /// Something about how the run was made held its score back, or kept it out of the rankings.
    private var hurt: Bool { result.validityFlags != 0 || !result.isVerified || !result.isComplete }

    /// What the run recorded about how it was made, from its own flags: "Started cool · Low Power Mode · Not charging".
    private var conditionsLine: String {
        let f = result.validityFlags
        var parts = [f & (BenchFlag.warmStarted | BenchFlag.cooldownTimeout) != 0 ? "Started warm" : "Started cool",
                     f & BenchFlag.envCapped != 0 ? "Low Power Mode" : "Normal power"]
        if !LeaderboardService.isMac { parts.append(f & BenchFlag.powerEvent != 0 ? "Charger connected" : "Not charging") }
        if f & BenchFlag.interference != 0 { parts.append(LeaderboardService.isMac ? "Another app in front" : "Busy in the background") }
        if !result.isComplete { parts.append("Not every section ran") }
        return parts.joined(separator: " · ")
    }

    /// The server's other lines about the run (the first is the headline unless the run is below typical), at most two.
    @ViewBuilder private func highlights(_ v: ResultVerdict.Verdict) -> some View {
        let all = submitAnswer?.highlights ?? []
        let rest = Array((v.state == .below ? all : Array(all.dropFirst())).prefix(2))
        if !rest.isEmpty {
            HighlightLines(lines: rest).dsCard()
        }
    }

    /// Only what the run recorded: verified or not, the flags that hurt it, the OS, the scoring version.
    private var testConditions: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("How it was tested").dsBody(15)
            WrapLayout {
                ForEach(Array(conditions.enumerated()), id: \.offset) { _, c in ConditionChip(text: c.0, kind: c.1) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, DS.pad).padding(.vertical, 14)
    }

    private var conditions: [(String, ConditionChip.Kind)] {
        var c: [(String, ConditionChip.Kind)] = []
        c.append(result.isVerified && result.isComplete ? ("Verified", .good) : ("Not verified", .attention))
        let f = result.validityFlags
        if !result.isComplete { c.append(("Not every section ran", .attention)) }
        if f & BenchFlag.envCapped != 0 { c.append(("Low Power Mode", .attention)) }
        if f & BenchFlag.powerEvent != 0 { c.append(("Charger connected", .attention)) }
        if f & (BenchFlag.warmStarted | BenchFlag.cooldownTimeout) != 0 { c.append(("Started warm", .heat)) }
        if f & BenchFlag.interference != 0 { c.append((LeaderboardService.isMac ? "Another app in front" : "Busy in the background", .attention)) }
        c.append((LeaderboardService.osLabel(LeaderboardService.osPlatform, record?.osVersion ?? UIDevice.current.systemVersion), .plain))
        c.append(("Scoring v\(BenchmarkScore.version)", .plain))
        return c
    }

    // MARK: below typical

    private struct Cause: Identifiable {
        let id: String
        let title: String
        let detail: String?
    }

    private var causes: [Cause] {
        var out: [Cause] = []
        let f = result.validityFlags
        if f & BenchFlag.envCapped != 0 {
            out.append(Cause(id: "lpm", title: "Low Power Mode was on", detail: "It caps the speed. Turn it off in Settings › Battery, then re-test."))
        }
        if f & BenchFlag.powerEvent != 0 {
            out.append(Cause(id: "charger", title: "A charger was connected", detail: "Charging heats the \(DS.deviceNoun). Unplug it, then re-test."))
        }
        if f & (BenchFlag.warmStarted | BenchFlag.cooldownTimeout) != 0 {
            out.append(Cause(id: "warm", title: "It started warm", detail: "Let it cool for a few minutes, out of its case, then re-test."))
        }
        if f & BenchFlag.interference != 0 {
            out.append(Cause(id: "busy", title: LeaderboardService.isMac ? "Another app was in front" : "Other work was running",
                             detail: "Close other apps, then re-test."))
        }
        // Phone Health's findings: which parts ran short of other units, and this device's own best
        let report = PhoneHealth.assess(result, model: model, stats: statsStore.stats,
                                        history: history.records.filter { $0.version == BenchmarkScore.version && ($0.deviceModel == nil || $0.deviceModel == model) },
                                        current: record, osVersion: UIDevice.current.systemVersion)
        for (i, finding) in report.findings.enumerated() where finding.severity >= 1 && !finding.text.hasPrefix("Not a verified run") {
            out.append(Cause(id: "finding\(i)", title: finding.text, detail: nil))
        }
        return out
    }

    private var whySlower: some View {
        let list = causes
        return VStack(alignment: .leading, spacing: 0) {
            Eyebrow("Why it's slower").padding(.bottom, 4).accessibilityAddTraits(.isHeader)
            if list.isEmpty {
                causeRow(Cause(id: "none", title: "We couldn't spot a cause",
                               detail: "Heat, a busy background app or wear can all slow \(DS.deviceNoun == "Mac" ? "a" : "an") \(DS.deviceNoun)."), first: true)
            } else {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, c in causeRow(c, first: i == 0) }
            }
            RowDivider(inset: 0)
            // the way forward is the pinned "Fix and test again"; this is the one more thing to try
            Text("A 30-second check finds settings that hold the \(DS.deviceNoun) back.").dsBody(15).padding(.top, 14)
            Button("Find my lost speed") { AppOverlays.shared.lostSpeed = true }
                .buttonStyle(SmallButtonStyle(color: DS.amber)).padding(.top, 10)
        }
        .dsCard()
    }

    private func causeRow(_ c: Cause, first: Bool) -> some View {
        VStack(spacing: 0) {
            if !first { RowDivider(inset: 0) }
            HStack(alignment: c.detail == nil ? .center : .top, spacing: 14) {
                IconCircle(systemName: "exclamationmark", color: DS.amber)
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.title).dsTitle(c.detail == nil ? 16 : 17).fixedSize(horizontal: false, vertical: true)
                    if let d = c.detail { Text(d).dsBody(15) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 12)
            .frame(minHeight: 64)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: sections

    @ViewBuilder private func versusTypical(_ v: ResultVerdict.Verdict) -> some View {
        let medians = statsStore.stats?.sections ?? [:]
        let compared = v.others >= 1 && v.state != .none && !medians.isEmpty
        let shown = sectionPoints.filter(\.2)
        let top = max(BenchmarkScore.refPoints * 1.5, Double(shown.map(\.1).max() ?? 0))
        VStack(alignment: .leading, spacing: 4) {
            Eyebrow(compared ? "Next to a typical \(model)" : "Each part").accessibilityAddTraits(.isHeader)
            ForEach(shown, id: \.0) { key, points, _ in
                SectionBarRow(key: key, points: points,
                              diff: compared ? SectionDiff(key: key, label: DS.sectionName(key), points: points, median: medians[key]).percent : nil,
                              plain: Double(points) / top)
            }
            if !compared { Text("The reference phone scores 9,000 in each part.").dsBody(14) }
            if sectionPoints.contains(where: { !$0.2 }) {
                Text("Not run: " + sectionPoints.filter { !$0.2 }.map { DS.sectionName($0.0) }.joined(separator: ", ")).dsBody(15, color: DS.amber)
            }
        }
        .dsCard()
    }

    // MARK: rankings

    @ObservedObject private var autoSendStore = AutoSendStore.shared

    /// This screen will send the run on its own: sharing is on, this is a build that really sends (not a debug build or a
    /// test, which never do), and the send hasn't already failed.
    private var autoWillSend: Bool { autoSendStore.state.isOn && AutoSend.releaseBuild && submitMessage == nil }

    /**
     What happened to the run: added to the rankings (a tap opens the sharing switch on My phone), being added, waiting for a
     connection, or not added with the reason and, when sharing is off, "Add it" to send just this one. Unverified runs say
     why they can't go. nil for a run that never can (not every section ran).
     */
    private var rankRow: RankStatusRow? {
        guard let record, record.complete else { return nil }
        if submitted {
            return RankStatusRow(mark: .done, text: rank.map { $0 > 0 ? "Added to the rankings · #\($0)" : "Added to the rankings" } ?? "Added to the rankings",
                                 note: "Tap to change")
        }
        if submitting { return RankStatusRow(mark: .busy, text: "Adding to the rankings…") }
        if !result.isVerified {
            return RankStatusRow(mark: .off, text: "Only on this \(DS.deviceNoun)", note: "Only verified runs go to the rankings.")
        }
        if autoWillSend {
            // sharing is on: this screen sends the run itself, as soon as there is a connection
            return network.isConnected ? RankStatusRow(mark: .waiting, text: "Adding to the rankings…", note: "Tap to change")
                : RankStatusRow(mark: .waiting, text: "Will be added when you are online", note: "Or add it from My \(DS.deviceNoun) later. Tap to change")
        }
        return RankStatusRow(mark: .off, text: "Not in the rankings",
                             note: network.isConnected ? nil : "Turn Wi-Fi or mobile data back on to add it.",
                             error: submitMessage, enabled: network.isConnected && !submitting, onAdd: { submit(record) })
    }

    /// The sharing switch lives on My phone, so the result closes and My phone opens.
    private var rankOpensSwitch: Bool { submitted || (!submitting && result.isVerified && autoWillSend) }

    @ViewBuilder private var rankLine: some View {
        if let row = rankRow {
            if rankOpensSwitch {
                Button {
                    onDismiss(pleased)
                    AppOverlays.shared.myRuns = true
                } label: { row.contentShape(Rectangle()) }
                    .buttonStyle(RowPressStyle())
                    .accessibilityHint("Opens the sharing switch on My \(DS.deviceNoun)")
            } else { row }
            RowDivider()
        }
    }

    /**
     AutoSend, as the result is shown: send the run on its own (the same submit as the button, so a challenge answer still
     carries its challenge and the highlights and duel come back) unless the switch on My phone was turned off. After the
     statistics, so the run is never counted twice in "others of its model" by a load that was already on its way.
     */
    private func autoSend() async {
        guard !autoSendHandled, let record else { return }
        let action = AutoSend.decide(state: AutoSendStore.shared.state, eligible: sendable, alreadySent: submitted || submitting,
                                     releaseBuild: AutoSend.releaseBuild)
        guard action == .send else { return }
        var waited = 0       // a statistics load someone else started is still on its way: up to 5 s for it
        while statsStore.loading, waited < 50, !Task.isCancelled { try? await Task.sleep(nanoseconds: 100_000_000); waited += 1 }
        guard !Task.isCancelled, !autoSendHandled, !submitted, !submitting else { return }
        autoSendHandled = true
        submit(record)
    }

    private func submit(_ record: BenchmarkRecord) {
        submitting = true
        submitMessage = nil
        Task {
            do {
                submitAnswer = try await BenchmarkUpload.submitAndRemember(record)
                await statsStore.load(force: true)     // the model's numbers now include this run
            } catch {
                submitMessage = error.localizedDescription
            }
            submitting = false
        }
    }

    /// The challenge this run just answered, and sending it back: this run's link, so whoever opens it can answer in turn.
    private func duelBlock(_ duel: ChallengeDuel) -> some View {
        DuelBlock(duel: duel) { anchor in
            AppTelemetry.logChallengeSent(place: "duel")
            let mine = submitAnswer?.score ?? result.total
            ShareService.share(.benchmark(card),
                               text: ShareLinks.duelText(device: card.device, opponent: duel.opponent.deviceModel, mine: DS.points(mine),
                                                         theirs: DS.points(duel.opponent.totalScore), won: duel.won,
                                                         url: ShareLinks.run(submitAnswer?.id ?? serverId), noun: ShareService.noun),
                               from: anchor)
        }
    }

    // MARK: more

    /// Where the run stands with the rankings, then everything else about it, folded away until asked for.
    private var aboutCard: some View {
        VStack(spacing: 0) {
            rankLine
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { moreOpen.toggle() }
            } label: {
                ListRowLabel(symbol: "ellipsis", color: Forge.ink1, title: "More about this run", sub: "Every test, report, \(DS.checkName == "Phone check" ? "phone check" : DS.checkName)",
                             chevron: "chevron.down", turn: moreOpen ? 180 : 0)
            }
            .buttonStyle(RowPressStyle())
            .accessibilityHint(moreOpen ? "Hides the list" : "Shows the list")
            if moreOpen {
                RowDivider()
                testConditions
                RowDivider()
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showDetails.toggle() }
                } label: {
                    ListRowLabel(symbol: "list.bullet", color: Forge.ink1, title: showDetails ? "Hide the tests" : "Every test",
                                 sub: "The raw numbers · \(result.gpuName)", chevron: "chevron.down", turn: showDetails ? 180 : 0)
                }
                .buttonStyle(RowPressStyle())
                RowDivider()
                ListRow(symbol: copied ? "checkmark" : "doc.on.doc", color: copied ? DS.teal : Forge.ink1, title: copied ? "Copied" : "Copy report",
                        sub: "The full text report", action: copyReport)
                RowDivider()
                ListRow(symbol: "play.rectangle", color: Forge.ink1, title: "Present", sub: "Full screen, for a camera or a reviewer") {
                    AppOverlays.shared.present = .benchmark(card)
                }
                RowDivider()
                AnchoredButton(action: {
                    ShareService.shareCSV(CsvExport.benchmark(result),
                                          name: ShareLinks.csvFileName(stress: false, device: card.device, date: card.date ?? Date()), from: $0)
                }) { ListRowLabel(symbol: "arrow.down.to.line", color: Forge.ink1, title: "Export CSV", sub: "Every number, for a spreadsheet") }
                .buttonStyle(RowPressStyle())
                // for selling the phone: the verified run as a page on the site, shown as a QR code by the phone itself
                if let record, result.isVerified && result.isComplete {
                    RowDivider()
                    ListRow(symbol: "checkmark.shield", color: DS.ice, title: DS.checkName,
                            sub: "A verified report for a buyer, with a QR code") {
                        AppOverlays.shared.certificate = CertificateRequest(record: record, device: card.device, os: card.os, total: result.total)
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous))
        .softCard()
    }

    private func copyReport() {
        UIPasteboard.general.string = BenchmarkReport.text(result, device: model,
            os: UIDevice.current.systemVersion + (StressEngine.osBuild().map { " (\($0))" } ?? ""),
            soc: BenchmarkUpload.chipName() ?? "?",
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?",
            time: Date().formatted(date: .numeric, time: .shortened))
        copied = true
        ThermoHaptics.tap()
    }

    /// Every test's raw numbers.
    @ViewBuilder private var details: some View {
        if let cpu = result.cpu {
            ForEach(CpuTest.allCases, id: \.self) { t in cpuCard(t, cpu) }
        }
        if let mem = result.mem { memCards(mem) }
        ForEach(result.gpu, id: \.test) { gpuCard($0) }
        if let ux = result.ux { uxCards(ux) }
        if let ai = result.ai { aiCards(ai) }
    }

    /// Keeps Phone Health's verdict for the speed check's note and the certificate's health line (as the old card did).
    private func remember() {
        let r = PhoneHealth.assess(result, model: model, stats: statsStore.stats, history: [], current: record, osVersion: UIDevice.current.systemVersion)
        guard let p = r.percent else { return }
        PhoneHealthMemo(recordId: record?.id, model: model, percent: p, runs: r.runs,
                        slower: r.verdict == .slower || r.verdict == .muchSlower).save()
    }

    // MARK: every test's numbers

    /// A missing or failed number.
    private var missing: Color { DS.amber }

    /// One test: its part and number, its name, its points, then its numbers one under the other.
    private func card<Content: View>(_ label: String, _ title: String, _ points: Int?, _ accent: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        SectionDot(color: accent)
                        Text(label).dsBody(14)
                    }
                    Text(BenchRunProgress.nice(title)).dsTitle(17).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let points {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(DS.points(points)).dsNumber(17, weight: .semibold)
                        Text("points").dsBody(14)
                    }
                    .fixedSize()
                }
            }
            content()
        }
        .dsCard()
    }

    private func cpuCard(_ t: CpuTest, _ cpu: CpuResult) -> some View {
        card("Processor · test \(t.number)" + (t.multiCore ? " · all cores" : ""), t.title, cpu.points(t), DS.sectionColor("cpu")) {
            if let run = cpu.runs.first(where: { $0.test == t }) {
                facts(run.rates.map { ("\($0.0)", ThermoNumber.grouped($0.1, fraction: $0.1 < 100 ? 1 : 0) + " ops/s", Forge.ink0) })
            }
        }
    }

    private func gpuCard(_ g: GpuTestResult) -> some View {
        card("Graphics · test \(g.test.number)", g.test.title, g.points, DS.sectionColor("gpu")) {
            if g.supported {
                facts([("Average", ThermoNumber.grouped(g.avgFps, fraction: 1) + " fps", Forge.ink0),
                       ("Slowest 1%", ThermoNumber.grouped(g.lowFps, fraction: 1) + " fps", Forge.ink0),
                       ("Stability", String(format: "%.0f%%", g.stabilityPct), Forge.ink0),
                       ("Frames", ThermoNumber.grouped(g.frames), Forge.ink0)])
            } else {
                note("Not run: \(result.rayTracingProblem ?? "the GPU has no ray tracing"), 0 points.")
            }
        }
    }

    /// A test's numbers, one to a line: the name on the left, the value on the right.
    private func facts(_ rows: [(String, String, Color)]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                RowDivider(inset: 0)
                FactRow(label: r.0, value: r.1, color: r.2)
            }
        }
    }

    private func whole(_ v: Double) -> String { ThermoNumber.grouped(v, fraction: 0) }

    @ViewBuilder private func memCards(_ m: MemResult) -> some View {
        card("Memory · test 1", "RAM", m.ramPoints, DS.sectionColor("mem")) {
            facts([("Read", ThermoNumber.grouped(m.ram.read, fraction: 1) + " GB/s", Forge.ink0),
                   ("Write", ThermoNumber.grouped(m.ram.write, fraction: 1) + " GB/s", Forge.ink0),
                   ("Copy", ThermoNumber.grouped(m.ram.copy, fraction: 1) + " GB/s", Forge.ink0),
                   ("Response time", whole(m.ram.latencyNs) + " ns", Forge.ink0)])
        }
        card("Memory · test 2", "STORAGE", m.storagePoints, DS.sectionColor("mem")) {
            facts([("Reading a big file", whole(m.storage.seqRead) + " MB/s", Forge.ink0),
                   ("Writing a big file", whole(m.storage.seqWrite) + " MB/s", Forge.ink0),
                   ("Random reads", whole(m.storage.randomRead) + " per second", Forge.ink0),
                   ("Random writes", whole(m.storage.randomWrite) + " per second", Forge.ink0)])
            note("\(m.storage.fileMb) MB test file, deleted afterwards. 4 MB sequential blocks; random 4 KB blocks from 4 threads. " +
                 (m.storage.direct ? "Direct I/O." : "The file system cached the reads."))
        }
        card("Memory · test 3", "DATABASE", m.dbPoints, DS.sectionColor("mem")) {
            facts([("Messages saved", whole(m.db.insert) + " per second", Forge.ink0),
                   ("Marked read", whole(m.db.update) + " per second", Forge.ink0),
                   ("Chats opened", whole(m.db.query) + " per second", Forge.ink0)])
        }
    }

    private func note(_ text: String, _ color: Color = Forge.ink1) -> some View {
        Text(text).dsBody(14, color: color)
    }

    private func uxCard<Content: View>(_ t: UxTest, _ points: Int, @ViewBuilder content: () -> Content) -> some View {
        card("Everyday apps · test \(t.number)", t.title, points, DS.sectionColor("ux"), content: content)
    }

    /** Codec rows × 4K30 … 8K240: ✓ real time with 10 % to spare, – too slow, ✗ can't, · not tested. */
    private func gridTable(_ rows: [(String, [VideoGrid.Cell])]) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                Spacer().frame(width: 52)
                ForEach(VideoGrid.tiers.indices, id: \.self) { i in
                    Text(VideoGrid.tiers[i].label).font(ThermoFont.fixed(12)).foregroundColor(Forge.ink1).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                }
            }
            ForEach(rows.indices, id: \.self) { r in
                HStack(spacing: 0) {
                    Text(rows[r].0).font(ThermoFont.fixed(13, weight: .semibold)).foregroundColor(Forge.ink0).lineLimit(1).minimumScaleFactor(0.8)
                        .frame(width: 52, alignment: .leading)
                    ForEach(rows[r].1.indices, id: \.self) { i in
                        let c = rows[r].1[i]
                        Text(c.rawValue).font(ThermoFont.fixed(15, weight: .semibold)).frame(maxWidth: .infinity)
                            .foregroundColor(c == .yes ? DS.teal : c == .unsupported ? missing : Forge.ink2)
                    }
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Forge.inset))
    }

    @ViewBuilder private func uxCards(_ ux: UxResult) -> some View {
        uxCard(.web, ux.webPoints) {
            if let w = ux.web {
                facts([("Layout", whole(w.layout), Forge.ink0), ("Drawing", whole(w.canvas), Forge.ink0), ("Animations", whole(w.css), Forge.ink0),
                       ("Vector graphics", whole(w.svg), Forge.ink0), ("Scripts", whole(w.js) + " ops/s", Forge.ink0)])
            } else { note("The web test didn't finish on this \(DS.deviceNoun).") }
        }
        uxCard(.scroll, ux.scrollPoints) {
            if let r = ux.scroll {
                facts([("Speed held", whole(r.speed) + " px/s", Forge.ink0), ("Dropped frames", String(format: "%.1f%%", r.droppedPct), Forge.ink0)])
            } else { note("The scrolling test didn't finish on this \(DS.deviceNoun).") }
        }
        uxCard(.gallery, ux.galleryPoints) {
            if let r = ux.gallery {
                facts([("JPEG", ThermoNumber.grouped(r.jpeg, fraction: 1) + " MP/s", Forge.ink0),
                       ("WebP", ThermoNumber.grouped(r.webp, fraction: 1) + " MP/s", Forge.ink0),
                       ("AVIF", r.avif > 0 ? ThermoNumber.grouped(r.avif, fraction: 1) + " MP/s" : "—", r.avif > 0 ? Forge.ink0 : missing)])
            } else { note("The gallery test didn't finish on this \(DS.deviceNoun).") }
        }
        uxCard(.photo, ux.photoPoints) {
            facts([("Edited", ThermoNumber.grouped(ux.photoMps, fraction: 1) + " MP/s", Forge.ink0)])
            note("Fisheye lens, blur, portrait bokeh, sharpening and a colour grade on a 12 MP photo, on the GPU.")
        }
        uxCard(.video, ux.videoPoints) {
            if let v = ux.video {
                facts(v.codecs.map { c in
                    ("\(c.clip.res) \(c.codec.short)", c.fps > 0 ? String(format: "%.0f fps", c.fps) + (c.hardware ? " · hardware" : " · software") : "Not supported",
                     c.fps > 0 ? Forge.ink0 : missing)
                })
                gridTable(VideoCodec.allCases.map { ($0.short, VideoGrid.playback(v, $0)) })
            }
            note("Frames per second decoding each clip flat out (an unsupported one 0); 4K counts three quarters, 8K one. The grid: what plays in real time with 10 % to spare.")
        }
        uxCard(.export, ux.exportPoints) {
            if let e = ux.export {
                facts(e.jobs.map { j in
                    let ok = j.fps > 0 && j.psnr >= VideoGrid.minPsnr
                    return ("\(j.job.res) \(j.job.label)", j.fps <= 0 ? "Not supported" : String(format: "%.0f fps", j.fps) + (j.hardware ? " · hardware" : " · software")
                                + String(format: ok ? " · %.1f dB" : " · low %.1f dB", j.psnr), ok ? Forge.ink0 : missing)
                })
                gridTable([VideoCodec.avc, .hevc, .av1].map { ($0.short, VideoGrid.export(e, $0)) })
            }
            note("Frames per second exporting a graded edit; each export is decoded again and compared with what went in — below \(Int(VideoGrid.minPsnr)) dB it doesn't count.")
        }
        uxCard(.qr, ux.qrPoints) {
            if let q = ux.qr {
                facts([("ZXing", ThermoNumber.grouped(q.rate, fraction: 1) + " scans/s", Forge.ink0),
                       ("Missed", "\(q.missed)", q.missed > 0 ? missing : Forge.ink0),
                       (q.referenceName, q.referenceRate.map { ThermoNumber.grouped($0, fraction: 1) + " scans/s" } ?? "—", Forge.ink0)])
                note("\(q.referenceName) (Apple's scanner) is shown for reference and not scored.")
            }
        }
    }

    @ViewBuilder private func aiCards(_ ai: AiResult) -> some View {
        card("AI · 6 models · int8", ai.shown.map(\.label).joined(separator: " · "), ai.score, DS.sectionColor("ai")) {
            facts(ai.shown.map { a in
                let pts = ai.accelScore(a)
                return (a.label, pts > 0 ? DS.points(pts) + " points" : "—", pts > 0 ? Forge.ink0 : missing)
            })
            note("The CPU and the GPU count half each." + (ai.shown.contains(.npu)
                 ? " NPU: \(ai.npuRuntime ?? ai.npuProblem ?? "not available") — report only, not scored." : ""))
        }
        ForEach(AiTest.allCases, id: \.self) { t in
            card("AI · test \(t.number)", t.title, nil, DS.sectionColor("ai")) {
                note(t.model)
                facts(ai.shown.map { a in
                    let ips = ai.ips(t, a)
                    return (a.label, ips > 0 ? ThermoNumber.grouped(ips, fraction: ips < 100 ? 1 : 0) + " inferences/s" : "—", ips > 0 ? Forge.ink0 : missing)
                })
                // why an accelerator has no number here. A device without an NPU says so once, on the summary above; any
                // other reason — a wrong answer, a failure, a crash before — belongs to its model
                ForEach(ai.runs.filter { $0.test == t && $0.error != nil && !($0.accel == .npu && $0.error == ai.npuProblem) }, id: \.accel) { run in
                    note("\(run.accel.label): \(run.error ?? "")", missing)
                }
            }
        }
    }

    /// Why a run isn't verified — the result and My phone say it the same way.
    static func validityNote(_ flags: Int) -> String {
        var notes: [String] = []
        if flags & BenchFlag.powerEvent != 0 { notes.append("charger connected during the run") }
        if flags & BenchFlag.envCapped != 0 { notes.append("Low Power Mode was on") }
        if flags & (BenchFlag.cooldownTimeout | BenchFlag.warmStarted) != 0 { notes.append("started warm") }
        if flags & BenchFlag.interference != 0 {
            notes.append(LeaderboardService.isMac ? "another app was in front during the run, or the Mac was busy"
                         : "the phone was busy with background work")
        }
        return notes.isEmpty ? "Not verified." : "Not verified: " + notes.joined(separator: ", ") + "."
    }
}

/// The soft light behind a score that is fine: never behind one below typical.
private struct ResultGlow: ViewModifier {
    let on: Bool
    let centerY: CGFloat
    func body(content: Content) -> some View {
        if on { content.mintGlow(radius: 280, centerY: centerY, strength: 0.18) } else { content }
    }
}
