import SwiftUI
import UIKit

/**
 A benchmark that answered a challenge, on its result: the server's headline and detail (as given), then the five sections
 as this run's bar against the challenger's — each pair scaled to the larger of the two, in the compare screen's colours
 (cyan this run, amber theirs) — and SEND IT BACK.
 */
struct DuelBlock: View {
    let duel: ChallengeDuel
    let device: String                  // this device, as the legend names it
    let onSend: (UIView?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Engraved(text: "CHALLENGE", color: CompareColor.b, size: 10)
            Text(duel.headline).font(ThermoFont.display(20, weight: .bold)).foregroundColor(Forge.ink0)
                .fixedSize(horizontal: false, vertical: true)
            Text(duel.detail).font(ThermoFont.display(13)).foregroundColor(Forge.ink1)
                .fixedSize(horizontal: false, vertical: true)
            legend
            VStack(spacing: 9) {
                ForEach(duel.sections, id: \.key) { row($0) }
            }
            AnchoredButton(action: onSend) {
                Text("Send it back").font(ThermoFont.display(16, weight: .bold)).foregroundColor(Forge.bg)
                    .frame(maxWidth: .infinity, minHeight: 48).background(RoundedRectangle(cornerRadius: 14).fill(CompareColor.b))
            }
            .padding(.top, 2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18).fill(Forge.surface))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(CompareColor.b.opacity(0.35), lineWidth: 1))
    }

    /// Which colour is which.
    private var legend: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(CompareColor.a).frame(width: 8, height: 8)
                Text(device).font(ThermoFont.mono(11, weight: .bold)).foregroundColor(CompareColor.a).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text("vs").font(ThermoFont.mono(11, weight: .medium)).foregroundColor(Forge.ink2)
            HStack(spacing: 6) {
                Text(duel.opponent.deviceModel).font(ThermoFont.mono(11, weight: .bold)).foregroundColor(CompareColor.b).lineLimit(1)
                Circle().fill(CompareColor.b).frame(width: 8, height: 8)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func row(_ s: DuelSection) -> some View {
        let top = max(s.mine, s.theirs)
        return HStack(alignment: .center, spacing: 8) {
            Text(s.title).font(ThermoFont.mono(11, weight: .medium)).foregroundColor(Forge.ink1)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 74, alignment: .leading)
            VStack(spacing: 3) {
                bar(s.mine, of: top, CompareColor.a)
                bar(s.theirs, of: top, CompareColor.b)
            }
        }
    }

    private func bar(_ value: Int, of top: Int, _ color: Color) -> some View {
        let fraction = top > 0 ? CGFloat(value) / CGFloat(top) : 0
        return HStack(spacing: 6) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Forge.ink0.opacity(0.06))
                    if value > 0 { Capsule().fill(color).frame(width: max(4, g.size.width * fraction)) }
                }
            }
            .frame(height: 5)
            Text(value.formatted()).font(ThermoFont.mono(11, weight: .bold)).foregroundColor(color)
                .lineLimit(1).frame(width: 46, alignment: .trailing)
        }
    }
}
