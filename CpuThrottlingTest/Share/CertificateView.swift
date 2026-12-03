import SwiftUI
import UIKit

// ─────────────────────────────────────────────────────────────────────────────
// VERIFIED HEALTH CERTIFICATE — for selling a used phone. The certificate is a
// page on the website, built from the run the server verified; the phone shows
// it as a QR code, so the buyer scans the code shown BY the phone being sold.
// ─────────────────────────────────────────────────────────────────────────────

/** A QR code from BenchCore's encoder (bc_qr_encode: error correction M, no quiet zone). */
enum QrCode {
    /// The code's modules row by row (true = dark), side × side; nil when `text` doesn't fit.
    static func modules(_ text: String) -> (side: Int, dark: [Bool])? {
        var buf = [UInt8](repeating: 0, count: 177 * 177)
        let side = Int(text.withCString { bc_qr_encode($0, &buf, Int32(buf.count)) })
        guard side > 0 else { return nil }
        return (side, buf.prefix(side * side).map { $0 != 0 })
    }

    /// The code one pixel per module, dark on white, with the 4-module quiet zone scanners need. Scaled up with
    /// `.interpolation(.none)` it stays sharp at any size.
    static func image(_ text: String) -> CGImage? {
        guard let m = modules(text) else { return nil }
        let side = m.side, dark = m.dark, quiet = 4, w = side + 2 * quiet
        var px = [UInt8](repeating: 255, count: w * w)
        for y in 0..<side { for x in 0..<side where dark[y * side + x] { px[(y + quiet) * w + x + quiet] = 0 } }
        guard let provider = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(width: w, height: w, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w,
                       space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

/** What the certificate is of: this device's own benchmark run. */
struct CertificateRequest {
    let record: BenchmarkRecord
    let device: String
    let os: String              // "iOS 26.4"
    let total: Int
}

/**
 The phone check (BuyCheck.dc.html) — the health certificate, redrawn: "Sold as" and the model, the verdict from the
 same rules as the result (typical / below typical / not enough runs yet), what the run measured against other units
 of the model, and the proof: the run's public page as a QR code shown by the device itself.
 */
struct CertificateView: View {
    let request: CertificateRequest
    let onClose: () -> Void
    @ObservedObject private var history = BenchmarkHistoryStore.shared
    @ObservedObject private var network = NetworkMonitor.shared
    @ObservedObject private var statsStore = ModelStatsStore.shared
    @ObservedObject private var stressHistory = RunHistoryStore.shared
    @State private var submitting = false
    @State private var submitError: String?

    private var serverId: Int? { history.record(request.record.id)?.serverId ?? request.record.serverId }
    private var record: BenchmarkRecord { history.record(request.record.id) ?? request.record }
    private var title: String { DS.deviceNoun == "phone" ? "Phone check" : "\(DS.deviceNoun) check" }

    /// "96% of the median iPhone 15 (41 runs)", from this run's Phone Health.
    private var healthLine: String? {
        guard let m = PhoneHealthMemo.last, m.recordId == request.record.id else { return nil }
        return "\(m.percent)% of the median \(m.model) (\(m.runs) runs)"
    }

    private var state: ResultVerdict.State {
        ResultVerdict.state(total: request.total, stats: ResultVerdict.Stats(statsStore.stats),
                            submittedAndVerified: record.submitted && record.validityFlags == 0)
    }

    var body: some View {
        ZStack {
            Forge.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        ScreenHeader(title: title, leadingSymbol: "xmark", leadingLabel: "Close", onLeading: onClose)
                        VStack(alignment: .leading, spacing: 6) {
                            Eyebrow("Sold as")
                            ScreenTitle(request.device, size: 24)
                            Text("\(request.os) · Checked \(ShareLinks.cardDate(request.record.timestamp))")
                                .font(ThermoFont.mono(12)).foregroundColor(Forge.ink1)
                        }
                        verdictCard
                        checks
                        if let id = serverId { proof(id) } else { notOnTheBoard }
                        Text("A below-typical result can also mean wear or heat, so this report says “below typical”, never “fake”.")
                            .dsBody(12, color: Forge.ink2)
                    }
                    .padding(.horizontal, DS.pad).padding(.top, 8).padding(.bottom, 20)
                }
                if let id = serverId {
                    let url = ShareLinks.certificate(id)
                    HStack(spacing: 10) {
                        Button("Done", action: onClose).buttonStyle(SecondaryButtonStyle(height: 56))
                            .keyboardShortcut(.cancelAction)
                        AnchoredButton(action: { anchor in
                            let items: [Any] = [ShareLinks.certificateText(device: request.device, url: url)] + [URL(string: url)].compactMap { $0 }
                            AppTelemetry.logResultShared(kind: "certificate", onBoard: true)
                            ShareSheet.present(items, from: anchor)
                        }) {
                            Text("Share report").font(ThermoFont.display(17, weight: .bold)).foregroundColor(Forge.bg)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background(RoundedRectangle(cornerRadius: 16).fill(DS.teal))
                        }
                    }
                    .padding(.horizontal, DS.pad).padding(.bottom, 12).padding(.top, 8)
                }
            }
            .frame(maxWidth: Forge.columnWidth)
        }
        .task(id: network.isConnected) { await statsStore.load() }
    }

