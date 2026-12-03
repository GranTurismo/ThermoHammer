import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// CHALLENGE CARDS (iOS) — on Home, next to the update banner: CHALLENGE while one
// is pending ("Take it" starts the benchmark like the normal button), and
// CHALLENGE ANSWERED when someone took one of this device's (the server's line,
// as given). Each shows as a compact banner; tapping it opens the full card.
// ─────────────────────────────────────────────────────────────────────────────

struct ChallengeCard: View {
    let challenge: PendingChallenge
    let onTake: () -> Void
    let onDismiss: () -> Void
    @State private var expanded = false

    var body: some View {
        let accent = CompareColor.b     // the challenger's colour, as in the duel
        if !expanded {
            HomeBanner(symbol: "flag.2.crossed", color: accent,
                       title: challenge.opponent.map { "\($0.deviceModel) scored \($0.totalScore.formatted())" } ?? "A friend challenged you",
                       sub: challenge.opponent == nil ? "Run the benchmark to answer" : "Can your \(ShareService.noun) beat it?",
                       actionTitle: "Take it", onAction: onTake, onDismiss: onDismiss,
                       openHint: "Shows the whole challenge") {
                withAnimation(.easeOut(duration: 0.2)) { expanded = true }
            }
        } else {
        ChallengeShell(accent: accent) {
            HStack(spacing: 8) {
                ShowLess(title: "Challenge", color: accent) { withAnimation(.easeOut(duration: 0.2)) { expanded = false } }
                Spacer()
                Button("Not now", action: onDismiss)
                    .font(ThermoFont.display(13, weight: .bold)).foregroundColor(Forge.ink1)
                    .frame(minHeight: 44)
            }
            .padding(.vertical, -10)
            Text(challenge.opponent.map { Challenge.cardText(opponent: $0.deviceModel, total: $0.totalScore.formatted(), noun: ShareService.noun) }
                 ?? Challenge.friendText)
                .font(ThermoFont.display(17, weight: .bold)).foregroundColor(Forge.ink0)
                .fixedSize(horizontal: false, vertical: true)
            Text("Only a run you finish from now on answers it.").dsBody(13, color: Forge.ink2)
            Button("Take the challenge", action: onTake)
                .buttonStyle(SecondaryButtonStyle(height: 48, color: accent, radius: 14, fontSize: 15))
        }
        }
    }
}

struct ChallengeAnsweredCard: View {
    let answer: ChallengeAnswer
    let more: Int                   // further unseen answers after this one
    let onOK: () -> Void
    @Environment(\.openURL) private var openURL
    @State private var expanded = false

    private func seeDuel() {
        if let url = URL(string: ShareLinks.run(answer.answer.id)) { openURL(url) }
    }

    var body: some View {
        let accent = Forge.phaseMeasured
        if !expanded {
            HomeBanner(symbol: "flag.checkered", color: accent,
                       title: more > 0 ? "Challenge answered · +\(more) more" : "Challenge answered",
                       sub: answer.text,
                       actionTitle: "See duel", onAction: seeDuel, dismissLabel: "Dismiss", onDismiss: onOK,
                       openHint: "Shows the whole answer") {
                withAnimation(.easeOut(duration: 0.2)) { expanded = true }
            }
        } else {
        ChallengeShell(accent: accent) {
            HStack(spacing: 8) {
                ShowLess(title: "Challenge answered", color: accent) { withAnimation(.easeOut(duration: 0.2)) { expanded = false } }
                Spacer()
                if more > 0 { Text("+\(more) more").font(ThermoFont.mono(11, weight: .medium)).foregroundColor(Forge.ink1) }
            }
            .padding(.vertical, -10)
            Text(answer.text)
                .font(ThermoFont.display(17, weight: .bold)).foregroundColor(Forge.ink0)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button("See the duel", action: seeDuel)
                    .buttonStyle(SecondaryButtonStyle(height: 48, color: accent, radius: 14, fontSize: 15))
                Button("OK", action: onOK)
                    .buttonStyle(SecondaryButtonStyle(height: 48, radius: 14, fontSize: 15))
                    .frame(width: 96)
            }
        }
        }
    }
}

/** The full card's eyebrow, which folds it back into its banner. */
private struct ShowLess: View {
    let title: String
    let color: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Eyebrow(title, color: color)
                Image(systemName: "chevron.up").font(.system(size: 10, weight: .bold)).foregroundColor(color)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), show less")
    }
}

/** The cards on Home: surface, radius 18, a tinted outline in the card's colour. */
private struct ChallengeShell<Content: View>: View {
    let accent: Color
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .dsCard(padding: 18, fill: accent.opacity(0.05), border: accent.opacity(0.35))
    }
}
