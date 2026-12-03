import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// BENCHMARK STAGE — full screen while the benchmark runs: which test, its live
// rate, a view of the work (CPU threads, the MEM block map, later the GPU
// scene), and one progress bar across all five sections.
// ─────────────────────────────────────────────────────────────────────────────

enum BenchColor {
    static let cpu = Color(hex: 0xE8C547)       // gold
    static let mem = Color(hex: 0xF2A65A)       // copper
    static let memWrite = Color(hex: 0xFF7A6B)  // coral
    static let ai = Color(hex: 0xC792EA)        // lavender
    static func gpu(_ t: GpuTest) -> Color {
        switch t { case .lakeValley: return Forge.phaseCalibration; case .neonCity: return Ramp.at(0.85); case .neonCityRT: return Forge.phaseCooldown }
    }
    static func ux(_ t: UxTest) -> Color {
        switch t {
        case .web: return Forge.phaseMeasured
        case .scroll: return Color(hex: 0x6FE3A0)
        case .gallery: return Color(hex: 0x7FD6E8)
        case .photo: return Color(hex: 0xFF8FB1)
        case .video: return Color(hex: 0x6FA8FF)
        case .export: return Color(hex: 0xFFB077)
        case .qr: return Ramp.at(0.55)
        }
    }
}

struct BenchmarkStageView: View {
    @ObservedObject var engine: BenchmarkEngine
    @State private var lastElapsed = 0.0     // between two tests no test is current: the progress holds

    private var accent: Color {
        engine.cpuTest != nil ? BenchColor.cpu : engine.memTest != nil ? BenchColor.mem : engine.aiTest != nil ? BenchColor.ai
            : engine.gpuTest.map(BenchColor.gpu) ?? engine.uxTest.map(BenchColor.ux) ?? Forge.phaseCooldown
    }

    /// The section running now (0 CPU … 4 AI), from the test that is current; nil while getting ready or between tests.
    private var sectionIndex: Int? {
        engine.cpuTest != nil ? 0 : engine.memTest != nil ? 1 : engine.gpuTest != nil ? 2 : engine.uxTest != nil ? 3 : engine.aiTest != nil ? 4 : nil
    }

