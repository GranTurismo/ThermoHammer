import SwiftUI
import UIKit

// ─────────────────────────────────────────────────────────────────────────────
// THE STRESS TEST, REDRAWN — setup (its existing options as segmented controls),
// the live view (the existing instruments under the slim run strip), the result
// (Stress.dc.html), and live diagnostics (the instrument panels the old main
// screen showed while idle).
// ─────────────────────────────────────────────────────────────────────────────

/** iOS's heat level in plain words (iOS gives no temperature reading). */
enum HeatLevel {
    static func word(_ raw: Int) -> String {
        switch raw {
        case 0: return "Cool"
        case 1: return "Warm"
        case 2: return "Hot"
        default: return "Very hot"
        }
    }
    static func color(_ raw: Int) -> Color {
        switch raw {
        case 0: return DS.teal
        case 1: return DS.amber
        case 2: return DS.emberText
        default: return Ramp.at(0.85)
        }
    }
}

/** The plain name of a stress phase. */
private func phaseWords(_ p: RunPhase) -> String {
    switch p {
    case .idle: return "Ready"
    case .cooldown: return "Cooling down first"
    case .warmup: return "Warming up"
    case .calibration: return "Finding its top speed"
    case .measured: return "Under load"
    }
}

// MARK: - Run strip

/**
 The slim strip over a running test: a colour dot and what's running, "{i} of {n}", segmented progress, the heat
 level, and Stop (asks first). Translucent, on top of the stage. Running.dc.html / the spec's "Testing".
 */
struct RunStrip: View {
    let dot: Color
    let title: String
    let step: String?
    /// One (colour, fill 0…1) per segment.
    let segments: [(Color, Double)]
    let heat: Int
    let stopTitle: String
    let onStop: () -> Void
    @State private var asking = false

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Circle().fill(dot).frame(width: 9, height: 9)
                Text(title).font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0).lineLimit(1).minimumScaleFactor(0.8)
                if let step { Text(step).font(ThermoFont.mono(12, weight: .medium)).foregroundColor(Forge.ink1).lineLimit(1) }
                Spacer(minLength: 6)
                HStack(spacing: 5) {
                    Circle().fill(HeatLevel.color(heat)).frame(width: 7, height: 7)
                    Text(HeatLevel.word(heat)).font(ThermoFont.mono(12, weight: .medium)).foregroundColor(HeatLevel.color(heat))
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Heat level: \(HeatLevel.word(heat))")
                Button { asking = true } label: {
                    Text("Stop").font(ThermoFont.display(14, weight: .bold)).foregroundColor(Forge.ink0)
                        .padding(.horizontal, 16).frame(minHeight: 44)
                        .overlay(Capsule().stroke(DS.hair2, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 4) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, s in
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(s.0.opacity(0.2))
                            Capsule().fill(s.0).frame(width: g.size.width * CGFloat(max(0, min(1, s.1))))
                        }
                    }
                    .frame(height: 5)
                }
            }
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(Forge.bg.opacity(0.8))
        .confirmationDialog(stopTitle, isPresented: $asking, titleVisibility: .visible) {
            Button("Stop", role: .destructive, action: onStop)
            Button("Keep testing", role: .cancel) {}
        }
    }
}

// MARK: - Setup

struct StressSetupScreen: View {
    @Binding var duration: TestDuration
    @Binding var threading: StressThreadingType
    let onStart: () -> Void
    let onClose: () -> Void

    private var minutes: Int { Int((duration.timeInterval ?? 300) / 60) }

