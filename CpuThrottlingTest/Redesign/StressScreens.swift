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
        default: return DS.ember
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
                        ScreenHeader(title: "Heat test", onLeading: onClose)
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
                Button("Start the heat test", action: onStart)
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
                RunStrip(dot: engine.state.phase == .cooldown ? DS.ice : DS.ember, title: "Heat test", step: timeLine,
                         segments: [(DS.ember, progress)], heat: engine.state.thermalState.rawValue,
                         stopTitle: "Stop the heat test? It won't get a result.", onStop: { engine.abort() })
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
                        liveChart
                        HStack(spacing: 10) {
                            let heat = engine.state.thermalState.rawValue
                            StatTile(label: "Heat level", value: HeatLevel.word(heat), color: HeatLevel.color(heat), valueSize: 20)
                            StatTile(label: "Other work", value: "\(Int((engine.state.systemLoad * 100).rounded()))%",
                                     sub: "of the \(DS.deviceNoun)'s processor", valueSize: 20)
                        }
                        CoreBars(topology: engine.topology, workerRatios: engine.state.workerRatios,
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

    /// The run so far against its start speed, over the whole test's length.
    private var liveChart: some View {
        let stamps = engine.state.stamps
        let pct = StressCurve.percentOf(stamps.map(\.ipsTotal), baseline: engine.state.baselineIps)
        let heat = stamps.map { (t: Double($0.elapsedMs) / 1000, level: $0.thermalState) }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                LegendItem(color: DS.teal, label: "Speed")
                if heat.contains(where: { $0.level > 0 }) { LegendItem(color: DS.ember, label: "Heat level", dashed: true) }
                Spacer()
            }
            SpeedChart(series: [SpeedSeries.of(elapsedMs: stamps.map(\.elapsedMs), percent: pct, color: DS.teal)],
                       durationS: max(60, engine.state.duration), heat: heat)
                .frame(height: 150)
                .accessibilityElement()
                .accessibilityLabel("Speed so far, against its start speed")
        }
        .dsCard(padding: 16)
    }
}

/**
 Each core's share of the work right now, grouped as the chip groups them (performance, efficiency). iOS and macOS
 don't report core speeds, so the bars are each worker's throughput against the busiest one.
 */
struct CoreBars: View {
    let topology: ClusterTopology
    let workerRatios: [Double]
    let activeWorkers: Int

    private func name(_ ci: Int) -> String {
        let n = topology.names.indices.contains(ci) ? topology.names[ci].uppercased() : ""
        return n.contains("PERF") ? "Performance cores" : n.contains("EFF") ? "Efficiency cores" : "Cores"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Cores at work").font(ThermoFont.display(16, weight: .bold)).foregroundColor(Forge.ink0)
            ForEach(0..<topology.clusters.count, id: \.self) { ci in
                let cores = topology.clusters[ci]
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(name(ci)) · \(cores.count)").font(ThermoFont.display(12, weight: .bold)).foregroundColor(Forge.ink2)
                    HStack(alignment: .bottom, spacing: 5) {
                        ForEach(cores, id: \.self) { core in
                            let active = core < activeWorkers
                            let r = active && core < workerRatios.count ? min(1, max(0, workerRatios[core])) : 0
                            GeometryReader { g in
                                ZStack(alignment: .bottom) {
                                    RoundedRectangle(cornerRadius: 4).fill(Forge.ink0.opacity(0.06))
                                    RoundedRectangle(cornerRadius: 4).fill(active ? DS.teal : Forge.ink2.opacity(0.3))
                                        .frame(height: g.size.height * CGFloat(r))
                                }
                            }
                            .frame(maxWidth: .infinity).frame(height: 34)
                            .animation(.easeOut(duration: 0.35), value: r)
                        }
                    }
                }
            }
            Text("Each bar is one core's share of the work against the busiest. \(LeaderboardService.isMac ? "macOS" : "iOS") doesn't report core speeds.")
                .dsBody(12, color: Forge.ink2)
        }
        .dsCard(padding: 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cores at work: \(topology.clusters.map(\.count).reduce(0, +)) cores, \(activeWorkers) busy")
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

/** The heat test's verdict in three plain words, from the share of its starting speed it kept over the run. */
enum HeatVerdict: Equatable {
    case holdsUp, slowsALittle, slowsALot

    /// 90 % is the line "it slowed down" has always been drawn at (StressSlowdown.ratio); under 75 % it slows a lot.
    static let holdsUpAt = 90.0
    static let slowsALittleAt = 75.0

    static func of(keptPercent: Double) -> HeatVerdict {
        keptPercent >= holdsUpAt ? .holdsUp : keptPercent >= slowsALittleAt ? .slowsALittle : .slowsALot
    }

    var pill: String {
        switch self {
        case .holdsUp: return "Holds up well"
        case .slowsALittle: return "Slows a little"
        case .slowsALot: return "Slows a lot"
        }
    }

    /// Mint for good, amber for a little, ember for a lot (ember is the heat colour).
    var color: Color {
        switch self {
        case .holdsUp: return DS.teal
        case .slowsALittle: return DS.amber
        case .slowsALot: return DS.ember
        }
    }

    /// "of its speed kept after 20 minutes at full power" (all cores), or "… on one core".
    static func keptLine(minutes: Int, allCores: Bool) -> String {
        "of its speed kept after \(minutes) minute\(minutes == 1 ? "" : "s") \(allCores ? "at full power" : "on one core")"
    }

    /// Seconds into the run as a short label: "40 s", "2 min 35 s", and from ten minutes on "18 min" (the nearest minute).
    static func minutes(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) s" }
        if seconds >= 600 { return "\(Int((Double(seconds) / 60).rounded())) min" }
        return seconds % 60 == 0 ? "\(seconds / 60) min" : "\(seconds / 60) min \(seconds % 60) s"
    }
}

