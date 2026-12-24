import SwiftUI
import UIKit

// ─────────────────────────────────────────────────────────────────────────────
// THE HEAT TEST — setup (its two options as segmented controls), the live view
// (the ring, the steps and the existing instruments under them), the result, and
// live diagnostics (the instrument panels the old main screen showed while idle).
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
        default: return DS.emberText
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
        KitScreen(title: "Heat test", onClose: onClose) {
            Button("Start the heat test", action: onStart).buttonStyle(PrimaryButtonStyle())
        } content: {
            VStack(spacing: 10) {
                IconCircle(systemName: "flame", color: DS.ember, size: 72).padding(.bottom, 6)
                ScreenTitle("Does it slow down\nwhen hot?", size: 30)
                Text("The \(DS.deviceNoun) works flat out while we record when it slows down, how far, and how hot it gets.").dsBody(17)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 4).padding(.bottom, 6)
            VStack(alignment: .leading, spacing: 10) {
                Text("How long").dsTitle(16)
                SegmentedPicker(options: [(TestDuration.minutes5, "5 min"), (.minutes15, "15 min"), (.minutes30, "30 min")],
                                selection: $duration)
                Text("Processor cores").dsTitle(16).padding(.top, 10)
                SegmentedPicker(options: [(StressThreadingType.multi, "All (best)"), (.single, "Only one")], selection: $threading)
            }
            .dsCard()
            Text("About \(minutes + 1) minutes. Keep the app open; the \(DS.deviceNoun) gets warm. The rankings compare runs of the same length and load.")
                .dsBody(15).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Live

/**
 The heat test at work: the ring with the time left, its four steps, the heat level and other work, one calm line, then the
 instruments it always had: the speed so far and each core's share.
 */
struct StressLiveScreen: View {
    @ObservedObject var engine: StressEngine
    let threading: StressThreadingType
    @State private var asking = false

    private var measured: Bool { engine.state.phase == .measured }
    private var progress: Double { measured && engine.state.duration > 0 ? min(1, engine.state.elapsed / engine.state.duration) : 0 }
    private var minutes: Int { Int((engine.testDuration.timeInterval ?? 300) / 60) }

    private var ringTitle: String {
        measured ? "\(Int(progress * 100))%" : engine.state.phase == .cooldown ? "Cooling down" : "Getting ready"
    }
    private var ringLine: String {
        measured ? BenchRunProgress.timeLeft(max(0, Int(engine.state.duration - engine.state.elapsed)))
            : "then \(minutes) min at full power"
    }

    private var capacity: Double {
        guard engine.state.baselineIps > 0 else { return 100 }
        return min(110, engine.state.liveIps / engine.state.baselineIps * 100)
    }

    private var steps: [RunStepState] {
        let order: [RunPhase] = [.cooldown, .warmup, .calibration, .measured]
        let at = order.firstIndex(of: engine.state.phase) ?? 0
        return order.indices.map { $0 < at ? .done : $0 == at ? .now : $0 == at + 1 ? .next : .waiting }
    }

    private var tip: String {
        engine.state.phase == .cooldown ? "Letting the \(DS.deviceNoun) cool first (\(Int(engine.state.cooldownElapsed)) s), so every run starts the same. The test starts by itself."
            : "Keep the app open. The \(DS.deviceNoun) gets warm: that is what this test measures."
    }

    var body: some View {
        ZStack {
            Forge.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                RunTopBar(title: "Heat test", onCancel: { asking = true })
                    .padding(.horizontal, DS.pad).frame(maxWidth: Forge.columnWidth)
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        RunRing(fraction: progress, size: 240, line: 15) {
                            VStack(spacing: 2) {
                                Text(ringTitle).font(ThermoFont.display(measured ? 60 : 26, weight: .semibold)).tracking(measured ? -2 : -0.7)
                                    .foregroundColor(Forge.ink0).lineLimit(measured ? 1 : 2).minimumScaleFactor(0.5)
                                Text(ringLine).bodyFont(16).foregroundColor(Forge.ink1).lineLimit(2).minimumScaleFactor(0.6)
                            }
                            .multilineTextAlignment(.center).padding(.horizontal, 32)
                        }
                        .mintGlow(radius: 220, centerY: 120, strength: 0.18)
                        .accessibilityElement()
                        .accessibilityLabel("Heat test, \(ringTitle), \(ringLine)")
                        RunSteps(states: steps, names: ["Cooling down", "Warming up", "Starting speed", "Under full load"], compact: false)
                        TileRow {
                            let heat = engine.state.thermalState.rawValue
                            StatTile(label: "Temperature", value: HeatLevel.word(heat), color: HeatLevel.color(heat))
                            StatTile(label: "Other work", value: "\(Int((engine.state.systemLoad * 100).rounded()))%")
                        }
                        Text(tip).dsBody(16).multilineTextAlignment(.center).padding(.horizontal, 8)
                        liveChart
                        CoreBars(topology: engine.topology, workerRatios: engine.state.workerRatios,
                                 activeWorkers: threading == .single ? 1 : engine.coreCount)
                    }
                    .padding(.horizontal, DS.pad).padding(.top, 4).padding(.bottom, 24)
                    .frame(maxWidth: Forge.columnWidth)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .animation(.easeInOut(duration: 0.3), value: engine.state.phase)
        .confirmationDialog("Cancel the heat test?", isPresented: $asking, titleVisibility: .visible) {
            Button("Cancel the test", role: .destructive) { engine.abort() }
            Button("Keep going", role: .cancel) {}
        } message: {
            Text("The test ends here and doesn't get a result.")
        }
    }

    /// The run so far against its start speed, over the whole test's length.
    private var liveChart: some View {
        let stamps = engine.state.stamps
        let pct = StressCurve.percentOf(stamps.map(\.ipsTotal), baseline: engine.state.baselineIps)
        let heat = stamps.map { (t: Double($0.elapsedMs) / 1000, level: $0.thermalState) }
        return VStack(alignment: .leading, spacing: 12) {
            Text(measured ? "Speed now: \(Int(capacity.rounded()))% of the start" : "Speed over time").dsTitle(17)
                .fixedSize(horizontal: false, vertical: true)
            if measured && engine.state.attribution != .none {
                ConditionChip(text: attributionWords(engine.state.attribution), kind: engine.state.attribution == .thermal ? .heat : .attention)
            }
            SpeedChart(series: [SpeedSeries.of(elapsedMs: stamps.map(\.elapsedMs), percent: pct, color: DS.mint)],
                       durationS: max(60, engine.state.duration), heat: heat)
                .frame(height: 170)
                .accessibilityElement()
                .accessibilityLabel("Speed so far, against its start speed")
            WrapLayout(spacing: 16, lineSpacing: 6) {
                LegendItem(color: DS.mint, label: "Speed")
                if heat.contains(where: { $0.level > 0 }) { LegendItem(color: DS.ember, label: "Heat level", dashed: true) }
            }
        }
        .dsCard()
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
        let widest = topology.clusters.map(\.count).max() ?? 1
        VStack(alignment: .leading, spacing: 12) {
            Text("Cores at work").dsTitle(17)
            ForEach(0..<topology.clusters.count, id: \.self) { ci in
                let cores = topology.clusters[ci]
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(name(ci)) · \(cores.count)").dsBody(15)
                    HStack(alignment: .bottom, spacing: 6) {
                        ForEach(cores, id: \.self) { core in
                            let active = core < activeWorkers
                            let r = active && core < workerRatios.count ? min(1, max(0, workerRatios[core])) : 0
                            GeometryReader { g in
                                ZStack(alignment: .bottom) {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Forge.interact)
                                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(active ? DS.mint : DS.hair2)
                                        .frame(height: g.size.height * CGFloat(r))
                                }
                            }
                            .frame(height: 40)
                            .animation(.easeOut(duration: 0.35), value: r)
                        }
                        // a smaller group's bars are as wide as the larger one's
                        ForEach(cores.count..<max(cores.count, widest), id: \.self) { _ in Color.clear.frame(height: 40) }
                    }
                }
            }
            Text("Each bar is one core's share of the work against the busiest. \(LeaderboardService.isMac ? "macOS" : "iOS") doesn't report core speeds.")
                .dsBody(14)
        }
        .dsCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cores at work: \(topology.clusters.map(\.count).reduce(0, +)) cores, \(activeWorkers) busy")
    }
}

