import SwiftUI
import UIKit

/** The finished benchmark: total, section scores, every test's raw numbers; copy the report or submit the run. */
struct BenchmarkResultView: View {
    let result: BenchmarkResult
    let record: BenchmarkRecord?
    let onDismiss: () -> Void

    @State private var submitting = false
    @StateObject private var network = NetworkMonitor.shared
    @State private var submitMessage: String?
    // the submit's answer, once submitted from here: its rank, the server's lines about it, the duel if it answered a
    // challenge — for this screen only, like the rank always was
    @State private var submitAnswer: BenchmarkSubmitResponse?
    @State private var copied = false
    @ObservedObject private var history = BenchmarkHistoryStore.shared

    /// The run's leaderboard id once submitted (here or from its certificate): its link, its certificate.
    private var serverId: Int? { record.flatMap { history.record($0.id)?.serverId } }
    /// Already on the leaderboard (here, from its certificate or from MY RUNS): no second submit button.
    private var submitted: Bool { record.flatMap { history.record($0.id)?.submitted } ?? false }
    /// Its place on the leaderboard, once submitted from here.
    private var rank: Int? { submitAnswer?.rank }

    /// The run as the share card and the presentation show it.
    private var card: BenchmarkCard {
        BenchmarkCard(device: LeaderboardService.shared.getDeviceModelName(),
                      os: LeaderboardService.osLabel(LeaderboardService.osPlatform, record?.osVersion ?? UIDevice.current.systemVersion),
                      date: record?.timestamp ?? Date(), chip: BenchmarkUpload.chipName(), total: result.total,
                      sections: SectionScore.of(result), verified: result.isVerified && result.isComplete,
                      serverId: serverId, mine: true, rank: rank, highlight: submitAnswer?.highlights.first?.inline)
    }

