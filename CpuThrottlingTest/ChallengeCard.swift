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
        if !expanded {
            HomeBanner(symbol: "flag.2.crossed", color: DS.teal,
                       title: "A friend challenged you",
                       sub: challenge.opponent.map { "\($0.deviceModel) · \(DS.points($0.totalScore)) points" } ?? "Take the speed test to answer",
                       actionTitle: "Take it", onAction: onTake, onDismiss: onDismiss,
                       openHint: "Shows the whole challenge") {
                withAnimation(.easeOut(duration: 0.2)) { expanded = true }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    ShowLess(title: "Challenge") { withAnimation(.easeOut(duration: 0.2)) { expanded = false } }
                    Spacer()
                    TextLink("Not now", color: Forge.ink1, chevron: false, action: onDismiss)
                }
                .padding(.vertical, -10)
                Text(challenge.opponent.map { Challenge.cardText(opponent: $0.deviceModel, total: DS.points($0.totalScore), noun: DS.deviceNoun) }
                     ?? Challenge.friendText)
                    .dsTitle(18).fixedSize(horizontal: false, vertical: true)
                Text("Only a run you finish from now on answers it.").dsBody(15)
                Button("Take the challenge", action: onTake).buttonStyle(SecondaryButtonStyle()).padding(.top, 4)
            }
            .dsCard()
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
        if !expanded {
            HomeBanner(symbol: "flag.checkered", color: DS.teal,
                       title: more > 0 ? "Challenge answered · +\(more) more" : "Challenge answered",
                       sub: answer.text,
                       actionTitle: "See duel", onAction: seeDuel, dismissLabel: "Dismiss", onDismiss: onOK,
                       openHint: "Shows the whole answer") {
                withAnimation(.easeOut(duration: 0.2)) { expanded = true }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    ShowLess(title: "Challenge answered") { withAnimation(.easeOut(duration: 0.2)) { expanded = false } }
                    Spacer()
                    if more > 0 { ConditionChip(text: "+\(more) more") }
                }
                .padding(.vertical, -10)
                Text(answer.text).dsTitle(18).fixedSize(horizontal: false, vertical: true)
                ButtonPair {
                    Button("OK", action: onOK).buttonStyle(SecondaryButtonStyle(fills: true))
                } second: {
                    Button("See the duel", action: seeDuel).buttonStyle(SecondaryButtonStyle(color: DS.teal, fills: true))
                }
                .padding(.top, 4)
            }
            .dsCard()
        }
    }
}

/** The full card's small label, which folds it back into its banner. */
private struct ShowLess: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Eyebrow(title, color: DS.teal)
                Image(systemName: "chevron.up").font(.system(size: 11, weight: .semibold)).foregroundColor(DS.teal)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), show less")
    }
}
