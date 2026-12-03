import SwiftUI
import UIKit

// ─────────────────────────────────────────────────────────────────────────────
// SHARE CARD — "Can your phone beat 36,614?" A run drawn as a 1080 × 1350 image
// (not a screenshot: a SwiftUI view rendered at scale 1) and handed to the
// share sheet with a line of text and the run's link. The same data feeds the
// full-screen presentation (PresentView).
// ─────────────────────────────────────────────────────────────────────────────

/** One benchmark section on a card: "cpu"… "ai", its label and points. */
struct SectionScore: Identifiable, Equatable {
    let key: String
    let label: String
    let points: Int
    var id: String { key }

    /// The app's colour for each section (the result screen's).
    var color: Color {
        switch key {
        case "cpu": return BenchColor.cpu
        case "mem": return BenchColor.mem
        case "gpu": return Forge.phaseCalibration
        case "ai": return BenchColor.ai
        default: return Forge.phaseMeasured
        }
    }

    /// CPU, MEM, GPU, UX, AI — the sections this run has.
    static func of(_ r: BenchmarkResult) -> [SectionScore] {
        [("cpu", "CPU", r.cpuScore, r.cpu != nil), ("mem", "MEM", r.memScore, r.mem != nil), ("gpu", "GPU", r.gpuScore, !r.gpu.isEmpty),
         ("ux", "UX", r.uxScore, r.ux != nil), ("ai", "AI", r.aiScore, r.ai != nil)]
            .filter { $0.3 }.map { SectionScore(key: $0.0, label: $0.1, points: $0.2) }
    }

    /// A leaderboard run's sections; one at 0 is one it didn't have (a run from before that section existed).
    static func of(_ e: BenchmarkDto) -> [SectionScore] {
        [("cpu", "CPU", e.cpuScore), ("mem", "MEM", e.memScore), ("gpu", "GPU", e.score), ("ux", "UX", e.uxScore),
         ("ai", "AI", e.aiScore)]
            .filter { $0.2 > 0 }.map { SectionScore(key: $0.0, label: $0.1, points: $0.2) }
    }
}

/** A benchmark run as the share card and the presentation show it. */
struct BenchmarkCard {
    let device: String
    let os: String              // "iOS 26.4"
    let date: Date?
    let chip: String?
    let total: Int
    let sections: [SectionScore]
    let verified: Bool
    let serverId: Int?
    let mine: Bool              // this device's own run (the text says "My …")
    var rank: Int? = nil        // its place on the leaderboard, when it was just submitted
    var highlight: String? = nil // the submit's best line about it, inside a sentence (Highlight.inline) — over the rank
    var pill: String? = nil     // the result's verdict pill ("Normal for this model"), when the model's stats were known
    var pillTone: ResultVerdict.Tone = .good
    var headline: String? = nil // the first highlight on its own ("The 3rd fastest iPhone tested")