    private var verdictCard: some View {
        let below = state == .below
        let color = below ? DS.amber : state == .none || state == .few || state == .first ? Forge.ink1 : DS.teal
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                IconCircle(systemName: below ? "exclamationmark" : state == .fastest || state == .normal ? "checkmark" : "minus", color: color)
                Text(ResultVerdict.phoneCheckLine(state, model: request.device))
                    .font(ThermoFont.display(18, weight: .bold)).foregroundColor(Forge.ink0)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("\(DS.points(request.total)) points" + (healthLine.map { " · \($0)" } ?? ""))
                .font(ThermoFont.mono(12)).foregroundColor(Forge.ink1)
        }
        .dsCard(padding: 16, fill: color.opacity(0.07), border: color.opacity(0.4))
    }

    /// What the run measured: each section against the model's median, and the stress test's sustained speed if one ran.
    private var checks: some View {
        let medians = statsStore.stats?.sections ?? [:]
        let scores = record.sectionScores
        let stress = stressHistory.records.filter { $0.deviceModel == request.device && ValidityFlag.submittable($0.validityFlags) }
            .max { $0.timestamp < $1.timestamp }
        return VStack(alignment: .leading, spacing: 0) {
            Text("Checks").font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0).padding(.bottom, 6)
            checkRow(ok: record.validityFlags == 0, title: record.validityFlags == 0 ? "Verified run" : "Unverified run",
                     value: record.validityFlags == 0 ? "cool, unplugged" : "flagged")
            ForEach(DS.sectionKeys, id: \.self) { key in
                if let p = scores[key] {
                    let d = SectionDiff(key: key, label: DS.sectionName(key), points: p, median: medians[key])
                    checkRow(ok: (d.percent ?? 0) > -10, title: DS.sectionName(key),
                             value: d.percent == nil ? DS.points(p) : "\(d.percentText) vs typical")
                }
            }
            if let s = stress {
                checkRow(ok: s.capacity >= 70, title: "Sustained speed",
                         value: "keeps \(Int(s.capacity.rounded()))% · \([5, 15, 30][min(2, max(0, s.durationType))]) min")
            }
        }
        .dsCard(padding: 16)
    }

    private func checkRow(ok: Bool, title: String, value: String) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(DS.divider).frame(height: 1)
            HStack(spacing: 10) {
                Image(systemName: ok ? "checkmark" : "exclamationmark").font(.system(size: 11, weight: .bold))
                    .foregroundColor(ok ? DS.teal : DS.amber)
                    .frame(width: 22, height: 22).background(Circle().fill((ok ? DS.teal : DS.amber).opacity(0.13)))
                Text(title).font(ThermoFont.display(14, weight: .bold)).foregroundColor(Forge.ink0)
                Spacer(minLength: 6)
                Text(value).font(ThermoFont.mono(12)).foregroundColor(ok ? Forge.ink1 : DS.amber).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(minHeight: 46)
            .accessibilityElement(children: .combine)
        }
    }

    private func proof(_ id: Int) -> some View {
        let url = ShareLinks.certificate(id)
        return HStack(alignment: .center, spacing: 14) {
            if let qr = QrCode.image(url) {
                Image(decorative: qr, scale: 1).resizable().interpolation(.none)
                    .frame(width: 96, height: 96)
                    .accessibilityLabel("QR code of the report's link")
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Verified run #\(id)").font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0)
                Text(ShareLinks.display(url)).font(ThermoFont.mono(11)).foregroundColor(DS.teal).lineLimit(2).minimumScaleFactor(0.7)
                Text("Buyer: scan this code from the \(ShareService.noun) being sold. The page shows this exact run as our server verified it.")
                    .dsBody(12, color: Forge.ink2)
            }
        }
        .dsCard(padding: 16)
    }

    /// Not submitted yet: the report is the run's page on the site, so it has to be on the rankings first.
    private var notOnTheBoard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("The report is a page on thermohammer.gtgroup.dev, so the run has to be on the rankings first.").dsBody(14)
            if let submitError { Text(submitError).font(ThermoFont.display(13)).foregroundColor(DS.emberText) }
            if !network.isConnected {
                Text("No internet connection. Turn on Wi-Fi or mobile data to add this run.").dsBody(13, color: DS.amber)
            } else {
                Button(submitting ? "Adding…" : "Add to the rankings") {
                    submitting = true
                    submitError = nil
                    Task {
                        do { _ = try await BenchmarkUpload.submitAndRemember(request.record) } catch { submitError = error.localizedDescription }
                        submitting = false
                    }
                }
                .buttonStyle(PrimaryButtonStyle(height: 52))
                .disabled(submitting)
            }
        }
        .dsCard(padding: 16)
    }
}