/**
 The heat test result (Heat.dc.html), one question on the first screen, "does it slow down when it is hot?": a pill, the
 share of its speed it kept, the run as a chart (mint until it starts slowing, ember after), when it slows and how hot it
 got, then See rankings and Run again. Scroll for what the run recorded: the speed with the heat level on it, how it was
 tested, adding it to the rankings, and export / share / present.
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
    var onRunAgain: () -> Void = {}
    let onDismiss: () -> Void

    @ObservedObject private var autoSendStore = AutoSendStore.shared

    private var model: String { LeaderboardService.shared.getDeviceModelName() }
    private var x: Int { Int(scorecard.deliveredCapacity.rounded()) }
    private var verdict: HeatVerdict { .of(keptPercent: scorecard.deliveredCapacity) }
    private var percent: [Double] { StressCurve.percentOf(stamps.map(\.ipsTotal), baseline: scorecard.baselineIps) }
    private var slowdown: StressSlowdown.Answer? {
        StressSlowdown.first(elapsedMs: stamps.map(\.elapsedMs), speed: stamps.map { Double($0.ipsTotal) })
    }
    private var slowSec: Int? { if case .at(let s)? = slowdown { return s } else { return nil } }
    private var hottest: Int { stamps.map(\.thermalState).max() ?? 0 }
    private var allCores: Bool { card.threads != "1 THREAD" }

    var body: some View {
        ZStack {
            Forge.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        ScreenHeader(title: "Heat test result", onLeading: onDismiss)
                        hero
                        speedOverTime
                        tiles
                        // ── below the first screen ──
                        if lostWhileCool { lostSpeedHint }
                        rankBlock
                        heatLevelCard
                        conditions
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
                VStack(spacing: 10) {
                    Button("See rankings", action: onCompare).buttonStyle(PrimaryButtonStyle())
                    Button("Run again", action: onRunAgain).buttonStyle(SecondaryButtonStyle())
                }
                .padding(.horizontal, DS.pad).padding(.bottom, 12).padding(.top, 8)
                .background(Forge.bg)
            }
            .frame(maxWidth: Forge.columnWidth)
        }
    }

    // MARK: the first screen

    private var hero: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                Circle().fill(verdict.color).frame(width: 8, height: 8)
                Text(verdict.pill).bodyFont(14, weight: .semibold).foregroundColor(verdict.color)
            }
            .padding(.vertical, 6).padding(.horizontal, 14)
            .background(Capsule().fill(verdict.color.opacity(0.12)))
            .accessibilityElement(children: .combine)
            Text("\(x)%").font(ThermoFont.display(84, weight: .bold)).tracking(-3.4).foregroundColor(Forge.ink0)
                .lineLimit(1).minimumScaleFactor(0.5)
                .padding(.top, 4).padding(.bottom, -8)
            Text(HeatVerdict.keptLine(minutes: card.minutes, allCores: allCores)).bodyFont(17).foregroundColor(Forge.ink1)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }

    /// The run's speed as % of its start: mint until it starts slowing, ember after, a dashed marker, the end value.
    private var speedOverTime: some View {
        let totalS = max(1, Double(stamps.last?.elapsedMs ?? 0) / 1000)
        let span = max(totalS, Double(card.minutes * 60))       // the test's length: "5 min", not the last sample's 4:59
        let series = SpeedSeries.of(elapsedMs: stamps.map(\.elapsedMs), percent: percent, color: DS.teal)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Speed over time").bodyFont(17, weight: .bold).foregroundColor(Forge.ink0).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text("Higher is better").bodyFont(13).foregroundColor(Forge.ink2)
            }
            HeatSpeedChart(points: series.points, durationS: span, slowSec: slowSec)
                .frame(height: 176)
                .accessibilityElement()
                .accessibilityLabel("Speed over \(StressCurve.mmss(Int(totalS))): keeps \(x)% of the start speed"
                                    + (slowSec.map { ", starts slowing at \(HeatVerdict.minutes($0))" } ?? ", never slowed below 90%")
                                    + ", hottest heat level \(HeatLevel.word(hottest)).")
        }
        .dsCard(padding: 16)
    }

    /// Slows from · Hottest · End speed. (No battery tile: a run doesn't record the battery.)
    private var tiles: some View {
        var items: [(String, String, Color)] = []
        switch slowdown {
        case .at(let s)?: items.append(("Slows from", HeatVerdict.minutes(s), DS.emberText))
        case .never?: items.append(("Slows from", "Never", DS.teal))
        case nil: break
        }
        items.append(("Hottest", HeatLevel.word(hottest), HeatLevel.color(hottest)))
        items.append(("End speed", "\(Int(scorecard.sustainedRatio.rounded()))%", Forge.ink0))
        return HStack(spacing: 10) {
            ForEach(items, id: \.0) { label, value, color in
                StatTile(label: label, value: value, color: color, valueSize: 22, fillsHeight: true)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: below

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

    /// The speed with the device's heat level over it (iOS reports four levels, not degrees).
    @ViewBuilder private var heatLevelCard: some View {
        if hottest > 0 {
            let totalS = max(1, Double(stamps.last?.elapsedMs ?? 0) / 1000)
            let span = max(totalS, Double(card.minutes * 60))
            let heat = stamps.map { (t: Double($0.elapsedMs) / 1000, level: $0.thermalState) }
            VStack(alignment: .leading, spacing: 10) {
                Text("Speed and heat").bodyFont(15, weight: .semibold).foregroundColor(Forge.ink0).accessibilityAddTraits(.isHeader)
                HStack(spacing: 14) {
                    LegendItem(color: DS.teal, label: "Speed")
                    LegendItem(color: DS.ember, label: "Heat level", dashed: true)
                    Spacer()
                }
                SpeedChart(series: [SpeedSeries.of(elapsedMs: stamps.map(\.elapsedMs), percent: percent, color: DS.teal)],
                           durationS: span, heat: heat, markerSec: slowSec)
                    .frame(height: 176)
                    .accessibilityElement()
                    .accessibilityLabel("Speed and heat level over \(StressCurve.mmss(Int(totalS))). Hottest heat level \(HeatLevel.word(hottest)).")
                Text("\(LeaderboardService.isMac ? "macOS" : "iOS") reports four heat levels, not degrees.").dsBody(12, color: Forge.ink2)
            }
            .dsCard(padding: 16)
        }
    }

    private var conditions: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("How it was tested").bodyFont(15, weight: .semibold).foregroundColor(Forge.ink0).accessibilityAddTraits(.isHeader)
            WrapLayout {
                ConditionChip(text: scorecard.isVerified ? "Verified" : "Unverified", kind: scorecard.isVerified ? .good : .attention)
                ConditionChip(text: LeaderboardService.osLabel(LeaderboardService.osPlatform, UIDevice.current.systemVersion))
                ConditionChip(text: "Confidence \(scorecard.confidence)%")
                ForEach(validityFlagNames(scorecard.validityFlags), id: \.self) { name in
                    ConditionChip(text: name, kind: name == "Started warm" ? .heat : .attention)
                }
            }
        }
        .dsCard()
    }

    private var lostSpeedHint: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("It slowed down while cool, likely a power setting.").bodyFont(15, weight: .semibold).foregroundColor(Forge.ink0)
                .fixedSize(horizontal: false, vertical: true)
            Button("Find my lost speed") { AppOverlays.shared.lostSpeed = true }
                .buttonStyle(SecondaryButtonStyle(height: 44, color: DS.amber, radius: 12, fontSize: 14))
        }
        .dsCard(padding: 16, fill: DS.amber.opacity(0.06), border: DS.amber.opacity(0.35))
    }

    /**
     What happened to the run, as on the speed test's result: on the rankings, being added, will be added when online, or not
     added (with "Add to the rankings" for just this one when sharing is off, or the reason).
     */
    @ViewBuilder private var rankBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                if let submitMsg {
                    status("checkmark.circle", DS.teal, submitMsg)
                } else if !scorecard.isVerified {
                    status("minus.circle", Forge.ink2, "Not in the rankings")
                } else if submitting {
                    ProgressView().tint(DS.teal).frame(width: 22, height: 22)
                    Text("Adding to the rankings…").bodyFont(14, weight: .medium).foregroundColor(Forge.ink0)
                    Spacer(minLength: 4)
                } else if autoWillSend && !online {
                    status("clock", Forge.ink1, "Will be added when you are online")
                } else if autoWillSend {
                    status("clock", Forge.ink1, "Adding to the rankings…")
                } else if canSubmit {
                    status("minus.circle", Forge.ink2, "Not in the rankings")
                    Button("Add it", action: onSubmit)
                        .bodyFont(14, weight: .semibold).foregroundColor(online ? DS.teal : Forge.ink2)
                        .padding(.horizontal, 10).frame(minHeight: 44)
                        .buttonStyle(.plain)
                        .disabled(!online || submitting)
                }
            }
            .padding(.leading, 16).padding(.trailing, 8).frame(minHeight: 52)
            if submitMsg == nil {
                if !scorecard.isVerified {
                    note("Only verified runs go to the rankings. This one is kept on your \(DS.deviceNoun).")
                } else if !online && !autoWillSend {
                    note("Turn Wi-Fi or mobile data back on to add it. The run is saved.")
                }
            }
            if let submitError, submitMsg == nil {
                Text(submitError).bodyFont(13).foregroundColor(DS.emberText).padding(.horizontal, 16).padding(.bottom, 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20).fill(Forge.surface))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(DS.hair, lineWidth: 1))
    }

    /// Sharing is on, this is a build that really sends, and the send hasn't failed.
    private var autoWillSend: Bool { autoSendStore.state.isOn && AutoSend.releaseBuild && scorecard.isVerified && submitError == nil }

    @ViewBuilder private func status(_ symbol: String, _ color: Color, _ text: String) -> some View {
        Image(systemName: symbol).font(.system(size: 19, weight: .semibold)).foregroundColor(color).frame(width: 22).accessibilityHidden(true)
        Text(text).bodyFont(14, weight: .medium).foregroundColor(Forge.ink0)
        Spacer(minLength: 4)
    }

    private func note(_ text: String) -> some View {
        Text(text).bodyFont(12).foregroundColor(Forge.ink2).padding(.horizontal, 16).padding(.bottom, 12)
    }
}

