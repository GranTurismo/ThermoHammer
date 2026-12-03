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
        let accent = DS.amber
        return shell(accent) {
            HStack(spacing: 8) {
                Eyebrow("Stress test · update detected", color: accent)
                Spacer()
                Button("Not now", action: onDismiss)
                    .font(ThermoFont.display(13, weight: .bold)).foregroundColor(Forge.ink1)
                    .frame(minHeight: 44)
            }
            .padding(.vertical, -10)
            HStack(alignment: .center) {
                osColumn("WAS", name: osName(p.last.osVersion), detail: osDetail(p.last.osBuild), alignment: .leading)
                Spacer(minLength: 6)
                Image(systemName: "arrow.right").font(.system(size: 15, weight: .semibold)).foregroundColor(Forge.ink2)
                Spacer(minLength: 6)
                osColumn("NOW", name: osName(p.nowOsVersion), detail: osDetail(p.nowOsBuild), alignment: .trailing)
            }
            Text(String(format: "Your last test: %.1f%% · %@ · %@", p.last.capacity,
                        settingsLabel(p.last), dateLabel(p.last.timestamp)))
                .font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0)
                .fixedSize(horizontal: false, vertical: true)
            Text("Run the same test again to see whether this update changed how your \(ShareService.noun) holds up under load.")
                .dsBody(13)
            actionButton("Run the same test", accent) { onRetest(p.last) }
        }
    }

    // MARK: result

    private func comparisonCard(_ c: UpdateImpact.Comparison) -> some View {
        let tint = verdictColor(c.verdict)
        return shell(tint) {
            HStack {
                Eyebrow("Stress test · update impact", color: tint)
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundColor(Forge.ink1)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Dismiss")
            }
            .padding(.vertical, -10)
            HStack(alignment: .center) {
                sideColumn("BEFORE", c.before, alignment: .leading)
                Spacer(minLength: 6)
                Image(systemName: "arrow.right").font(.system(size: 15, weight: .semibold)).foregroundColor(Forge.ink2)
                Spacer(minLength: 6)
                sideColumn("AFTER", c.after, alignment: .trailing)
            }
            HStack(alignment: .lastTextBaseline, spacing: 10) {
                Text(signed(c.deltaPts) + " pts")
                    .font(ThermoFont.mono(28, weight: .bold)).foregroundColor(tint)
                Text(verdictText(c.verdict)).font(ThermoFont.display(13, weight: .bold)).foregroundColor(tint)
            }
            Text(c.verdict == .noClearChange
                 ? String(format: "Within normal run-to-run variation (±%.0f pts). Nothing here shows the update changed your phone.", c.thresholdPts)
                 : String(format: "Bigger than normal run-to-run variation (±%.0f pts) for this phone and test.", c.thresholdPts))
                .dsBody(13)
            Text("Same phone, same settings, clean runs only. This shows what changed after the update — " +
                 "not what caused it. Room temperature, case and battery level still matter.")
                .dsBody(12, color: Forge.ink2)
            if c.weak {
                Text("Based on \(runs(c.before.runs.count)) before and \(runs(c.after.runs.count)) after — run again to confirm.")
                    .dsBody(13, color: DS.amber)
                actionButton("Run again to confirm", tint) { onRetest(c.before.latest) }
            }
        }
    }

    // MARK: pieces

    private func shell<Content: View>(_ accent: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .dsCard(padding: 18, fill: accent.opacity(0.05), border: accent.opacity(0.35))
    }

    private func osColumn(_ tag: String, name: String, detail: String, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Eyebrow(tag)
            Text(name).font(ThermoFont.mono(14, weight: .bold)).foregroundColor(Forge.ink0)
            if !detail.isEmpty {
                Text(detail).font(ThermoFont.mono(11)).foregroundColor(Forge.ink1)
            }
        }
    }

    private func sideColumn(_ tag: String, _ side: UpdateImpact.Side, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Eyebrow(tag)
            Text(String(format: "%.1f%%", side.median))
                .font(ThermoFont.mono(20, weight: .bold)).foregroundColor(Forge.ink0)
            Text(osName(side.latest.osVersion)).font(ThermoFont.mono(12, weight: .bold)).foregroundColor(Forge.ink0)
            let d = osDetail(side.latest.osBuild)
            if !d.isEmpty { Text(d).font(ThermoFont.mono(11)).foregroundColor(Forge.ink1) }
            Text(side.runs.count == 1 ? "1 run" : "median of \(side.runs.count) runs")
                .font(ThermoFont.mono(11)).foregroundColor(Forge.ink2)
        }
    }

    private func actionButton(_ text: String, _ accent: Color, action: @escaping () -> Void) -> some View {
        Button(text, action: action)
            .buttonStyle(SecondaryButtonStyle(height: 48, color: accent, radius: 14, fontSize: 15))
    }

    // MARK: formatting

    private func verdictColor(_ v: UpdateImpact.Verdict) -> Color {
        switch v {
        case .slower:        return DS.amber
        case .faster:        return Forge.phaseMeasured
        case .noClearChange: return Forge.ink1
        }
    }

    private func verdictText(_ v: UpdateImpact.Verdict) -> String {
        switch v {
        case .slower:        return "lower after the update"
        case .faster:        return "higher after the update"
        case .noClearChange: return "no clear change"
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
