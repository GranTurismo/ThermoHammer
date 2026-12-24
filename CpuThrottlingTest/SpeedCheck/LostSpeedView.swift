import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// FIND MY LOST SPEED (iOS) — intro → a 30-second check → what's holding the
// phone back → "I changed it — check again" → before and after, side by side.
// iOS has no settings deep link for any of it: the steps are text.
// ─────────────────────────────────────────────────────────────────────────────

struct LostSpeedView: View {
    let onClose: () -> Void
    @ObservedObject private var runner = SpeedCheckRunner.shared
    @ObservedObject private var stress = StressEngine.shared
    @ObservedObject private var bench = BenchmarkEngine.shared

    private var noun: String { DS.deviceNoun }
    /// Never alongside a benchmark or a stress run: they'd measure each other.
    private var busy: Bool { stress.isRunning || bench.isRunning }

    /// The last benchmark's Phone Health, when it found this model slower than its median.
    private var healthNote: SpeedCheck.HealthNote? {
        guard let memo = PhoneHealthMemo.last, memo.slower, memo.model == LeaderboardService.shared.getDeviceModelName() else { return nil }
        return SpeedCheck.HealthNote(percentBelow: max(0, 100 - memo.percent), model: memo.model)
    }

    private func close() {
        if runner.running { runner.cancel("The check was stopped.") }
        onClose()
    }