/**
 The heat result's chart: the run's speed as % of its start, mint until it starts slowing and ember after, a dashed marker
 "Starts slowing at 8 min", and a dot with the end value. 100 % at the top; the lines below it every 10 %.
 */
struct HeatSpeedChart: View {
    let points: [(t: Double, pct: Double)]
    let durationS: Double
    let slowSec: Int?

    private static let leftPad: CGFloat = 40

    /// 100 % is the top (the start speed is the run's own 95th percentile, so a few samples sit a little above it: they
    /// run along the top line).
    private var topValue: Double { 100 }
    private var bottomValue: Double {
        let m = points.map(\.pct).min() ?? 100
        return max(0, min(80, ((m - 4) / 10).rounded(.down) * 10))
    }

    var body: some View {
        let span = max(1, durationS)
        VStack(spacing: 6) {
            Canvas { ctx, size in
                let top = topValue, bottom = bottomValue
                let plot = CGRect(x: Self.leftPad, y: 6, width: size.width - Self.leftPad - 8, height: size.height - 12)
                func y(_ v: Double) -> CGFloat { plot.minY + CGFloat((top - max(bottom, min(top, v))) / (top - bottom)) * plot.height }
                func x(_ t: Double) -> CGFloat { plot.minX + CGFloat(min(1, max(0, t / span))) * plot.width }
                ctx.fill(Path(roundedRect: plot, cornerRadius: 6), with: .color(Color.white.opacity(0.03)))
                // the grid: every 10 % from the top
                var g = top
                while g >= bottom - 0.001 {
                    var p = Path(); p.move(to: CGPoint(x: plot.minX, y: y(g))); p.addLine(to: CGPoint(x: plot.maxX, y: y(g)))
                    ctx.stroke(p, with: .color(Color.white.opacity(g == top ? 0.10 : 0.07)), lineWidth: 1)
                    ctx.draw(Text("\(Int(g))%").font(ThermoFont.body(12)).foregroundColor(Forge.ink1),
                             at: CGPoint(x: Self.leftPad - 6, y: y(g)), anchor: .trailing)
                    g -= 10
                }
                guard points.count > 1 else { return }
                // the marker, under the line
                if let s = slowSec {
                    let px = x(Double(s))
                    var p = Path(); p.move(to: CGPoint(x: px, y: plot.minY)); p.addLine(to: CGPoint(x: px, y: plot.maxY))
                    ctx.stroke(p, with: .color(DS.ember.opacity(0.7)), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    // on whichever side of the marker has room for the words; the shorter ones if neither has
                    func label(_ text: String) -> (Text, CGFloat) {
                        let t = Text(text).font(ThermoFont.body(14, weight: .semibold)).foregroundColor(DS.emberText)
                        return (t, ctx.resolve(t).measure(in: CGSize(width: 1000, height: 40)).width)
                    }
                    let full = label("Starts slowing at \(HeatVerdict.minutes(s))"), short = label("Slows at \(HeatVerdict.minutes(s))")
                    let right = plot.maxX - px - 10, left = px - plot.minX - 10
                    let pick = right >= full.1 || left >= full.1 ? full : short
                    let onRight = right >= pick.1 || right >= left
                    ctx.draw(pick.0, at: CGPoint(x: onRight ? min(px + 8, plot.maxX - pick.1) : px - 8, y: plot.maxY - 14),
                             anchor: onRight ? .leading : .trailing)
                }
                // mint to the slowdown, ember from it
                let cut = slowSec.map(Double.init) ?? .infinity
                var mint = Path(), ember = Path()
                var lastMint: CGPoint?
                for v in points {
                    let pt = CGPoint(x: x(v.t), y: y(v.pct))
                    if v.t < cut {
                        if lastMint == nil { mint.move(to: pt) } else { mint.addLine(to: pt) }
                        lastMint = pt
                    } else {
                        if ember.isEmpty { ember.move(to: lastMint ?? pt) }
                        ember.addLine(to: pt)
                    }
                }
                ctx.stroke(mint, with: .color(DS.teal), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                ctx.stroke(ember, with: .color(DS.ember), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                // the end: a dot and its value
                if let last = points.last {
                    let c = CGPoint(x: x(last.t), y: y(last.pct))
                    let col = slowSec == nil ? DS.teal : DS.ember
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - 5, y: c.y - 5, width: 10, height: 10)), with: .color(col))
                    ctx.draw(Text("\(Int(last.pct.rounded()))%").font(ThermoFont.body(16, weight: .bold)).foregroundColor(Forge.ink0),
                             at: CGPoint(x: c.x - 4, y: c.y - 16), anchor: .trailing)
                }
            }
            HStack {
                Text("Start")
                Spacer()
                if span >= 120 { Text(SpeedChart.timeLabel(span / 2)); Spacer() }
                Text(SpeedChart.timeLabel(span))
            }
            .bodyFont(13).foregroundColor(Forge.ink1)
            .padding(.leading, Self.leftPad).padding(.trailing, 8)
            .accessibilityHidden(true)
        }
    }
}