    var body: some View {
        ForgeOverlayScrim {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    Text("THERMOHAMMER BENCHMARK").font(ThermoFont.mono(9, weight: .bold)).tracking(2).foregroundColor(Forge.ink2)
                    Text(result.total.formatted()).font(ThermoFont.mono(46, weight: .black)).foregroundColor(Forge.ink0)
                    Text("TOTAL POINTS").font(ThermoFont.mono(9)).tracking(1.5).foregroundColor(Forge.ink2)
                    verifiedPill
                    HStack(spacing: 4) {
                        section("CPU", result.cpuScore, BenchColor.cpu, ran: result.cpu != nil)
                        section("MEM", result.memScore, BenchColor.mem, ran: result.mem != nil)
                        section("GPU", result.gpuScore, Forge.phaseCalibration, ran: !result.gpu.isEmpty)
                        section("UX", result.uxScore, Forge.phaseMeasured, ran: result.ux != nil)
                        section("AI", result.aiScore, BenchColor.ai, ran: result.ai != nil)
                    }
                    Text("\(LeaderboardService.shared.getDeviceModelName()) · \(result.gpuName)")
                        .font(ThermoFont.mono(10, weight: .bold)).foregroundColor(Forge.ink1)
                    if !result.isComplete {
                        Text("Not every section ran — this run can't go to the leaderboard.")
                            .font(ThermoFont.mono(9)).foregroundColor(Ramp.at(0.5)).multilineTextAlignment(.center)
                    }
                    if !result.isVerified {
                        Text(Self.validityNote(result.validityFlags)).font(ThermoFont.mono(9)).foregroundColor(Ramp.at(0.5)).multilineTextAlignment(.center)
                    }
                    // first thing under the score, not after twenty cards: where it ranks, then sharing that
                    rankBlock
                    if let duel = submitAnswer?.duel { duelBlock(duel) }
                    HealthCard(result: result, record: record, onFindLostSpeed: { AppOverlays.shared.lostSpeed = true })
                    if let cpu = result.cpu {
                        ForEach(CpuTest.allCases, id: \.self) { t in cpuCard(t, cpu) }
                    }
                    if let mem = result.mem { memCards(mem) }
                    ForEach(result.gpu, id: \.test) { gpuCard($0) }
                    if let ux = result.ux { uxCards(ux) }
                    if let ai = result.ai { aiCards(ai) }
                    buttons
                }
                .padding(18)
                .background(Forge.raised)
                .cornerRadius(18)
                .padding(.horizontal, 14).padding(.vertical, 30)
            }
        }
    }

    /** Verified: none of the validity flags — scored on the server, eligible for the leaderboard. */
    private var verifiedPill: some View {
        let ok = result.isVerified && result.isComplete
        let color = ok ? Forge.phaseMeasured : Ramp.at(0.5)
        return HStack(spacing: 0) {
            Text(ok ? "✓ VERIFIED RUN" : "UNVERIFIED RUN").font(ThermoFont.mono(9, weight: .bold))
            Text(ok ? " · SCORED ON OUR SERVER" : " · NOT FOR THE LEADERBOARD").font(ThermoFont.mono(8)).opacity(0.75)
        }
        .foregroundColor(color)
        .padding(.horizontal, 12).padding(.vertical, 5)
        .background(color.opacity(0.14))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(color.opacity(0.5), lineWidth: 1))
    }

    private func section(_ label: String, _ value: Int, _ color: Color, ran: Bool) -> some View {
        VStack(spacing: 2) {
            Text(ran ? value.formatted() : "—").font(ThermoFont.mono(13, weight: .black)).foregroundColor(ran ? color : Forge.ink2)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(ThermoFont.mono(8)).foregroundColor(Forge.ink2)
        }
        .frame(maxWidth: .infinity)
    }

    private func card<Content: View>(_ label: String, _ title: String, _ points: Int, _ accent: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).font(ThermoFont.mono(9, weight: .bold)).foregroundColor(accent)
                    Text(title).font(ThermoFont.mono(13, weight: .black)).foregroundColor(Forge.ink0)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(points.formatted()).font(ThermoFont.mono(16, weight: .black)).foregroundColor(Forge.ink0)
                    Text("POINTS").font(ThermoFont.mono(7)).foregroundColor(Forge.ink2)
                }
            }
            content()
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Forge.surface)
        .cornerRadius(14)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(accent.opacity(0.3), lineWidth: 1))
    }

    private func cpuCard(_ t: CpuTest, _ cpu: CpuResult) -> some View {
        card("CPU TEST \(t.number)" + (t.multiCore ? " · ALL CORES" : ""), t.title, cpu.points(t), BenchColor.cpu) {
            if let run = cpu.runs.first(where: { $0.test == t }) {
                Text(run.rates.map { "\($0.0) " + ($0.1 < 100 ? String(format: "%.1f", $0.1) : $0.1.formatted(.number.precision(.fractionLength(0)))) }
                        .joined(separator: "  ·  ") + "  ops/s")
                    .font(ThermoFont.mono(8)).foregroundColor(Forge.ink1)
            }
        }
    }

    private func gpuCard(_ g: GpuTestResult) -> some View {
        card("GPU TEST \(g.test.number)", g.test.title, g.points, BenchColor.gpu(g.test)) {
            if g.supported {
                HStack {
                    metric("AVG FPS", String(format: "%.1f", g.avgFps)); Spacer()
                    metric("1% LOW", String(format: "%.1f", g.lowFps)); Spacer()
                    metric("STABILITY", String(format: "%.0f%%", g.stabilityPct)); Spacer()
                    metric("FRAMES", "\(g.frames)")
                }
            } else {
                Text("Not run: \(result.rayTracingProblem ?? "the GPU has no ray tracing") — 0 points.")
                    .font(ThermoFont.mono(8)).foregroundColor(Forge.ink2)
            }
        }
    }

    private func metric(_ label: String, _ value: String, _ color: Color = Forge.ink0) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(ThermoFont.mono(12, weight: .bold)).foregroundColor(color)
            Text(label).font(ThermoFont.mono(7)).foregroundColor(Forge.ink2)
        }
    }

    @ViewBuilder private func memCards(_ m: MemResult) -> some View {
        card("MEM TEST 1", "RAM", m.ramPoints, BenchColor.mem) {
            HStack {
                metric("READ GB/S", String(format: "%.1f", m.ram.read)); Spacer()
                metric("WRITE GB/S", String(format: "%.1f", m.ram.write)); Spacer()
                metric("COPY GB/S", String(format: "%.1f", m.ram.copy)); Spacer()
                metric("LATENCY NS", String(format: "%.0f", m.ram.latencyNs))
            }
        }
        card("MEM TEST 2", "STORAGE", m.storagePoints, BenchColor.mem) {
            HStack {
                metric("SEQ READ MB/S", m.storage.seqRead.formatted(.number.precision(.fractionLength(0)))); Spacer()
                metric("SEQ WRITE MB/S", m.storage.seqWrite.formatted(.number.precision(.fractionLength(0))))
            }
            HStack {
                metric("RANDOM READ IOPS", m.storage.randomRead.formatted(.number.precision(.fractionLength(0)))); Spacer()
                metric("RANDOM WRITE IOPS", m.storage.randomWrite.formatted(.number.precision(.fractionLength(0))))
            }
            Text("\(m.storage.fileMb) MB test file, deleted afterwards. 4 MB sequential blocks; random 4 KB blocks from 4 threads. " +
                 (m.storage.direct ? "Direct I/O." : "The file system cached the reads."))
                .font(ThermoFont.mono(8)).foregroundColor(Forge.ink2)
        }
        card("MEM TEST 3", "DATABASE", m.dbPoints, BenchColor.mem) {
            HStack {
                metric("MESSAGES SAVED/S", m.db.insert.formatted(.number.precision(.fractionLength(0)))); Spacer()
                metric("MARKED READ/S", m.db.update.formatted(.number.precision(.fractionLength(0)))); Spacer()
                metric("CHATS OPENED/S", m.db.query.formatted(.number.precision(.fractionLength(0))))
            }
        }
    }

    private func note(_ text: String, _ color: Color = Forge.ink2) -> some View {
        Text(text).font(ThermoFont.mono(8)).foregroundColor(color)
    }

    private func uxCard<Content: View>(_ t: UxTest, _ points: Int, @ViewBuilder content: () -> Content) -> some View {
        card("UX TEST \(t.number)", t.title, points, BenchColor.ux(t), content: content)
    }

    /** One clip or export: its rate, what it is, how it ran — a column of equal width, so four never run together. */
    private func codecMetric(_ value: String, _ name: String, _ how: String, _ ok: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(ThermoFont.mono(12, weight: .bold)).foregroundColor(ok ? Forge.ink0 : Ramp.at(0.85))
            Text(name).font(ThermoFont.mono(7)).foregroundColor(Forge.ink2).lineLimit(1)
            Text(how).font(ThermoFont.mono(7)).foregroundColor(ok ? Forge.ink1 : Ramp.at(0.85)).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /** Codec rows × 4K30 … 8K240: ✓ real time with 10 % to spare, – too slow, ✗ can't, · not tested. */
    private func gridTable(_ rows: [(String, [VideoGrid.Cell])], _ accent: Color) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 0) {
                Spacer().frame(width: 40)
                ForEach(VideoGrid.tiers.indices, id: \.self) { i in
                    Text(VideoGrid.tiers[i].label).font(ThermoFont.mono(7)).foregroundColor(Forge.ink2).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                }
            }
            ForEach(rows.indices, id: \.self) { r in
                HStack(spacing: 0) {
                    Text(rows[r].0).font(ThermoFont.mono(9, weight: .bold)).foregroundColor(Forge.ink1).frame(width: 40, alignment: .leading)
                    ForEach(rows[r].1.indices, id: \.self) { i in
                        let c = rows[r].1[i]
                        Text(c.rawValue).font(ThermoFont.mono(11, weight: .black)).frame(maxWidth: .infinity)
                            .foregroundColor(c == .yes ? accent : c == .no ? Forge.ink2 : c == .unsupported ? Ramp.at(0.85) : Forge.ink2.opacity(0.4))
                    }
                }
            }
        }
        .padding(.top, 4)
    }

    @ViewBuilder private func uxCards(_ ux: UxResult) -> some View {
        let missing = Ramp.at(0.85)
        uxCard(.web, ux.webPoints) {
            if let w = ux.web {
                HStack {
                    metric("LAYOUT", String(format: "%.0f", w.layout)); Spacer()
                    metric("CANVAS", String(format: "%.0f", w.canvas)); Spacer()
                    metric("CSS", String(format: "%.0f", w.css)); Spacer()
                    metric("SVG", String(format: "%.0f", w.svg)); Spacer()
                    metric("JS OPS/S", String(format: "%.0f", w.js), Forge.ink1)
                }
            } else { note("The WebKit test didn't finish on this phone.", Forge.ink1) }
        }
        uxCard(.scroll, ux.scrollPoints) {
            if let r = ux.scroll {
                HStack {
                    metric("SPEED HELD PX/S", r.speed.formatted(.number.precision(.fractionLength(0)))); Spacer()
                    metric("DROPPED FRAMES", String(format: "%.1f%%", r.droppedPct), Forge.ink1)
                }
            } else { note("The scrolling test didn't finish on this phone.", Forge.ink1) }
        }
        uxCard(.gallery, ux.galleryPoints) {
            if let r = ux.gallery {
                HStack {
                    metric("JPEG MP/S", String(format: "%.1f", r.jpeg)); Spacer()
                    metric("WEBP MP/S", String(format: "%.1f", r.webp)); Spacer()
                    metric("AVIF MP/S", r.avif > 0 ? String(format: "%.1f", r.avif) : "—", r.avif > 0 ? Forge.ink0 : missing)
                }
            } else { note("The gallery test didn't finish on this phone.", Forge.ink1) }
        }
        uxCard(.photo, ux.photoPoints) {
            metric("MEGAPIXELS EDITED PER SECOND", String(format: "%.1f", ux.photoMps))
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
                    metric("ZXING SCANS/S", String(format: "%.1f", q.rate)); Spacer()
                    metric("MISSED", "\(q.missed)", q.missed > 0 ? missing : Forge.ink1); Spacer()
                    metric("\(q.referenceName.uppercased()) SCANS/S", q.referenceRate.map { String(format: "%.1f", $0) } ?? "—", Forge.ink1)
                }
                note("\(q.referenceName) (Apple's scanner) is shown for reference and not scored.")
            }
        }
    }

    @ViewBuilder private func aiCards(_ ai: AiResult) -> some View {
        let missing = Ramp.at(0.85)
        card("AI · 6 MODELS · INT8", ai.shown.map(\.label).joined(separator: " · "), ai.score, BenchColor.ai) {
            HStack {
                ForEach(ai.shown, id: \.self) { a in
                    let pts = ai.accelScore(a)
                    metric("\(a.label) POINTS", pts > 0 ? pts.formatted() : "—", pts > 0 ? Forge.ink0 : missing)
                    if a != ai.shown.last { Spacer() }
                }
            }
            note("The CPU and the GPU count half each." + (ai.shown.contains(.npu)
                 ? " NPU: \(ai.npuRuntime ?? ai.npuProblem ?? "not available") — report only, not scored." : ""))
        }
        ForEach(AiTest.allCases, id: \.self) { t in
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("AI TEST \(t.number)").font(ThermoFont.mono(9, weight: .bold)).foregroundColor(BenchColor.ai)
                    Text(t.title).font(ThermoFont.mono(13, weight: .black)).foregroundColor(Forge.ink0)
                    Text(t.model).font(ThermoFont.mono(8)).foregroundColor(Forge.ink2)
                }
                HStack {
                    ForEach(ai.shown, id: \.self) { a in
                        let ips = ai.ips(t, a)
                        metric("\(a.label) INF/S", ips > 0 ? (ips < 100 ? String(format: "%.1f", ips) : ips.formatted(.number.precision(.fractionLength(0)))) : "—",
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
            .padding(.horizontal, 14).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Forge.surface)
            .cornerRadius(14)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(BenchColor.ai.opacity(0.3), lineWidth: 1))
        }
    }

    private var buttons: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                AnchoredButton(action: { ShareService.share(.benchmark(card), from: $0) }) { RunActionLabel(text: "SHARE") }
                Button { AppOverlays.shared.present = .benchmark(card) } label: { RunActionLabel(text: "PRESENT") }
                AnchoredButton(action: {
                    ShareService.shareCSV(CsvExport.benchmark(result),
                                          name: ShareLinks.csvFileName(stress: false, device: card.device, date: card.date ?? Date()), from: $0)
                }) { RunActionLabel(text: "EXPORT CSV") }
            }
            // for selling the phone: the verified run as a page on the site, shown as a QR code by the phone itself
            if let record, result.isVerified && result.isComplete {
                Button {
                    AppOverlays.shared.certificate = CertificateRequest(record: record, device: card.device, os: card.os, total: result.total)
                } label: {
                    Text("HEALTH CERTIFICATE").font(ThermoFont.mono(11, weight: .black)).tracking(1).foregroundColor(Forge.phaseMeasured)
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(Forge.phaseMeasured.opacity(0.10)).cornerRadius(10)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Forge.phaseMeasured.opacity(0.45), lineWidth: 1))
                }
            }
            HStack(spacing: 10) {
                Button {
                    UIPasteboard.general.string = BenchmarkReport.text(result, device: LeaderboardService.shared.getDeviceModelName(),
                        os: UIDevice.current.systemVersion + (StressEngine.osBuild().map { " (\($0))" } ?? ""),
                        soc: BenchmarkUpload.chipName() ?? "?",
                        appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?",
                        time: Date().formatted(date: .numeric, time: .shortened))
                    copied = true
                    ThermoHaptics.tap()
                } label: {
                    Text(copied ? "COPIED" : "COPY REPORT").font(ThermoFont.mono(11, weight: .black)).foregroundColor(Forge.ink0)
                        .frame(maxWidth: .infinity).padding(.vertical, 12).background(Forge.interact).cornerRadius(10)
                }
                Button(action: onDismiss) {
                    Text("DONE").font(ThermoFont.mono(11, weight: .black)).foregroundColor(Forge.ink0)
                        .frame(maxWidth: .infinity).padding(.vertical, 12).background(Forge.interact).cornerRadius(10)
                }
            }
        }
        .padding(.top, 6)
    }

    /// "PHONE", "IPAD" or "MAC" — what the button calls this device.
    private var deviceWord: String {
        LeaderboardService.isMac ? "MAC" : UIDevice.current.userInterfaceIdiom == .pad ? "IPAD" : "PHONE"
    }

    /**
     * Where the run stands on the leaderboard, under the score: one tap to see its rank (submitting it), then the rank
     * and a share of it (its own page as the link). Unverified runs say why they can't go there; offline, how to get there.
     */
    @ViewBuilder private var rankBlock: some View {
        let here = LeaderboardService.isMac ? "Mac" : UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
        VStack(spacing: 6) {
            if let record, record.complete {
                if submitted {
                    if let rank, rank > 0 {
                        Text("#\(rank)").font(ThermoFont.mono(34, weight: .black)).foregroundColor(Forge.phaseMeasured)
                        Text("ON THE LEADERBOARD").font(ThermoFont.mono(10, weight: .bold)).tracking(1).foregroundColor(Forge.ink1)
                    } else {
                        Text("✓ ON THE LEADERBOARD").font(ThermoFont.mono(10, weight: .bold)).tracking(1).foregroundColor(Forge.phaseMeasured)
                    }
                    // what's worth telling about it, as the server words it: the best line first, prominent
                    if let lines = submitAnswer?.highlights, !lines.isEmpty {
                        HighlightLines(lines: lines, firstSize: 15).padding(.top, 2)
                    }
                    // its link is its page on the site, which is where a friend takes the challenge
                    AnchoredButton(action: { ShareService.share(.benchmark(card), from: $0) }) {
                        Text(serverId != nil ? "CHALLENGE A FRIEND" : "SHARE MY RESULT").font(ThermoFont.mono(12, weight: .black)).foregroundColor(Forge.bg)
                            .frame(maxWidth: .infinity).padding(.vertical, 14).background(Forge.phaseMeasured).cornerRadius(12)
                    }
                    .padding(.top, 4)
                } else if !result.isVerified {
                    Text("Only verified runs can go to the leaderboard. This one is kept on your \(here) for your own comparisons.")
                        .font(ThermoFont.mono(9)).foregroundColor(Forge.ink1).multilineTextAlignment(.center)
                } else if !network.isConnected {
                    Text("SEE WHERE YOUR \(deviceWord) RANKS").font(ThermoFont.mono(10, weight: .bold)).foregroundColor(Forge.ink0)
                    Text("Turn Wi-Fi or mobile data back on and a button appears here. The run is saved on your \(here).")
                        .font(ThermoFont.mono(9)).foregroundColor(Forge.ink1).multilineTextAlignment(.center)
                } else {
                    Button {
                        submitting = true
                        submitMessage = nil
                        Task {
                            do {
                                submitAnswer = try await BenchmarkUpload.submitAndRemember(record)
                            } catch {
                                submitMessage = error.localizedDescription
                            }
                            submitting = false
                        }
                    } label: {
                        Text(submitting ? "FINDING YOUR RANK…" : "SEE WHERE YOUR \(deviceWord) RANKS").font(ThermoFont.mono(12, weight: .black))
                            .foregroundColor(Forge.bg)
                            .frame(maxWidth: .infinity).padding(.vertical, 14).background(Forge.phaseMeasured).cornerRadius(12)
                    }
                    .disabled(submitting)
                    Text("Adds this run to the public leaderboard: the \(here)'s model and its scores, nothing about you.")
                        .font(ThermoFont.mono(9)).foregroundColor(Forge.ink2).multilineTextAlignment(.center)
                }
                if let submitMessage, !submitted {
                    Text("⚠ \(submitMessage)").font(ThermoFont.mono(9)).foregroundColor(Ramp.at(0.85)).multilineTextAlignment(.center)
                }
            }
        }
        .padding(.vertical, 4)
    }

    /// The challenge this run just answered, and sending it back: this run's link, so whoever opens it can answer in turn.
    private func duelBlock(_ duel: ChallengeDuel) -> some View {
        DuelBlock(duel: duel, device: card.device) { anchor in
            let mine = submitAnswer?.score ?? result.total
            ShareService.share(.benchmark(card),
                               text: ShareLinks.duelText(device: card.device, opponent: duel.opponent.deviceModel, mine: mine.formatted(),
                                                         theirs: duel.opponent.totalScore.formatted(), won: duel.won,
                                                         url: ShareLinks.run(submitAnswer?.id ?? serverId), noun: ShareService.noun),
                               from: anchor)
        }
    }

    /// Why a run isn't verified — the result and MY RUNS say it the same way.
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
