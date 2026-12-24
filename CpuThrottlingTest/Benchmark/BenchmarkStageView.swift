import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// BENCHMARK STAGE — full screen while the benchmark runs: which test, its live
// rate, a view of the work (CPU threads, the MEM block map, the GPU scene …),
// and the five sections as steps. Dark, so a test's own picture stands out; only
// the cool-down before the first test is on the app's pale ground.
// ─────────────────────────────────────────────────────────────────────────────

enum BenchColor {
    static let cpu = Color(hex: 0xE8C547)       // gold
    static let mem = Color(hex: 0xF2A65A)       // copper
    static let memWrite = Color(hex: 0xFF7A6B)  // coral
    static let ai = Color(hex: 0xC792EA)        // lavender
    static func gpu(_ t: GpuTest) -> Color {
        switch t { case .lakeValley: return ForgeStage.phaseCalibration; case .neonCity: return RampStage.at(0.85); case .neonCityRT: return ForgeStage.phaseCooldown }
    }
    static func ux(_ t: UxTest) -> Color {
        switch t {
        case .web: return ForgeStage.phaseMeasured
        case .scroll: return Color(hex: 0x6FE3A0)
        case .gallery: return Color(hex: 0x7FD6E8)
        case .photo: return Color(hex: 0xFF8FB1)
        case .video: return Color(hex: 0x6FA8FF)
        case .export: return Color(hex: 0xFFB077)
        case .qr: return RampStage.at(0.55)
        }
    }
}

struct BenchmarkStageView: View {
    @ObservedObject var engine: BenchmarkEngine
    @State private var lastElapsed = 0.0     // between two tests no test is current: the progress holds

    private var accent: Color {
        engine.cpuTest != nil ? BenchColor.cpu : engine.memTest != nil ? BenchColor.mem : engine.aiTest != nil ? BenchColor.ai
            : engine.gpuTest.map(BenchColor.gpu) ?? engine.uxTest.map(BenchColor.ux) ?? ForgeStage.phaseCooldown
    }

    /// The section running now (0 CPU … 4 AI), from the test that is current; nil while getting ready or between tests.
    private var sectionIndex: Int? {
        engine.cpuTest != nil ? 0 : engine.memTest != nil ? 1 : engine.gpuTest != nil ? 2 : engine.uxTest != nil ? 3 : engine.aiTest != nil ? 4 : nil
    }

    private var elapsed: Double { max(BenchRunProgress.elapsed(engine), engine.phase == .running ? lastElapsed : 0) }

    @State private var asking = false

    /// The whole run as 0…1, by the seconds each section takes (the same plan the strip always drew).
    private var fraction: Double {
        let total = BenchRunProgress.sectionSeconds.reduce(0, +)
        return total > 0 ? min(1, max(0, elapsed / total)) : 0
    }
    private var remainingSeconds: Int { max(0, Int((Double(RunPlan.benchmarkSeconds) - elapsed).rounded(.up))) }
    private var preparing: Bool { engine.phase == .preparing }
    private var activeSection: Int { sectionIndex ?? BenchRunProgress.section(at: elapsed) }

    /// Once the first test starts the screen is dark until the last one ends, so it never flashes between two of them.
    private var look: RunPalette { preparing ? .light : .stage }

