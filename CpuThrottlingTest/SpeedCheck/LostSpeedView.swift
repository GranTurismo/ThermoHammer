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

    private var noun: String { ShareService.noun }
    /// Never alongside a benchmark or a stress run: they'd measure each other.
    private var busy: Bool { stress.isRunning || bench.isRunning }

    /// The last benchmark's Phone Health, when it found this model slower than its median.
    private var healthNote: SpeedCheck.HealthNote? {
        guard let memo = PhoneHealthMemo.last, memo.slower, memo.model == LeaderboardService.shared.getDeviceModelName() else { return nil }
        return SpeedCheck.HealthNote(percentBelow: max(0, 100 - memo.percent), model: memo.model)
    }

    var body: some View {
        ZStack {
            Forge.bg.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenHeader(title: "Find my lost speed", leadingSymbol: "xmark", leadingLabel: "Close") {
                        if runner.running { runner.cancel("The check was stopped.") }
                        onClose()
                    }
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
                .padding(.horizontal, DS.pad).padding(.top, 8).padding(.bottom, 24)
            }
            .frame(maxWidth: Forge.columnWidth)
        }
        .background(Button("") {
            if runner.running { runner.cancel("The check was stopped.") }
            onClose()
        }.keyboardShortcut(.cancelAction).opacity(0))
        .onAppear { runner.dropStale() }
    }

    // MARK: states

    private var intro: some View {
        VStack(alignment: .leading, spacing: 16) {
            ScreenTitle("Is your \(noun) running slower than it should?", size: 26)
            Text("A 30-second check of how fast your \(noun) really runs, then what's slowing it down and what to change.")
                .dsBody(15)
            VStack(alignment: .leading, spacing: 10) {
                step("speedometer", "30 seconds with every core busy")
                step("magnifyingglass", "What's holding it back: heat, Low Power Mode, other apps")
                step("arrow.triangle.2.circlepath", "Change it, check again, see before and after")
            }
            .dsCard(padding: 16)
            stoppedNote
            if busy { busyNote }
            primary("Start the 30-second check") { runner.start(again: false) }.disabled(busy)
        }
    }

    private func step(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            IconCircle(systemName: symbol, color: DS.teal, size: 30)
            Text(text).font(ThermoFont.display(14, weight: .medium)).foregroundColor(Forge.ink0)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var running: some View {
        VStack(alignment: .leading, spacing: 14) {
            Eyebrow(runner.again ? "Check 2 · after your change" : "Check 1 · all cores · 30 s")
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                ThermoNumber.mono(rate(runner.live), size: 44).foregroundColor(Forge.ink0).monospacedDigit()
                Text("work/s").font(ThermoFont.display(15)).foregroundColor(Forge.ink1)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Forge.ink0.opacity(0.07))
                    Capsule().fill(DS.teal)
                        .frame(width: g.size.width * CGFloat(min(1, runner.elapsed / Double(SpeedCheck.seconds))))
                }
            }
            .frame(height: 8)
            Text("\(max(0, SpeedCheck.seconds - Int(runner.elapsed))) s left · every core busy with the speed test's processor work")
                .font(ThermoFont.mono(12)).foregroundColor(Forge.ink2)
            Sparkline(values: runner.perSecond, slots: SpeedCheck.seconds)
                .stroke(DS.teal, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .frame(height: 90)
                .dsCard(padding: 14)
            secondary("Stop") { runner.cancel("The check was stopped.") }
        }
    }

    private func diagnosis(_ m: SpeedCheck.Measurement) -> some View {
        let d = SpeedCheck.diagnose(m, mac: LeaderboardService.isMac, noun: noun, health: healthNote)
        return VStack(alignment: .leading, spacing: 14) {
            numbers(m)
            ForEach(Array(d.findings.enumerated()), id: \.offset) { _, f in
                let color = f.cause == .nothingFound ? DS.teal : f.cause == .heat ? DS.emberText : DS.amber
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        IconCircle(systemName: f.cause == .nothingFound ? "checkmark" : f.cause == .heat ? "flame" : "exclamationmark",
                                   color: color, size: 28)
                        Text(f.title).font(ThermoFont.display(16, weight: .bold)).foregroundColor(Forge.ink0)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(f.text).dsBody(14)
                    if let s = f.steps { Text(s).font(ThermoFont.display(14, weight: .bold)).foregroundColor(Forge.ink0)
                        .fixedSize(horizontal: false, vertical: true) }
                }
                .dsCard(padding: 16, border: color.opacity(0.35))
            }
            if let note = d.note { Text(note).dsBody(14) }
            if d.foundCause {
                Text("Change the setting, come back, and check again. This check is kept for an hour.").dsBody(13, color: Forge.ink2)
            }
            stoppedNote
            if busy { busyNote }
            if d.foundCause {
                primary("I changed it, check again") { runner.start(again: true) }.disabled(busy)
                HStack(spacing: 10) {
                    secondary("Start over") { runner.start(again: false) }.disabled(busy)
                    secondary("Done", action: onClose)
                }
            } else {
                // nothing to change: no before/after, just done — or a fresh check
                primary("Done", dims: false, action: onClose)
                secondary("Check again") { runner.start(again: false) }.disabled(busy)
            }
        }
    }

    private func comparison(_ a: SpeedCheck.Measurement, _ b: SpeedCheck.Measurement) -> some View {
        let c = SpeedCheck.compare(before: a, after: b, noun: noun)
        let color = c.verdict == .faster ? DS.teal : c.verdict == .slower ? DS.amber : Forge.ink0
        let top = max(1, [a.burst, a.sustained, b.burst, b.sustained].max() ?? 1)
        return VStack(alignment: .leading, spacing: 14) {
            ScreenTitle(c.title, size: 28, color: color)
            Text(c.text).dsBody(15)
            HStack(alignment: .top, spacing: 12) {
                runColumn("Before", a, top: top)
                runColumn("After", b, top: top)
            }
            primary("Done") {
                runner.reset()
                onClose()
            }
        }
    }

    // MARK: pieces

    private func numbers(_ m: SpeedCheck.Measurement) -> some View {
        HStack(spacing: 10) {
            StatTile(label: "Burst", value: rate(m.burst), sub: "work/s", valueSize: 20)
            StatTile(label: "Sustained", value: rate(m.sustained), sub: "work/s", valueSize: 20)
            StatTile(label: "Drop", value: "\(Int((max(0, m.drop) * 100).rounded()))%",
                     color: m.drop >= SpeedCheck.dropThreshold ? DS.amber : DS.teal, valueSize: 20)
        }
    }

    private func runColumn(_ tag: String, _ m: SpeedCheck.Measurement, top: Double) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tag).font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0)
            bar("Burst", m.burst, top: top, color: Forge.ink1)
            bar("Sustained", m.sustained, top: top, color: DS.teal)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsCard(padding: 14)
    }

    private func bar(_ label: String, _ v: Double, top: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(ThermoFont.display(12, weight: .bold)).foregroundColor(Forge.ink2)
                Spacer()
                ThermoNumber.mono(rate(v), size: 12).foregroundColor(Forge.ink0)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Forge.ink0.opacity(0.07))
                    Capsule().fill(color).frame(width: max(6, g.size.width * CGFloat(v / top)))
                }
            }
            .frame(height: 8)
        }
    }

    @ViewBuilder private var stoppedNote: some View {
        if let s = runner.stopped { Text(s).dsBody(14, color: DS.amber) }
    }

    private var busyNote: some View {
        Text("A test is running. The check can start when it's done.").dsBody(14, color: DS.amber)
    }

    private func rate(_ v: Double) -> String {
        v > 0 ? ThermoNumber.grouped(v, fraction: v < 100 ? 1 : 0) : "—"
    }

    /// `dims`: greyed out while a test runs (a button that starts a check); Done never is.
    private func primary(_ text: String, dims: Bool = true, action: @escaping () -> Void) -> some View {
        Button(text, action: action).buttonStyle(PrimaryButtonStyle(height: 56, color: dims && busy ? Forge.interact : DS.teal))
    }

    private func secondary(_ text: String, action: @escaping () -> Void) -> some View {
        Button(text, action: action).buttonStyle(SecondaryButtonStyle(height: 50, radius: 14))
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