    var body: some View {
        KitScreen(title: runner.running || runner.first != nil ? "Find my lost speed" : "", closes: true, onClose: close) {
            actions
        } content: {
            if runner.running {
                running
            } else if let a = runner.first, let b = runner.second {
                comparison(a, b)
            } else if let a = runner.first {
                diagnosis(a)
            } else {
                intro
            }
        }
        .background(Button("", action: close).keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true))
        .onAppear { runner.dropStale() }
    }

    // MARK: states

    /// The bottom bar of each state: one main action, the second ones under it.
    @ViewBuilder private var actions: some View {
        if runner.running {
            Button("Stop") { runner.cancel("The check was stopped.") }.buttonStyle(SecondaryButtonStyle(height: 60))
        } else if runner.first != nil, runner.second != nil {
            Button("Done") {
                runner.reset()
                onClose()
            }
            .buttonStyle(PrimaryButtonStyle())
        } else if let m = runner.first {
            if SpeedCheck.diagnose(m, mac: LeaderboardService.isMac, noun: noun, health: healthNote).foundCause {
                Button("I changed it, check again") { runner.start(again: true) }.buttonStyle(PrimaryButtonStyle()).disabled(busy)
                ButtonPair {
                    Button("Start over") { runner.start(again: false) }.buttonStyle(QuietButtonStyle(height: 48, fills: true)).disabled(busy)
                } second: {
                    Button("Done", action: onClose).buttonStyle(QuietButtonStyle(height: 48, fills: true))
                }
            } else {
                // nothing to change: no before/after, just done — or a fresh check
                Button("Done", action: onClose).buttonStyle(PrimaryButtonStyle())
                Button("Check again") { runner.start(again: false) }.buttonStyle(QuietButtonStyle(height: 48)).disabled(busy)
            }
        } else {
            Button("Start 30-second check") { runner.start(again: false) }.buttonStyle(PrimaryButtonStyle()).disabled(busy)
        }
    }

    @ViewBuilder private var intro: some View {
        VStack(spacing: 10) {
            IconCircle(systemName: "bolt", color: DS.amber, size: 72).padding(.bottom, 6)
            ScreenTitle("Find my lost speed", size: 30)
            Text("Is your \(noun) slower than it should be? We check how fast it really runs, then show what holds it back and what to change.")
                .dsBody(17)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.bottom, 6)
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow("What it can find").padding(.bottom, 6)
            find("battery.25", DS.amber, "Low Power Mode", "It saves battery by slowing the \(noun) down")
            RowDivider(inset: 0)
            find("flame", DS.ember, "Heat", "A hot \(noun) slows itself down to cool off")
            RowDivider(inset: 0)
            find("square.stack", Forge.ink1, "Other apps", "Work in the background takes its share")
        }
        .dsCard()
        VStack(spacing: 8) {
            Text("Takes 30 seconds. Keep the app open.").dsBody(15)
            stoppedNote
            if busy { busyNote }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private func find(_ symbol: String, _ color: Color, _ title: String, _ text: String) -> some View {
        HStack(spacing: 14) {
            IconCircle(systemName: symbol, color: color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).dsTitle(17)
                Text(text).dsBody(15)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var running: some View {
        VStack(alignment: .leading, spacing: 4) {
            Eyebrow(runner.again ? "Second check, after your change" : "First check, every core busy")
            Text(rate(runner.live)).font(ThermoFont.display(52, weight: .semibold)).monospacedDigit().tracking(-1.6).foregroundColor(Forge.ink0)
                .lineLimit(1).minimumScaleFactor(0.5)
            Text("work units a second").dsBody(17)
        }
        .padding(.horizontal, 4)
        VStack(alignment: .leading, spacing: 10) {
            PlainBar(fraction: runner.elapsed / Double(SpeedCheck.seconds)).frame(height: 10)
            Text("\(max(0, SpeedCheck.seconds - Int(runner.elapsed))) seconds left. Keep the app open.").dsBody(15)
        }
        .padding(.horizontal, 4)
        VStack(alignment: .leading, spacing: 14) {
            Text("Speed, second by second").dsTitle(17)
            Sparkline(values: runner.perSecond, slots: SpeedCheck.seconds)
                .stroke(DS.mint, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                .frame(height: 110)
                .accessibilityHidden(true)
        }
        .dsCard()
    }

    @ViewBuilder private func diagnosis(_ m: SpeedCheck.Measurement) -> some View {
        let d = SpeedCheck.diagnose(m, mac: LeaderboardService.isMac, noun: noun, health: healthNote)
        let kept = Int((min(1, max(0, 1 - m.drop)) * 100).rounded())
        ScreenTitle(d.foundCause ? "Something is holding your \(noun) back" : "Nothing is holding your \(noun) back", size: 30)
            .padding(.horizontal, 4)
        VStack(alignment: .leading, spacing: 10) {
            Text("\(kept)% of its first speed kept").dsTitle(17, color: m.drop >= SpeedCheck.dropThreshold ? DS.amber : Forge.ink0)
                .fixedSize(horizontal: false, vertical: true)
            bar("First seconds", m.burst, top: max(m.burst, m.sustained, 1), color: Forge.ink1)
            bar("Last seconds", m.sustained, top: max(m.burst, m.sustained, 1), color: DS.mint)
            Text("Work units a second").dsBody(14)
        }
        .dsCard()
        ForEach(Array(d.findings.enumerated()), id: \.offset) { _, f in
            let color = f.cause == .nothingFound ? DS.teal : f.cause == .heat ? DS.ember : DS.amber
            HStack(alignment: .top, spacing: 14) {
                IconCircle(systemName: f.cause == .nothingFound ? "checkmark" : f.cause == .heat ? "flame" : "exclamationmark", color: color)
                VStack(alignment: .leading, spacing: 6) {
                    Text(f.title).dsTitle(17).fixedSize(horizontal: false, vertical: true)
                    Text(f.text).dsBody(15)
                    if let s = f.steps { Text(s).dsTitle(15).fixedSize(horizontal: false, vertical: true) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .dsCard()
        }
        VStack(alignment: .leading, spacing: 8) {
            if let note = d.note { Text(note).dsBody(15) }
            if d.foundCause {
                Text("Change the setting, come back, and check again. This check is kept for an hour.").dsBody(15)
            }
            stoppedNote
            if busy { busyNote }
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder private func comparison(_ a: SpeedCheck.Measurement, _ b: SpeedCheck.Measurement) -> some View {
        let c = SpeedCheck.compare(before: a, after: b, noun: noun)
        let color = c.verdict == .faster ? DS.teal : c.verdict == .slower ? DS.amber : Forge.ink1
        let top = max(1, [a.burst, a.sustained, b.burst, b.sustained].max() ?? 1)
        VStack(alignment: .leading, spacing: 10) {
            StatusPill(c.verdict == .faster ? "Faster" : c.verdict == .slower ? "Slower" : "About the same", color: color)
            ScreenTitle(c.title, size: 30)
            Text(c.text).dsBody(17)
        }
        .padding(.horizontal, 4)
        TileRow {
            runColumn("Before", a, top: top)
            runColumn("After", b, top: top)
        }
        Text("Work units a second").dsBody(14).padding(.horizontal, 4)
    }

    // MARK: pieces

    private func runColumn(_ tag: String, _ m: SpeedCheck.Measurement, top: Double) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tag).dsTitle(17)
            bar("First seconds", m.burst, top: top, color: Forge.ink1)
            bar("Last seconds", m.sustained, top: top, color: DS.mint)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .softCard(radius: DS.tileRadius)
    }

    private func bar(_ label: String, _ v: Double, top: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            WrapLayout(spacing: 8, lineSpacing: 0) {
                Text(label).dsBody(14)
                Text(rate(v)).dsNumber(15, weight: .semibold)
            }
            PlainBar(fraction: v / top, color: color).frame(height: 8)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var stoppedNote: some View {
        if let s = runner.stopped { Text(s).dsBody(15, color: DS.amber) }
    }

    private var busyNote: some View {
        Text("A test is running. The check can start when it's done.").dsBody(15, color: DS.amber)
    }

    private func rate(_ v: Double) -> String {
        v > 0 ? ThermoNumber.grouped(v, fraction: v < 100 ? 1 : 0) : "—"
    }
}

/** The check's seconds so far, across the 30 it will have; scaled to its own peak. */
struct Sparkline: Shape {
    let values: [Double]
    let slots: Int

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard values.count >= 2, slots > 1, let top = values.max(), top > 0 else { return p }
        for (i, v) in values.enumerated() {
            let pt = CGPoint(x: rect.minX + rect.width * CGFloat(i) / CGFloat(slots - 1),
                             y: rect.maxY - rect.height * CGFloat(v / (top * 1.1)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}
