import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// BENCHMARK UPDATE BANNER (iOS) — Home's compact update row (Main.dc.html):
// "{OS} {version} is new" with Re-test while there is no run on the new version,
// then "{OS} {version}: 5% slower" once there is. Tapping it opens My phone,
// which keeps the full story ("What iOS X changed", or the update and Re-test).
// ─────────────────────────────────────────────────────────────────────────────

struct BenchmarkUpdateCard: View {
    let insight: BenchmarkUpdateImpact.Insight
    let onRun: () -> Void
    let onDismiss: () -> Void
    let onOpen: () -> Void          // My phone: the full update details

    private var os: String { LeaderboardService.isMac ? "macOS" : "iOS" }

    var body: some View {
        switch insight {
        case .prompt(let p):
            HomeBanner(symbol: "arrow.triangle.2.circlepath", color: DS.amber,
                       title: "\(os) \(p.nowOsVersion) is new",
                       sub: "Since your last test",
                       actionTitle: "Re-test", onAction: onRun, onDismiss: onDismiss,
                       openHint: "Opens My \(DS.deviceNoun) with the details", onOpen: onOpen)
        case .comparison(let c):
            let version = c.after.latest.osVersion ?? ""
            let pct = Int((abs(c.delta) * 100).rounded())
            HomeBanner(symbol: "arrow.triangle.2.circlepath",
                       color: c.verdict == .slower ? DS.amber : c.verdict == .faster ? DS.teal : Forge.ink1,
                       title: c.verdict == .noClearChange ? "\(os) \(version): no clear change"
                            : "\(os) \(version): \(pct)% \(c.verdict == .slower ? "slower" : "faster")",
                       sub: "Than before the update",
                       actionTitle: "Re-test", onAction: onRun, onDismiss: onDismiss,
                       openHint: "Opens My \(DS.deviceNoun) with the details", onOpen: onOpen)
        }
    }
}

/** Which benchmark update cards were dismissed (per OS transition, per result), on this device only. */
final class BenchmarkUpdateDismissals: ObservableObject {
    static let shared = BenchmarkUpdateDismissals()
    @Published private(set) var keys: Set<String>
    private static let key = "benchmarkUpdateImpact.dismissed"

    private init() { keys = Set(UserDefaults.standard.stringArray(forKey: Self.key) ?? []) }

    func dismiss(_ insight: BenchmarkUpdateImpact.Insight) {
        keys.insert(insight.dismissKey)
        UserDefaults.standard.set(Array(keys.suffix(50)), forKey: Self.key)
    }
}