    private var elapsed: Double { max(BenchRunProgress.elapsed(engine), engine.phase == .running ? lastElapsed : 0) }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                TimelineView(.periodic(from: .now, by: 2)) { _ in
                    let done = elapsed
                    let at = BenchRunProgress.section(at: done)
                    RunStrip(dot: sectionIndex.map { DS.sectionColor(DS.sectionKeys[$0]) } ?? DS.ice,
                             title: engine.phase == .preparing ? "Getting ready" : DS.sectionName(DS.sectionKeys[sectionIndex ?? at]),
                             step: engine.phase == .preparing ? nil : "\((sectionIndex ?? at) + 1) of 5",
                             segments: DS.sectionKeys.indices.map { (DS.sectionColor(DS.sectionKeys[$0]), BenchRunProgress.fill(section: $0, elapsed: done)) },
                             heat: ProcessInfo.processInfo.thermalState.rawValue,
                             stopTitle: "Stop the benchmark? This run won't get a score.",
                             onStop: { engine.stop() })
                }
                if stageShowing {
                    header
                        .padding(.horizontal, 20).padding(.top, 10)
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
                        // getting ready, between two tests: the run at a glance (Running.dc.html)
                        RunningOverview(engine: engine, elapsed: elapsed, current: sectionIndex)
                    }
                }
                .padding(.horizontal, 20)
                Spacer(minLength: 12)
                if engine.inBackground {
                    Text("Keep ThermoHammer in front: a covered window runs slower, so this run is now unverified.")
                        .font(ThermoFont.display(13, weight: .bold)).foregroundColor(DS.amber)
                        .multilineTextAlignment(.center).padding(.horizontal, 20).padding(.bottom, 8)
                }
                if stageShowing {
                    let remaining = max(0, Int((Double(RunPlan.benchmarkSeconds) - elapsed).rounded(.up)))
                    Text("About \(StressCurve.mmss(remaining)) left · keep the app open")
                        .font(ThermoFont.mono(11)).foregroundColor(Forge.ink2)
                        .padding(.bottom, 12)
                }
            }
        }
        .onChange(of: Int(BenchRunProgress.elapsed(engine))) { e in if e > 0 { lastElapsed = max(lastElapsed, Double(e)) } }
    }

    /// A test's own picture is on screen (not the overview).
    private var stageShowing: Bool {
        engine.cpuTest != nil || engine.memTest != nil || engine.webPage != nil || engine.uxTest == .video || engine.uxTest == .export
            || engine.aiTest != nil || engine.uxTest == .qr || ((engine.gpuTest != nil || engine.uxTest == .photo) && GpuBench.shared != nil)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                if let t = engine.cpuTest {
                    Text("Test \(t.number) of \(CpuTest.allCases.count) · \(BenchRunProgress.nice(t.title))").font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0)
                    Text(engine.cpuProgress?.kernel ?? "").font(ThermoFont.mono(11)).foregroundColor(Forge.ink1)
                } else if let t = engine.memTest {
                    Text("Test \(t.number) of \(MemTest.allCases.count) · \(BenchRunProgress.nice(t.title))").font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0)
                    Text(engine.memProgress?.measure ?? t.labels[0]).font(ThermoFont.mono(11)).foregroundColor(Forge.ink1)
                } else if let t = engine.gpuTest {
                    Text("Test \(t.number) of \(GpuTest.allCases.count) · \(BenchRunProgress.nice(t.title))").font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0)
                    Text("\(GpuBench.shared?.name ?? "GPU") · 1920×1080 offscreen").font(ThermoFont.mono(11)).foregroundColor(Forge.ink1)
                } else if let t = engine.uxTest {
                    Text("Test \(t.number) of \(UxTest.allCases.count) · \(BenchRunProgress.nice(t.title))").font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0)
                    Text(engine.uxDetail).font(ThermoFont.mono(11)).foregroundColor(Forge.ink1).lineLimit(1)
                } else if let t = engine.aiTest {
                    Text("Test \(t.number) of \(AiTest.allCases.count) · \(BenchRunProgress.nice(t.title))").font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0)
                    Text(engine.aiDetail).font(ThermoFont.mono(11)).foregroundColor(Forge.ink1).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            Spacer()
            if let (value, unit) = liveRate {
                HStack(alignment: .lastTextBaseline, spacing: 5) {
                    Text(value < 100 ? String(format: "%.1f", value) : value.formatted(.number.precision(.fractionLength(0))))
                        .font(ThermoFont.mono(24, weight: .bold)).foregroundColor(Forge.ink0)
                        .contentTransition(.numericText())
                    Text(unit.lowercased()).font(ThermoFont.mono(11, weight: .medium)).foregroundColor(Forge.ink2)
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

    /// "LAKE VALLEY" → "Lake Valley", keeping the acronyms.
    static func nice(_ title: String) -> String {
        let keep: Set<String> = ["JSON", "XML", "RAM", "QR", "RT", "AI", "CPU", "GPU", "&"]
        return title.split(separator: " ").map { w in keep.contains(String(w)) ? String(w) : w.capitalized }.joined(separator: " ")
    }
}

/** Getting ready or between two tests: the section in front, the progress, time and heat, the five sections. */
private struct RunningOverview: View {
    @ObservedObject var engine: BenchmarkEngine
    let elapsed: Double
    let current: Int?

    var body: some View {
        let at = current ?? BenchRunProgress.section(at: elapsed)
        let key = DS.sectionKeys[at]
        let preparing = engine.phase == .preparing
        let remaining = max(0, Int((Double(RunPlan.benchmarkSeconds) - elapsed).rounded(.up)))
        VStack(alignment: .leading, spacing: 16) {
            Eyebrow(preparing ? "Getting ready" : "Now testing")
            Text(preparing ? (engine.preparingBusy ? "Waiting for background work to finish" : "Letting the \(DS.deviceNoun) cool to a fair start")
                 : DS.sectionName(key))
                .font(ThermoFont.display(preparing ? 24 : 32, weight: .bold)).foregroundColor(preparing ? Forge.ink0 : DS.sectionColor(key))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 4) {
                ForEach(DS.sectionKeys.indices, id: \.self) { i in
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(DS.sectionColor(DS.sectionKeys[i]).opacity(0.2))
                            Capsule().fill(DS.sectionColor(DS.sectionKeys[i]))
                                .frame(width: g.size.width * CGFloat(preparing ? 0 : BenchRunProgress.fill(section: i, elapsed: elapsed)))
                        }
                    }
                    .frame(height: 8)
                }
            }
            HStack(spacing: 12) {
                tile("Time", preparing ? "\(engine.preparingElapsed) s" : "\(StressCurve.mmss(remaining)) left",
                     preparing ? "getting ready" : "about \(RunPlan.benchmarkMinutes) min in all", Forge.ink0)
                let heat = ProcessInfo.processInfo.thermalState.rawValue
                tile("Heat level", HeatLevel.word(heat), "no temperature reading on this \(DS.deviceNoun)", HeatLevel.color(heat))
            }
            VStack(spacing: 0) {
                ForEach(DS.sectionKeys.indices, id: \.self) { i in
                    if i > 0 { Rectangle().fill(DS.divider).frame(height: 1) }
                    let fill = BenchRunProgress.fill(section: i, elapsed: elapsed)
                    let status = preparing ? "waiting" : fill >= 1 && i != current ? "done" : i == at ? "testing" : "waiting"
                    HStack(spacing: 10) {
                        Circle().fill(DS.sectionColor(DS.sectionKeys[i])).frame(width: 8, height: 8)
                        Text(DS.sectionName(DS.sectionKeys[i])).font(ThermoFont.display(15, weight: .bold)).foregroundColor(Forge.ink0)
                        Spacer()
                        if status == "done" { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundColor(DS.teal) }
                        Text(status).font(ThermoFont.mono(12, weight: .medium))
                            .foregroundColor(status == "testing" ? DS.sectionColor(DS.sectionKeys[i]) : status == "done" ? DS.teal : Forge.ink2)
                    }
                    .frame(minHeight: 44)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 16)
            .background(RoundedRectangle(cornerRadius: 18).fill(Forge.surface))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(DS.hair, lineWidth: 1))
        }
        .frame(maxWidth: Forge.columnWidth)
    }

    private func tile(_ label: String, _ value: String, _ sub: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(ThermoFont.display(12, weight: .bold)).foregroundColor(Forge.ink1)
            Text(value).font(ThermoFont.mono(22, weight: .bold)).foregroundColor(color).lineLimit(1).minimumScaleFactor(0.6)
            Text(sub).font(ThermoFont.mono(10)).foregroundColor(Forge.ink2).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16).fill(Forge.surface))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(DS.hair, lineWidth: 1))
        .accessibilityElement(children: .combine)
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
                    .foregroundColor(now ? accent : done ? Forge.ink1 : Forge.ink2)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .frame(maxWidth: .infinity)
                    .background(now ? accent.opacity(0.18) : Forge.surface)
                    .cornerRadius(10)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(now ? accent : done ? accent.opacity(0.4) : Forge.hairline, lineWidth: 1))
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
                                RoundedRectangle(cornerRadius: 5).fill(Forge.surface).frame(width: 22, height: 96)
                                RoundedRectangle(cornerRadius: 5).fill(accent.opacity(busy ? 0.35 + 0.65 * h : 0.15)).frame(width: 22, height: 96 * h)
                            }
                            Text("T\(i)").font(ThermoFont.mono(8)).foregroundColor(Forge.ink2)
                        }
                    }
                }
            }
            .frame(height: 120)
            Text(threads > 1 ? "\(threads) THREADS · EVERY CORE" : "1 THREAD · ONE CORE")
                .font(ThermoFont.mono(9)).tracking(1.5).foregroundColor(Forge.ink2)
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
            Text(progress?.detail ?? "").font(ThermoFont.mono(9)).tracking(1.5).foregroundColor(Forge.ink2)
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
            ctx.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(Forge.surface))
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
                Text(verbatim: osd.format).foregroundColor(Forge.ink1).lineLimit(1).minimumScaleFactor(0.7)
                Text("\(osd.mbps) MBPS").foregroundColor(Forge.ink1)
                Text(osd.speed > 0 ? String(format: "×%.1f REAL TIME", osd.speed) : "×— REAL TIME")
                    .foregroundColor(Forge.bg).padding(.horizontal, 6).padding(.vertical, 2)
                    .background(accent).cornerRadius(5)
            }
            .font(ThermoFont.mono(8, weight: .bold))
            .foregroundColor(Forge.ink0)
            GeometryReader { geo in
                let wdt = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Forge.ink2.opacity(0.35)).frame(height: 3)
                    let f = osd.durationS > 0 ? min(1, max(0, osd.positionS / osd.durationS)) : 0
                    Capsule().fill(accent).frame(width: wdt * f, height: 3)
                    Circle().fill(Forge.ink0).frame(width: 9, height: 9).offset(x: wdt * f - 4.5)
                }
                .frame(height: 10)
            }
            .frame(height: 10)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(Forge.bg.opacity(0.62))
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
                    .font(ThermoFont.mono(8, weight: .bold)).foregroundColor(Forge.bg)
                    .padding(.horizontal, 6).padding(.vertical, 2).background(accent).cornerRadius(5)
            }
            Text(verbatim: j.fileName).font(ThermoFont.mono(12, weight: .black)).foregroundColor(Forge.ink0).lineLimit(1).minimumScaleFactor(0.8)
                .padding(.top, 8)
            Text(verbatim: "\(j.label) · \(j.width)×\(j.height) · \(j.fps) FPS · \(j.mbps) MBPS · \(st.hardware ? "HARDWARE" : "SOFTWARE")")
                .font(ThermoFont.mono(8)).foregroundColor(Forge.ink1).lineLimit(1).minimumScaleFactor(0.8)
            HStack(spacing: 10) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Forge.ink2.opacity(0.3))
                        Capsule().fill(LinearGradient(colors: [accent.opacity(0.7), accent], startPoint: .leading, endPoint: .trailing))
                            .frame(width: geo.size.width * st.progress)
                            .animation(.easeOut(duration: 0.22), value: st.progress)
                    }
                }
                .frame(height: 11)
                Text("\(Int(st.progress * 100))%").font(ThermoFont.mono(15, weight: .black)).foregroundColor(Forge.ink0)
                    .frame(minWidth: 46, alignment: .trailing)
            }
            .padding(.top, 10)
            Text(verbatim: "\(st.framesDone) / \(j.frames) FRAMES · " + String(format: "%.1f S · ", st.elapsedS) + st.timeLeftText + st.step)
                .font(ThermoFont.mono(8)).foregroundColor(ok ? Forge.ink1 : Ramp.at(0.85)).lineLimit(1).minimumScaleFactor(0.8)
                .padding(.top, 6)
            Rectangle().fill(Forge.hairline).frame(height: 1).padding(.vertical, 9)
            HStack(alignment: .top, spacing: 4) {
                ForEach(st.queue.indices, id: \.self) { i in
                    let item = st.queue[i]
                    let mark = item.state == .done ? "✓" : item.state == .active ? "●" : item.state == .skipped ? "✗" : "○"
                    let color: Color = item.state == .done ? accent : item.state == .active ? Forge.ink0
                        : item.state == .skipped ? Ramp.at(0.85) : Forge.ink2
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(mark) \(item.job.res) \(item.job.label)").font(ThermoFont.mono(8, weight: .bold)).foregroundColor(color).lineLimit(1)
                        Text(item.state == .done ? String(format: "%.0f FPS · %.1f dB", item.fps, item.psnr)
                             : item.state == .active ? (st.fps > 0 ? String(format: "%.0f FPS", st.fps) : "…")
                             : item.state == .skipped ? "0 POINTS" : "QUEUED")
                            .font(ThermoFont.mono(7)).foregroundColor(Forge.ink2).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
        .background(Forge.surface.opacity(0.94))
        .cornerRadius(14)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(accent.opacity(0.35), lineWidth: 1))
    }
}
