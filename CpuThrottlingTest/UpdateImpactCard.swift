import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// UPDATE IMPACT CARD (iOS)
//
//   The phone compared with ITSELF across an OS update. Two states:
//     PROMPT — the OS changed and there is no usable test since: offer to repeat the old one
//     RESULT — before → after, medians of like-for-like clean runs, with a verdict that
//              only appears when the change is bigger than normal run-to-run noise
//   Wording is deliberately temporal ("after update"), never causal.
// ─────────────────────────────────────────────────────────────────────────────

struct UpdateImpactCard: View {
    let insight: UpdateImpact.Insight
    let onRetest: (RunRecord) -> Void
    let onDismiss: () -> Void

    var body: some View {
        switch insight {
        case .prompt(let p):     promptCard(p)
        case .comparison(let c): comparisonCard(c)
        }
    }

    // MARK: prompt

    private func promptCard(_ p: UpdateImpact.Prompt) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            heading("\(osName(p.nowOsVersion)) is new since your heat test")
            HStack(alignment: .center, spacing: 10) {
                osColumn("Before", name: osName(p.last.osVersion), detail: osDetail(p.last.osBuild), alignment: .leading)
                arrow
                osColumn("Now", name: osName(p.nowOsVersion), detail: osDetail(p.nowOsBuild), alignment: .trailing)
            }
            .padding(.vertical, 4)
            Text(String(format: "Your last heat test kept %.1f%% of its speed · %@ · %@", p.last.capacity,
                        settingsLabel(p.last), dateLabel(p.last.timestamp)))
                .dsTitle(15).fixedSize(horizontal: false, vertical: true)
            Text("Run the same test again to see whether this update changed how your \(DS.deviceNoun) holds up when it's hot.")
                .dsBody(15)
            Button("Run the same test") { onRetest(p.last) }.buttonStyle(SmallButtonStyle(color: DS.amber)).padding(.top, 2)
        }
        .dsCard()
    }

    // MARK: result

    private func comparisonCard(_ c: UpdateImpact.Comparison) -> some View {
        let tint = verdictColor(c.verdict)
        return VStack(alignment: .leading, spacing: 10) {
            heading("Heat test before and after the update")
            HStack(alignment: .center, spacing: 10) {
                sideColumn("Before", c.before, alignment: .leading)
                arrow
                sideColumn("After", c.after, alignment: .trailing)
            }
            .padding(.vertical, 4)
            StatusPill(c.verdict == .noClearChange ? verdictText(c.verdict) : "\(signed(c.deltaPts)) points, \(verdictText(c.verdict))", color: tint)
            Text(c.verdict == .noClearChange
                 ? String(format: "Runs always differ a little (±%.0f points). Nothing here shows the update changed your \(DS.deviceNoun).", c.thresholdPts)
                 : String(format: "More than runs normally differ (±%.0f points) on this \(DS.deviceNoun) and test.", c.thresholdPts))
                .dsBody(15)
            Text("Same \(DS.deviceNoun), same settings, clean runs only. This shows what changed after the update, " +
                 "not what caused it: room temperature, a case and the battery level still matter.")
                .dsBody(14, color: Forge.ink2)
            if c.weak {
                Text("Based on \(runs(c.before.runs.count)) before and \(runs(c.after.runs.count)) after. Run it again to be sure.")
                    .dsBody(15, color: DS.amber)
                Button("Run it again") { onRetest(c.before.latest) }.buttonStyle(SmallButtonStyle(color: tint))
            }
        }
        .dsCard()
    }

    // MARK: pieces

    private func heading(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(text).dsTitle(17).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            Button(action: onDismiss) {
                Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).foregroundColor(Forge.ink2)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
            .padding(.vertical, -11).padding(.trailing, -12)
        }
    }

    private var arrow: some View {
        Image(systemName: "arrow.right").font(.system(size: 15, weight: .semibold)).foregroundColor(Forge.ink2).accessibilityHidden(true)
    }

    private func osColumn(_ tag: String, name: String, detail: String, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Eyebrow(tag)
            Text(name).dsTitle(17)
            if !detail.isEmpty { Text(detail).dsBody(14) }
        }
        .multilineTextAlignment(alignment == .leading ? .leading : .trailing)
        .frame(maxWidth: .infinity, alignment: alignment == .leading ? .leading : .trailing)
    }

    private func sideColumn(_ tag: String, _ side: UpdateImpact.Side, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Eyebrow(tag)
            Text(String(format: "%.1f%%", side.median)).font(ThermoFont.display(24, weight: .semibold)).foregroundColor(Forge.ink0)
            Text(osName(side.latest.osVersion)).dsBody(14)
            let d = osDetail(side.latest.osBuild)
            if !d.isEmpty { Text(d).dsBody(14) }
            Text(side.runs.count == 1 ? "1 run" : "middle of \(side.runs.count) runs").dsBody(14)
        }
        .multilineTextAlignment(alignment == .leading ? .leading : .trailing)
        .frame(maxWidth: .infinity, alignment: alignment == .leading ? .leading : .trailing)
    }

    // MARK: formatting

    private func verdictColor(_ v: UpdateImpact.Verdict) -> Color {
        switch v {
        case .slower:        return DS.amber
        case .faster:        return DS.teal
        case .noClearChange: return Forge.ink1
        }
    }

    private func verdictText(_ v: UpdateImpact.Verdict) -> String {
        switch v {
        case .slower:        return "less speed kept"
        case .faster:        return "more speed kept"
        case .noClearChange: return "No clear change"
        }
    }

    /// Proper minus sign; an exact zero stays unsigned.
    private func signed(_ v: Double) -> String {
        if v > 0.05 { return String(format: "+%.1f", v) }
        if v < -0.05 { return String(format: "−%.1f", -v) }
        return "0.0"
    }

    private func runs(_ n: Int) -> String { n == 1 ? "1 run" : "\(n) runs" }
    private func osName(_ version: String) -> String { LeaderboardService.osLabel(LeaderboardService.osPlatform, version) }
    private func osDetail(_ build: String?) -> String {
        guard let b = build, !b.isEmpty else { return "" }
        return "build \(b)"
    }

    private func settingsLabel(_ r: RunRecord) -> String {
        let dur: String = { switch r.durationType { case 0: return "5 min"; case 1: return "15 min"; case 2: return "30 min"; default: return "?" } }()
        return "\(dur) · \(r.threadingType == 0 ? "one thread" : "all cores")"
    }

    private func dateLabel(_ ts: Double) -> String {
        let f = DateFormatter()
        f.dateFormat = "d MMM"
        return f.string(from: Date(timeIntervalSince1970: ts))
    }
}
