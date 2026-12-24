import SwiftUI
import XCTest
@testable import CpuThrottlingTest

/**
 Every screen of the light design, with made-up runs where it needs one. Without `TEST_RUNNER_SNAPSHOT_DIR` each renders once,
 on a phone, and must not come out blank. With `TEST_RUNNER_SNAPSHOT_DIR=/some/dir xcodebuild test …` each is also drawn on a
 small phone, with large text and on an iPad in both directions, and the pictures are written there, to look at: "…-first.png"
 is what the screen shows before scrolling, "….png" the whole of it.
 */
@MainActor
final class RedesignScreenshotTests: XCTestCase {

    private func snapshot<V: View>(_ view: V, _ name: String, size: CGSize = CGSize(width: 390, height: 844)) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = UIHostingController(rootView: view.preferredColorScheme(.light))
        window.isHidden = false
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        window.rootViewController = nil     // the view dies with its window: a hidden one would still react to the network coming up
        let png = try XCTUnwrap(image.pngData())
        XCTAssertGreaterThan(png.count, 10_000, "\(name) rendered blank")
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], !dir.isEmpty {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
        }
    }

    func testStressResultRenders() throws {
        try renderStressResult(height: 1900, name: "redesign-stress-result.png")
    }

    /// The first screen of the heat result alone (what a phone shows before any scrolling).
    func testStressResultFirstScreenRenders() throws {
        try renderStressResult(height: 844, name: "redesign-stress-result-first.png")
    }

    private func renderStressResult(height: CGFloat, name: String) throws {
        // five minutes: holds, slows from 2:10, settles near 72 %; the heat level rises to Hot
        let stamps: [StampV2] = (0..<300).map { s in
            let ips: Int64 = s < 130 ? 1_000_000 - Int64(s % 7) * 4_000 : Int64(max(700_000, 1_000_000 - (s - 130) * 6_000) + (s % 5) * 8_000)
            return StampV2(tNs: Int64(s) * 1_000_000_000, windowNs: 1_000_000_000, ipsTotal: ips, ipsPerWorker: [ips], schedFracAvg: 1,
                           thermalState: s < 100 ? 0 : s < 200 ? 1 : 2, systemLoad: 0.1, attribution: 0, envFlags: 0)
        }
        var sc = Scorecard()
        sc.baselineIps = 1_000_000
        sc.deliveredCapacity = 81.4
        sc.sustainedRatio = 72.3
        sc.throttleOnsetSec = 131
        sc.confidence = 96
        try snapshot(StressResultScreen(scorecard: sc, stamps: stamps, card: SnapshotRenderTests.stress, submitting: false, submitMsg: nil,
                                        submitError: nil, canSubmit: true, online: true, lostWhileCool: false,
                                        onSubmit: {}, onCompare: {}, onDismiss: {}),
                     name, size: CGSize(width: 390, height: height))
    }

    /// The first screen of a result that is about typical for its model, with a record so the status row shows.
    func testNormalResultFirstScreenRenders() throws {
        var r = BenchmarkResult()
        r.ai = AiResult(runs: AiTest.allCases.flatMap { t in [AiAccel.cpu, .gpu].map { AiRun(test: t, accel: $0, ips: AiScore.ref(t, $0) * 1.4) } },
                        npuRuntime: nil)
        let median = Int((Double(r.total) * 0.97).rounded())
        ModelStatsStore.shared.pin(ModelStats(deviceModel: "iPhone 17e", runs: 40,
                                              total: .init(median: median, p25: median - 600, p75: median + 900, best: median + 2_400),
                                              sections: ["ai": median], parts: nil, byOsVersion: nil))
        defer { ModelStatsStore.shared.pin(nil) }
        var rec = BenchmarkRecord(r)
        rec.complete = true
        try snapshot(BenchmarkResultView(result: r, record: rec, onDismiss: { _ in }), "redesign-result-normal.png")
    }

    func testBelowTypicalResultRenders() throws {
        // only the AI section, at 80 % of the reference, Low Power Mode on — against a model whose median is 28 % higher
        var r = BenchmarkResult()
        r.ai = AiResult(runs: AiTest.allCases.flatMap { t in [AiAccel.cpu, .gpu].map { AiRun(test: t, accel: $0, ips: AiScore.ref(t, $0) * 0.8) } },
                        npuRuntime: nil)
        r.validityFlags = BenchFlag.envCapped
        let median = Int((Double(r.total) * 1.28).rounded())
        ModelStatsStore.shared.pin(ModelStats(deviceModel: "iPhone 17e", runs: 20,
                                              total: .init(median: median, p25: median - 500, p75: median + 900, best: median + 2_000),
                                              sections: ["ai": median], parts: nil, byOsVersion: nil))
        defer { ModelStatsStore.shared.pin(nil) }
        try snapshot(BenchmarkResultView(result: r, record: nil, onDismiss: { _ in }), "redesign-result-below.png", size: CGSize(width: 390, height: 2300))
    }

    /// The speed test's running screen between two tests (the shared engine, idle: no test is current, so the ring and the steps
    /// fill the screen). A test's own picture is shown by the simulator run instead (-autoBenchmark).
    func testRunningOverviewRenders() throws {
        try snapshot(BenchmarkStageView(engine: BenchmarkEngine.shared), "redesign-running-overview.png")
    }

    /// My phone with the auto-send switch at the bottom (shown on: auto-send is on until someone turns it off).
    func testMyPhoneWithTheAutoSendRowRenders() throws {
        try snapshot(MyPhoneScreen(onRunBenchmark: {}, onPhoneCheck: {}, stressUpdate: { EmptyView() }),
                     "redesign-my-phone-auto-send.png", size: CGSize(width: 390, height: 1100))
    }

    // MARK: - Every screen, in every size

    private struct Look {
        let name: String
        let size: CGSize
        var type: DynamicTypeSize = .large
        var whole = true            // also draw what is below the fold
    }

    private static let looks = [
        Look(name: "phone", size: CGSize(width: 402, height: 874)),
        Look(name: "small", size: CGSize(width: 320, height: 568)),
        Look(name: "largetext", size: CGSize(width: 390, height: 844), type: .accessibility2),
        Look(name: "ipad", size: CGSize(width: 1032, height: 1376), whole: false),
        Look(name: "ipadland", size: CGSize(width: 1376, height: 1032), whole: false),
    ]

    private static var folder: String? {
        ProcessInfo.processInfo.environment["SNAPSHOT_DIR"].flatMap { $0.isEmpty ? nil : $0 }
    }

    private static func scrollViews(_ v: UIView) -> [UIScrollView] {
        (v as? UIScrollView).map { [$0] } ?? v.subviews.flatMap { scrollViews($0) }
    }

    /// The screen in each look (only the phone when nothing is written out): its first view, then a window grown by what its
    /// scroll view hides.
    private func shoot<V: View>(_ name: String, dark: Bool = false, wait: Double = 0.5, only: [String]? = nil, _ view: () -> V) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        for look in Self.looks where Self.folder != nil ? only?.contains(look.name) ?? true : look.name == "phone" {
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(origin: .zero, size: look.size)
            window.rootViewController = UIHostingController(rootView: view().environment(\.dynamicTypeSize, look.type)
                .preferredColorScheme(dark ? .dark : .light))
            window.isHidden = false
            window.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(wait))
            func below() -> CGFloat {
                Self.scrollViews(window).map { $0.contentSize.height + $0.adjustedContentInset.top + $0.adjustedContentInset.bottom - $0.bounds.height }.max() ?? 0
            }
            let hidden = below()
            try draw(window, "\(name)-\(look.name)\(look.whole && hidden > 2 ? "-first" : "").png")
            if look.whole, hidden > 2 {
                for _ in 0..<3 where below() > 0 && window.bounds.height < Self.tallest {
                    window.frame.size.height = min(Self.tallest, window.bounds.height + below())
                    window.layoutIfNeeded()
                    RunLoop.main.run(until: Date().addingTimeInterval(0.25))
                }
                try draw(window, "\(name)-\(look.name).png")
                if below() > 2 {                             // too tall for one picture: its end as a second one
                    for s in Self.scrollViews(window) {
                        s.contentOffset.y = max(0, s.contentSize.height + s.adjustedContentInset.bottom - s.bounds.height)
                    }
                    RunLoop.main.run(until: Date().addingTimeInterval(0.25))
                    try draw(window, "\(name)-\(look.name)-end.png")
                }
            }
            window.isHidden = true
            window.rootViewController = nil
        }
    }

    /// A higher window comes out black.
    private static let tallest: CGFloat = 2600

    private func draw(_ window: UIWindow, _ name: String) throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let png = try XCTUnwrap(image.pngData())
        XCTAssertGreaterThan(Self.shades(image), 3, "\(name) rendered blank")
        if let dir = Self.folder { try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name)) }
    }

    /// How many different greys a small copy of the picture has: one when nothing was drawn.
    private static func shades(_ image: UIImage) -> Int {
        guard let cg = image.cgImage else { return 0 }
        var px = [UInt8](repeating: 0, count: 64 * 64)
        px.withUnsafeMutableBytes { b in
            CGContext(data: b.baseAddress, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 64, space: CGColorSpaceCreateDeviceGray(),
                      bitmapInfo: CGImageAlphaInfo.none.rawValue)?.draw(cg, in: CGRect(x: 0, y: 0, width: 64, height: 64))
        }
        return Set(px).count
    }

    // MARK: made-up runs

    /// A whole run at about `f` × the reference; `gpu` scales the graphics on their own.
    static func result(_ f: Double, gpu: Double = 1, flags: Int = 0) -> BenchmarkResult {
        var r = BenchmarkResult()
        r.cpu = CpuResult(runs: CpuTest.allCases.map { t in CpuTestRun(test: t, rates: t.labels.map { ($0, CpuScore.ref(t) * f) }) })
        r.mem = MemResult(ram: RamResult(read: 63.5 * f, write: 28.3 * f, copy: 19.7 * f, latencyNs: 134 / f),
                          storage: StorageResult(seqRead: 1780 * f, seqWrite: 1309 * f, randomRead: 24_700 * f, randomWrite: 13_380 * f, direct: true, fileMb: 256),
                          db: DbResult(insert: 15_700 * f, update: 389_000 * f, query: 43_800 * f))
        r.gpu = GpuTest.allCases.map { t in
            let fps = [92.4, 31.2, 12.8][min(2, t.number - 1)] * f * gpu
            return GpuTestResult(test: t, avgFps: fps, lowFps: fps * 0.86, frames: Int(fps * 20), stabilityPct: 97, startTempC: nil, endTempC: nil,
                                 points: Int(7_200 * f * gpu))
        }
        r.gpuName = "Apple A19 Pro GPU"
        r.ux = UxResult(web: WebResult(layout: 3061 * f, canvas: 4818 * f, css: 3061 * f, svg: 4898 * f, js: 4002 * f),
                        scroll: ScrollResult(speed: 66_560 * f, droppedPct: 0.4), gallery: GalleryResult(jpeg: 229 * f, webp: 168 * f, avif: 174 * f),
                        photoMps: 350 * f,
                        video: VideoResult(codecs: VideoClip.allCases.map { VideoCodecResult(clip: $0, fps: ($0.k8 ? 83 : 296) * f, decoder: "VideoToolbox", hardware: true) }),
                        export: ExportResult(jobs: ExportJob.allCases.map { ExportJobResult(job: $0, fps: ($0.k8 ? 34 : 136) * f, psnr: 33.1, encoder: "VideoToolbox", hardware: true) }),
                        qr: QrResult(rate: 1_171 * f, decoded: 4_000, missed: 12, referenceRate: 96, referenceName: "Vision"))
        r.ai = AiResult(runs: AiTest.allCases.flatMap { t in [AiAccel.cpu, .gpu].map { AiRun(test: t, accel: $0, ips: AiScore.ref(t, $0) * f) } }, npuRuntime: nil)
        r.validityFlags = flags
        return r
    }

    private static func stats(median: Int, sections: [String: Int], runs: Int = 41) -> ModelStats {
        ModelStats(deviceModel: LeaderboardService.shared.getDeviceModelName(), runs: runs,
                   total: .init(median: median, p25: median - 1_400, p75: median + 1_300, best: median + 4_000),
                   sections: sections, parts: nil, byOsVersion: nil)
    }

    private static func board() throws -> [BenchmarkDto] {
        let names = ["iPhone 17 Pro Max", "iPhone Air", "Mac (M5 Pro)", "iPad Pro 13-inch (M5)", "iPhone 16 Pro", "iPhone 16e", "iPhone 15 Pro Max",
                     LeaderboardService.shared.getDeviceModelName(), "iPhone 15", "iPad Air 11-inch (M3)", "iPhone SE (3rd Gen)", "iPhone 13 mini"]
        let rows: [[String: Any]] = names.enumerated().map { i, n in
            let t = 104_231 - i * 7_377
            return ["id": 900 + i, "deviceManufacturer": "Apple", "deviceModel": n, "socModel": i % 2 == 0 ? "A19 Pro" : "A18", "gpuName": "Apple GPU",
                    "os": n.hasPrefix("Mac") ? 3 : 1, "osVersion": "27.2", "score": t / 5 + 2_100, "uxScore": t / 5 - 900, "cpuScore": t / 5 + 700,
                    "aiScore": t / 5 - 2_300, "memScore": t / 5 + 400, "totalScore": t, "test3Fps": 14.2, "rayTracing": true, "runs": 1 + i % 4]
        }
        return try JSONDecoder().decode([BenchmarkDto].self, from: JSONSerialization.data(withJSONObject: rows))
    }

    private static func detail(_ e: BenchmarkDto, f: Double) throws -> BenchmarkDetail {
        func row(_ l: String, _ v: Double, _ u: String, _ better: String = "higher") -> [String: Any] {
            ["label": l, "value": "\(ThermoNumber.grouped(v, fraction: v < 100 ? 1 : 0)) \(u)", "number": v, "better": better]
        }
        func group(_ t: String, _ p: Int, _ rows: [[String: Any]]) -> [String: Any] { ["title": t, "points": p, "rows": rows] }
        let json: [String: Any] = [
            "id": e.id, "createdAt": "2026-12-18T10:11:12.1234567Z", "deviceManufacturer": "Apple", "deviceModel": e.deviceModel, "socModel": e.socModel ?? "",
            "gpuName": "Apple A19 Pro GPU", "os": e.os, "osVersion": e.osVersion, "osBuild": "24B156", "appVersion": "2.5.0", "totalScore": e.totalScore,
            "sections": [
                ["key": "cpu", "title": "CPU", "score": e.cpuScore, "groups": [group("Math", 16_574, [row("Throughput", 5_219 * f, "ops/s")]),
                                                                                group("Compression & crypto", 14_207, [row("Throughput", 1_979 * f, "ops/s")])]],
                ["key": "mem", "title": "MEMORY", "score": e.memScore, "groups": [group("Storage", 18_878, [row("Sequential read", 3_608 * f, "MB/s"),
                                                                                    row("Random write (4 KB)", 22_363 * f, "IOPS")]),
                                                                                   group("RAM", 17_031, [row("Read", 72.8 * f, "GB/s"), row("Latency", 104.6 / f, "ns", "lower")])]],
                ["key": "gpu", "title": "GPU", "score": e.score, "groups": [group("Neon City RT", 14_078, [row("Average", 13.3 * f, "fps"), row("1% low", 9.3 * f, "fps")])]],
                ["key": "ux", "title": "EVERYDAY UX", "score": e.uxScore, "groups": [group("Web scrolling", 21_550, [row("Speed held", 154_555 * f, "px/s"),
                                                                                      row("Frames dropped", 0.4, "%", "lower")])]],
                ["key": "ai", "title": "AI", "score": e.aiScore, "groups": [group("Super resolution", 13_020, [row("CPU", 12.5 * f, "inf/s"), row("GPU", 88.4 * f, "inf/s")])]],
            ],
            "highlights": [["text": "The 3rd fastest iPhone tested", "inline": "the 3rd fastest iPhone tested"],
                           ["text": "Faster in AI than 92% of all devices", "inline": "faster in AI than 92% of all devices"]],
            "hardware": [["label": "Cores", "value": "6: 2 fast at 4.26 GHz, 4 efficient at 2.60 GHz"], ["label": "RAM", "value": "12 GB"]],
        ]
        return try JSONDecoder().decode(BenchmarkDetail.self, from: JSONSerialization.data(withJSONObject: json))
    }

    private static func heatBoard() throws -> [HammerDto] {
        let names = ["iPad Pro 13-inch (M5)", "iPhone 17 Pro Max", "Mac (M5)", "iPhone 16 Pro", LeaderboardService.shared.getDeviceModelName(), "iPhone 15 Pro Max", "iPhone 13 mini"]
        let rows: [[String: Any]] = names.enumerated().map { i, n in
            ["id": 700 + i, "type": i % 3, "deviceManufacturer": "Apple", "deviceModel": n, "os": n.hasPrefix("Mac") ? 3 : 1, "osVersion": "27.2",
             "stabilityPercentage": 98.6 - Double(i) * 5.7, "testThreadingType": 1, "createdAt": "2026-12-18T10:11:12.1234567Z", "socModel": "A19 Pro"]
        }
        return try JSONDecoder().decode([HammerDto].self, from: JSONSerialization.data(withJSONObject: rows))
    }

    /// A heat test's seconds: full speed until `slowFrom`, then down to `floor` %.
    private static func heatStamps(minutes: Int, slowFrom: Int, floor: Double) -> [DeviceHammerStamp] {
        let n = minutes * 60
        return (0..<n).map { s in
            let pct = s < slowFrom ? 100 - Double(s % 7) * 0.4 : max(floor, 100 - Double(s - slowFrom) * 0.12) + Double(s % 5) * 0.6
            return DeviceHammerStamp(elapsedMs: s * 1000, score: Int(pct * 400), thermalState: s < n / 3 ? 0 : s < 2 * n / 3 ? 1 : 2)
        }
    }

    private static func heatRun(_ model: String, minutes: Int, slowFrom: Int, floor: Double, kept: Double, id: Int = 0) -> PendingTestResult {
        PendingTestResult(id: UUID(), timestamp: 1_766_000_000, durationSeconds: minutes * 60, testDurationType: minutes == 5 ? 0 : 1, testThreadingType: 1,
                          minStability: floor, finalStability: kept, worstThermalState: 2, stamps: heatStamps(minutes: minutes, slowFrom: slowFrom, floor: floor),
                          deviceModel: model, deviceManufacturer: "Apple", osVersion: "27.2", sessionId: id, encryptionKey: "")
    }

    private static let duel = ChallengeDuel(
        opponent: ChallengeRunRef(id: 901, deviceModel: "iPhone 17 Pro Max", os: 1, totalScore: 48_380), won: true, margin: 0.06,
        sections: [DuelSection(key: "cpu", title: "CPU", mine: 10_412, theirs: 9_120), DuelSection(key: "mem", title: "MEMORY", mine: 9_870, theirs: 9_910),
                   DuelSection(key: "gpu", title: "GPU", mine: 11_240, theirs: 9_300), DuelSection(key: "ux", title: "EVERYDAY UX", mine: 9_880, theirs: 10_440),
                   DuelSection(key: "ai", title: "AI", mine: 9_890, theirs: 9_610)],
        headline: "You beat the iPhone 17 Pro Max by 6%", detail: "Overall you lead, 51,292 to 48,380.")

    // MARK: the pictures

    func testHomeAndItsCards() throws {
        let store = UserDefaults.standard.string(forKey: "homeDeviceName")
        defer { UserDefaults.standard.set(store, forKey: "homeDeviceName") }
        try shoot("home") {
            HomeScreen(cards: { EmptyView() }, onRunBenchmark: {}, onStress: {}, onPhoneCheck: {}, onLostSpeed: {}, onDiagnostics: {}, onHelp: {}, onDetails: {}).background(Forge.bg)
        }
        try shoot("home-more") {
            HomeScreen(cards: { EmptyView() }, onRunBenchmark: {}, onStress: {}, onPhoneCheck: {}, onLostSpeed: {}, onDiagnostics: {}, onHelp: {}, onDetails: {}, moreOpen: true).background(Forge.bg)
        }
        let model = LeaderboardService.shared.getDeviceModelName()
        func run(_ day: Double, _ os: String, _ f: Double) -> BenchmarkRecord {
            var r = BenchmarkRecord(Self.result(f))
            r.timestamp = Date(timeIntervalSince1970: 1_765_000_000 + day * 86_400)
            r.osVersion = os; r.osBuild = os; r.deviceModel = model; r.complete = true
            return r
        }
        let prompt = try XCTUnwrap(BenchmarkUpdateImpact.insight(history: [run(1, "27.1", 1)], deviceModel: model, osVersion: "27.2", osBuild: "27.2"))
        let change = try XCTUnwrap(BenchmarkUpdateImpact.insight(history: [run(1, "27.1", 1), run(3, "27.2", 0.9)], deviceModel: model, osVersion: "27.2", osBuild: "27.2"))
        func heat(_ os: String, _ kept: Double, _ day: Double) -> RunRecord {
            RunRecord(id: UUID(), timestamp: 1_765_000_000 + day * 86_400, deviceModel: model, osVersion: os, osBuild: os, durationType: 0, threadingType: 1,
                      capacity: kept, onsetSec: 130, validityFlags: 0, confidence: 96)
        }
        let heatPrompt = try XCTUnwrap(UpdateImpact.insight(history: [heat("27.1", 88, 1)], deviceModel: model, osVersion: "27.2", osBuild: "27.2"))
        let heatChange = try XCTUnwrap(UpdateImpact.insight(history: [heat("27.1", 88, 1), heat("27.2", 76, 3)], deviceModel: model, osVersion: "27.2", osBuild: "27.2"))
        let challenge = PendingChallenge(runId: 901, receivedAt: Date(), opponent: ChallengeOpponent(
            deviceModel: "iPhone 17 Pro Max", os: 1, totalScore: 48_380, sections: ["cpu": 9_120, "mem": 9_910, "gpu": 9_300, "ux": 10_440, "ai": 9_610]))
        let answer = ChallengeAnswer(answer: ChallengeRunRef(id: 950, deviceModel: "iPhone 16 Pro", os: 1, totalScore: 45_100),
                                     challenge: ChallengeRunRef(id: 901, deviceModel: model, os: 1, totalScore: 48_380), challengerWon: true,
                                     text: "The iPhone 16 Pro took your challenge and lost: 45,100 to your 48,380.")
        try shoot("cards") {
            ScrollView {
                VStack(spacing: 14) {
                    ChallengeCard(challenge: challenge, onTake: {}, onDismiss: {})
                    ChallengeAnsweredCard(answer: answer, more: 2, onOK: {})
                    BenchmarkUpdateCard(insight: prompt, onRun: {}, onDismiss: {}, onOpen: {})
                    BenchmarkUpdateCard(insight: change, onRun: {}, onDismiss: {}, onOpen: {})
                    UpdateImpactCard(insight: heatPrompt, onRetest: { _ in }, onDismiss: {})
                    UpdateImpactCard(insight: heatChange, onRetest: { _ in }, onDismiss: {})
                }
                .padding(20).frame(maxWidth: 600).frame(maxWidth: .infinity)
            }
            .background(Forge.bg)
        }
    }

    func testBeforeAndDuringATest() throws {
        try shoot("preflight-speed", wait: 1.5) { PreflightScreen(benchmark: true, stressMinutes: 5, onStart: {}, onCancel: {}) }
        try shoot("preflight-heat", wait: 1.5) { PreflightScreen(benchmark: false, stressMinutes: 15, onStart: {}, onCancel: {}) }
        try shoot("heat-setup") { StressSetupScreen(duration: .constant(.minutes5), threading: .constant(.multi), onStart: {}, onClose: {}) }
        try shoot("heat-live") { StressLiveScreen(engine: StressEngine.shared, threading: .multi) }
        try shoot("speed-live", dark: true) { BenchmarkStageView(engine: BenchmarkEngine.shared) }
        try shoot("stopped") {
            BenchmarkStoppedScreen(error: "The app went to the background, so the test stopped.", onRetry: {}, onClose: {})
        }
        try shoot("aborted") { AbortOverlay(elapsed: 142, onDismiss: {}) }
        try shoot("offline") { ConnectionOverlay(onRetry: {}, onDismiss: {}) }
        try shoot("sensors", wait: 1.5) { DiagnosticsScreen(engine: StressEngine.shared, threading: .multi, onClose: {}) }
    }

    func testResults() throws {
        defer { ModelStatsStore.shared.pin(nil) }
        let r = Self.result(1.1)
        var rec = BenchmarkRecord(r)
        rec.complete = true
        let median = ["cpu": r.cpuScore - 300, "mem": r.memScore + 500, "gpu": r.gpuScore - 700, "ux": r.uxScore, "ai": r.aiScore + 1_200]
        ModelStatsStore.shared.pin(Self.stats(median: median.values.reduce(0, +), sections: median))
        try shoot("result-normal") { BenchmarkResultView(result: r, record: rec, onDismiss: { _ in }) }
        try shoot("result-details") { BenchmarkResultView(result: r, record: rec, onDismiss: { _ in }, moreOpen: true, showDetails: true) }
        ModelStatsStore.shared.pin(Self.stats(median: Int(Double(r.total) * 0.8), sections: median.mapValues { Int(Double($0) * 0.8) }))
        try shoot("result-fastest", only: ["phone", "small"]) { BenchmarkResultView(result: r, record: rec, onDismiss: { _ in }) }
        let slow = Self.result(0.9, gpu: 0.7, flags: BenchFlag.envCapped)
        ModelStatsStore.shared.pin(Self.stats(median: r.total, sections: median))
        try shoot("result-below") { BenchmarkResultView(result: slow, record: nil, onDismiss: { _ in }) }
        ModelStatsStore.shared.pin(Self.stats(median: r.total, sections: [:], runs: 1))
        try shoot("result-few", only: ["phone", "small", "largetext"]) { BenchmarkResultView(result: r, record: rec, onDismiss: { _ in }) }
        try shoot("duel") { ScrollView { DuelBlock(duel: Self.duel, onSend: { _ in }).padding(20).frame(maxWidth: 600).frame(maxWidth: .infinity) }.background(Forge.bg) }

        let stamps: [StampV2] = (0..<300).map { s in
            let ips: Int64 = s < 130 ? 1_000_000 - Int64(s % 7) * 4_000 : Int64(max(700_000, 1_000_000 - (s - 130) * 6_000) + (s % 5) * 8_000)
            return StampV2(tNs: Int64(s) * 1_000_000_000, windowNs: 1_000_000_000, ipsTotal: ips, ipsPerWorker: [ips], schedFracAvg: 1,
                           thermalState: s < 100 ? 0 : s < 200 ? 1 : 2, systemLoad: 0.1, attribution: 0, envFlags: 0)
        }
        var hot = Scorecard()
        hot.baselineIps = 1_000_000; hot.deliveredCapacity = 81.4; hot.sustainedRatio = 72.3; hot.throttleOnsetSec = 131; hot.confidence = 96
        try shoot("heat-result") {
            StressResultScreen(scorecard: hot, stamps: stamps, card: SnapshotRenderTests.stress, submitting: false, submitMsg: nil, submitError: nil,
                               canSubmit: true, online: true, lostWhileCool: false, onSubmit: {}, onCompare: {}, onDismiss: {})
        }
        var cool = Scorecard()
        cool.baselineIps = 1_000_000; cool.deliveredCapacity = 98.6; cool.sustainedRatio = 98; cool.confidence = 97
        try shoot("heat-result-cool", only: ["phone", "small"]) {
            StressResultScreen(scorecard: cool, stamps: stamps.map { StampV2(tNs: $0.tNs, windowNs: $0.windowNs, ipsTotal: 985_000 + $0.tNs / 1_000_000_000 % 7 * 3_000,
                                                                             ipsPerWorker: [], schedFracAvg: 1, thermalState: 0, systemLoad: 0.1, attribution: 0, envFlags: 0) },
                               card: SnapshotRenderTests.stress, submitting: false, submitMsg: "Added to the rankings", submitError: nil,
                               canSubmit: false, online: true, lostWhileCool: false, onSubmit: {}, onCompare: {}, onDismiss: {})
        }
    }

    func testRankingsAndMyPhone() throws {
        let board = try Self.board(), heat = try Self.heatBoard()
        func title(_ b: Int, open: Bool = false) -> AnyView {
            AnyView(RankingsHeader(board: .constant(b), filtersOpen: .constant(open), filtering: false, onHow: {}))
        }
        try shoot("rankings-speed") {
            BenchmarkBoardView(platform: .constant(.all), sameChip: .constant(false), search: .constant(""), header: title(0), preloaded: board).background(Forge.bg)
        }
        try shoot("rankings-speed-filters") {
            BenchmarkBoardView(platform: .constant(.all), sameChip: .constant(false), search: .constant(""), filtersOpen: true, header: title(0, open: true), preloaded: board).background(Forge.bg)
        }
        try shoot("rankings-speed-picking") {
            BenchmarkBoardView(platform: .constant(.all), sameChip: .constant(false), search: .constant(""), filtersOpen: true, header: title(0, open: true), preloaded: board, picking: true).background(Forge.bg)
        }
        try shoot("rankings-heat-picking") {
            LeaderboardView(platform: .constant(.all), search: .constant(""), filtersOpen: true, header: title(1, open: true), preloaded: heat, picking: true,
                            selectedCompareRuns: [Self.heatRun("iPhone 17 Pro", minutes: 5, slowFrom: 130, floor: 78, kept: 81.4, id: heat[3].id)]).background(Forge.bg)
        }
        try shoot("rankings-heat") {
            LeaderboardView(platform: .constant(.all), search: .constant(""), header: title(1), preloaded: heat).background(Forge.bg)
        }
        try shoot("rankings-heat-filters") {
            LeaderboardView(platform: .constant(.all), search: .constant(""), filtersOpen: true, header: title(1, open: true), preloaded: heat).background(Forge.bg)
        }
        let a = try Self.detail(board[0], f: 1.12), b = try Self.detail(board[4], f: 1)
        try shoot("run-speed") { BenchmarkDetailOverlay(entry: board[0], rank: 1, onCompare: {}, canChallenge: true, onClose: {}, preloaded: a) }
        try shoot("compare-speed") { BenchmarkCompareOverlay(a: board[0], rankA: 1, b: board[4], rankB: 5, onClose: {}, preloaded: (a, b)) }
        try shoot("compare-speed-open") {
            BenchmarkCompareOverlay(a: board[0], rankA: 1, b: board[4], rankB: 5, onClose: {}, preloaded: (a, b), open: ["cpu", "mem", "gpu", "ux", "ai"])
        }
        let hot = Self.heatRun("iPhone 17 Pro", minutes: 5, slowFrom: 130, floor: 78, kept: 81.4, id: 703)
        let long = Self.heatRun("iPad Pro 13-inch (M5)", minutes: 15, slowFrom: 200, floor: 64, kept: 71.6, id: 704)
        try shoot("run-heat") {
            HeatRunDetail(entry: heat[3], rank: 4, card: SnapshotRenderTests.stress, stamps: hot.stamps, onCompare: {}, onClose: {})
        }
        try shoot("compare-heat") { ComparisonView(preselectedRunA: hot, preselectedRunB: long) }
        try shoot("my-phone-all") { MyPhoneScreen(onRunBenchmark: {}, onPhoneCheck: {}, stressUpdate: { EmptyView() }, showAllRuns: true).background(Forge.bg) }
        try shoot("my-phone") { MyPhoneScreen(onRunBenchmark: {}, onPhoneCheck: {}, stressUpdate: { EmptyView() }).background(Forge.bg) }
    }

    func testCheckAndLostSpeed() throws {
        defer { ModelStatsStore.shared.pin(nil) }
        let r = Self.result(1.02, gpu: 0.85)
        var rec = BenchmarkRecord(r)
        rec.complete = true; rec.submitted = true; rec.serverId = 2031
        let median = ["cpu": r.cpuScore - 300, "mem": r.memScore, "gpu": Int(Double(r.gpuScore) * 1.2), "ux": r.uxScore - 90, "ai": r.aiScore + 600]
        ModelStatsStore.shared.pin(Self.stats(median: median.values.reduce(0, +), sections: median))
        let model = LeaderboardService.shared.getDeviceModelName()
        try shoot("check") { CertificateView(request: CertificateRequest(record: rec, device: model, os: "iOS 27.2", total: r.total), onClose: {}) }
        rec.submitted = false; rec.serverId = nil
        try shoot("check-not-sent", only: ["phone", "largetext"]) {
            CertificateView(request: CertificateRequest(record: rec, device: model, os: "iOS 27.2", total: r.total), onClose: {})
        }
        try shoot("check-intro") { PhoneCheckIntro(onRun: {}, onClose: {}) }
        try shoot("lost-speed") { LostSpeedView(onClose: {}) }
    }

    func testWelcomePages() throws {
        for p in 0..<6 { try shoot("welcome\(p)", wait: p == 5 ? 6 : 2.2) { WelcomeView(onDone: {}, first: p) } }
    }

    /// What stays dark: the full-screen presentation.
    func testPresentation() throws {
        try shoot("present-speed", dark: true) { PresentView(card: .benchmark(SnapshotRenderTests.benchmark), onClose: {}) }
        try shoot("present-heat", dark: true) { PresentView(card: .stress(SnapshotRenderTests.stress), onClose: {}) }
    }
}