    var url: String { ShareLinks.run(serverId) }
    var subline: String { [os, date.map(ShareLinks.cardDate), chip].compactMap { $0 }.joined(separator: " · ") }
    /// The facts under the presentation and the image: OS · date · verified · scoring version.
    var facts: String {
        [os, date.map(ShareLinks.cardDate), verified ? "Verified" : "Unverified", "Scoring v\(BenchmarkScore.version)"]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

/** A stress run as the share card and the presentation show it. */
struct StressCard {
    let device: String
    let os: String
    let date: Date?
    let chip: String?
    let capacity: Double        // % of its speed it kept
    let minutes: Int            // the test's length
    let load: String            // CPU · GPU · CPU+GPU — always CPU on iOS
    let threads: String?        // "MULTI THREAD", when known
    let curve: [Double]         // % of baseline, evenly spaced over the run (StressCurve)
    let durationS: Double       // what the curve spans
    let onsetSec: Int?          // nil = never throttled
    let verified: Bool
    let serverId: Int?
    let mine: Bool

    var url: String { ShareLinks.stress(serverId) }
    var subline: String { [os, date.map(ShareLinks.cardDate), chip].compactMap { $0 }.joined(separator: " · ") }
    /// "Keeps 81% of its speed over 5 minutes" — the stress result's headline.
    var headline: String { "Keeps \(Int(capacity.rounded()))% of its speed over \(minutes) minute\(minutes == 1 ? "" : "s")" }
    /// The facts under the presentation and the image: OS · date · the test's settings · verified.
    var facts: String {
        let how = threads == "1 THREAD" ? "one thread" : threads == nil ? nil : "all cores"
        return [os, date.map(ShareLinks.cardDate), "\(minutes) min \(load)", how, verified ? "Verified" : "Unverified"]
            .compactMap { $0 }.joined(separator: " · ")
    }
    /// The curve as a chart series: its points evenly spread over the run.
    var series: SpeedSeries {
        let n = curve.count
        return SpeedSeries(color: DS.teal, points: curve.enumerated().map { (t: n > 1 ? Double($0.offset) / Double(n - 1) * durationS : 0, pct: $0.element) })
    }
    /// What the chart's time axis spans: the test's length ("5 min", not the last sample's 4:59), or more if it ran longer.
    var span: Double { max(durationS, Double(minutes * 60)) }
    /// "2:10", "None" (never slowed).
    var slowdownText: String { onsetSec.map(StressCurve.mmss) ?? "None" }
}

enum ShareCard {
    case benchmark(BenchmarkCard)
    case stress(StressCard)

    var device: String { switch self { case .benchmark(let b): return b.device; case .stress(let s): return s.device } }
    var verified: Bool { switch self { case .benchmark(let b): return b.verified; case .stress(let s): return s.verified } }
    var subline: String { switch self { case .benchmark(let b): return b.subline; case .stress(let s): return s.subline } }
    var url: String { switch self { case .benchmark(let b): return b.url; case .stress(let s): return s.url } }
    var mine: Bool { switch self { case .benchmark(let b): return b.mine; case .stress(let s): return s.mine } }
    /// For the analytics: "benchmark" or "stress".
    var kind: String { switch self { case .benchmark: return "benchmark"; case .stress: return "stress" } }
    var facts: String { switch self { case .benchmark(let b): return b.facts; case .stress(let s): return s.facts } }

    var text: String {
        switch self {
        case .benchmark(let b):
            return ShareLinks.benchmarkText(device: b.device, total: ThermoNumber.grouped(b.total), url: b.url, mine: b.mine, noun: ShareService.noun,
                                            rank: b.serverId == nil ? nil : b.rank, highlight: b.serverId == nil ? nil : b.highlight)
        case .stress(let s):
            return ShareLinks.stressText(device: s.device, capacity: s.capacity, minutes: s.minutes, url: s.url, mine: s.mine, noun: ShareService.noun)
        }
    }

    func fileName(now: Date = Date()) -> String {
        switch self {
        case .benchmark(let b): return ShareLinks.imageFileName(stress: false, serverId: b.serverId, date: b.date ?? now)
        case .stress(let s): return ShareLinks.imageFileName(stress: true, serverId: s.serverId, date: s.date ?? now)
        }
    }
}

// MARK: - The card

/**
 The image a run is shared as (polish spec B4), 1080 × 1350 px as before: the mark and "ThermoHammer", the device and
 its OS, the verdict pill or the first highlight, the score, the five sections as bars with plain names, and the site's
 address (with a QR code while the run has a page on the board). A stress run: its headline, its curve, three tiles.
 */
struct ShareCardView: View {
    let card: ShareCard
    static let size = CGSize(width: 1080, height: 1350)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 18) {
                Image("HammerMark").resizable().interpolation(.high).frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                Text("ThermoHammer").font(ThermoFont.display(40, weight: .bold)).foregroundColor(Forge.ink0)
                Spacer()
                if card.verified {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 26, weight: .bold))
                        Text("Verified").font(ThermoFont.display(28, weight: .bold))
                    }
                    .foregroundColor(DS.teal)
                    .padding(.horizontal, 22).padding(.vertical, 10)
                    .background(Capsule().fill(DS.teal.opacity(0.12)))
                    .overlay(Capsule().stroke(DS.teal.opacity(0.45), lineWidth: 2))
                }
            }
            Text(card.device).font(ThermoFont.display(72, weight: .bold)).tracking(-2).foregroundColor(Forge.ink0)
                .lineLimit(2).minimumScaleFactor(0.6)
                .padding(.top, 56)
            Text(card.subline).font(ThermoFont.mono(30)).foregroundColor(Forge.ink1).lineLimit(1).minimumScaleFactor(0.6)
                .padding(.top, 8)
            switch card {
            case .benchmark(let b): benchmark(b)
            case .stress(let s): stress(s)
            }
            Spacer(minLength: 0)
            footer
        }
        .padding(72)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(Forge.bg)
    }

    @ViewBuilder private func benchmark(_ b: BenchmarkCard) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let line = b.pill ?? b.headline {
                let c = b.pill == nil ? DS.teal : DS.tone(b.pillTone)
                HStack(spacing: 14) {
                    Circle().fill(c).frame(width: 16, height: 16)
                    Text(line).font(ThermoFont.display(34, weight: .bold)).foregroundColor(c).lineLimit(1).minimumScaleFactor(0.6)
                }
                .padding(.horizontal, 30).padding(.vertical, 14)
                .background(Capsule().fill(c.opacity(0.12)))
                .overlay(Capsule().stroke(c.opacity(0.4), lineWidth: 2))
                .padding(.top, 44)
            }
            HStack(alignment: .lastTextBaseline, spacing: 20) {
                ThermoNumber.mono(b.total, size: 168).foregroundColor(Forge.ink0).lineLimit(1).minimumScaleFactor(0.5)
                Text("points").font(ThermoFont.display(44)).foregroundColor(Forge.ink1)
            }
            .padding(.top, 36)
            SectionBars(sections: b.sections, nameSize: 34, valueSize: 36, barHeight: 18, spacing: 26, nameWidth: 290, valueWidth: 170)
                .padding(.top, 48)
        }
    }

    @ViewBuilder private func stress(_ s: StressCard) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(s.headline).font(ThermoFont.display(56, weight: .bold)).tracking(-1.5).foregroundColor(Forge.ink0)
                .lineLimit(2).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 36)
            SpeedChart(series: [s.series], durationS: s.span, markerSec: s.onsetSec, scale: 2.4)
                .frame(height: 290)
                .padding(32)
                .background(RoundedRectangle(cornerRadius: 36).fill(Forge.surface))
                .overlay(RoundedRectangle(cornerRadius: 36).stroke(DS.hair, lineWidth: 2))
                .padding(.top, 32)
            HStack(spacing: 24) {
                tile("Stability", "\(Int(s.capacity.rounded()))%", Forge.ink0)
                tile("First slowdown", s.slowdownText, s.onsetSec == nil ? DS.teal : DS.amber)
                tile("Length", "\(s.minutes) min", Forge.ink0)
            }
            .padding(.top, 28)
        }
    }

    private func tile(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(ThermoFont.display(28, weight: .bold)).foregroundColor(Forge.ink1).lineLimit(1).minimumScaleFactor(0.7)
            ThermoNumber.mono(value, size: 56).foregroundColor(color).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 32).fill(Forge.surface))
        .overlay(RoundedRectangle(cornerRadius: 32).stroke(DS.hair, lineWidth: 2))
    }

    private var challengeTotal: String? {
        if case .benchmark(let b) = card { return ThermoNumber.grouped(b.total) }
        return nil
    }

    private var footer: some View {
        HStack(alignment: .bottom, spacing: 32) {
            VStack(alignment: .leading, spacing: 10) {
                Text(ShareLinks.challengeLine(noun: ShareService.noun, total: challengeTotal)).font(ThermoFont.display(42, weight: .bold))
                    .foregroundColor(Forge.ink0).lineLimit(2).minimumScaleFactor(0.7)
                Text(ShareLinks.display(card.url)).font(ThermoFont.mono(30, weight: .bold)).foregroundColor(DS.teal)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if card.url != ShareLinks.site + "/", let qr = QrCode.image(card.url) {
                Image(decorative: qr, scale: 1).resizable().interpolation(.none)
                    .frame(width: 180, height: 180)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            }
        }
        .padding(.top, 28)
        .overlay(Rectangle().fill(DS.hair).frame(height: 2), alignment: .top)
    }
}

