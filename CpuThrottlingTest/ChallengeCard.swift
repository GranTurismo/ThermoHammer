import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// CHALLENGE CARDS (iOS) — on the start screen, where the update cards show:
// CHALLENGE while one is pending (TAKE THE CHALLENGE starts the benchmark like
// the normal button), and CHALLENGE ANSWERED when someone took one of this
// device's (the server's line, as given). The same cards as Android and Windows.
// ─────────────────────────────────────────────────────────────────────────────

struct ChallengeCard: View {
    let challenge: PendingChallenge
    let onTake: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        let accent = CompareColor.b     // the challenger's colour, as in the duel
        ChallengeShell(accent: accent) {
            HStack(spacing: 8) {
                StatusLED(color: accent)
                Engraved(text: "CHALLENGE", color: accent, size: 10)
                Spacer()
                Button(action: onDismiss) { Engraved(text: "NOT NOW", size: 7.5) }
                    .padding(.horizontal, 6).padding(.vertical, 4)
            }
            Text(challenge.opponent.map { Challenge.cardText(opponent: $0.deviceModel, total: $0.totalScore.formatted(), noun: ShareService.noun) }
                 ?? Challenge.friendText)
                .font(ThermoFont.mono(9.5)).foregroundColor(Forge.ink0)
                .fixedSize(horizontal: false, vertical: true)
            ChallengeButton(text: "TAKE THE CHALLENGE", accent: accent, action: onTake)
        }
    }
}

struct ChallengeAnsweredCard: View {
    let answer: ChallengeAnswer
    let more: Int                   // further unseen answers after this one
    let onOK: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        let accent = Forge.phaseMeasured
        ChallengeShell(accent: accent) {
            HStack(spacing: 8) {
                StatusLED(color: accent)
                Engraved(text: "CHALLENGE ANSWERED", color: accent, size: 10)
                Spacer()
                if more > 0 { Text("+\(more) more").font(ThermoFont.mono(8, weight: .bold)).foregroundColor(Forge.ink1) }
            }
            Text(answer.text)
                .font(ThermoFont.mono(9.5)).foregroundColor(Forge.ink0)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                // the answering run's page on the site, which shows the duel
                ChallengeButton(text: "SEE THE DUEL", accent: accent) {
                    if let url = URL(string: ShareLinks.run(answer.answer.id)) { openURL(url) }
                }
                Button(action: onOK) {
                    Text("OK").font(ThermoFont.mono(9, weight: .black)).tracking(1.2).foregroundColor(Forge.ink1)
                        .frame(width: 64).padding(.vertical, 12)
                        .background(Forge.interact).cornerRadius(10)
                }
            }
        }
    }
}

/** The update cards' look: a surface with an accent outline and corner ticks. */
private struct ChallengeShell<Content: View>: View {
    let accent: Color
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Forge.surface)
            .cornerRadius(12)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(accent.opacity(0.25), lineWidth: 1))
            .cornerTicks(color: accent.opacity(0.5))
    }
}

/** The update cards' action button: accent text on a tint of it. */
private struct ChallengeButton: View {
    let text: String
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(ThermoFont.mono(9, weight: .black)).tracking(1.2)
                .foregroundColor(accent)
                .frame(maxWidth: .infinity).padding(.vertical, 12)
                .background(accent.opacity(0.10))
                .cornerRadius(10)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(accent.opacity(0.4), lineWidth: 1))
        }
    }
}