    var body: some View {
        ZStack {
            Forge.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        ScreenHeader(title: "Stress test", onLeading: onClose)
                        ScreenTitle("How long can it keep its speed?", size: 28)
                        Text("The processor runs flat out while we chart every second: when the \(DS.deviceNoun) slows down, how far, and why.")
                            .dsBody()
                        VStack(alignment: .leading, spacing: 8) {
                            Eyebrow("Duration")
                            SegmentedPicker(options: [(TestDuration.minutes5, "5 min"), (.minutes15, "15 min"), (.minutes30, "30 min")],
                                            selection: $duration)
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            Eyebrow("Load")
                            SegmentedPicker(options: [(StressThreadingType.multi, "All cores"), (.single, "One thread")], selection: $threading)
                            Text(threading == .multi ? "Every core at once: the most heat, the truest test of throttling."
                                 : "A single core: how one busy app holds up.")
                                .dsBody(13)
                        }
                        HStack(spacing: 8) {
                            Image(systemName: "clock").font(.system(size: 12, weight: .semibold))
                            Text("\(minutes) min + about 1 min warm-up · Keep the app open")
                        }
                        .font(ThermoFont.mono(12, weight: .medium)).foregroundColor(Forge.ink1)
                    }
                    .padding(.horizontal, DS.pad).padding(.top, 8).padding(.bottom, 20)
                }
                Button("Start stress test", action: onStart)
                    .buttonStyle(PrimaryButtonStyle(height: 60))
                    .padding(.horizontal, DS.pad).padding(.bottom, 12).padding(.top, 8)
            }
            .frame(maxWidth: Forge.columnWidth)
        }
    }
}

// MARK: - Live

struct StressLiveScreen: View {
    @ObservedObject var engine: StressEngine
    let threading: StressThreadingType

    private var progress: Double {
        switch engine.state.phase {
        case .measured: return engine.state.duration > 0 ? min(1, engine.state.elapsed / engine.state.duration) : 0
        default: return 0
        }
    }

    private var timeLine: String {
        switch engine.state.phase {
        case .measured:
            let r = max(0, Int(engine.state.duration - engine.state.elapsed))
            return "\(StressCurve.mmss(r)) left"
        case .cooldown: return "\(Int(engine.state.cooldownElapsed)) s"
        default: return ""
        }
    }

    private var capacity: Double {
        guard engine.state.baselineIps > 0 else { return 100 }
        return min(110, engine.state.liveIps / engine.state.baselineIps * 100)
    }

    var body: some View {
        ZStack {
            Forge.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                RunStrip(dot: engine.state.phase == .cooldown ? DS.ice : DS.ember, title: "Stress test", step: timeLine,
                         segments: [(DS.ember, progress)], heat: engine.state.thermalState.rawValue,
                         stopTitle: "Stop the stress test? It won't get a result.", onStop: { engine.abort() })
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        Eyebrow(phaseWords(engine.state.phase), color: engine.state.phase == .cooldown ? DS.ice : DS.emberText)
                        if engine.state.phase == .measured {
                            HStack(alignment: .lastTextBaseline, spacing: 8) {
                                Text("\(Int(capacity.rounded()))%").font(ThermoFont.mono(40, weight: .bold)).foregroundColor(Forge.ink0)
                                    .contentTransition(.numericText())
                                Text("of its top speed right now").dsBody(14)
                            }
                        } else {
                            Text(engine.state.phase == .cooldown ? "Letting it cool to a fair start, so the result compares."
                                 : "Measuring its top speed before the clock starts.")
                                .font(ThermoFont.display(20, weight: .bold)).foregroundColor(Forge.ink0)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if engine.state.phase == .measured && engine.state.attribution != .none {
                            ConditionChip(text: attributionWords(engine.state.attribution),
                                          kind: engine.state.attribution == .thermal ? .heat : .attention)
                        }
                        ThermalReactor(state: engine.state, topology: engine.topology, completed: engine.wasCompleted)
                            .frame(maxWidth: .infinity)
                        ThroughputRibbon(stamps: engine.state.stamps, preRun: engine.state.preRunIps,
                                         baselineIps: engine.state.baselineIps, duration: engine.state.duration)
                            .padding(.horizontal, 14)
                            .background(RoundedRectangle(cornerRadius: 18).fill(Forge.surface))
                            .overlay(RoundedRectangle(cornerRadius: 18).stroke(DS.hair, lineWidth: 1))
                        CoreConstellation(topology: engine.topology, workerRatios: engine.state.workerRatios,
                                          activeWorkers: threading == .single ? 1 : engine.coreCount)
                    }
                    .padding(.horizontal, DS.pad).padding(.vertical, 14)
                    .frame(maxWidth: Forge.columnWidth)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .animation(.easeInOut(duration: 0.3), value: engine.state.phase)
    }
}

/** What slowed the run at this moment, in plain words. */
private func attributionWords(_ a: Attribution) -> String {
    switch a {
    case .none: return "Running clean"
    case .thermal: return "Slowing down from heat"
    case .contention: return "Other work is competing"
    case .unknown: return "Can't tell why"
    }
}

// MARK: - Result

/**
 The stress result (Stress.dc.html): how much of its speed it keeps, the run as a chart, Stability · First slowdown ·
 Heat level · End speed, the run's conditions, adding it to the rankings, and export / share / present / compare.
 */
struct StressResultScreen: View {
    let scorecard: Scorecard
    let stamps: [StampV2]
    let card: StressCard
    let submitting: Bool
    let submitMsg: String?
    let submitError: String?
    let canSubmit: Bool
    let online: Bool
    let lostWhileCool: Bool
    let onSubmit: () -> Void
    let onCompare: () -> Void
    let onDismiss: () -> Void