/** The phone check with no verified run to show yet: what it is, and the benchmark that makes one. */
struct PhoneCheckIntro: View {
    let onRun: () -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Forge.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        ScreenHeader(title: DS.deviceNoun == "phone" ? "Phone check" : "\(DS.deviceNoun) check", onLeading: onClose)
                        IconCircle(systemName: "checkmark.shield.fill", color: DS.ice, size: 48)
                        ScreenTitle("Before you buy or sell", size: 28)
                        Text("A verified benchmark run becomes a report a buyer can trust: how this \(DS.deviceNoun) compares with others of its model, on a public page shown as a QR code by the \(DS.deviceNoun) itself.")
                            .dsBody()
                        Text("There's no verified run yet. Run the benchmark, cool and unplugged, then come back here.").dsBody(14, color: Forge.ink2)
                    }
                    .padding(.horizontal, DS.pad).padding(.top, 8).padding(.bottom, 20)
                }
                Button("Run benchmark", action: onRun).buttonStyle(PrimaryButtonStyle(height: 60))
                    .padding(.horizontal, DS.pad).padding(.bottom, 12)
            }
            .frame(maxWidth: Forge.columnWidth)
        }
    }
}

/** The certificate itself: the device, its OS and the run's date, the score, its health, the QR code and the link. */
struct CertificateCard: View {
    let device: String
    let line: String
    let total: Int
    let healthLine: String?
    let url: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(device).font(ThermoFont.display(24, weight: .bold)).foregroundColor(Forge.ink0).lineLimit(2).minimumScaleFactor(0.7)
                Text(line).font(ThermoFont.mono(10)).foregroundColor(Forge.ink2)
            }
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(total.formatted()).font(ThermoFont.mono(30, weight: .black)).foregroundColor(Forge.ink0)
                Engraved(text: "BENCHMARK POINTS", size: 8)
            }
            if let healthLine {
                Text(healthLine).font(ThermoFont.mono(10, weight: .bold)).foregroundColor(Forge.phaseMeasured)
            }
            if let qr = QrCode.image(url) {
                GeometryReader { g in
                    // whole points per module: on a phone's 2× / 3× screen every module is the same number of pixels
                    let module = max(1, floor(min(g.size.width, 300) / CGFloat(qr.width)))
                    Image(decorative: qr, scale: 1)
                        .resizable()
                        .interpolation(.none)
                        .frame(width: module * CGFloat(qr.width), height: module * CGFloat(qr.width))
                        .frame(width: g.size.width)
                        .accessibilityLabel("QR code of the certificate's link")
                }
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: 300)
                .frame(maxWidth: .infinity)
            }
            Text(ShareLinks.display(url)).font(ThermoFont.mono(11, weight: .bold)).foregroundColor(Forge.phaseMeasured)
                .lineLimit(1).minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity)
        }
    }
}