// MARK: - Pieces shared with the presentation

/** The five section bars, plain names and points: each bar's length is its points against max(2 × the reference
 *  (18,000), the largest section). */
struct SectionBars: View {
    let sections: [SectionScore]
    var nameSize: CGFloat = 14
    var valueSize: CGFloat = 16
    var barHeight: CGFloat = 8
    var spacing: CGFloat = 10
    var nameWidth: CGFloat = 110
    var valueWidth: CGFloat = 80

    var body: some View {
        let top = max(2 * BenchmarkScore.refPoints, Double(sections.map(\.points).max() ?? 0))
        VStack(spacing: spacing) {
            ForEach(sections) { s in
                HStack(spacing: nameSize * 0.6) {
                    HStack(spacing: nameSize * 0.4) {
                        Circle().fill(s.color).frame(width: nameSize * 0.45, height: nameSize * 0.45)
                        Text(DS.sectionName(s.key)).font(ThermoFont.display(nameSize, weight: .medium)).foregroundColor(Forge.ink1)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(width: nameWidth, alignment: .leading)
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Forge.ink0.opacity(0.06))
                            Capsule().fill(s.color)
                                .frame(width: max(barHeight, g.size.width * CGFloat(min(1, Double(s.points) / top))))
                        }
                    }
                    .frame(height: barHeight)
                    ThermoNumber.mono(s.points, size: valueSize).foregroundColor(Forge.ink0)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .frame(width: valueWidth, alignment: .trailing)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(DS.sectionName(s.key)): \(s.points) points")
            }
        }
    }
}

