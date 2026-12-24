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
 The phone check — the health certificate: "Sold as" and the model, the verdict from the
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
    @Environment(\.displayScale) private var displayScale
    @State private var submitting = false
    @State private var submitError: String?

    private var serverId: Int? { history.record(request.record.id)?.serverId ?? request.record.serverId }
    private var record: BenchmarkRecord { history.record(request.record.id) ?? request.record }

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
        KitScreen(title: DS.checkName, hasBottom: serverId != nil, onClose: onClose) {
            if let id = serverId {
                let url = ShareLinks.certificate(id)
                AnchoredButton(action: { anchor in
                    let items: [Any] = [ShareLinks.certificateText(device: request.device, url: url)] + [URL(string: url)].compactMap { $0 }
                    AppTelemetry.logResultShared(kind: "certificate", onBoard: true)
                    ShareSheet.present(items, from: anchor)
                }) { Text("Share report") }
                    .buttonStyle(PrimaryButtonStyle())
            }
        } content: {
            VStack(alignment: .leading, spacing: 4) {
                Eyebrow("Sold as")
                ScreenTitle(request.device, size: 30)
                Text("\(request.os) · Checked \(ShareLinks.cardDate(request.record.timestamp))").dsBody(15)
            }
            .padding(.horizontal, 4)
            verdictCard
            checks
            if let id = serverId { proof(id) } else { notOnTheBoard }
            Text("A below-typical result can also mean wear or heat, so this report says “below typical”, never “fake”.")
                .dsBody(14).padding(.horizontal, 4)
        }
        .background(Button("", action: onClose).keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true))
        .task(id: network.isConnected) { await statsStore.load() }
    }

    private var verdictCard: some View {
        let below = state == .below
        let known = state == .fastest || state == .normal
        return HStack(spacing: 14) {
            IconCircle(systemName: below ? "exclamationmark" : "checkmark.shield", color: below ? DS.amber : known ? DS.teal : Forge.ink1, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(ResultVerdict.phoneCheckLine(state, model: request.device)).dsTitle(17).fixedSize(horizontal: false, vertical: true)
                Text("\(DS.points(request.total)) points" + (healthLine.map { " · \($0)" } ?? "")).dsBody(15)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .dsCard()
        .accessibilityElement(children: .combine)
    }

    /// What the run measured: each section against the model's median, and the stress test's sustained speed if one ran.
    private var checks: some View {
        let medians = statsStore.stats?.sections ?? [:]
        let scores = record.sectionScores
        let stress = stressHistory.records.filter { $0.deviceModel == request.device && ValidityFlag.submittable($0.validityFlags) }
            .max { $0.timestamp < $1.timestamp }
        return VStack(alignment: .leading, spacing: 0) {
            Eyebrow("What was checked").padding(.bottom, 4).accessibilityAddTraits(.isHeader)
            checkRow(ok: record.validityFlags == 0, title: record.validityFlags == 0 ? "Verified run" : "Run not verified",
                     value: record.validityFlags == 0 ? "cool, unplugged" : "see its notes")
            ForEach(DS.sectionKeys, id: \.self) { key in
                if let p = scores[key] {
                    let d = SectionDiff(key: key, label: DS.sectionName(key), points: p, median: medians[key]).percent
                    RowDivider(inset: 0)
                    checkRow(ok: (d ?? 0) > -10, title: DS.sectionTitle(key),
                             value: d.map { $0 == 0 ? "the same as typical" : "\(DS.diffWords($0)) than typical" } ?? "\(DS.points(p)) points")
                }
            }
            if let s = stress {
                RowDivider(inset: 0)
                checkRow(ok: s.capacity >= 70, title: "When hot",
                         value: "keeps \(Int(s.capacity.rounded()))% after \([5, 15, 30][min(2, max(0, s.durationType))]) min")
            }
        }
        .dsCard()
    }

    private func checkRow(ok: Bool, title: String, value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: ok ? "checkmark" : "exclamationmark").font(.system(size: 13, weight: .bold)).foregroundColor(ok ? DS.teal : DS.amber)
                .frame(width: 26, height: 26).background(Circle().fill(DS.tint(ok ? DS.teal : DS.amber)))
                .accessibilityLabel(ok ? "OK" : "Attention")
            VStack(alignment: .leading, spacing: 1) {
                Text(title).dsTitle(16)
                Text(value).dsBody(15, color: ok ? Forge.ink1 : DS.amber)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 10)
        .frame(minHeight: 50)
        .accessibilityElement(children: .combine)
    }

    private func proof(_ id: Int) -> some View {
        let url = ShareLinks.certificate(id)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 16) {
                if let qr = QrCode.image(url) {
                    // whole pixels per module, so every module is the same size and scans
                    let side = floor(140 * displayScale / CGFloat(qr.width)) * CGFloat(qr.width) / displayScale
                    Image(decorative: qr, scale: 1).resizable().interpolation(.none)
                        .frame(width: side, height: side)
                        .accessibilityLabel("QR code of the report's link")
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: "Verified run #\(id)").dsTitle(17).fixedSize(horizontal: false, vertical: true)
                    Text("The buyer scans this code").dsBody(15)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(ShareLinks.display(url)).dsTitle(15, color: DS.teal).lineLimit(1).minimumScaleFactor(0.6)
                Text("Show it on the \(DS.deviceNoun) being sold. The page is our server's own copy, so the report can't be edited.").dsBody(15)
            }
        }
        .dsCard()
    }

    /// Not submitted yet: the report is the run's page on the site, so it has to be on the rankings first.
    private var notOnTheBoard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Not in the rankings yet").dsTitle(17)
            Text("The report is a page on thermohammer.gtgroup.dev, so the run has to be in the rankings first.").dsBody(15)
            if let submitError { Text(submitError).dsBody(15, color: DS.emberText) }
            if !network.isConnected {
                Text("No internet connection. Turn on Wi-Fi or mobile data to add this run.").dsBody(15, color: DS.amber)
            } else {
                Button(submitting ? "Adding…" : "Add to the rankings") {
                    submitting = true
                    submitError = nil
                    Task {
                        do { _ = try await BenchmarkUpload.submitAndRemember(request.record) } catch { submitError = error.localizedDescription }
                        submitting = false
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(submitting)
            }
        }
        .dsCard()
    }
}