// MARK: - Live diagnostics

/** What the device reports right now: its heat level and how it has moved, battery and power, and each core's work. */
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
                    Text("Heat level \(HeatLevel.word(engine.state.thermalState.rawValue).lowercased()). These panels update live; the heat test draws on them while it runs.")
                        .dsBody()
                    heatCard
                    powerCard
                    CoreBars(topology: engine.topology, workerRatios: engine.state.workerRatios,
                             activeWorkers: threading == .single ? 1 : engine.coreCount)
                }
                .padding(.horizontal, DS.pad).padding(.top, 8).padding(.bottom, 24)
                .frame(maxWidth: Forge.columnWidth)
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear { UIDevice.current.isBatteryMonitoringEnabled = true }
    }

    private var heatCard: some View {
        let now = engine.state.thermalState.rawValue
        let history = engine.state.stamps.map { (t: Double($0.elapsedMs) / 1000, level: $0.thermalState) }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Heat level").font(ThermoFont.display(16, weight: .bold)).foregroundColor(Forge.ink0)
                Spacer()
                Text(HeatLevel.word(now)).font(ThermoFont.display(20, weight: .bold)).foregroundColor(HeatLevel.color(now))
            }
            HStack(spacing: 4) {
                ForEach(0..<4, id: \.self) { l in
                    Capsule().fill(l <= now ? HeatLevel.color(l) : Forge.ink0.opacity(0.06)).frame(height: 8)
                }
            }
            HStack {
                ForEach(0..<4, id: \.self) { l in
                    Text(HeatLevel.word(l)).font(ThermoFont.mono(10)).foregroundColor(l == now ? Forge.ink0 : Forge.ink2)
                    if l < 3 { Spacer() }
                }
            }
            if history.count > 1 {
                SpeedChartHeatOnly(history: history).frame(height: 44)
            }
            Text("\(LeaderboardService.isMac ? "macOS" : "iOS") reports four heat levels, not degrees.").dsBody(12, color: Forge.ink2)
        }
        .dsCard(padding: 16)
        .accessibilityElement(children: .combine)
    }

    private var powerCard: some View {
        let mac = LeaderboardService.isMac
        let level = UIDevice.current.batteryLevel
        let charging = deviceCharging()
        let low = ProcessInfo.processInfo.isLowPowerModeEnabled
        return VStack(alignment: .leading, spacing: 10) {
            Text("Power").font(ThermoFont.display(16, weight: .bold)).foregroundColor(Forge.ink0)
            HStack(spacing: 10) {
                if !mac {
                    StatTile(label: "Battery", value: level >= 0 ? "\(Int((level * 100).rounded()))%" : "—",
                             sub: charging ? "charging" : "on battery", color: charging ? DS.amber : Forge.ink0, valueSize: 20)
                }
                StatTile(label: "Other work", value: "\(Int((engine.state.systemLoad * 100).rounded()))%", sub: "of the processor", valueSize: 20)
            }
            HStack(spacing: 8) {
                ConditionChip(text: low ? "Low Power Mode on" : "Low Power Mode off", kind: low ? .attention : .plain)
                if charging { ConditionChip(text: "Charging", kind: .attention) }
            }
        }
        .dsCard(padding: 16)
    }
}

/** The heat level over the run so far, as a step line: cool at the bottom, very hot at the top. */
private struct SpeedChartHeatOnly: View {
    let history: [(t: Double, level: Int)]
    var body: some View {
        Canvas { ctx, size in
            let span = max(1, history.last?.t ?? 1)
            var p = Path()
            for (i, h) in history.enumerated() {
                let pt = CGPoint(x: CGFloat(h.t / span) * size.width, y: size.height - CGFloat(h.level) / 3 * (size.height - 4) - 2)
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            ctx.stroke(p, with: .color(DS.ember), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
        }
    }
}