    private var model: String { LeaderboardService.shared.getDeviceModelName() }
    private var x: Int { Int(scorecard.deliveredCapacity.rounded()) }
    private var percent: [Double] { StressCurve.percentOf(stamps.map(\.ipsTotal), baseline: scorecard.baselineIps) }
    private var slowdown: StressSlowdown.Answer? {
        StressSlowdown.first(elapsedMs: stamps.map(\.elapsedMs), speed: stamps.map { Double($0.ipsTotal) })
    }
    private var hottest: Int { stamps.map(\.thermalState).max() ?? 0 }

    var body: some View {
        ZStack {
            Forge.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        ScreenHeader(title: model, leadingSymbol: "xmark", leadingLabel: "Close", onLeading: onDismiss) {
                            AnchoredButton(action: { ShareService.share(.stress(card), from: $0) }) {
                                Image(systemName: "square.and.arrow.up").font(.system(size: 17, weight: .semibold)).foregroundColor(Forge.ink0)
                                    .frame(width: 44, height: 44).background(Circle().fill(Forge.surface))
                                    .overlay(Circle().stroke(DS.hair, lineWidth: 1))
                            }
                            .accessibilityLabel("Share")
                        }
                        Eyebrow("\(card.minutes) min · CPU\(card.threads == "1 THREAD" ? ", one thread" : "") · \(model)")
                        ScreenTitle("Keeps \(x)% of its speed over \(card.minutes) minutes")
                        chart
                        tiles
                        conditions
                        if lostWhileCool { lostSpeedHint }
                        rankBlock
                        HStack(spacing: 10) {
                            AnchoredButton(action: {
                                ShareService.shareCSV(CsvExport.stress(stamps, baseline: scorecard.baselineIps),
                                                      name: ShareLinks.csvFileName(stress: true, device: card.device, date: card.date ?? Date()), from: $0)
                            }) { smallAction("Export CSV", "tablecells") }
                            Button { AppOverlays.shared.present = .stress(card) } label: { smallAction("Present", "play.rectangle") }
                                .buttonStyle(.plain)
                            AnchoredButton(action: { ShareService.share(.stress(card), from: $0) }) { smallAction("Share", "square.and.arrow.up") }
                        }
                    }
                    .padding(.horizontal, DS.pad).padding(.top, 8).padding(.bottom, 20)
                }
                HStack(spacing: 10) {
                    Button("Compare", action: onCompare).buttonStyle(SecondaryButtonStyle(height: 56))
                    Button("Done", action: onDismiss).buttonStyle(PrimaryButtonStyle(height: 56))
                }
                .padding(.horizontal, DS.pad).padding(.bottom, 12).padding(.top, 8)
            }
            .frame(maxWidth: Forge.columnWidth)
        }
    }

    private func smallAction(_ title: String, _ symbol: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).frame(height: 18)
            Text(title).font(ThermoFont.display(12, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundColor(Forge.ink0)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, minHeight: 58)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(DS.hair2, lineWidth: 1))
        .contentShape(Rectangle())
    }

    private var chart: some View {
        let pts = StressCurve.downsample(percent, max: 160)
        let totalS = max(1, Double(stamps.last?.elapsedMs ?? 0) / 1000)
        let heat = stamps.map(\.thermalState)
        let slowSec: Int? = { if case .at(let s)? = slowdown { return s } else { return nil } }()
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                legend(DS.teal, "Speed", dashed: false)
                if hottest > 0 { legend(DS.ember, "Heat level", dashed: true) }
                Spacer()
            }
            Canvas { ctx, size in
                let top: Double = 110, bottom: Double = 40
                func y(_ v: Double) -> CGFloat { CGFloat((top - max(bottom, min(top, v))) / (top - bottom)) * size.height }
                for g in [100.0, 75, 50] {
                    var p = Path(); p.move(to: CGPoint(x: 0, y: y(g))); p.addLine(to: CGPoint(x: size.width, y: y(g)))
                    ctx.stroke(p, with: .color(DS.divider), lineWidth: 1)
                    ctx.draw(Text("\(Int(g))%").font(ThermoFont.mono(9)).foregroundColor(Forge.ink2), at: CGPoint(x: 2, y: y(g) - 7), anchor: .leading)
                }
                if let s = slowSec {
                    let x = CGFloat(Double(s) / totalS) * size.width
                    var p = Path(); p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height))
                    ctx.stroke(p, with: .color(DS.amber.opacity(0.8)), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    ctx.draw(Text("first slowdown \(StressCurve.mmss(s))").font(ThermoFont.mono(9)).foregroundColor(DS.amber),
                             at: CGPoint(x: min(x + 4, size.width - 4), y: size.height - 6), anchor: x > size.width * 0.6 ? .trailing : .leading)
                }
                if hottest > 0, heat.count > 1 {
                    // the heat level as a step line: cool at the bottom, very hot at the top
                    var p = Path()
                    for (i, h) in heat.enumerated() {
                        let px = CGFloat(i) / CGFloat(heat.count - 1) * size.width
                        let py = size.height - CGFloat(h) / 3 * size.height * 0.9 - 2
                        if i == 0 { p.move(to: CGPoint(x: px, y: py)) } else { p.addLine(to: CGPoint(x: px, y: py)) }
                    }
                    ctx.stroke(p, with: .color(DS.ember), style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                }
                if pts.count > 1 {
                    var p = Path()
                    for (i, v) in pts.enumerated() {
                        let pt = CGPoint(x: CGFloat(i) / CGFloat(pts.count - 1) * size.width, y: y(v))
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                    ctx.stroke(p, with: .color(DS.teal), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                }
            }
            .frame(height: 156)
            .accessibilityElement()
            .accessibilityLabel("Speed over \(StressCurve.mmss(Int(totalS))): averages \(x)% of the start speed"
                                + (slowSec.map { ", first slowdown at \(StressCurve.mmss($0))" } ?? "")
                                + ", hottest heat level \(HeatLevel.word(hottest)).")
            HStack {
                Text("0:00")
                Spacer()
                Text(StressCurve.mmss(Int(totalS)))
            }
            .font(ThermoFont.mono(10)).foregroundColor(Forge.ink2)
        }
        .dsCard(padding: 16)
    }

    private func legend(_ c: Color, _ label: String, dashed: Bool) -> some View {
        HStack(spacing: 6) {
            Path { p in p.move(to: CGPoint(x: 0, y: 4)); p.addLine(to: CGPoint(x: 16, y: 4)) }
                .stroke(c, style: StrokeStyle(lineWidth: 2, dash: dashed ? [4, 3] : []))
                .frame(width: 16, height: 8)
            Text(label).font(ThermoFont.mono(11)).foregroundColor(Forge.ink1)
        }
    }

    private var tiles: some View {
        var items: [(String, String, String, Color)] = [
            ("Stability", "\(x)%", "average ÷ start speed", Forge.ink0),
        ]
        switch slowdown {
        case .at(let s)?: items.append(("First slowdown", StressCurve.mmss(s), "below 90% for 10 s", DS.amber))
        case .never?: items.append(("First slowdown", "None", "never below 90% for 10 s", DS.teal))
        case nil: break
        }
        items.append(("Heat level", HeatLevel.word(hottest), "the hottest it got", HeatLevel.color(hottest)))
        items.append(("End speed", "\(Int(scorecard.sustainedRatio.rounded()))%", "last quarter ÷ start speed", Forge.ink0))
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: columns, spacing: 12) {
            ForEach(items, id: \.0) { label, value, sub, color in
                VStack(alignment: .leading, spacing: 4) {
                    Text(label).font(ThermoFont.display(12, weight: .bold)).foregroundColor(Forge.ink1)
                    Text(value).font(ThermoFont.mono(24, weight: .bold)).foregroundColor(color).lineLimit(1).minimumScaleFactor(0.6)
                    Text(sub).font(ThermoFont.mono(11)).foregroundColor(Forge.ink2).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 16).fill(Forge.surface))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(DS.hair, lineWidth: 1))
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var conditions: some View {
        WrapLayout {
            ConditionChip(text: scorecard.isVerified ? "Verified" : "Unverified", kind: scorecard.isVerified ? .good : .attention)
            ConditionChip(text: LeaderboardService.osLabel(LeaderboardService.osPlatform, UIDevice.current.systemVersion))
            ConditionChip(text: "Confidence \(scorecard.confidence)%")
            ForEach(validityFlagNames(scorecard.validityFlags), id: \.self) { name in
                ConditionChip(text: name.capitalized, kind: name.contains("WARM") ? .heat : .attention)
            }
        }
    }

    private var lostSpeedHint: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("It slowed down while cool — likely a power setting.").font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0)
                .fixedSize(horizontal: false, vertical: true)
            Button("Find my lost speed") { AppOverlays.shared.lostSpeed = true }
                .buttonStyle(SecondaryButtonStyle(height: 44, color: DS.amber, radius: 12, fontSize: 14))
        }
        .dsCard(padding: 16, fill: DS.amber.opacity(0.06), border: DS.amber.opacity(0.35))
    }

    @ViewBuilder private var rankBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let submitMsg {
                HStack(spacing: 8) {
                    IconCircle(systemName: "checkmark", color: DS.teal)
                    Text(submitMsg).font(ThermoFont.display(15, weight: .bold)).foregroundColor(DS.teal)
                }
            } else if !scorecard.isVerified {
                Text("Only verified runs go to the rankings. This one is kept on your \(DS.deviceNoun).").dsBody(13)
            } else if !online {
                Text("You're offline. The run is saved: add it to the rankings from Rankings › Stress test when you're back online.").dsBody(13)
            } else if canSubmit {
                Button(submitting ? "Adding…" : "Add to the rankings", action: onSubmit)
                    .buttonStyle(SecondaryButtonStyle(height: 48, color: DS.teal, radius: 14, fontSize: 15))
                    .disabled(submitting)
                Text("Adds this run to the public rankings: the model and its numbers, nothing about you.").dsBody(12, color: Forge.ink2)
            }
            if let submitError, submitMsg == nil {
                Text(submitError).font(ThermoFont.display(13)).foregroundColor(DS.emberText)
            }
        }
    }
}

// MARK: - Live diagnostics

/** The instrument panels the old main screen showed: heat level, battery and power, cores, the chip's layout. */
struct DiagnosticsScreen: View {
    @ObservedObject var engine: StressEngine
    let threading: StressThreadingType
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Forge.bg.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    ScreenHeader(title: "Live diagnostics", onLeading: onClose)
                    ScreenTitle("Right now", size: 28)
                    Text("Heat level \(HeatLevel.word(engine.state.thermalState.rawValue).lowercased()). These panels update live; the stress test draws on them while it runs.")
                        .dsBody()
                    ThermalHorizon(thermalState: engine.state.thermalState, systemLoad: engine.state.systemLoad,
                                   history: engine.state.stamps.map { $0.thermalState })
                    CoreConstellation(topology: engine.topology, workerRatios: engine.state.workerRatios,
                                      activeWorkers: threading == .single ? 1 : engine.coreCount)
                    ThermalXRay(state: engine.state, topology: engine.topology,
                                activeWorkers: threading == .single ? 1 : engine.coreCount)
                }
                .padding(.horizontal, DS.pad).padding(.top, 8).padding(.bottom, 24)
                .frame(maxWidth: Forge.columnWidth)
                .frame(maxWidth: .infinity)
            }
        }
    }
}
