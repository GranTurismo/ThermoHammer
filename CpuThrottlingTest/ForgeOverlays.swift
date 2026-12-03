import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// The stress run's two dialogs: a stopped run, and a submit with no internet.
// ─────────────────────────────────────────────────────────────────────────────

struct AbortOverlay: View {
    let elapsed: TimeInterval
    let onDismiss: () -> Void
    var body: some View {
        DSDialog(title: "Run stopped", tint: DS.amber) {
            Text("\(StressCurve.mmss(Int(elapsed))) was recorded. It's kept on this \(DS.deviceNoun), marked as a short run.")
                .dsBody(15)
                .fixedSize(horizontal: false, vertical: true)
            Button("OK", action: onDismiss).buttonStyle(PrimaryButtonStyle(height: 50))
                .keyboardShortcut(.defaultAction)
                .padding(.top, 4)
        }
    }
}

struct ConnectionOverlay: View {
    let onRetry: () -> Void
    let onDismiss: () -> Void
    var body: some View {
        DSDialog(title: "No internet connection") {
            Text("Turn on Wi-Fi or mobile data to submit this result. Until then it's saved on this \(DS.deviceNoun): submit it from the rankings when you're online.")
                .dsBody(15)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button("Later", action: onDismiss).buttonStyle(SecondaryButtonStyle(height: 50, radius: 14))
                Button("Try again", action: onRetry).buttonStyle(PrimaryButtonStyle(height: 50))
            }
            .padding(.top, 4)
        }
    }
}
