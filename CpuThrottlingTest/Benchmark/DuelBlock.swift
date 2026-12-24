import SwiftUI
import UIKit

/**
 A benchmark that answered a challenge, on its result: the server's headline and detail (as given), then the five sections
 as this run's bar against the challenger's — each pair scaled to the larger of the two, this device in green and theirs in
 grey — and Send it back. Every bar carries its number, so colour never stands alone.
 */
struct DuelBlock: View {
    let duel: ChallengeDuel
    let onSend: (UIView?) -> Void
    /// The numbers' column, as wide as "10 412" at any text size, so every bar is equally long.
    @ScaledMetric(relativeTo: .body) private var numbers: CGFloat = 54

    private static let you = DS.mint, them = Forge.ink1

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow("Challenge")
            Text(duel.headline).dsH1(22)
            Text(duel.detail).dsBody(15)
            WrapLayout(spacing: 16, lineSpacing: 6) {
                legend("You", Self.you)
                legend(duel.opponent.deviceModel, Self.them)
            }
            VStack(spacing: 2) { ForEach(duel.sections, id: \.key) { row($0) } }
            AnchoredButton(action: onSend) { Text("Send it back") }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 4)
        }
        .dsCard()
    }

    private func legend(_ name: String, _ color: Color) -> some View {
        HStack(spacing: 6) {
            SectionDot(color: color)
            Text(name).dsBody(14)
        }
        .accessibilityElement(children: .combine)
    }

    private func row(_ s: DuelSection) -> some View {
        let top = max(s.mine, s.theirs)
        let name = DS.sectionKeys.contains(s.key) ? DS.sectionName(s.key) : s.title
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text(name).dsTitle(15).fixedSize(horizontal: false, vertical: true)
                PlainBar(fraction: top > 0 ? Double(s.mine) / Double(top) : 0, color: Self.you).frame(height: 6)
                PlainBar(fraction: top > 0 ? Double(s.theirs) / Double(top) : 0, color: Self.them).frame(height: 6)
            }
            VStack(alignment: .trailing, spacing: 0) {
                Text(DS.points(s.mine)).dsNumber(15, weight: .semibold)
                Text(DS.points(s.theirs)).dsNumber(15, color: Forge.ink1)
            }
            .fixedSize()
            .frame(minWidth: numbers, alignment: .trailing)
        }
        .padding(.vertical, 5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name): you \(s.mine), \(duel.opponent.deviceModel) \(s.theirs)")
    }
}