/** The phone check with no verified run to show yet: what it is, and the benchmark that makes one. */
struct PhoneCheckIntro: View {
    let onRun: () -> Void
    let onClose: () -> Void

    var body: some View {
        KitScreen(title: DS.checkName, onClose: onClose) {
            Button("Start the speed test", action: onRun).buttonStyle(PrimaryButtonStyle())
        } content: {
            VStack(spacing: 10) {
                IconCircle(systemName: "checkmark.shield", color: DS.ice, size: 72).padding(.bottom, 6)
                ScreenTitle("Before you buy or sell", size: 30)
                Text("A verified speed test becomes a report a buyer can trust. It shows how this \(DS.deviceNoun) compares with others of its model, on a public page that opens from a QR code.")
                    .dsBody(17)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 6)
            VStack(alignment: .leading, spacing: 6) {
                Text("No verified speed test yet").dsTitle(17).fixedSize(horizontal: false, vertical: true)
                Text("Take the speed test with the \(DS.deviceNoun) cool and unplugged, then come back here.").dsBody(15)
            }
            .dsCard()
        }
    }
}

/** The certificate as one card: the device, its OS and the run's date, the score, its health, the QR code and the link. */
struct CertificateCard: View {
    let device: String
    let line: String
    let total: Int
    let healthLine: String?
    let url: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                ScreenTitle(device, size: 24)
                Text(line).dsBody(14)
            }
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(DS.points(total)).font(ThermoFont.display(34, weight: .semibold)).tracking(-1).foregroundColor(Forge.ink0)
                Text("points").dsBody(15)
            }
            if let healthLine { Text(healthLine).dsTitle(15, color: DS.teal) }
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
            Text(ShareLinks.display(url)).dsTitle(14, color: DS.teal)
                .lineLimit(1).minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity)
        }
    }
}
