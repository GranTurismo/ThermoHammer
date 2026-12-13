import SwiftUI
import UIKit

/**
 The finished speed test (Result.dc.html), one question on the first screen, "is my device fine?": a status pill, the
 score, how it compares with the same model, a Slower | Typical | Faster bar with You on it, one plain sentence, the
 conditions in one quiet line, and a status row (added to the rankings or why not). See rankings and Challenge a friend
 sit at the bottom. Scroll for everything else: what may be slowing it, each section against a typical device, the duel
 if it answered a challenge, share / present / export / the phone check, and every test's raw numbers.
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
    @State private var showDetails = false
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
        ZStack {
            Forge.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        ScreenHeader(title: "Your result", onLeading: { onDismiss(pleased) })
                        hero(v)
                        if v.showsBar, let s = ResultVerdict.Stats(statsStore.stats) {
                            SpeedPositionBar(position: SpeedPosition.at(total: result.total, median: s.median, p25: s.p25, best: s.best),
                                             spoken: spokenPosition(v))
                                .padding(.top, 2)
                        }
                        summaryCard(v)
                        // ── below the first screen ──
                        highlights(v)
                        if v.state == .below { whySlower }
                        versusTypical(v)
                        if let duel = submitAnswer?.duel { duelBlock(duel) }
                        testConditions
                        moreActions
                        details
                    }
                    .padding(.horizontal, DS.pad).padding(.top, 8).padding(.bottom, 20)
                }
                bottomBar(v)
            }
            .frame(maxWidth: Forge.columnWidth)
        }
        .task(id: network.isConnected) {
            await statsStore.load(force: true)
            remember()
            await autoSend()
        }
    }

    // MARK: the first screen

    /// The pill, the score, and how it compares with the same model, centred.
    private func hero(_ v: ResultVerdict.Verdict) -> some View {
        VStack(spacing: 6) {
            if let pill = ResultVerdict.screenPill(v) { VerdictPill(text: pill, tone: v.tone) }
            Text(DS.points(result.total)).font(ThermoFont.display(84, weight: .bold)).tracking(-3.4)
                .foregroundColor(Forge.ink0).lineLimit(1).minimumScaleFactor(0.45)
                .padding(.top, 4).padding(.bottom, -12)
            Text("points").bodyFont(16).foregroundColor(Forge.ink1)
            if v.headline != scoreLine {
                DS.mintPercent(v.headline).font(ThermoFont.display(23, weight: .bold)).foregroundColor(Forge.ink0)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8).padding(.top, 10)
                    .accessibilityAddTraits(.isHeader)
            } else if statsStore.loading && statsStore.stats == nil {
                Text("Comparing with other \(DS.peers(model))…").bodyFont(14).foregroundColor(Forge.ink2).padding(.top, 8)
            } else if let note = v.note {
                Text(note).bodyFont(14).foregroundColor(Forge.ink2).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }

    private func spokenPosition(_ v: ResultVerdict.Verdict) -> String {
        let where_ = v.state == .below ? "below the typical score" : v.state == .fastest ? "above the typical score" : "near the typical score"
        return "Your score is \(where_) for the same \(DS.deviceNoun) model. The typical score is at the middle of the scale."
    }

    /// The one sentence, the conditions in one quiet line, and the status row.
    private func summaryCard(_ v: ResultVerdict.Verdict) -> some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                if let line = ResultVerdict.sentence(v.state, noun: DS.deviceNoun, model: model) {
                    Text(line).bodyFont(16, weight: .medium).foregroundColor(Forge.ink0)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(conditionsLine).bodyFont(13).foregroundColor(Forge.ink2).fixedSize(horizontal: false, vertical: true)
                if !result.isVerified {
                    Text(Self.validityNote(result.validityFlags)).bodyFont(13).foregroundColor(DS.amber)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 14)
            if record?.complete == true {
                Rectangle().fill(DS.hair).frame(height: 1)
                statusRow
            }
        }
        .background(RoundedRectangle(cornerRadius: 20).fill(Forge.surface))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(DS.hair, lineWidth: 1))
    }

    /// What the run recorded about how it was made, from its own flags: "Started cool · Normal power · Not charging".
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
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(rest.enumerated()), id: \.offset) { i, h in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: i == 0 ? "star.fill" : "arrow.up.right").font(.system(size: 13, weight: .bold))
                            .foregroundColor(DS.teal).frame(width: 18).padding(.top, 2)
                            .accessibilityHidden(true)
                        Text(h.text).dsBody(15, color: Forge.ink0)
                    }
                }
            }
            .dsCard(padding: 16)
        }
    }

    /// Only what the run recorded: verified or not, the flags that hurt it, the OS, the scoring version.
    private var testConditions: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("How it was tested").bodyFont(15, weight: .semibold).foregroundColor(Forge.ink0)
                .accessibilityAddTraits(.isHeader)
            WrapLayout {
                ForEach(Array(conditions.enumerated()), id: \.offset) { _, c in ConditionChip(text: c.0, kind: c.1) }
            }
        }
        .dsCard()
    }

    private var conditions: [(String, ConditionChip.Kind)] {
        var c: [(String, ConditionChip.Kind)] = []
        c.append(result.isVerified && result.isComplete ? ("Verified", .good) : ("Unverified", .attention))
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
            Text("What may be slowing it").bodyFont(15, weight: .semibold).foregroundColor(Forge.ink0).padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)
            if list.isEmpty {
                causeRow(Cause(id: "none", title: "We couldn't spot a cause.",
                               detail: "Heat, a busy background app or wear can all slow a \(DS.deviceNoun)."), first: true)
            } else {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, c in causeRow(c, first: i == 0) }
            }
            Rectangle().fill(DS.divider).frame(height: 1)
            // the way forward is the pinned "Fix and test again"; this is the one more thing to try
            Button("Find my lost speed") { AppOverlays.shared.lostSpeed = true }
                .buttonStyle(SecondaryButtonStyle(height: 44, color: DS.amber, radius: 12, fontSize: 14))
                .padding(.top, 12)
            Text("Find my lost speed: a 30-second check for settings that hold the \(DS.deviceNoun) back.")
                .dsBody(12, color: Forge.ink2).padding(.top, 8)
        }
        .dsCard(padding: 16, fill: DS.amber.opacity(0.05), border: DS.amber.opacity(0.35))
    }

    private func causeRow(_ c: Cause, first: Bool) -> some View {
        VStack(spacing: 0) {
            if !first { Rectangle().fill(DS.divider).frame(height: 1) }
            HStack(alignment: .top, spacing: 12) {
                IconCircle(systemName: "exclamationmark", color: DS.amber)
                VStack(alignment: .leading, spacing: 3) {
                    Text(c.title).font(ThermoFont.display(15, weight: c.detail == nil ? .medium : .bold)).foregroundColor(Forge.ink0)
                        .fixedSize(horizontal: false, vertical: true)
                    if let d = c.detail { Text(d).dsBody(13) }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 12)
            .frame(minHeight: 64)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: sections

    @ViewBuilder private func versusTypical(_ v: ResultVerdict.Verdict) -> some View {
        let medians = statsStore.stats?.sections ?? [:]
        let diverging = v.others >= 1 && v.state != .none && !medians.isEmpty
        VStack(alignment: .leading, spacing: 6) {
            Text(diverging ? "Against a typical \(model)" : "Scores by area").bodyFont(15, weight: .semibold).foregroundColor(Forge.ink0)
                .accessibilityAddTraits(.isHeader)
            Text(diverging ? "Each section against what most \(DS.peers(model)) score." : "Each section against 9,000, the reference score.")
                .dsBody(13, color: Forge.ink2).padding(.bottom, 4)
            if diverging {
                let diffs = sectionPoints.filter(\.2).map { SectionDiff(key: $0.0, label: DS.sectionName($0.0), points: $0.1, median: medians[$0.0]) }
                let scale = diffs.compactMap { $0.percent.map(abs) }.max() ?? 10
                ForEach(diffs, id: \.key) { d in
                    DivergingRow(label: d.label, dot: DS.sectionColor(d.key), percent: d.percent, text: d.percentText, scale: scale)
                }
            } else {
                ForEach(sectionPoints.filter(\.2), id: \.0) { key, points, _ in ReferenceRow(key: key, points: points) }
            }
            if sectionPoints.contains(where: { !$0.2 }) {
                Text("Not run: " + sectionPoints.filter { !$0.2 }.map { DS.sectionName($0.0) }.joined(separator: ", ")).dsBody(12, color: DS.amber)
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
     The last row of the summary card, what happened to the run: added to the rankings (and "Change", which opens the
     switch on My phone), being added, waiting for a connection, or not added with the reason and, when sharing is
     off, "Add it" to send just this one. Unverified runs say why they can't go.
     */
    @ViewBuilder private var statusRow: some View {
        if let record, record.complete {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    if submitted {
                        statusIcon("checkmark.circle", DS.teal)
                        Text(rank.map { $0 > 0 ? "Added to the rankings · #\($0)" : "Added to the rankings" } ?? "Added to the rankings")
                            .bodyFont(14, weight: .medium).foregroundColor(Forge.ink0)
                        Spacer(minLength: 4)
                        changeButton
                    } else if submitting {
                        ProgressView().tint(DS.teal).frame(width: 20, height: 20)
                        Text("Adding to the rankings…").bodyFont(14, weight: .medium).foregroundColor(Forge.ink0)
                        Spacer(minLength: 4)
                    } else if !result.isVerified {
                        statusIcon("minus.circle", Forge.ink2)
                        Text("Not in the rankings").bodyFont(14, weight: .medium).foregroundColor(Forge.ink0)
                        Spacer(minLength: 4)
                    } else if autoWillSend {
                        // sharing is on: this screen sends the run itself, as soon as there is a connection
                        statusIcon("clock", Forge.ink1)
                        Text(network.isConnected ? "Adding to the rankings…" : "Will be added when you are online")
                            .bodyFont(14, weight: .medium).foregroundColor(Forge.ink0)
                        Spacer(minLength: 4)
                        changeButton
                    } else {
                        statusIcon("minus.circle", Forge.ink2)
                        Text("Not in the rankings").bodyFont(14, weight: .medium).foregroundColor(Forge.ink0)
                        Spacer(minLength: 4)
                        Button("Add it") { submit(record) }
                            .bodyFont(14, weight: .semibold).foregroundColor(network.isConnected ? DS.teal : Forge.ink2)
                            .padding(.horizontal, 10).frame(minHeight: 44)
                            .buttonStyle(.plain)
                            .disabled(!network.isConnected || submitting)
                    }
                }
                .padding(.leading, 16).padding(.trailing, 8)
                .frame(minHeight: 52)
                if !result.isVerified {
                    Text("Only verified runs go to the rankings. This one is kept on your \(deviceWord).").bodyFont(12).foregroundColor(Forge.ink2)
                        .padding(.horizontal, 16).padding(.bottom, 12)
                } else if !submitted && autoWillSend && !network.isConnected {
                    Text("Or add it from My \(deviceWord) later.").bodyFont(12).foregroundColor(Forge.ink2)
                        .padding(.horizontal, 16).padding(.bottom, 12)
                } else if !submitted && !autoWillSend && !network.isConnected {
                    Text("Turn Wi-Fi or mobile data back on to add it.").bodyFont(12).foregroundColor(Forge.ink2)
                        .padding(.horizontal, 16).padding(.bottom, 12)
                }
                if let submitMessage, !submitted {
                    Text(submitMessage).bodyFont(13).foregroundColor(DS.emberText)
                        .padding(.horizontal, 16).padding(.bottom, 12)
                }
            }
        }
    }

    private func statusIcon(_ symbol: String, _ color: Color) -> some View {
        Image(systemName: symbol).font(.system(size: 19, weight: .semibold)).foregroundColor(color).frame(width: 22)
            .accessibilityHidden(true)
    }

    /// "Change": the sharing switch lives on My phone, so the result closes and My phone opens.
    private var changeButton: some View {
        Button("Change") {
            onDismiss(pleased)
            AppOverlays.shared.myRuns = true
        }
        .bodyFont(14, weight: .semibold).foregroundColor(DS.teal)
        .padding(.horizontal, 10).frame(minHeight: 44)
        .buttonStyle(.plain)
        .accessibilityHint("Opens the sharing switch on My \(deviceWord)")
    }

    /// "iPhone", "iPad" or "Mac" — what the status row calls this device.
    private var deviceWord: String { DS.deviceNoun }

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
        DuelBlock(duel: duel, device: card.device) { anchor in
            AppTelemetry.logChallengeSent(place: "duel")
            let mine = submitAnswer?.score ?? result.total
            ShareService.share(.benchmark(card),
                               text: ShareLinks.duelText(device: card.device, opponent: duel.opponent.deviceModel, mine: DS.points(mine),
                                                         theirs: DS.points(duel.opponent.totalScore), won: duel.won,
                                                         url: ShareLinks.run(submitAnswer?.id ?? serverId), noun: ShareService.noun),
                               from: anchor)
        }
    }

    // MARK: actions

    private var moreActions: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button { AppOverlays.shared.present = .benchmark(card) } label: { smallAction("Present", "play.rectangle") }
                    .buttonStyle(.plain)
                AnchoredButton(action: {
                    ShareService.shareCSV(CsvExport.benchmark(result),
                                          name: ShareLinks.csvFileName(stress: false, device: card.device, date: card.date ?? Date()), from: $0)
                }) { smallAction("Export CSV", "tablecells") }
                Button {
                    UIPasteboard.general.string = BenchmarkReport.text(result, device: model,
                        os: UIDevice.current.systemVersion + (StressEngine.osBuild().map { " (\($0))" } ?? ""),
                        soc: BenchmarkUpload.chipName() ?? "?",
                        appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?",
                        time: Date().formatted(date: .numeric, time: .shortened))
                    copied = true
                    ThermoHaptics.tap()
                } label: { smallAction(copied ? "Copied" : "Copy report", copied ? "checkmark" : "doc.on.doc") }
                    .buttonStyle(.plain)
            }
            // for selling the phone: the verified run as a page on the site, shown as a QR code by the phone itself
            if let record, result.isVerified && result.isComplete {
                MoreRow(symbol: "checkmark.shield.fill", color: DS.ice, title: "Phone check",
                        sub: "A verified report for a buyer, with a QR code") {
                    AppOverlays.shared.certificate = CertificateRequest(record: record, device: card.device, os: card.os, total: result.total)
                }
                .padding(.horizontal, 14)
                .background(RoundedRectangle(cornerRadius: 16).fill(Forge.surface))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(DS.hair, lineWidth: 1))
            }
        }
    }

    private func smallAction(_ title: String, _ symbol: String) -> some View {
        // icon over the words: three to a row fit even a narrow phone
        VStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).frame(height: 18)
            Text(title).font(ThermoFont.display(12, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundColor(Forge.ink0)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, minHeight: 58)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(DS.hair2, lineWidth: 1))
        .contentShape(Rectangle())
    }

    /// Every test's raw numbers, as before, folded away.
    private var details: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { showDetails.toggle() }
            } label: {
                HStack {
                    Text("Every test's numbers").font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0)
                    Spacer()
                    Text(result.gpuName).font(ThermoFont.mono(11)).foregroundColor(Forge.ink2).lineLimit(1)
                    Image(systemName: showDetails ? "chevron.up" : "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundColor(Forge.ink1)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(showDetails ? "Hides the raw numbers" : "Shows every test's raw numbers")
            if showDetails {
                if let cpu = result.cpu {
                    ForEach(CpuTest.allCases, id: \.self) { t in cpuCard(t, cpu) }
                }
                if let mem = result.mem { memCards(mem) }
                ForEach(result.gpu, id: \.test) { gpuCard($0) }
                if let ux = result.ux { uxCards(ux) }
                if let ai = result.ai { aiCards(ai) }
            }
        }
    }

    private func bottomBar(_ v: ResultVerdict.Verdict) -> some View {
        VStack(spacing: 10) {
            Button("See rankings") { onSeeRankings(pleased) }.buttonStyle(PrimaryButtonStyle())
            if v.state == .below {
                // slower than usual: the way forward is to fix what slows it and test again
                Button("Fix and test again", action: onRetest)
                    .buttonStyle(SecondaryButtonStyle(color: DS.amber))
            } else {
                // its link is its page on the site, which is where a friend takes the challenge
                AnchoredButton(action: {
                    if serverId != nil { AppTelemetry.logChallengeSent(place: "result") }
                    ShareService.share(.benchmark(card), from: $0)
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 17, weight: .semibold))
                        Text(serverId != nil ? "Challenge a friend" : "Share result")
                    }
                    .bodyFont(16, weight: .semibold).foregroundColor(Forge.ink0)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(RoundedRectangle(cornerRadius: 18).fill(Color.clear))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(DS.hair2, lineWidth: 1))
                    .contentShape(Rectangle())
                }
            }
        }
        .padding(.horizontal, DS.pad).padding(.bottom, 12).padding(.top, 8)
        .background(Forge.bg)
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

    private func card<Content: View>(_ label: String, _ title: String, _ points: Int, _ accent: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Circle().fill(accent).frame(width: 7, height: 7)
                        Text(label).font(ThermoFont.display(12, weight: .bold)).foregroundColor(Forge.ink2)
                    }
                    Text(BenchRunProgress.nice(title)).font(ThermoFont.display(16, weight: .bold)).foregroundColor(Forge.ink0)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    ThermoNumber.mono(points, size: 17).foregroundColor(Forge.ink0)
                    Text("points").font(ThermoFont.display(11)).foregroundColor(Forge.ink2)
                }
            }
            content()
        }
        .dsCard(padding: 14, radius: 14)
    }

    private func cpuCard(_ t: CpuTest, _ cpu: CpuResult) -> some View {
        card("Processor · test \(t.number)" + (t.multiCore ? " · all cores" : ""), t.title, cpu.points(t), BenchColor.cpu) {
            if let run = cpu.runs.first(where: { $0.test == t }) {
                ThermoNumber.mono(run.rates.map { "\($0.0) " + ThermoNumber.grouped($0.1, fraction: $0.1 < 100 ? 1 : 0) }
                        .joined(separator: "  ·  ") + "  ops/s", size: 11, weight: .regular)
                    .foregroundColor(Forge.ink1)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func gpuCard(_ g: GpuTestResult) -> some View {
        card("Graphics · test \(g.test.number)", g.test.title, g.points, BenchColor.gpu(g.test)) {
            if g.supported {
                HStack {
                    metric("Average fps", ThermoNumber.grouped(g.avgFps, fraction: 1)); Spacer()
                    metric("1% low", ThermoNumber.grouped(g.lowFps, fraction: 1)); Spacer()
                    metric("Stability", String(format: "%.0f%%", g.stabilityPct)); Spacer()
                    metric("Frames", ThermoNumber.grouped(g.frames))
                }
            } else {
                note("Not run: \(result.rayTracingProblem ?? "the GPU has no ray tracing"), 0 points.")
            }
        }
    }

    private func metric(_ label: String, _ value: String, _ color: Color = Forge.ink0) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ThermoNumber.mono(value, size: 14).foregroundColor(color).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(ThermoFont.display(11)).foregroundColor(Forge.ink2).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func whole(_ v: Double) -> String { ThermoNumber.grouped(v, fraction: 0) }

    @ViewBuilder private func memCards(_ m: MemResult) -> some View {
        card("Memory · test 1", "RAM", m.ramPoints, BenchColor.mem) {
            HStack {
                metric("Read GB/s", ThermoNumber.grouped(m.ram.read, fraction: 1)); Spacer()
                metric("Write GB/s", ThermoNumber.grouped(m.ram.write, fraction: 1)); Spacer()
                metric("Copy GB/s", ThermoNumber.grouped(m.ram.copy, fraction: 1)); Spacer()
                metric("Latency ns", whole(m.ram.latencyNs))
            }
        }
        card("Memory · test 2", "STORAGE", m.storagePoints, BenchColor.mem) {
            HStack {
                metric("Sequential read MB/s", whole(m.storage.seqRead)); Spacer()
                metric("Sequential write MB/s", whole(m.storage.seqWrite))
            }
            HStack {
                metric("Random read IOPS", whole(m.storage.randomRead)); Spacer()
                metric("Random write IOPS", whole(m.storage.randomWrite))
            }
            Text("\(m.storage.fileMb) MB test file, deleted afterwards. 4 MB sequential blocks; random 4 KB blocks from 4 threads. " +
                 (m.storage.direct ? "Direct I/O." : "The file system cached the reads."))
                .dsBody(12, color: Forge.ink2)
        }
        card("Memory · test 3", "DATABASE", m.dbPoints, BenchColor.mem) {
            HStack {
                metric("Messages saved/s", whole(m.db.insert)); Spacer()
                metric("Marked read/s", whole(m.db.update)); Spacer()
                metric("Chats opened/s", whole(m.db.query))
            }
        }
    }

    private func note(_ text: String, _ color: Color = Forge.ink2) -> some View {
        Text(text).dsBody(12, color: color)
    }

    private func uxCard<Content: View>(_ t: UxTest, _ points: Int, @ViewBuilder content: () -> Content) -> some View {
        card("Everyday apps · test \(t.number)", t.title, points, BenchColor.ux(t), content: content)
    }

    /** One clip or export: its rate, what it is, how it ran — a column of equal width, so four never run together. */
    private func codecMetric(_ value: String, _ name: String, _ how: String, _ ok: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(ThermoFont.mono(14, weight: .bold)).foregroundColor(ok ? Forge.ink0 : missing)
            Text(name).font(ThermoFont.mono(10)).foregroundColor(Forge.ink2).lineLimit(1).minimumScaleFactor(0.8)
            Text(how).font(ThermoFont.mono(10)).foregroundColor(ok ? Forge.ink1 : missing).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /** Codec rows × 4K30 … 8K240: ✓ real time with 10 % to spare, – too slow, ✗ can't, · not tested. */
    private func gridTable(_ rows: [(String, [VideoGrid.Cell])], _ accent: Color) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 0) {
                Spacer().frame(width: 40)
                ForEach(VideoGrid.tiers.indices, id: \.self) { i in
                    Text(VideoGrid.tiers[i].label).font(ThermoFont.mono(9)).foregroundColor(Forge.ink2).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                }
            }
            ForEach(rows.indices, id: \.self) { r in
                HStack(spacing: 0) {
                    Text(rows[r].0).font(ThermoFont.mono(11, weight: .bold)).foregroundColor(Forge.ink1).frame(width: 40, alignment: .leading)
                    ForEach(rows[r].1.indices, id: \.self) { i in
                        let c = rows[r].1[i]
                        Text(c.rawValue).font(ThermoFont.mono(13, weight: .bold)).frame(maxWidth: .infinity)
                            .foregroundColor(c == .yes ? accent : c == .no ? Forge.ink2 : c == .unsupported ? missing : Forge.ink2.opacity(0.4))
                    }
                }
            }
        }
        .padding(.top, 4)
    }

    @ViewBuilder private func uxCards(_ ux: UxResult) -> some View {
        uxCard(.web, ux.webPoints) {
            if let w = ux.web {
                HStack {
                    metric("Layout", whole(w.layout)); Spacer()
                    metric("Canvas", whole(w.canvas)); Spacer()
                    metric("CSS", whole(w.css)); Spacer()
                    metric("SVG", whole(w.svg)); Spacer()
                    metric("JS ops/s", whole(w.js), Forge.ink1)
                }
            } else { note("The WebKit test didn't finish on this phone.", Forge.ink1) }
        }
        uxCard(.scroll, ux.scrollPoints) {
            if let r = ux.scroll {
                HStack {
                    metric("Speed held px/s", whole(r.speed)); Spacer()
                    metric("Dropped frames", String(format: "%.1f%%", r.droppedPct), Forge.ink1)
                }
            } else { note("The scrolling test didn't finish on this phone.", Forge.ink1) }
        }
        uxCard(.gallery, ux.galleryPoints) {
            if let r = ux.gallery {
                HStack {
                    metric("JPEG MP/s", ThermoNumber.grouped(r.jpeg, fraction: 1)); Spacer()
                    metric("WebP MP/s", ThermoNumber.grouped(r.webp, fraction: 1)); Spacer()
                    metric("AVIF MP/s", r.avif > 0 ? ThermoNumber.grouped(r.avif, fraction: 1) : "—", r.avif > 0 ? Forge.ink0 : missing)
                }
            } else { note("The gallery test didn't finish on this phone.", Forge.ink1) }
        }
        uxCard(.photo, ux.photoPoints) {
            metric("Megapixels edited per second", ThermoNumber.grouped(ux.photoMps, fraction: 1))
            note("Fisheye lens, blur, portrait bokeh, sharpening and a colour grade on a 12 MP photo, on the GPU.")
        }
        uxCard(.video, ux.videoPoints) {
            if let v = ux.video {
                ForEach([false, true], id: \.self) { k8 in
                    HStack(alignment: .top, spacing: 4) {
                        ForEach(v.codecs.filter { $0.clip.k8 == k8 }, id: \.clip) { c in
                            codecMetric(c.fps > 0 ? String(format: "%.0f", c.fps) : "—", "\(c.clip.res) \(c.codec.short)",
                                        c.fps > 0 ? (c.hardware ? "HW" : "SW") : "N/A", c.fps > 0)
                        }
                        if k8 { Spacer().frame(maxWidth: .infinity); Spacer().frame(maxWidth: .infinity) }   // 8K: two clips under four
                    }
                }
                gridTable(VideoCodec.allCases.map { ($0.short, VideoGrid.playback(v, $0)) }, BenchColor.ux(.video))
            }
            note("Frames per second decoding each clip flat out (an unsupported one 0); 4K counts three quarters, 8K one. The grid: what plays in real time with 10 % to spare.")
        }
        uxCard(.export, ux.exportPoints) {
            if let e = ux.export {
                HStack(alignment: .top, spacing: 4) {
                    ForEach(e.jobs, id: \.job) { j in
                        let ok = j.fps > 0 && j.psnr >= VideoGrid.minPsnr
                        codecMetric(j.fps > 0 ? String(format: "%.0f", j.fps) : "—", "\(j.job.res) \(j.job.label)",
                                    j.fps <= 0 ? "N/A" : (j.hardware ? "HW · " : "SW · ") + String(format: ok ? "%.1f dB" : "LOW %.1f dB", j.psnr), ok)
                    }
                }
                gridTable([VideoCodec.avc, .hevc, .av1].map { ($0.short, VideoGrid.export(e, $0)) }, BenchColor.ux(.export))
            }
            note("Frames per second exporting a graded edit; each export is decoded again and compared with what went in — below \(Int(VideoGrid.minPsnr)) dB it doesn't count.")
        }
        uxCard(.qr, ux.qrPoints) {
            if let q = ux.qr {
                HStack {
                    metric("ZXing scans/s", ThermoNumber.grouped(q.rate, fraction: 1)); Spacer()
                    metric("Missed", "\(q.missed)", q.missed > 0 ? missing : Forge.ink1); Spacer()
                    metric("\(q.referenceName) scans/s", q.referenceRate.map { ThermoNumber.grouped($0, fraction: 1) } ?? "—", Forge.ink1)
                }
                note("\(q.referenceName) (Apple's scanner) is shown for reference and not scored.")
            }
        }
    }

    @ViewBuilder private func aiCards(_ ai: AiResult) -> some View {
        card("AI · 6 models · int8", ai.shown.map(\.label).joined(separator: " · "), ai.score, BenchColor.ai) {
            HStack {
                ForEach(ai.shown, id: \.self) { a in
                    let pts = ai.accelScore(a)
                    metric("\(a.label) points", pts > 0 ? DS.points(pts) : "—", pts > 0 ? Forge.ink0 : missing)
                    if a != ai.shown.last { Spacer() }
                }
            }
            note("The CPU and the GPU count half each." + (ai.shown.contains(.npu)
                 ? " NPU: \(ai.npuRuntime ?? ai.npuProblem ?? "not available") — report only, not scored." : ""))
        }
        ForEach(AiTest.allCases, id: \.self) { t in
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Circle().fill(BenchColor.ai).frame(width: 7, height: 7)
                        Text("AI · test \(t.number)").font(ThermoFont.display(12, weight: .bold)).foregroundColor(Forge.ink2)
                    }
                    Text(BenchRunProgress.nice(t.title)).font(ThermoFont.display(16, weight: .bold)).foregroundColor(Forge.ink0)
                    Text(t.model).font(ThermoFont.mono(11)).foregroundColor(Forge.ink2)
                }
                HStack {
                    ForEach(ai.shown, id: \.self) { a in
                        let ips = ai.ips(t, a)
                        metric("\(a.label) inferences/s", ips > 0 ? ThermoNumber.grouped(ips, fraction: ips < 100 ? 1 : 0) : "—",
                               ips > 0 ? Forge.ink0 : missing)
                        if a != ai.shown.last { Spacer() }
                    }
                }
                // why an accelerator has no number here. A device without an NPU says so once, on the summary above; any
                // other reason — a wrong answer, a failure, a crash before — belongs to its model
                ForEach(ai.runs.filter { $0.test == t && $0.error != nil && !($0.accel == .npu && $0.error == ai.npuProblem) }, id: \.accel) { run in
                    note("\(run.accel.label): \(run.error ?? "")", missing)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .dsCard(padding: 14, radius: 14)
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
        return notes.isEmpty ? "Unverified." : "Unverified: " + notes.joined(separator: ", ") + "."
    }
}