    /**
     The speed test's running screen: "Speed test" and Cancel on top, a progress ring with the percent, the five sections as
     steps, the heat level and the battery, and one calm line. Between two tests (and while getting ready) the ring and steps
     fill the screen. While a test shows its own picture (the graphics and smoothness tests draw to a live surface that has to
     stay visible and on top), that picture, in the place and the size it always had, stays in the middle, with a small ring
     above it and the steps and the readings in a row under it.
     */
    var body: some View {
        ZStack {
            look.ground.ignoresSafeArea()
            VStack(spacing: 0) {
                RunTopBar(title: "Speed test", look: look, onCancel: { asking = true })
                    .frame(maxWidth: Forge.columnWidth).padding(.horizontal, 20)
                if stageShowing {
                    header
                        .frame(maxWidth: Forge.columnWidth).padding(.horizontal, 20).padding(.top, 6)
                }
                Spacer(minLength: 12)
                Group {
                    if let test = engine.cpuTest {
                        CpuStageView(test: test, progress: engine.cpuProgress, accent: BenchColor.cpu)
                    } else if let test = engine.memTest {
                        MemStageView(test: test, progress: engine.memProgress)
                    } else if let page = engine.webPage {
                        WebBenchView(page: page, engine: engine)
                            .id(page)
                            .aspectRatio(16 / 9, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    } else if engine.uxTest == .video {
                        ZStack(alignment: .bottom) {
                            Color.black
                            if let img = engine.videoFrame { Image(uiImage: img).resizable().scaledToFit() }
                            if let osd = engine.videoOsd { VideoOsdBar(osd: osd, accent: BenchColor.ux(.video)).padding(10) }
                        }
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    } else if engine.uxTest == .export {
                        // the frame being encoded, and an editor's export sheet under it
                        VStack(spacing: 12) {
                            ZStack {
                                Color.black
                                if let img = engine.videoFrame { Image(uiImage: img).resizable().scaledToFit() }
                            }
                            .aspectRatio(16 / 9, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            if let st = engine.exportStage { ExportDialogView(st: st, accent: BenchColor.ux(.export)).frame(maxWidth: 600) }
                        }
                    } else if engine.aiTest != nil {
                        AiStageView(visual: engine.aiVisual, accent: BenchColor.ai)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    } else if engine.uxTest == .qr {
                        QrStageView(frame: engine.qrFrame, found: engine.qrFound, accent: BenchColor.ux(.qr))
                            .aspectRatio(16 / 9, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    } else if engine.gpuTest != nil || engine.uxTest == .photo, let bench = GpuBench.shared {
                        GpuFrameView(bench: bench)
                            .aspectRatio(16 / 9, contentMode: .fit)
                            .overlay { if engine.uxTest == .photo { PhotoPanelLabels() } }
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    } else {
                        // getting ready, between two tests: the run at a glance
                        RunningOverview(engine: engine, fraction: fraction, remaining: remainingSeconds, states: stepStates, look: look)
                    }
                }
                .padding(.horizontal, 20)
                Spacer(minLength: 12)
                if engine.inBackground {
                    Text("Keep ThermoHammer in front: a covered window runs slower, so this run is now unverified.")
                        .bodyFont(14, weight: .semibold).foregroundColor(look.amber)
                        .multilineTextAlignment(.center).padding(.horizontal, 20).padding(.bottom, 8)
                }
                if stageShowing {
                    VStack(spacing: 10) {
                        RunSteps(states: stepStates, compact: true, look: look)
                        RunVitals(look: look)
                        RunTip(look: look).padding(.top, 2)
                    }
                    .frame(maxWidth: Forge.columnWidth).padding(.horizontal, 20).padding(.bottom, 12)
                }
            }
        }
        .animation(.easeInOut(duration: 0.35), value: preparing)
        .confirmationDialog("Cancel the speed test?", isPresented: $asking, titleVisibility: .visible) {
            Button("Cancel the test", role: .destructive) { engine.stop() }
            Button("Keep going", role: .cancel) {}
        } message: {
            Text("The test ends here and isn't scored.")
        }
        .onChange(of: Int(BenchRunProgress.elapsed(engine))) { e in if e > 0 { lastElapsed = max(lastElapsed, Double(e)) } }
    }

    /// Done / testing now / next / waiting, one per section, in the order they run.
    private var stepStates: [RunStepState] {
        DS.sectionKeys.indices.map { i in
            if preparing { return i == 0 ? .next : .waiting }
            let fill = BenchRunProgress.fill(section: i, elapsed: elapsed)
            if i == activeSection { return fill >= 1 && sectionIndex == nil ? .done : .now }
            if i < activeSection { return .done }
            return i == activeSection + 1 ? .next : .waiting
        }
    }

    /// A test's own picture is on screen (not the overview).
    private var stageShowing: Bool {
        engine.cpuTest != nil || engine.memTest != nil || engine.webPage != nil || engine.uxTest == .video || engine.uxTest == .export
            || engine.aiTest != nil || engine.uxTest == .qr || ((engine.gpuTest != nil || engine.uxTest == .photo) && GpuBench.shared != nil)
    }

    /// Above a test's picture: the small ring with the percent, what is being measured, the time left, the live rate.
    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            RunRing(fraction: fraction, size: 76, line: 8, look: look) {
                Text("\(Int((fraction * 100).rounded()))%").font(ThermoFont.display(20, weight: .semibold)).foregroundColor(ForgeStage.ink0)
                    .minimumScaleFactor(0.7).lineLimit(1)
            }
            .accessibilityElement()
            .accessibilityLabel("Progress \(Int((fraction * 100).rounded())) percent, \(BenchRunProgress.timeLeft(remainingSeconds))")
            VStack(alignment: .leading, spacing: 3) {
                if let t = engine.cpuTest {
                    Text("Test \(t.number) of \(CpuTest.allCases.count) · \(BenchRunProgress.nice(t.title))").bodyFont(15, weight: .semibold).foregroundColor(ForgeStage.ink0)
                    Text(engine.cpuProgress?.kernel ?? "").font(ThermoFont.mono(12)).foregroundColor(ForgeStage.ink1)
                } else if let t = engine.memTest {
                    Text("Test \(t.number) of \(MemTest.allCases.count) · \(BenchRunProgress.nice(t.title))").bodyFont(15, weight: .semibold).foregroundColor(ForgeStage.ink0)
                    Text(engine.memProgress?.measure ?? t.labels[0]).font(ThermoFont.mono(12)).foregroundColor(ForgeStage.ink1)
                } else if let t = engine.gpuTest {
                    Text("Test \(t.number) of \(GpuTest.allCases.count) · \(BenchRunProgress.nice(t.title))").bodyFont(15, weight: .semibold).foregroundColor(ForgeStage.ink0)
                    Text("\(GpuBench.shared?.name ?? "GPU") · 1920×1080 offscreen").font(ThermoFont.mono(12)).foregroundColor(ForgeStage.ink1)
                } else if let t = engine.uxTest {
                    Text("Test \(t.number) of \(UxTest.allCases.count) · \(BenchRunProgress.nice(t.title))").bodyFont(15, weight: .semibold).foregroundColor(ForgeStage.ink0)
                    Text(engine.uxDetail).font(ThermoFont.mono(12)).foregroundColor(ForgeStage.ink1).lineLimit(1)
                } else if let t = engine.aiTest {
                    Text("Test \(t.number) of \(AiTest.allCases.count) · \(BenchRunProgress.nice(t.title))").bodyFont(15, weight: .semibold).foregroundColor(ForgeStage.ink0)
                    Text(engine.aiDetail).font(ThermoFont.mono(12)).foregroundColor(ForgeStage.ink1).lineLimit(1).minimumScaleFactor(0.7)
                }
                Text(BenchRunProgress.timeLeft(remainingSeconds)).bodyFont(14).foregroundColor(ForgeStage.ink1)
            }
            Spacer(minLength: 4)
            if let (value, unit) = liveRate {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(value < 100 ? String(format: "%.1f", value) : value.formatted(.number.precision(.fractionLength(0))))
                        .font(ThermoFont.mono(22, weight: .bold)).foregroundColor(ForgeStage.ink0).lineLimit(1).minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                    Text(unit.lowercased()).font(ThermoFont.mono(12, weight: .medium)).foregroundColor(ForgeStage.ink2)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var liveRate: (Double, String)? {
        if engine.cpuTest != nil, let p = engine.cpuProgress, p.rate >= 0 { return (p.rate, "OPS/S") }
        if engine.memTest != nil, let p = engine.memProgress, p.rate >= 0 { return (p.rate, p.unit) }
        if engine.gpuTest != nil, engine.gpuFps >= 0 { return (engine.gpuFps, "FPS") }
        if engine.uxTest != nil, engine.uxValue >= 0 { return (engine.uxValue, engine.uxUnit) }
        if engine.aiTest != nil, engine.aiRate >= 0 { return (engine.aiRate, "INF/S") }
        return nil
    }
}

/** Where the benchmark is in its plan: seconds done, which section, each section's fill. */
enum BenchRunProgress {
    static let sectionSeconds: [Double] = [
        Double(CpuTest.allCases.reduce(0) { $0 + $1.seconds }), Double(MemTest.allCases.reduce(0) { $0 + $1.seconds }),
        Double(GpuTest.allCases.reduce(0) { $0 + $1.seconds }), Double(UxTest.allCases.reduce(0) { $0 + $1.seconds }),
        Double(AiTest.allCases.reduce(0) { $0 + $1.seconds }),
    ]

    @MainActor static func elapsed(_ engine: BenchmarkEngine) -> Double {
        let s = sectionSeconds
        if let t = engine.cpuTest {
            return Double(CpuTest.allCases.filter { $0.number < t.number }.reduce(0) { $0 + $1.seconds }) + (engine.cpuProgress?.fraction ?? 0) * Double(t.seconds)
        }
        if let t = engine.memTest {
            return s[0] + Double(MemTest.allCases.filter { $0.number < t.number }.reduce(0) { $0 + $1.seconds }) + (engine.memProgress?.fraction ?? 0) * Double(t.seconds)
        }
        if let t = engine.gpuTest {
            return s[0] + s[1] + Double(GpuTest.allCases.filter { $0.number < t.number }.reduce(0) { $0 + $1.seconds }) + engine.gpuProgress * Double(t.seconds)
        }
        if let t = engine.uxTest {
            return s[0] + s[1] + s[2] + Double(UxTest.allCases.filter { $0.number < t.number }.reduce(0) { $0 + $1.seconds }) + engine.uxProgress * Double(t.seconds)
        }
        if let t = engine.aiTest {
            return s[0] + s[1] + s[2] + s[3] + Double(AiTest.allCases.filter { $0.number < t.number }.reduce(0) { $0 + $1.seconds }) + engine.aiProgress * Double(t.seconds)
        }
        return 0
    }

    /// The section a number of seconds falls in (0…4).
    static func section(at elapsed: Double) -> Int {
        var start = 0.0
        for (i, d) in sectionSeconds.enumerated() {
            if elapsed < start + d { return i }
            start += d
        }
        return sectionSeconds.count - 1
    }

    static func fill(section i: Int, elapsed: Double) -> Double {
        let start = sectionSeconds.prefix(i).reduce(0, +)
        return max(0, min(1, (elapsed - start) / sectionSeconds[i]))
    }

    /// "1 min 30 s left", "2 min left", "40 s left".
    static func timeLeft(_ seconds: Int) -> String {
        guard seconds >= 60 else { return "\(seconds) s left" }
        return seconds % 60 == 0 ? "\(seconds / 60) min left" : "\(seconds / 60) min \(seconds % 60) s left"
    }

    /// "LAKE VALLEY" → "Lake Valley", keeping the acronyms.
    static func nice(_ title: String) -> String {
        let keep: Set<String> = ["JSON", "XML", "RAM", "QR", "RT", "AI", "CPU", "GPU", "&"]
        return title.split(separator: " ").map { w in keep.contains(String(w)) ? String(w) : w.capitalized }.joined(separator: " ")
    }
}

/** The running screen's colours: the app's own while it gets ready, the dark stage's from the first test on. */
struct RunPalette {
    let ground, ink0, ink1, ink2, card, track, line, waiting, fill, onFill, accent, amber, hot: Color

    static let light = RunPalette(ground: Forge.bg, ink0: Forge.ink0, ink1: Forge.ink1, ink2: Forge.ink2, card: Forge.surface,
                                  track: DS.track, line: DS.divider, waiting: DS.hair2, fill: DS.mint, onFill: DS.onTeal,
                                  accent: DS.teal, amber: DS.amber, hot: DS.emberText)
    static let stage = RunPalette(ground: ForgeStage.bg, ink0: ForgeStage.ink0, ink1: ForgeStage.ink1, ink2: ForgeStage.ink2, card: ForgeStage.surface,
                                  track: ForgeStage.track, line: ForgeStage.divider, waiting: ForgeStage.hair2, fill: ForgeStage.teal,
                                  onFill: ForgeStage.onTeal, accent: ForgeStage.teal, amber: ForgeStage.amber, hot: ForgeStage.emberText)

    var isStage: Bool { ground == ForgeStage.bg }

    /// The heat level's colour: green while cool, amber when warm, orange from hot on.
    func heat(_ raw: Int) -> Color { raw == 0 ? accent : raw == 1 ? amber : hot }
}

extension View {
    /// The running screen's card: white with a soft shadow on the pale ground, a flat dark one on the stage.
    @ViewBuilder func runCard(radius: CGFloat, look: RunPalette) -> some View {
        if look.isStage { background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(look.card)) }
        else { softCard(radius: radius) }
    }
}

/**
 Getting ready or between two tests: the ring with the percent and the time left, the five sections as steps, the heat level
 and the battery, and one calm line. It shrinks the ring, then scrolls, rather than clip on a small screen or a large text size.
 */
private struct RunningOverview: View {
    @ObservedObject var engine: BenchmarkEngine
    let fraction: Double
    let remaining: Int
    let states: [RunStepState]
    let look: RunPalette

    var body: some View {
        ViewThatFits(in: .vertical) {
            content(ring: 240)
            content(ring: 170)
            ScrollView(showsIndicators: false) { content(ring: 200).padding(.vertical, 4) }
        }
        .frame(maxWidth: Forge.columnWidth)
    }

    private func content(ring: CGFloat) -> some View {
        let preparing = engine.phase == .preparing
        let percent = Int((fraction * 100).rounded())
        return VStack(spacing: 18) {
            RunRing(fraction: preparing ? 0 : fraction, size: ring, line: ring * 15 / 240, look: look) {
                VStack(spacing: 2) {
                    if preparing {
                        Text(engine.preparingBusy ? "Waiting" : "Getting ready").font(ThermoFont.display(ring >= 220 ? 26 : 22, weight: .semibold)).tracking(-0.7)
                            .foregroundColor(look.ink0).multilineTextAlignment(.center).minimumScaleFactor(0.6)
                        Text("\(engine.preparingElapsed) s").bodyFont(16).foregroundColor(look.ink1)
                    } else {
                        Text("\(percent)%").font(ThermoFont.display(ring >= 220 ? 60 : 46, weight: .semibold)).tracking(-2).foregroundColor(look.ink0)
                            .lineLimit(1).minimumScaleFactor(0.5)
                        Text(BenchRunProgress.timeLeft(remaining)).bodyFont(16).foregroundColor(look.ink1).lineLimit(2)
                            .multilineTextAlignment(.center).minimumScaleFactor(0.6)
                    }
                }
                .padding(.horizontal, ring * 0.13)
            }
            .modifier(RingGlow(on: !look.isStage, ring: ring))
            .accessibilityElement()
            .accessibilityLabel(preparing ? "Getting ready" : "Progress \(percent) percent, \(BenchRunProgress.timeLeft(remaining))")
            RunSteps(states: states, compact: false, look: look)
            RunVitals(look: look)
            if preparing {
                Text(engine.preparingBusy ? "Your \(DS.deviceNoun) is busy with other work. The test starts by itself when it is quiet."
                     : "Letting your \(DS.deviceNoun) cool first, so every run starts the same. The test starts by itself.")
                    .bodyFont(16).foregroundColor(look.ink1).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
            } else {
                RunTip(look: look)
            }
        }
    }
}

/// The soft green light behind the ring, on the pale ground only.
private struct RingGlow: ViewModifier {
    let on: Bool
    let ring: CGFloat
    func body(content: Content) -> some View {
        if on { content.mintGlow(radius: ring * 0.9, centerY: ring / 2, strength: 0.18) } else { content }
    }
}

// MARK: - The running screen's parts

enum RunStepState { case done, now, next, waiting }

/** The test's name and Cancel: Cancel asks first, and a run stopped this way gets no score. */
struct RunTopBar: View {
    let title: String
    var look: RunPalette = .light
    let onCancel: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Text(title).dsH1(26, color: look.ink0).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button(action: onCancel) {
                Text("Cancel").dsTitle(15, color: look.ink0).fixedSize()
                    .padding(.horizontal, 18).frame(minHeight: 44)
                    .background(Capsule().fill(look.isStage ? ForgeStage.interact : Forge.interact))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cancel the \(title.lowercased())")
        }
        .frame(minHeight: 60)
    }
}

/** A ring that fills clockwise from the top, with whatever words belong inside it. */
struct RunRing<Center: View>: View {
    let fraction: Double
    let size: CGFloat
    let line: CGFloat
    var look: RunPalette = .light
    @ViewBuilder var center: () -> Center
    var body: some View {
        ZStack {
            Circle().stroke(look.track, lineWidth: line)
            Circle().trim(from: 0, to: max(0.002, min(1, fraction)))
                .stroke(look.fill, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(fraction > 0 ? 1 : 0)
            center().dynamicTypeSize(...DynamicTypeSize.xLarge)      // the ring doesn't grow with the text
        }
        .padding(line / 2)
        .frame(width: size, height: size)
    }
}

/** A run's steps: done (a green check), testing now (a green dot in a halo), next and waiting (an empty ring). */
struct RunSteps: View {
    let states: [RunStepState]
    /// The steps' names; the speed test's five sections unless given.
    var names: [String] = DS.sectionKeys.map(DS.sectionTitle)
    let compact: Bool
    var look: RunPalette = .light
    @Environment(\.dynamicTypeSize) private var type

    private func word(_ s: RunStepState) -> String {
        switch s { case .done: return "Done"; case .now: return "Testing now"; case .next: return "Next"; case .waiting: return "Waiting" }
    }

    private func icon(_ s: RunStepState, _ size: CGFloat) -> some View {
        ZStack {
            switch s {
            case .done:
                Circle().fill(look.fill)
                Image(systemName: "checkmark").font(.system(size: size * 0.46, weight: .bold)).foregroundColor(look.onFill)
            case .now:
                Circle().fill(look.fill.opacity(look.isStage ? 0.24 : 0.18))
                Circle().fill(look.fill).frame(width: size * 0.46, height: size * 0.46)
            case .next, .waiting:
                Circle().strokeBorder(look.waiting, lineWidth: 2)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    var body: some View {
        if compact {
            HStack(alignment: .top, spacing: 2) {
                ForEach(states.indices, id: \.self) { i in
                    VStack(spacing: 5) {
                        icon(states[i], 20)
                        // the short name: five of them share one line
                        Text(names[i] == "Everyday apps" ? "Everyday" : names[i]).bodyFont(12, weight: states[i] == .now ? .semibold : .medium)
                            .foregroundColor(states[i] == .now ? look.accent : states[i] == .done ? look.ink0 : look.ink2)
                            .lineLimit(1).minimumScaleFactor(0.65)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(names[i]), \(word(states[i]).lowercased())")
                }
            }
        } else {
            VStack(spacing: 0) {
                ForEach(states.indices, id: \.self) { i in
                    if i > 0 { Rectangle().fill(look.line).frame(height: 1).padding(.horizontal, 12) }
                    let active = states[i] == .now || states[i] == .done
                    HStack(spacing: 14) {
                        icon(states[i], 26)
                        Text(names[i]).font(ThermoFont.display(17, weight: states[i] == .now ? .semibold : .medium)).tracking(-0.17)
                            .foregroundColor(active ? look.ink0 : look.ink1)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if !type.isAccessibilitySize || states[i] == .now {
                            Text(word(states[i])).bodyFont(15, weight: states[i] == .now ? .semibold : .regular)
                                .foregroundColor(states[i] == .now ? look.accent : look.ink2)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .frame(minHeight: 54)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(names[i]), \(word(states[i]).lowercased())")
                }
            }
            .padding(8)
            .runCard(radius: DS.cardRadius, look: look)
        }
    }
}

/**
 What the device reports while it works: its heat level (iOS gives four levels, not degrees) and its battery. No battery
 tile on a Mac, or where the battery level is unknown (the simulator).
 */
struct RunVitals: View {
    var look: RunPalette = .light
    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { _ in
            let heat = ProcessInfo.processInfo.thermalState.rawValue
            let level = UIDevice.current.batteryLevel
            let charging = UIDevice.current.batteryState == .charging || UIDevice.current.batteryState == .full
            HStack(spacing: 10) {
                tile("Temperature", HeatLevel.word(heat), look.heat(heat))
                if !LeaderboardService.isMac && level >= 0 {
                    tile("Battery", "\(Int((level * 100).rounded()))%", charging ? look.amber : look.ink0, suffix: charging ? "charging" : nil)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { UIDevice.current.isBatteryMonitoringEnabled = true }
    }

    private func tile(_ label: String, _ value: String, _ color: Color, suffix: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).dsCaption(14, color: look.ink1)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(value).font(ThermoFont.display(22, weight: .semibold)).foregroundColor(color).lineLimit(1).minimumScaleFactor(0.6)
                if let suffix { Text(suffix).dsTitle(15, color: color).lineLimit(1).minimumScaleFactor(0.7) }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, look.isStage ? 10 : 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .runCard(radius: DS.tileRadius, look: look)
        .accessibilityElement(children: .combine)
    }
}

/** The one calm line at the bottom. */
struct RunTip: View {
    var look: RunPalette = .light
    var body: some View {
        Text(LeaderboardService.isMac ? "Keep this window in front. It is normal for your Mac to get a little warm."
             : "Leave the screen on and put the \(DS.deviceNoun) down. It is normal for it to get a little warm.")
            .bodyFont(15).foregroundColor(look.ink1).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }
}

/** The test's measurements as chips: done, running, waiting. */
struct StageChips: View {
    let labels: [String]
    let current: Int
    let accent: Color
    var body: some View {
        let cols = [GridItem(.adaptive(minimum: 104), spacing: 8)]
        LazyVGrid(columns: cols, spacing: 8) {
            ForEach(Array(labels.enumerated()), id: \.offset) { i, label in
                let done = i < current, now = i == current
                Text((done ? "✓ " : "") + label)
                    .font(ThermoFont.mono(10, weight: now ? .black : .bold))
                    .foregroundColor(now ? accent : done ? ForgeStage.ink1 : ForgeStage.ink2)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .frame(maxWidth: .infinity)
                    .background(now ? accent.opacity(0.18) : ForgeStage.surface)
                    .cornerRadius(10)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(now ? accent : done ? accent.opacity(0.4) : ForgeStage.hair, lineWidth: 1))
            }
        }
    }
}

// MARK: - CPU

/** The test's kernels, and one lane per thread at work (iOS shows apps no core clocks). */
struct CpuStageView: View {
    let test: CpuTest
    let progress: CpuProgress?
    let accent: Color

    var body: some View {
        let labels = test.labels
        let current = progress.map { labels.firstIndex(of: $0.kernel) ?? 0 } ?? 0
        let threads = progress?.threads ?? 1
        let lanes = ProcessInfo.processInfo.activeProcessorCount
        VStack(spacing: 26) {
            StageChips(labels: labels, current: current, accent: accent)
            TimelineView(.animation) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(0..<lanes, id: \.self) { i in
                        let busy = i < threads
                        let h = busy ? 0.55 + 0.45 * abs(sin(t * 3 + Double(i) * 0.9)) : 0.06
                        VStack(spacing: 4) {
                            ZStack(alignment: .bottom) {
                                RoundedRectangle(cornerRadius: 5).fill(ForgeStage.surface).frame(width: 22, height: 96)
                                RoundedRectangle(cornerRadius: 5).fill(accent.opacity(busy ? 0.35 + 0.65 * h : 0.15)).frame(width: 22, height: 96 * h)
                            }
                            Text("T\(i)").font(ThermoFont.mono(8)).foregroundColor(ForgeStage.ink2)
                        }
                    }
                }
            }
            .frame(height: 120)
            Text(threads > 1 ? "\(threads) threads · every core" : "1 thread · one core")
                .font(ThermoFont.mono(12)).foregroundColor(ForgeStage.ink2)
        }
    }
}

// MARK: - MEM

/** The test's measurements over a block map of the RAM buffer or the test file (reads copper, writes coral). */
struct MemStageView: View {
    let test: MemTest
    let progress: MemProgress?
    @StateObject private var map = BlockMap()

    var body: some View {
        let current = progress.map { test.labels.firstIndex(of: $0.measure) ?? 0 } ?? 0
        VStack(spacing: 20) {
            StageChips(labels: test.labels, current: current, accent: BenchColor.mem)
            TimelineView(.animation) { tl in
                Canvas { ctx, size in
                    map.step(now: tl.date.timeIntervalSinceReferenceDate, access: progress?.access, lanes: test == .ram)
                    map.draw(ctx, size, accent: BenchColor.mem)
                }
            }
            .aspectRatio(CGFloat(BlockMap.cols) / CGFloat(BlockMap.rows) * 0.9, contentMode: .fit)
            Text(progress?.detail ?? "").font(ThermoFont.mono(11)).foregroundColor(ForgeStage.ink2)
                .multilineTextAlignment(.center)
        }
    }
}

/** The buffer or file as cols × rows blocks; each glows when touched and fades. */
final class BlockMap: ObservableObject {
    static let cols = 24, rows = 12
    private var heat = [Float](repeating: 0, count: cols * rows)
    private var written = [Bool](repeating: false, count: cols * rows)
    private var trail: [Int] = []
    private var head: Double = 0
    private var last: Double = 0
    private var hopIn: Double = 0
    private var access: MemAccess?
    private var rng = SplitMix(seed: 11)

    func step(now: Double, access a: MemAccess?, lanes: Bool) {
        if a != access { access = a; heat = heat.map { _ in 0 }; trail.removeAll(); head = 0 }
        let dt = last == 0 ? 0 : min(0.1, now - last)
        last = now
        let fade = Float(exp(-dt * 5))
        for i in heat.indices { heat[i] *= fade }
        func touch(_ i: Int, _ write: Bool) { heat[i] = 1; written[i] = write }
        let cols = Self.cols, rows = Self.rows
        switch a {
        case .read?, .write?:
            let write = a == .write
            let span = lanes ? cols : cols * rows
            let from = Int(head)
            head = (head + dt * (lanes ? 22 : 60)).truncatingRemainder(dividingBy: Double(span))
            var c = from
            while c != Int(head) {
                if lanes { for r in 0..<rows { touch(r * cols + (c + r * 5) % cols, write) } } else { touch(c, write) }
                c = (c + 1) % span
            }
        case .copy?:
            let from = Int(head)
            head = (head + dt * 22).truncatingRemainder(dividingBy: Double(cols))
            var c = from
            while c != Int(head) {
                for r in 0..<(rows / 2) {
                    touch(r * cols + (c + r * 5) % cols, false)
                    touch((r + rows / 2) * cols + (c + r * 5) % cols, true)
                }
                c = (c + 1) % cols
            }
        case .randomRead?, .randomWrite?:
            for _ in 0..<max(1, Int(dt * 160)) { touch(rng.below(heat.count), a == .randomWrite) }
        case .chase?:
            hopIn -= dt
            if hopIn <= 0 {
                hopIn = 0.07
                let next = rng.below(heat.count)
                touch(next, false)
                trail.append(next)
                if trail.count > 7 { trail.removeFirst() }
            }
        case nil: break
        }
    }

    func draw(_ ctx: GraphicsContext, _ size: CGSize, accent: Color) {
        let gap: CGFloat = 3, cols = Self.cols, rows = Self.rows
        let cw = (size.width - gap * CGFloat(cols - 1)) / CGFloat(cols)
        let ch = (size.height - gap * CGFloat(rows - 1)) / CGFloat(rows)
        func rect(_ i: Int) -> CGRect { CGRect(x: CGFloat(i % cols) * (cw + gap), y: CGFloat(i / cols) * (ch + gap), width: cw, height: ch) }
        for i in heat.indices {
            let r = rect(i)
            ctx.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(ForgeStage.surface))
            if heat[i] > 0.02 {
                ctx.fill(Path(roundedRect: r, cornerRadius: 2),
                         with: .color((written[i] ? BenchColor.memWrite : accent).opacity(0.15 + 0.85 * Double(heat[i]))))
            }
        }
        if access == .chase, trail.count > 1 {
            for k in 1..<trail.count {
                var p = Path()
                p.move(to: CGPoint(x: rect(trail[k - 1]).midX, y: rect(trail[k - 1]).midY))
                p.addLine(to: CGPoint(x: rect(trail[k]).midX, y: rect(trail[k]).midY))
                ctx.stroke(p, with: .color(accent.opacity(0.2 + 0.8 * Double(k) / Double(trail.count))), lineWidth: 1.5)
            }
        }
    }
}

// MARK: - progress across the whole benchmark

/** The QR frame under the scanner, with the code it found outlined. */
private struct QrStageView: View {
    let frame: UIImage?
    let found: [CGPoint]?
    let accent: Color

    var body: some View {
        ZStack {
            Color.black
            if let frame { Image(uiImage: frame).resizable().scaledToFit() }
            Canvas { ctx, size in
                guard let pts = found, pts.count >= 3 else { return }
                // frame pixels onto the fitted image
                let s = min(size.width / CGFloat(QrBench.width), size.height / CGFloat(QrBench.height))
                let ox = (size.width - CGFloat(QrBench.width) * s) / 2, oy = (size.height - CGFloat(QrBench.height) * s) / 2
                let mapped = pts.map { CGPoint(x: ox + $0.x * s, y: oy + $0.y * s) }
                var path = Path()
                path.addLines(mapped)
                path.closeSubpath()
                ctx.stroke(path, with: .color(accent.opacity(0.8)), lineWidth: 2)
                for p in mapped { ctx.stroke(Path(ellipseIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10)), with: .color(accent), lineWidth: 2) }
            }
        }
    }
}

/** Names the photo editor's four preview panels (top-left, top-right, bottom-left, bottom-right). */
private struct PhotoPanelLabels: View {
    var body: some View {
        GeometryReader { g in
            ForEach(Array(PhotoEditScene.panels.enumerated()), id: \.offset) { i, name in
                Text("\(i + 1) · \(name)")
                    .font(ThermoFont.mono(7, weight: .bold)).foregroundColor(.white)
                    .padding(.horizontal, 4).padding(.vertical, 2)
                    .background(Color.black.opacity(0.55)).cornerRadius(4)
                    .position(x: g.size.width * (i % 2 == 0 ? 0.25 : 0.75), y: g.size.height * (i < 2 ? 0.06 : 0.56))
            }
        }
    }
}

/** A player's chrome over the decoded clip — timecode, scrub bar, format, bitrate and how far past real time it runs (Android's VideoOsdBar). */
struct VideoOsdBar: View {
    let osd: VideoOsd
    let accent: Color

    private func tc(_ s: Double) -> String { String(format: "%02d:%05.2f", Int(s / 60), s.truncatingRemainder(dividingBy: 60)) }

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 8) {
                Text("▶").foregroundColor(accent)
                Text(verbatim: "\(tc(osd.positionS)) / \(tc(osd.durationS))")
                Spacer(minLength: 4)
                Text(verbatim: osd.format).foregroundColor(ForgeStage.ink1).lineLimit(1).minimumScaleFactor(0.7)
                Text("\(osd.mbps) MBPS").foregroundColor(ForgeStage.ink1)
                Text(osd.speed > 0 ? String(format: "×%.1f REAL TIME", osd.speed) : "×— REAL TIME")
                    .foregroundColor(ForgeStage.onTeal).padding(.horizontal, 6).padding(.vertical, 2)
                    .background(accent).cornerRadius(5)
            }
            .font(ThermoFont.mono(8, weight: .bold))
            .foregroundColor(ForgeStage.ink0)
            GeometryReader { geo in
                let wdt = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(ForgeStage.ink2.opacity(0.35)).frame(height: 3)
                    let f = osd.durationS > 0 ? min(1, max(0, osd.positionS / osd.durationS)) : 0
                    Capsule().fill(accent).frame(width: wdt * f, height: 3)
                    Circle().fill(ForgeStage.ink0).frame(width: 9, height: 9).offset(x: wdt * f - 4.5)
                }
                .frame(height: 10)
            }
            .frame(height: 10)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(ForgeStage.bg.opacity(0.62))
        .cornerRadius(10)
    }
}

/**
 * An editor's export sheet (Android's ExportDialog): the file, its format and encoder, a progress bar of the frames
 * written (the job is a fixed timeline, so this is the export's real progress), time spent and left, the step, and the
 * render queue.
 */
struct ExportDialogView: View {
    let st: ExportStage
    let accent: Color

    var body: some View {
        let j = st.job
        let active = st.queue.firstIndex { $0.job == j } ?? 0
        let ok = ["ENCODING", "FINISHING THE FILE", "CHECKING QUALITY"].contains(st.step)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(verbatim: "⤓ EXPORTING  \(active + 1) OF \(st.queue.count)").font(ThermoFont.mono(8, weight: .bold)).tracking(1).foregroundColor(accent)
                Spacer()
                Text(verbatim: st.speedText)
                    .font(ThermoFont.mono(8, weight: .bold)).foregroundColor(ForgeStage.onTeal)
                    .padding(.horizontal, 6).padding(.vertical, 2).background(accent).cornerRadius(5)
            }
            Text(verbatim: j.fileName).font(ThermoFont.mono(12, weight: .black)).foregroundColor(ForgeStage.ink0).lineLimit(1).minimumScaleFactor(0.8)
                .padding(.top, 8)
            Text(verbatim: "\(j.label) · \(j.width)×\(j.height) · \(j.fps) FPS · \(j.mbps) MBPS · \(st.hardware ? "HARDWARE" : "SOFTWARE")")
                .font(ThermoFont.mono(8)).foregroundColor(ForgeStage.ink1).lineLimit(1).minimumScaleFactor(0.8)
            HStack(spacing: 10) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(ForgeStage.ink2.opacity(0.3))
                        Capsule().fill(LinearGradient(colors: [accent.opacity(0.7), accent], startPoint: .leading, endPoint: .trailing))
                            .frame(width: geo.size.width * st.progress)
                            .animation(.easeOut(duration: 0.22), value: st.progress)
                    }
                }
                .frame(height: 11)
                Text("\(Int(st.progress * 100))%").font(ThermoFont.mono(15, weight: .black)).foregroundColor(ForgeStage.ink0)
                    .frame(minWidth: 46, alignment: .trailing)
            }
            .padding(.top, 10)
            Text(verbatim: "\(st.framesDone) / \(j.frames) FRAMES · " + String(format: "%.1f S · ", st.elapsedS) + st.timeLeftText + st.step)
                .font(ThermoFont.mono(8)).foregroundColor(ok ? ForgeStage.ink1 : RampStage.at(0.85)).lineLimit(1).minimumScaleFactor(0.8)
                .padding(.top, 6)
            Rectangle().fill(ForgeStage.hair).frame(height: 1).padding(.vertical, 9)
            HStack(alignment: .top, spacing: 4) {
                ForEach(st.queue.indices, id: \.self) { i in
                    let item = st.queue[i]
                    let mark = item.state == .done ? "✓" : item.state == .active ? "●" : item.state == .skipped ? "✗" : "○"
                    let color: Color = item.state == .done ? accent : item.state == .active ? ForgeStage.ink0
                        : item.state == .skipped ? RampStage.at(0.85) : ForgeStage.ink2
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(mark) \(item.job.res) \(item.job.label)").font(ThermoFont.mono(8, weight: .bold)).foregroundColor(color).lineLimit(1)
                        Text(item.state == .done ? String(format: "%.0f FPS · %.1f dB", item.fps, item.psnr)
                             : item.state == .active ? (st.fps > 0 ? String(format: "%.0f FPS", st.fps) : "…")
                             : item.state == .skipped ? "0 POINTS" : "QUEUED")
                            .font(ThermoFont.mono(7)).foregroundColor(ForgeStage.ink2).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
        .background(ForgeStage.surface.opacity(0.94))
        .cornerRadius(14)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(accent.opacity(0.35), lineWidth: 1))
    }
}
