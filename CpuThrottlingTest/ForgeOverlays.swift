import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// The heat test's two end screens: a stopped run, and a finished one with no internet.
// ─────────────────────────────────────────────────────────────────────────────

struct AbortOverlay: View {
    let elapsed: TimeInterval
    let onDismiss: () -> Void
    var body: some View {
        MessageScreen(symbol: "stop.fill", color: Forge.ink1, title: "The heat test stopped",
                      text: "\(StressCurve.mmss(Int(elapsed))) was recorded. It's kept on this \(DS.deviceNoun), marked as a short run.") {
            Button("OK", action: onDismiss).buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
        }
    }
}

struct ConnectionOverlay: View {
    let onRetry: () -> Void
    let onDismiss: () -> Void
    var body: some View {
        MessageScreen(symbol: "checkmark", color: DS.teal, title: "Your heat test is done",
                      text: "You're offline. Turn on Wi-Fi or mobile data now to add it to the rankings, or keep it on this \(DS.deviceNoun) and add it later.") {
            Button("I turned it on", action: onRetry).buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
            Button("Add it later", action: onDismiss).buttonStyle(QuietButtonStyle())
        }
    }
}
