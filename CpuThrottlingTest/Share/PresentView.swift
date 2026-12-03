import SwiftUI
import UIKit

// ─────────────────────────────────────────────────────────────────────────────
// PRESENT — reviewer mode: one run full screen, for filming and screenshots
// (polish spec B3). The mark and "ThermoHammer" small, the device, its verdict,
// the score at presentation size with the five sections, a line of facts, and
// the run's QR code once it is on the board. The close button fades after 3 s
// and comes back on a tap; Esc closes. The screen stays awake while it's open.
// Lays itself out for the window it gets: portrait, landscape, a Mac window
// being resized (the iPhone app itself stays portrait-only).
// ─────────────────────────────────────────────────────────────────────────────

struct PresentView: View {
    let card: ShareCard
    let onClose: () -> Void
    @State private var closeShown = true
    @State private var hideTask: Task<Void, Never>?
    @State private var idleWasDisabled = false

    var body: some View {
        GeometryReader { g in
            let wide = g.size.width > g.size.height * 1.15
            let unit = min(g.size.width, g.size.height)
            ZStack(alignment: .topTrailing) {
                Group {
                    switch card {
                    case .benchmark(let b): benchmark(b, size: g.size, wide: wide, unit: unit)
                    case .stress(let s): stress(s, size: g.size, wide: wide, unit: unit)
                    }
                }
                .padding(.horizontal, max(20, unit * 0.06)).padding(.vertical, max(20, unit * 0.05))
                .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)

                Button(action: onClose) {
                    Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).foregroundColor(Forge.ink1)
                        .frame(width: 44, height: 44).background(Circle().fill(Forge.ink0.opacity(0.08)))
                        .overlay(Circle().stroke(DS.hair2, lineWidth: 1))
                }
                .accessibilityLabel("Close")
                .padding(14)
                .opacity(closeShown ? 1 : 0)
                .allowsHitTesting(closeShown)
            }
        }
        .background(Forge.bg.ignoresSafeArea())
        .contentShape(Rectangle())
        .onTapGesture { showClose() }
        .background(Button("", action: onClose).keyboardShortcut(.cancelAction).opacity(0))   // Esc, even while the ✕ is hidden
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            idleWasDisabled = UIApplication.shared.isIdleTimerDisabled
            UIApplication.shared.isIdleTimerDisabled = true
            showClose()
        }
        .onDisappear {
            hideTask?.cancel()
            UIApplication.shared.isIdleTimerDisabled = idleWasDisabled
        }
    }

    private func showClose() {
        withAnimation(.easeOut(duration: 0.2)) { closeShown = true }
        hideTask?.cancel()
        hideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.6)) { closeShown = false }
        }
    }

    // MARK: - Pieces

    private func brand(_ unit: CGFloat) -> some View {
        HStack(spacing: unit * 0.018) {
            Image("HammerMark").resizable().interpolation(.high).frame(width: unit * 0.05, height: unit * 0.05)
                .clipShape(RoundedRectangle(cornerRadius: unit * 0.012))
            Text("ThermoHammer").font(ThermoFont.display(max(13, unit * 0.03), weight: .bold)).foregroundColor(Forge.ink1)
        }
        .accessibilityElement(children: .combine)
    }

    private func model(_ device: String, unit: CGFloat) -> some View {
        Text(device).font(ThermoFont.display(unit * 0.085, weight: .bold)).tracking(-unit * 0.002).foregroundColor(Forge.ink0)
            .lineLimit(2).minimumScaleFactor(0.55).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private func pill(_ b: BenchmarkCard, unit: CGFloat) -> some View {
        let c = b.pill == nil ? DS.teal : DS.tone(b.pillTone)
        return HStack(spacing: unit * 0.014) {
            Circle().fill(c).frame(width: unit * 0.016, height: unit * 0.016)
            Text(b.pill ?? b.headline ?? "").font(ThermoFont.display(max(13, unit * 0.032), weight: .bold)).foregroundColor(c)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, unit * 0.03).padding(.vertical, unit * 0.014)
        .background(Capsule().fill(c.opacity(0.12)))
        .overlay(Capsule().stroke(c.opacity(0.4), lineWidth: 1))
    }

    private func score(_ total: Int, unit: CGFloat) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: unit * 0.02) {
            ThermoNumber.mono(total, size: unit * 0.2).foregroundColor(Forge.ink0).lineLimit(1).minimumScaleFactor(0.4)
            Text("points").font(ThermoFont.display(max(14, unit * 0.045))).foregroundColor(Forge.ink1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(total) points")
    }

    private func facts(_ line: String, unit: CGFloat) -> some View {
        Text(line).font(ThermoFont.mono(max(11, unit * 0.024))).foregroundColor(Forge.ink2)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The run's QR code and address, while it has a page on the board.
    @ViewBuilder private func link(_ url: String, onBoard: Bool, unit: CGFloat) -> some View {
        if onBoard, let qr = QrCode.image(url) {
            HStack(spacing: unit * 0.03) {
                Image(decorative: qr, scale: 1).resizable().interpolation(.none)
                    .frame(width: unit * 0.17, height: unit * 0.17).clipShape(RoundedRectangle(cornerRadius: unit * 0.015))
                VStack(alignment: .leading, spacing: unit * 0.008) {
                    Text("See this run").font(ThermoFont.display(max(13, unit * 0.03), weight: .bold)).foregroundColor(Forge.ink0)
                    Text(ShareLinks.display(url)).font(ThermoFont.mono(max(10, unit * 0.022))).foregroundColor(DS.teal)
                        .lineLimit(2).minimumScaleFactor(0.7)
                }
            }
        }
    }

    // MARK: - Benchmark

    @ViewBuilder
    private func benchmark(_ b: BenchmarkCard, size: CGSize, wide: Bool, unit: CGFloat) -> some View {
        let bars = SectionBars(sections: b.sections, nameSize: max(13, unit * 0.032), valueSize: max(14, unit * 0.034),
                               barHeight: max(6, unit * 0.014), spacing: unit * 0.024, nameWidth: unit * 0.26, valueWidth: unit * 0.16)
        if wide {
            HStack(alignment: .top, spacing: unit * 0.08) {
                VStack(alignment: .leading, spacing: unit * 0.03) {
                    brand(unit)
                    model(b.device, unit: unit)
                    if b.pill != nil || b.headline != nil { pill(b, unit: unit) }
                    score(b.total, unit: unit)
                    Spacer(minLength: 0)
                    facts(b.facts, unit: unit)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: unit * 0.05) {
                    Spacer(minLength: unit * 0.1)
                    bars
                    Spacer(minLength: 0)
                    link(b.url, onBoard: b.serverId != nil, unit: unit)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            VStack(alignment: .leading, spacing: unit * 0.045) {
                brand(unit)
                VStack(alignment: .leading, spacing: unit * 0.03) {
                    model(b.device, unit: unit)
                    if b.pill != nil || b.headline != nil { pill(b, unit: unit) }
                }
                .padding(.top, unit * 0.04)
                score(b.total, unit: unit)
                bars
                Spacer(minLength: 0)
                facts(b.facts, unit: unit)
                link(b.url, onBoard: b.serverId != nil, unit: unit)
            }
        }
    }

    // MARK: - Stress

    private func tiles(_ s: StressCard, unit: CGFloat) -> some View {
        HStack(spacing: unit * 0.025) {
            tile("Stability", "\(Int(s.capacity.rounded()))%", Forge.ink0, unit: unit)
            tile("First slowdown", s.slowdownText, s.onsetSec == nil ? DS.teal : DS.amber, unit: unit)
            tile("Length", "\(s.minutes) min", Forge.ink0, unit: unit)
        }
    }

    private func tile(_ label: String, _ value: String, _ color: Color, unit: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: unit * 0.01) {
            Text(label).font(ThermoFont.display(max(11, unit * 0.026), weight: .bold)).foregroundColor(Forge.ink1)
                .lineLimit(1).minimumScaleFactor(0.6)
            ThermoNumber.mono(value, size: max(16, unit * 0.055)).foregroundColor(color).lineLimit(1).minimumScaleFactor(0.5)
        }
        .padding(unit * 0.03)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: unit * 0.03).fill(Forge.surface))
        .overlay(RoundedRectangle(cornerRadius: unit * 0.03).stroke(DS.hair, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private func chart(_ s: StressCard, unit: CGFloat) -> some View {
        SpeedChart(series: [s.series], durationS: s.span, markerSec: s.onsetSec, scale: max(1, unit * 0.0022))
            .accessibilityElement()
            .accessibilityLabel("Speed over the run: kept \(Int(s.capacity.rounded()))% of its start speed")
    }

    private func headline(_ s: StressCard, unit: CGFloat) -> some View {
        Text(s.headline).font(ThermoFont.display(unit * 0.07, weight: .bold)).tracking(-unit * 0.0015).foregroundColor(Forge.ink0)
            .lineLimit(3).minimumScaleFactor(0.6).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func stress(_ s: StressCard, size: CGSize, wide: Bool, unit: CGFloat) -> some View {
        if wide {
            HStack(alignment: .top, spacing: unit * 0.06) {
                VStack(alignment: .leading, spacing: unit * 0.03) {
                    brand(unit)
                    Text(s.device).font(ThermoFont.display(max(15, unit * 0.04), weight: .bold)).foregroundColor(Forge.ink1)
                        .lineLimit(2).minimumScaleFactor(0.7)
                    headline(s, unit: unit)
                    Spacer(minLength: 0)
                    tiles(s, unit: unit)
                    facts(s.facts, unit: unit)
                }
                .frame(width: size.width * 0.4, alignment: .leading)
                VStack(alignment: .leading, spacing: unit * 0.04) {
                    chart(s, unit: unit).padding(.top, unit * 0.06)
                    link(s.url, onBoard: s.serverId != nil, unit: unit)
                }
                .frame(maxWidth: .infinity)
            }
        } else {
            VStack(alignment: .leading, spacing: unit * 0.045) {
                brand(unit)
                VStack(alignment: .leading, spacing: unit * 0.02) {
                    Text(s.device).font(ThermoFont.display(max(15, unit * 0.045), weight: .bold)).foregroundColor(Forge.ink1)
                        .lineLimit(2).minimumScaleFactor(0.7)
                    headline(s, unit: unit)
                }
                .padding(.top, unit * 0.04)
                chart(s, unit: unit).frame(height: size.height * 0.34)
                tiles(s, unit: unit)
                Spacer(minLength: 0)
                facts(s.facts, unit: unit)
                link(s.url, onBoard: s.serverId != nil, unit: unit)
            }
        }
    }
}
