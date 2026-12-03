import SwiftUI
import UIKit

// ─────────────────────────────────────────────────────────────────────────────
// FORGE OVERLAYS — preflight checklist · verdict seal · abort · connection
// ─────────────────────────────────────────────────────────────────────────────

// MARK: - Shared glass card shell

struct ForgeCard<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        content()
            .padding(20)
            .background(Forge.raised)
            .cornerRadius(16)
            .cornerTicks(color: Forge.ink2.opacity(0.8))
            .shadow(color: .black.opacity(0.6), radius: 24)
    }
}

struct ForgeOverlayScrim<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        ZStack {
            Color.black.opacity(0.72).ignoresSafeArea()
            content()
                .frame(maxWidth: Forge.columnWidth - 40)       // a card, not a banner, on a wide window
        }
        .transition(.opacity)
    }
}

// MARK: - Abort / offline / banner overlays

struct AbortOverlay: View {
    let elapsed: TimeInterval
    let onDismiss: () -> Void
    var body: some View {
        ForgeOverlayScrim {
            ForgeCard {
                VStack(spacing: 12) {
                    Engraved(text: "RUN ABORTED", color: Ramp.at(0.5), size: 11)
                    Text(String(format: "%d:%02d recorded", Int(elapsed) / 60, Int(elapsed) % 60))
                        .font(ThermoFont.display(22, weight: .bold))
                        .foregroundColor(Forge.ink0)
                    Engraved(text: "partial data is kept but flagged SHORT RUN", size: 8)
                    Button(action: onDismiss) {
                        Text("DISMISS").font(ThermoFont.mono(10, weight: .bold))
                            .foregroundColor(Forge.ink1)
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                            .background(Forge.interact).cornerRadius(10)
                    }
                }
            }
            .frame(width: 280)
        }
    }
}

struct ConnectionOverlay: View {
    let onRetry: () -> Void
    let onDismiss: () -> Void
    var body: some View {
        ForgeOverlayScrim {
            ForgeCard {
                VStack(spacing: 12) {
                    Engraved(text: "NO INTERNET CONNECTION", color: Ramp.at(0.5), size: 11)
                    Text("Turn on Wi-Fi or mobile data to submit this result. Until then it's saved on this device — submit it from the leaderboard when you're online.")
                        .font(ThermoFont.mono(8)).foregroundColor(Forge.ink1)
                        .multilineTextAlignment(.center)
                    HStack(spacing: 10) {
                        Button(action: onDismiss) {
                            Text("LATER").font(ThermoFont.mono(10, weight: .bold))
                                .foregroundColor(Forge.ink1)
                                .frame(maxWidth: .infinity).padding(.vertical, 10)
                                .background(Forge.interact).cornerRadius(10)
                        }
                        Button(action: onRetry) {
                            Text("RETRY").font(ThermoFont.mono(10, weight: .black))
                                .foregroundColor(Forge.bg)
                                .frame(maxWidth: .infinity).padding(.vertical, 10)
                                .background(Forge.phaseMeasured).cornerRadius(10)
                        }
                    }
                }
            }
            .frame(width: 300)
        }
    }
}