/** What slowed the run at this moment, in plain words. */
private func attributionWords(_ a: Attribution) -> String {
    switch a {
    case .none: return "Running well"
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

    /// Green for good, amber for a little, orange for a lot (orange is the heat colour).
    var color: Color {
        switch self {
        case .holdsUp: return DS.teal
        case .slowsALittle: return DS.amber
        case .slowsALot: return DS.emberText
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
 The heat test's result, one question on the first screen, "does it slow down when it is hot?": the share of its speed it
 kept, in words, the run as a chart (green until it starts slowing, orange after), when it slows and how hot it got. Below:
 whether it is in the rankings, the speed with the heat level on it, how it was tested, and share / present / export. See
 rankings and Run again stay in reach at the bottom.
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
        KitScreen(title: "Heat test result", onClose: onDismiss) {
            Button("See rankings", action: onCompare).buttonStyle(PrimaryButtonStyle())
            Button("Run again", action: onRunAgain).buttonStyle(QuietButtonStyle(height: 48))
        } content: {
            hero
            speedOverTime
            tiles
            // ── below the first screen ──
            if lostWhileCool { lostSpeedHint }
            VStack(spacing: 0) {
                rankRow
                RowDivider()
                AnchoredButton(action: { ShareService.share(.stress(card), from: $0) }) {
                    ListRowLabel(symbol: "square.and.arrow.up", color: Forge.ink1, title: "Share result", sub: "A picture of this heat test")
                }
                .buttonStyle(RowPressStyle())
                RowDivider()
                ListRow(symbol: "play.rectangle", color: Forge.ink1, title: "Present", sub: "Full screen, for a camera or a reviewer") {
                    AppOverlays.shared.present = .stress(card)
                }
                RowDivider()
                AnchoredButton(action: {
                    ShareService.shareCSV(CsvExport.stress(stamps, baseline: scorecard.baselineIps),
                                          name: ShareLinks.csvFileName(stress: true, device: card.device, date: card.date ?? Date()), from: $0)
                }) { ListRowLabel(symbol: "arrow.down.to.line", color: Forge.ink1, title: "Export CSV", sub: "Every second of this heat test") }
                .buttonStyle(RowPressStyle())
            }
            .clipShape(RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous))
            .softCard()
            heatLevelCard
            conditions
        }
    }

    // MARK: the first screen

    private var hero: some View {
        VStack(spacing: 8) {
            Text("\(x)%").font(ThermoFont.display(92, weight: .semibold)).tracking(-3).foregroundColor(Forge.ink0)
                .lineLimit(1).minimumScaleFactor(0.5)
                .padding(.bottom, -8)
            Text(HeatVerdict.keptLine(minutes: card.minutes, allCores: allCores)).dsBody(17)
            StatusPill(verdict.pill, color: verdict.color).padding(.top, 6)
            if !scorecard.isVerified {
                let why = validityFlagNames(scorecard.validityFlags).map { $0.prefix(1).lowercased() + $0.dropFirst() }.joined(separator: ", ")
                Text("Not verified\(why.isEmpty ? "" : ": \(why)"). It stays on your \(DS.deviceNoun) and isn't ranked.")
                    .dsBody(15, color: DS.amber).padding(.top, 4)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.bottom, 4)
        .modifier(GoodGlow(on: verdict == .holdsUp))
        .accessibilityElement(children: .contain)
    }

    /// The run's speed as % of its start: green until it starts slowing, orange after, a dashed marker, the end value.
    private var speedOverTime: some View {
        let totalS = max(1, Double(stamps.last?.elapsedMs ?? 0) / 1000)
        let span = max(totalS, Double(card.minutes * 60))       // the test's length: "5 min", not the last sample's 4:59
        let series = SpeedSeries.of(elapsedMs: stamps.map(\.elapsedMs), percent: percent, color: DS.mint)
        return VStack(alignment: .leading, spacing: 12) {
            WrapLayout(spacing: 12, lineSpacing: 2) {
                Text("Speed over time").dsTitle(17).accessibilityAddTraits(.isHeader)
                Text("Higher is better").dsBody(15)
            }
            HeatSpeedChart(points: series.points, durationS: span, slowSec: slowSec)
                .frame(height: 190)
                .accessibilityElement()
                .accessibilityLabel("Speed over \(StressCurve.mmss(Int(totalS))): keeps \(x)% of the start speed"
                                    + (slowSec.map { ", starts slowing at \(HeatVerdict.minutes($0))" } ?? ", never slowed below 90%")
                                    + ", hottest heat level \(HeatLevel.word(hottest)).")
        }
        .dsCard()
    }

    /// Slows from · Hottest · End speed. (No battery tile: a run doesn't record the battery.)
    private var tiles: some View {
        TileRow {
            switch slowdown {
            case .at(let s)?: StatTile(label: "Slows from", value: StressCurve.mmss(s), color: DS.emberText)
            case .never?: StatTile(label: "Slows from", value: "Never", color: DS.teal)
            case nil: EmptyView()
            }
            StatTile(label: "Hottest", value: HeatLevel.word(hottest), color: HeatLevel.color(hottest))
            StatTile(label: "End speed", value: "\(Int(scorecard.sustainedRatio.rounded()))%")
        }
    }

    // MARK: below

    /// The speed with the device's heat level over it (iOS reports four levels, not degrees).
    @ViewBuilder private var heatLevelCard: some View {
        if hottest > 0 {
            let totalS = max(1, Double(stamps.last?.elapsedMs ?? 0) / 1000)
            let span = max(totalS, Double(card.minutes * 60))
            let heat = stamps.map { (t: Double($0.elapsedMs) / 1000, level: $0.thermalState) }
            VStack(alignment: .leading, spacing: 12) {
                Text("Speed and heat").dsTitle(17).accessibilityAddTraits(.isHeader)
                SpeedChart(series: [SpeedSeries.of(elapsedMs: stamps.map(\.elapsedMs), percent: percent, color: DS.mint)],
                           durationS: span, heat: heat, markerSec: slowSec)
                    .frame(height: 190)
                    .accessibilityElement()
                    .accessibilityLabel("Speed and heat level over \(StressCurve.mmss(Int(totalS))). Hottest heat level \(HeatLevel.word(hottest)).")
                WrapLayout(spacing: 16, lineSpacing: 6) {
                    LegendItem(color: DS.mint, label: "Speed")
                    LegendItem(color: DS.ember, label: "Heat level", dashed: true)
                }
                Text("\(LeaderboardService.isMac ? "macOS" : "iOS") reports four heat levels, not degrees.").dsBody(14)
            }
            .dsCard()
        }
    }

    private var conditions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How it was tested").dsTitle(17).accessibilityAddTraits(.isHeader)
            WrapLayout {
                ConditionChip(text: scorecard.isVerified ? "Verified" : "Not verified", kind: scorecard.isVerified ? .good : .attention)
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
            Text("It slowed down while still cool").dsTitle(17).fixedSize(horizontal: false, vertical: true)
            Text("That's usually a power setting, not heat. A 30-second check finds it.").dsBody(15)
            Button("Find my lost speed") { AppOverlays.shared.lostSpeed = true }
                .buttonStyle(SmallButtonStyle(color: DS.amber)).padding(.top, 2)
        }
        .dsCard()
    }

    /**
     What happened to the run, as on the speed test's result: on the rankings, being added, will be added when online, or not
     added (with "Add it" for just this one when sharing is off, or the reason).
     */
    private var rankRow: RankStatusRow {
        if let submitMsg { return RankStatusRow(mark: .done, text: submitMsg) }
        if !scorecard.isVerified {
            return RankStatusRow(mark: .off, text: "Not in the rankings", note: "Only verified runs go to the rankings. This one is kept on your \(DS.deviceNoun).",
                                 error: submitError)
        }
        if submitting { return RankStatusRow(mark: .busy, text: "Adding to the rankings…") }
        if autoWillSend {
            return RankStatusRow(mark: .waiting, text: online ? "Adding to the rankings…" : "Will be added when you are online")
        }
        return RankStatusRow(mark: .off, text: "Not in the rankings",
                             note: online ? nil : "Turn Wi-Fi or mobile data back on to add it. The run is saved.",
                             error: submitError, enabled: online && !submitting, onAdd: canSubmit ? onSubmit : nil)
    }

    /// Sharing is on, this is a build that really sends, and the send hasn't failed.
    private var autoWillSend: Bool { autoSendStore.state.isOn && AutoSend.releaseBuild && scorecard.isVerified && submitError == nil }
}

/// The soft light behind a good result's number.
private struct GoodGlow: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on { content.mintGlow(radius: 260, centerY: 70, strength: 0.16) } else { content }
    }
}