// MARK: - Sharing

enum ShareService {
    /// What the texts call this device: "phone" (Windows says "PC"; the app on a Mac, "Mac").
    static var noun: String { LeaderboardService.isMac ? "Mac" : "phone" }

    /// The card as a PNG, 1080 × 1350 px.
    @MainActor static func png(_ card: ShareCard) -> Data? {
        let renderer = ImageRenderer(content: ShareCardView(card: card))
        renderer.scale = 1
        renderer.proposedSize = ProposedViewSize(ShareCardView.size)
        return renderer.uiImage?.pngData()
    }

    /// `Caches/<folder>/<name>` — written over each time.
    static func cacheFile(_ folder: String, _ name: String) -> URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(name)
    }

    /// The card image (also kept as Caches/share/thermohammer-….png) and its text, through the share sheet. `text`: another
    /// line in place of the card's own (a duel's SEND IT BACK).
    @MainActor static func share(_ card: ShareCard, text: String? = nil, from anchor: UIView?) {
        guard let png = png(card), let image = UIImage(data: png) else { return }
        if card.mine { AppTelemetry.logResultShared(kind: card.kind, onBoard: card.url != ShareLinks.run(nil)) }
        try? png.write(to: cacheFile("share", card.fileName()), options: .atomic)
        ShareSheet.present([image, text ?? card.text], from: anchor)
    }

    /// A CSV export (Caches/export/<name>) through the share sheet, as a file.
    @MainActor static func shareCSV(_ csv: String, name: String, from anchor: UIView?) {
        let url = cacheFile("export", name)
        guard (try? Data(csv.utf8).write(to: url, options: .atomic)) != nil else { return }
        ShareSheet.present([url], from: anchor)
    }
}

/** UIActivityViewController over whatever is on screen — as a popover from `anchor` on an iPad or a Mac, where one
 *  without a source crashes. */
enum ShareSheet {
    @MainActor static func present(_ items: [Any], from anchor: UIView?) {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        guard let root = (windows.first { $0.isKeyWindow } ?? windows.first)?.rootViewController else { return }
        var top = root
        while let shown = top.presentedViewController, !shown.isBeingDismissed { top = shown }
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let popover = sheet.popoverPresentationController {
            if let anchor, anchor.window != nil {
                popover.sourceView = anchor
                popover.sourceRect = anchor.bounds
            } else {
                popover.sourceView = top.view
                popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
                popover.permittedArrowDirections = []
            }
        }
        top.present(sheet, animated: true)
    }
}

/** Where a button is, as a UIView the share sheet can point at. */
final class ShareAnchor {
    weak var view: UIView?
}

private struct ShareAnchorView: UIViewRepresentable {
    let anchor: ShareAnchor
    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.isUserInteractionEnabled = false          // only marks the spot: the button takes the tap
        v.backgroundColor = .clear
        anchor.view = v
        return v
    }
    func updateUIView(_ v: UIView, context: Context) { anchor.view = v }
}

/** A button that hands its own place on screen to its action — for a share sheet that pops over it. */
struct AnchoredButton<Label: View>: View {
    let action: (UIView?) -> Void
    @ViewBuilder let label: () -> Label
    @State private var anchor = ShareAnchor()

    var body: some View {
        Button { action(anchor.view) } label: { label().background(ShareAnchorView(anchor: anchor)) }
    }
}