/**
 The heat result's chart: the run's speed as % of its start, green until it starts slowing and orange after, a dashed marker
 "Starts slowing at 8 min", and a dot with the end value. 100 % at the top; three to five lines below it.
 */
struct HeatSpeedChart: View {
    let points: [(t: Double, pct: Double)]
    let durationS: Double
    let slowSec: Int?

    private static let leftPad: CGFloat = 44

    /// 100 % is the top (the start speed is the run's own 95th percentile, so a few samples sit a little above it: they
    /// run along the top line).
    private var topValue: Double { 100 }
    private var bottomValue: Double {
        let m = points.map(\.pct).min() ?? 100
        let b = max(0, min(80, ((m - 4) / 10).rounded(.down) * 10))
        return b < 60 ? (b / 20).rounded(.down) * 20 : b            // the wide steps of 20 end on a line
    }

    var body: some View {
        let span = max(1, durationS)
        VStack(spacing: 6) {
            Canvas { ctx, size in
                let top = topValue, bottom = bottomValue
                let plot = CGRect(x: Self.leftPad, y: 6, width: size.width - Self.leftPad - 8, height: size.height - 12)
                func y(_ v: Double) -> CGFloat { plot.minY + CGFloat((top - max(bottom, min(top, v))) / (top - bottom)) * plot.height }
                func x(_ t: Double) -> CGFloat { plot.minX + CGFloat(min(1, max(0, t / span))) * plot.width }
                // the grid from the top, every 10 % (every 20 % when it reaches far down)
                let step: Double = top - bottom > 40 ? 20 : 10
                var g = top
                while g >= bottom - 0.001 {
                    var p = Path(); p.move(to: CGPoint(x: plot.minX, y: y(g))); p.addLine(to: CGPoint(x: plot.maxX, y: y(g)))
                    ctx.stroke(p, with: .color(DS.divider), lineWidth: 1)
                    ctx.draw(Text("\(Int(g))%").font(ThermoFont.fixed(13)).foregroundColor(Forge.ink1),
                             at: CGPoint(x: Self.leftPad - 6, y: y(g)), anchor: .trailing)
                    g -= step
                }
                guard points.count > 1 else { return }
                // the marker, under the line
                if let s = slowSec {
                    let px = x(Double(s))
                    var p = Path(); p.move(to: CGPoint(x: px, y: plot.minY)); p.addLine(to: CGPoint(x: px, y: plot.maxY))
                    ctx.stroke(p, with: .color(DS.ember.opacity(0.7)), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    // on whichever side of the marker has room for the words; the shorter ones if neither has
                    func label(_ text: String) -> (Text, CGFloat) {
                        let t = Text(text).font(ThermoFont.fixed(14, weight: .semibold)).foregroundColor(DS.emberText)
                        return (t, ctx.resolve(t).measure(in: CGSize(width: 1000, height: 40)).width)
                    }
                    let full = label("Starts slowing at \(StressCurve.mmss(s))"), short = label("Slows at \(StressCurve.mmss(s))")
                    let right = plot.maxX - px - 10, left = px - plot.minX - 10
                    let pick = right >= full.1 || left >= full.1 ? full : short
                    let onRight = right >= pick.1 || right >= left
                    let from = onRight ? min(px + 8, plot.maxX - pick.1) : max(plot.minX, px - 8 - pick.1)
                    // on a narrow chart the words may cross the marker: it makes way for them
                    ctx.fill(Path(CGRect(x: from - 3, y: plot.maxY - 24, width: pick.1 + 6, height: 20)), with: .color(Forge.surface))
                    ctx.draw(pick.0, at: CGPoint(x: from, y: plot.maxY - 14), anchor: .leading)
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
                ctx.stroke(mint, with: .color(DS.mint), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                ctx.stroke(ember, with: .color(DS.ember), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                // the end: a dot and its value
                if let last = points.last {
                    let c = CGPoint(x: x(last.t), y: y(last.pct))
                    let col = slowSec == nil ? DS.mint : DS.ember
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - 5, y: c.y - 5, width: 10, height: 10)), with: .color(col))
                    ctx.draw(Text("\(Int(last.pct.rounded()))%").font(ThermoFont.fixed(16, weight: .semibold)).foregroundColor(Forge.ink0),
                             at: CGPoint(x: c.x - 4, y: c.y - 16), anchor: .trailing)
                }
            }
            HStack {
                Text("Start")
                Spacer()
                if span >= 120 { Text(SpeedChart.timeLabel(span / 2)); Spacer() }
                Text(SpeedChart.timeLabel(span))
            }
            .font(ThermoFont.fixed(13)).foregroundColor(Forge.ink1)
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
        KitScreen(title: "Live sensors", onClose: onClose) {
            Text("What your \(DS.deviceNoun) reports right now. The heat test draws on the same panels while it runs.").dsBody(17)
                .padding(.horizontal, 4)
            heatCard
            powerCard
            CoreBars(topology: engine.topology, workerRatios: engine.state.workerRatios,
                     activeWorkers: threading == .single ? 1 : engine.coreCount)
        }
        .onAppear { UIDevice.current.isBatteryMonitoringEnabled = true }
    }

    private var heatCard: some View {
        let now = engine.state.thermalState.rawValue
        let history = engine.state.stamps.map { (t: Double($0.elapsedMs) / 1000, level: $0.thermalState) }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Heat level").dsTitle(17)
                Spacer()
                Text(HeatLevel.word(now)).font(ThermoFont.display(22, weight: .semibold)).foregroundColor(HeatLevel.color(now))
            }
            // four steps, each with its name under it
            HStack(alignment: .top, spacing: 6) {
                ForEach(0..<4, id: \.self) { l in
                    VStack(alignment: .leading, spacing: 6) {
                        Capsule().fill(l <= now ? (l == 0 ? DS.mint : l == 1 ? DS.amber : DS.ember) : DS.track).frame(height: 8)
                        Text(HeatLevel.word(l)).dsCaption(14, color: l == now ? Forge.ink0 : Forge.ink1).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if history.count > 1 {
                SpeedChartHeatOnly(history: history).frame(height: 44)
            }
            Text("\(LeaderboardService.isMac ? "macOS" : "iOS") reports four heat levels, not degrees.").dsBody(14)
        }
        .dsCard()
        .accessibilityElement(children: .combine)
    }

    private var powerCard: some View {
        let mac = LeaderboardService.isMac
        let level = UIDevice.current.batteryLevel
        let charging = deviceCharging()
        let low = ProcessInfo.processInfo.isLowPowerModeEnabled
        return VStack(alignment: .leading, spacing: 4) {
            Text("Power").dsTitle(17).padding(.bottom, 4)
            if !mac {
                FactRow(label: "Battery", value: level >= 0 ? "\(Int((level * 100).rounded()))%\(charging ? ", charging" : "")" : "Unknown",
                        color: charging ? DS.amber : Forge.ink0, minHeight: 48)
                RowDivider(inset: 0)
            }
            FactRow(label: "Low Power Mode", value: low ? "On" : "Off", color: low ? DS.amber : Forge.ink0, minHeight: 48)
            RowDivider(inset: 0)
            FactRow(label: "Processor busy with other work", value: "\(Int((engine.state.systemLoad * 100).rounded()))%", minHeight: 48)
        }
        .dsCard()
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
