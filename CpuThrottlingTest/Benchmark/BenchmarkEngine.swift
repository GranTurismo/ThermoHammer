import Foundation
import UIKit
import os   // os_proc_available_memory

// ─────────────────────────────────────────────────────────────────────────────
// BENCHMARK ENGINE — the run, in Android's order: getting ready (cool and
// quiet), then CPU → MEM → GPU → UX → AI. The work runs on its own thread;
// the stage reads the published state.
// ─────────────────────────────────────────────────────────────────────────────

/** A section the iPhone port can't run yet reports why here; the run is then incomplete (not submittable). */
protocol BenchmarkSection {
    func run(_ engine: BenchmarkEngine, _ result: inout BenchmarkResult) throws
}

final class BenchmarkEngine: ObservableObject {
    static let shared = BenchmarkEngine()

    enum Phase { case idle, preparing, running, done }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var preparingBusy = false
    @Published private(set) var preparingElapsed = 0
    // each test the stage shows is also where the run trace says the run is (RunTrace)
    @Published private(set) var cpuTest: CpuTest? { didSet { if let cpuTest { RunTrace.shared.test("cpu.\(cpuTest)") } } }
    @Published private(set) var cpuProgress: CpuProgress?
    @Published private(set) var memTest: MemTest? { didSet { if let memTest { RunTrace.shared.test("mem.\(memTest)") } } }
    @Published private(set) var memProgress: MemProgress?
    @Published private(set) var gpuTest: GpuTest? { didSet { if let gpuTest { RunTrace.shared.test("gpu.\(gpuTest)") } } }
    @Published private(set) var gpuFps = -1.0
    @Published private(set) var gpuProgress = 0.0     // 0..1 through the test's timeline
    @Published private(set) var uxTest: UxTest? { didSet { if let uxTest { RunTrace.shared.test("ux.\(uxTest)") } } }
    @Published private(set) var uxProgress = 0.0
    @Published private(set) var uxDetail = ""
    @Published private(set) var uxValue = -1.0
    @Published private(set) var uxUnit = ""
    @Published private(set) var webPage: String?    // the page the stage shows (web tests)
    @Published private(set) var videoFrame: UIImage?  // a decoded (or exported) frame now and then (UX 5–6)
    @Published private(set) var videoOsd: VideoOsd?   // the player overlay (UX 5)
    @Published private(set) var exportStage: ExportStage?   // the export dialog (UX 6)
    @Published private(set) var qrFrame: UIImage?     // the frame under the scanner (QR test)
    @Published private(set) var qrFound: [CGPoint]?   // where the scanner found the code in it, frame pixels
    @Published var stageTitle = ""                 // set by later sections (AI)
    @Published private(set) var aiTest: AiTest? { didSet { traceAi() } }
    @Published private(set) var aiAccel: AiAccel? { didSet { traceAi() } }
    @Published private(set) var aiProgress = 0.0     // 0..1 through the model's three accelerators
    @Published private(set) var aiRate = -1.0
    @Published private(set) var aiDetail = ""
    @Published private(set) var aiVisual: AiVisual?
    @Published private(set) var inBackground = false  // on a Mac: another app is in front of the run
    private let runActivity = RunActivity()           // a Mac: no App Nap while the run is on
    @Published private(set) var result: BenchmarkResult?
    @Published private(set) var error: String?
    @Published private(set) var record: BenchmarkRecord?

    /// Sections after MEM, in run order (GPU, UX, AI).
    var laterSections: [BenchmarkSection] = [GpuSection(), UxSection(), AiSection()]

    static let cooldownMaxS = 30.0
    static let quietShare: Float = 0.85        // starts once it gets ≥ 85 % of the CPU…
    static let quietSteady: Float = 0.05       // …or 3 checks in a row agree within 5 points (the phone's normal)
    static let quietPollS = 3.0
    static let quietMaxS = 60.0

    private let lock = NSLock()
    private var active = false
    private var lostFront = false       // the app wasn't in front at some point of the run (Mac)
    private var focusObservers: [NSObjectProtocol] = []
    private var benchStartDate = Date()
    var isActive: Bool { lock.withLock { active } }
    var isRunning: Bool { phase == .preparing || phase == .running }

    private init() {
        // a marker the last launch left aside in the background: iOS ended the app there, it didn't crash
        for key in Self.markerKeys { UserDefaults.standard.removeObject(forKey: key + Self.aside) }
        // quitting mid-run (⌘Q on a Mac) isn't a crash either: the markers mustn't outlive a normal exit
        NotificationCenter.default.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: nil) { _ in
            for key in Self.markerKeys { Self.clearRunningMarker(key) }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { _ in
            Self.markersAside(true)
        }
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: nil) { _ in
            Self.markersAside(false)
        }
    }

    // MARK: - the AI test's crash marker

    /*
     * TensorFlow Lite's and Core ML's crashes can't be caught: while an accelerator runs, the AI test leaves a "running"
     * marker (AiSection), and one found at the next launch means the app went down.
     * Only the front counts — iOS ends apps suspended in the background, a user swipes one away there — so while the app
     * is in the background its marker is kept aside, including one set there, and comes back if the app does.
     */
    private static let markerKeys = ["benchmark.aiRunning"]
    private static let aside = ".background"
    private static let markerLock = NSLock()
    nonisolated(unsafe) private static var inBackground = false     // guarded by markerLock

    static func setRunningMarker(_ value: String, forKey key: String) {
        markerLock.withLock { UserDefaults.standard.set(value, forKey: inBackground ? key + aside : key) }
    }

    static func clearRunningMarker(_ key: String) {
        markerLock.withLock { for k in [key, key + aside] { UserDefaults.standard.removeObject(forKey: k) } }
    }

    private static func markersAside(_ background: Bool) {
        markerLock.withLock {
            inBackground = background
            let d = UserDefaults.standard, (from, to) = background ? ("", aside) : (aside, "")
            for key in markerKeys {
                if let marker = d.string(forKey: key + from) { d.set(marker, forKey: key + to); d.removeObject(forKey: key + from) }
            }
        }
    }

    /** `-benchFrom gpu|rt|ux|photo|qr|ai` (simulator checks) skips everything before that test. */
    let startFrom: String? = ProcessInfo.processInfo.arguments.firstIndex(of: "-benchFrom").flatMap { i in
        ProcessInfo.processInfo.arguments.dropFirst(i + 1).first }

    func start() {
        guard !isRunning else { return }
        UIDevice.current.isBatteryMonitoringEnabled = true
        lock.withLock { active = true }
        result = nil; error = nil; record = nil; cpuTest = nil; memTest = nil; cpuProgress = nil; memProgress = nil
        phase = .preparing
        watchFront()
        UIApplication.shared.isIdleTimerDisabled = true
        runActivity.begin("ThermoHammer benchmark")
        RunTrace.shared.begin()
        let t = Thread { [weak self] in self?.runAll() }
        t.qualityOfService = .userInitiated
        t.stackSize = 8 << 20
        t.start()
    }

    func stop() {
        lock.withLock { active = false }
    }

    func dismissResult() { phase = .idle; result = nil; record = nil; error = nil }

    /**
     * On a Mac the run shares the screen: a window covered by another app gets its web content throttled by
     * macOS (the browser tests stall), and whatever is in front competes for the chip. Losing the front during
     * the run flags it unverified, and the stage says so while it lasts. (A phone runs the app full screen.)
     */
    private func watchFront() {
        lock.withLock { lostFront = false }
        inBackground = false
        guard LeaderboardService.isMac, focusObservers.isEmpty else { return }
        let nc = NotificationCenter.default
        focusObservers = [
            nc.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                guard let self, self.isRunning else { return }
                if self.phase == .running { self.lock.withLock { self.lostFront = true } }   // getting ready doesn't count
                self.inBackground = true
            },
            nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                self?.inBackground = false
            },
        ]
    }

    // MARK: - the run (worker thread)

    private func ui(_ block: @escaping () -> Void) { DispatchQueue.main.async(execute: block) }

    func publishVideoFrame(_ image: UIImage?) { if let image { ui { self.videoFrame = image } } }

    func publishVideoOsd(_ osd: VideoOsd?) { ui { self.videoOsd = osd } }

    func publishExportStage(_ stage: ExportStage?) { ui { self.exportStage = stage } }

    func publishQr(_ frame: UIImage?, found: [CGPoint]?) { ui { self.qrFrame = frame; self.qrFound = found } }

    /** The AI model on the stage now, on which accelerator (nil between them), and its live rate. */
    func publishAi(_ test: AiTest?, accel: AiAccel?, progress: Double, rate: Double, detail: String) {
        ui { self.uxTest = nil; self.aiTest = test; self.aiAccel = accel; self.aiProgress = progress; self.aiRate = rate; self.aiDetail = detail }
    }

    func publishAiVisual(_ v: AiVisual?) { ui { self.aiVisual = v } }

    private func traceAi() {
        if let aiTest { RunTrace.shared.test("ai.\(aiTest).\(aiAccel.map { "\($0)" } ?? "loading")") }
    }

    /** The UX test on the stage now: its progress, what it's doing and its live number. */
    func publishUx(_ test: UxTest?, progress: Double = 0, detail: String = "", value: Double = -1, unit: String = "") {
        ui { self.uxTest = test; self.uxProgress = progress; self.uxDetail = detail; self.uxValue = value; self.uxUnit = unit }
    }

    // MARK: web tests — the stage's WebKit view reports here

    private let webLock = NSLock()
    private var webResult: Result<String, Error>?
    private var webWait: DispatchSemaphore?

    /** From the page: Web browsing reports each ramping scene; scrolling and gallery send their HUD line and big number. */
    func webProgress(scene: String, fraction: Double, complexity: Int, value: Double, index: Int) {
        switch uxTest {
        case .web?:
            let unit = ["CARDS", "SHAPES", "TILES", "PATHS"].indices.contains(index) ? ["CARDS", "SHAPES", "TILES", "PATHS"][index] : "OPS"
            uxProgress = min(1, max(0, (Double(index) + fraction) / 5))
            uxDetail = "\(scene.uppercased()) · \(complexity.formatted()) \(unit)"
            uxValue = value > 0 ? value : -1
            uxUnit = value > 0 ? "FPS" : ""
        case .scroll?, .gallery?:
            uxProgress = min(1, max(0, fraction))
            uxDetail = scene.uppercased()
            uxValue = value > 0 ? value : -1
            uxUnit = uxTest == .scroll ? "PX/S" : "MP/S"
        default: break
        }
    }

    func webFinished(_ result: Result<String, Error>) {
        webLock.withLock {
            guard webResult == nil else { return }
            webResult = result
            webWait?.signal()
        }
    }

    /** Shows `test`'s page on the stage and waits for its JSON (worker thread). Nil if the run was stopped. */
    func runWebPage(_ test: UxTest) -> Result<[String: Any], Error>? {
        let wait = DispatchSemaphore(value: 0)
        webLock.withLock { webResult = nil; webWait = wait }
        ui { self.uxTest = test; self.uxProgress = 0; self.uxDetail = "LOADING"; self.uxValue = -1; self.webPage = test.page }
        let deadline = Date().addingTimeInterval(Double(test.seconds) * 4 + 60)
        var outcome: Result<String, Error>?
        while outcome == nil {
            if !isActive { break }
            if wait.wait(timeout: .now() + 0.25) == .success { outcome = webLock.withLock { webResult } }
            else if Date() > deadline { outcome = .failure(GpuError(message: "timed out")) }
        }
        ui { self.webPage = nil }
        webLock.withLock { webWait = nil }
        guard isActive, let outcome else { return nil }
        return outcome.flatMap { json in
            guard let o = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] else {
                return .failure(GpuError(message: "unreadable result"))
            }
            return .success(o)
        }
    }

    /** The GPU test on the stage now (nil when the GPU section is over). */
    func publishGpu(_ test: GpuTest?, fps: Double, progress: Double) {
        ui { self.gpuTest = test; self.gpuFps = fps; self.gpuProgress = progress }
    }

    private func charging() -> Bool {
        // a Mac: UIDevice's battery reading there is made up (1 %, charging, whatever the Mac's own says), and a Mac on
        // its charger is how it's normally used — the phone's charger rule doesn't apply
        if LeaderboardService.isMac { return false }
        return DispatchQueue.main.sync { [.charging, .full].contains(UIDevice.current.batteryState) }
    }

    private func runAll() {
        var r = BenchmarkResult()
        r.gpuName = BenchmarkUpload.gpuName()
        if ProcessInfo.processInfo.isLowPowerModeEnabled { r.validityFlags |= BenchFlag.envCapped }
        benchStartDate = Date()
        AppTelemetry.logBenchmarkStarted(partial: startFrom != nil)

        // getting ready: cool, and nothing else eating the CPU. Not cooling all the way doesn't flag the run: the wait
        // is a courtesy, not a condition (as on Android)
        let cooled = coolDown()
        let quiet = waitUntilQuiet()
        if cooled && quiet.waited >= 20 { _ = coolDown() }   // it had cooled; the busy spell may have warmed it
        if !quiet.quiet { r.validityFlags |= BenchFlag.interference }
        r.startCpuShare = quiet.share
        r.quietWaitSec = quiet.waited
        guard isActive else { return finish(nil, error: nil) }
        ui {
            self.phase = .running
            if self.inBackground { self.lock.withLock { self.lostFront = true } }
        }

        do {
            let from = startFrom
            if from == nil {
                AppTelemetry.setPhaseContext(mode: "benchmark", section: "cpu")
                // each section in its own autorelease pool: what the frameworks hand back autoreleased (images, pixel
                // buffers, Metal command buffers) is freed when it ends, not when the run's thread does
                r.cpu = try autoreleasepool { try runCpu() }
                guard isActive else { return finish(nil, error: nil) }
                if charging() { r.validityFlags |= BenchFlag.powerEvent }
                AppTelemetry.setPhaseContext(mode: "benchmark", section: "mem")
                r.mem = try autoreleasepool { try runMem() }
                guard isActive else { return finish(nil, error: nil) }
            }
            for section in laterSections where !(["ux", "photo", "video", "export", "qr", "ai"].contains(from) && section is GpuSection)
                && !(from == "ai" && section is UxSection) && !(from == "rt" && !(section is GpuSection)) {
                if charging() { r.validityFlags |= BenchFlag.powerEvent }
                let secName = section is GpuSection ? "gpu" : section is UxSection ? "ux" : section is AiSection ? "ai" : "other"
                AppTelemetry.setPhaseContext(mode: "benchmark", section: secName)
                try autoreleasepool { try section.run(self, &r) }
                guard isActive else { return finish(nil, error: nil) }
            }
            if lock.withLock({ lostFront }) { r.validityFlags |= BenchFlag.interference }
            finish(r, error: nil)
        } catch {
            finish(nil, error: isActive ? error.localizedDescription : nil)   // a stop is not an error
        }
    }

    private func finish(_ r: BenchmarkResult?, error: String?) {
        lock.withLock { active = false }
        RunTrace.shared.end()   // the run ended here: nothing to report at the next launch
        let durationSec = max(0, Int(Date().timeIntervalSince(benchStartDate)))
        if let r {
            AppTelemetry.logBenchmarkFinished(status: "completed", totalScore: r.total, verified: r.isVerified, durationSec: durationSec)
        } else {
            AppTelemetry.logBenchmarkFinished(status: error == nil ? "cancelled" : "failed", totalScore: 0, verified: false, durationSec: durationSec)
        }
        let record = r.map(BenchmarkRecord.init)
        ui {
            UIApplication.shared.isIdleTimerDisabled = false
            self.runActivity.end()
            self.cpuTest = nil; self.memTest = nil; self.gpuTest = nil; self.uxTest = nil; self.webPage = nil
            self.videoFrame = nil; self.qrFrame = nil; self.qrFound = nil; self.stageTitle = ""
            self.aiTest = nil; self.aiAccel = nil; self.aiVisual = nil
            self.inBackground = false
            self.error = error
            self.result = r
            self.record = record
            if let record { BenchmarkHistoryStore.shared.add(record) }
            self.phase = r != nil || error != nil ? .done : .idle
        }
        // simulator checks (`simctl launch --console … -autoBenchmark`): the report on the console
        if ProcessInfo.processInfo.arguments.contains("-autoBenchmark") {
            print(r.map { BenchmarkReport.text($0, device: "simulator", os: UIDevice.current.systemVersion, soc: "?", appVersion: "?", time: "") }
                  ?? "benchmark ended: \(error ?? "stopped")")
        }
    }

    /** Waits (up to 30 s) for the thermal state to return to nominal — iOS shows apps no temperatures. */
    private func coolDown() -> Bool {
        let t0 = Date()
        while isActive {
            if ProcessInfo.processInfo.thermalState == .nominal { return true }
            let waited = Date().timeIntervalSince(t0)
            if waited >= Self.cooldownMaxS { return false }
            ui { self.preparingBusy = false; self.preparingElapsed = Int(waited) }
            Thread.sleep(forTimeInterval: 1)
        }
        return true
    }

    /**
     * Holds the run while something else is eating the CPU. A share that holds steady below the bar is the phone's
     * normal (parked cores, its own UI), not work that will pass, so the run starts. Not quiet if it never settled
     * within a minute (flagged).
     */
    private func waitUntilQuiet() -> (quiet: Bool, share: Float, waited: Int) {
        let t0 = Date()
        var recent: [Float] = []
        var share: Float = 1
        defer { ui { self.preparingBusy = false } }
        while isActive {
            share = QuietProbe.cpuShare()
            let waited = Date().timeIntervalSince(t0)
            if share >= Self.quietShare { return (true, share, Int(waited)) }
            recent.append(share)
            if recent.count > 3 { recent.removeFirst() }
            if recent.count == 3, recent.max()! - recent.min()! <= Self.quietSteady { return (true, share, Int(waited)) }
            if waited >= Self.quietMaxS { return (false, share, Int(waited)) }
            ui { self.preparingBusy = true; self.preparingElapsed = Int(waited) }
            Thread.sleep(forTimeInterval: Self.quietPollS)
        }
        return (true, share, Int(Date().timeIntervalSince(t0)))
    }

    private func runCpu() throws -> CpuResult {
        let bench = CpuBench()
        var runs: [CpuTestRun] = []
        var last = DispatchTime.now().uptimeNanoseconds
        for test in CpuTest.allCases {
            guard isActive else { break }
            ui { self.cpuTest = test; self.cpuProgress = CpuProgress(kernel: test.labels[0], fraction: 0, rate: -1, threads: test.multiCore ? bench.threads : 1) }
            let run = try bench.run(test, isActive: { self.isActive }) { p in
                let now = DispatchTime.now().uptimeNanoseconds
                guard now - last > 120_000_000 else { return }
                last = now
                self.ui { self.cpuProgress = p }
            }
            runs.append(run)
        }
        ui { self.cpuTest = nil }
        return CpuResult(runs: runs)
    }

    private func runMem() throws -> MemResult {
        let bench = MemBench()
        var ram: RamResult?, storage: StorageResult?, db: DbResult?
        for test in MemTest.allCases {
            guard isActive else { break }
            ui { self.memTest = test; self.memProgress = nil }
            let report: (MemProgress) -> Void = { p in self.ui { self.memProgress = p } }
            switch test {
            case .ram: ram = try bench.ram(isActive: { self.isActive }, onProgress: report)
            case .storage: storage = try bench.storage(isActive: { self.isActive }, onProgress: report)
            case .database: db = try bench.database(isActive: { self.isActive }, onProgress: report)
            }
        }
        ui { self.memTest = nil }
        guard let ram, let storage, let db else { throw MemError(message: "stopped") }
        return MemResult(ram: ram, storage: storage, db: db)
    }
}

// MARK: - the run trace

/**
 * Where a benchmark was when the app went away. iOS can end an app mid-run without a crash report (over its memory
 * limit, or its watchdog), and a user can swipe it away: neither reaches Crashlytics, and Analytics only sees a run
 * that started and never ended. So while a run is on, a small record in UserDefaults says which test is running,
 * whether the app is in front, and how close the app has come to its memory limit. Every way a run ends (done,
 * stopped, failed) removes it; one still there at the next launch is reported (AppTelemetry.reportInterruptedRun).
 *
 * `state` is the app's at the end: "active" (in front: iOS ended it, or it crashed), "inactive" (the app switcher,
 * Control Center, a call: a swipe away from the switcher ends it here) or "background" (left; iOS ends suspended
 * apps when it needs the memory). It measures, it never changes the run.
 */
final class RunTrace {
    static let shared = RunTrace()
    static let key = "benchmark.trace"

    private let lock = NSLock()
    private var trace: [String: Any]?
    private var timer: DispatchSourceTimer?
    private var observers: [NSObjectProtocol] = []
    private var savedAt: TimeInterval = 0
    private var savedAvailMin = Int.max, savedFootMax = 0

    private init() {}

    func begin() {
        let now = Date().timeIntervalSince1970
        let version = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")
            + " (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"))"
        lock.withLock {
            trace = ["version": version, "started": now, "at": now, "section": "preparing", "test": "preparing",
                     "state": "active", "leftFront": false, "terminated": false, "thermalMax": 0]
            savedAvailMin = .max; savedFootMax = 0
            persist(now)
            observers.forEach(NotificationCenter.default.removeObserver)
            let nc = NotificationCenter.default
            let states: [(Notification.Name, String)] = [
                (UIApplication.didBecomeActiveNotification, "active"), (UIApplication.willResignActiveNotification, "inactive"),
                (UIApplication.didEnterBackgroundNotification, "background"), (UIApplication.willEnterForegroundNotification, "inactive")]
            observers = states.map { name, state in
                nc.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                    self?.change { t in
                        t["state"] = state
                        if state != "active" { t["leftFront"] = true }
                    }
                }
            }
            observers.append(nc.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: nil) { [weak self] _ in
                self?.change { $0["terminated"] = true }   // a normal end (⌘Q on a Mac, iOS asking a running app to quit)
            })
            timer?.cancel()
            let t = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
            t.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(250))
            t.setEventHandler { [weak self] in self?.sample() }
            t.resume()
            timer = t
        }
        sample()
    }

    /** The test the stage shows now, as "section.test" (e.g. "ux.export", "ai.depth.gpu"). */
    func test(_ name: String) {
        lock.withLock {
            guard var t = trace, t["test"] as? String != name else { return }
            t["test"] = name
            t["section"] = String(name.prefix { $0 != "." })
            trace = t
            persist(Date().timeIntervalSince1970)
        }
    }

    func end() {
        lock.withLock {
            trace = nil
            UserDefaults.standard.removeObject(forKey: Self.key)
            timer?.cancel(); timer = nil
            observers.forEach(NotificationCenter.default.removeObserver); observers = []
        }
    }

    /** The trace the last launch left (the app went away mid-run), removed as it's read. */
    static func takeLeftover() -> [String: Any]? {
        let d = UserDefaults.standard
        guard let t = d.dictionary(forKey: key) else { return nil }
        d.removeObject(forKey: key)
        return t
    }

    private func change(_ body: (inout [String: Any]) -> Void) {
        lock.withLock {
            guard var t = trace else { return }
            body(&t)
            trace = t
            persist(Date().timeIntervalSince1970)
        }
    }

    /** Once a second: memory and heat. Saved when it reaches a new low of free memory or a new high (by 32 MB), else every 10 s. */
    private func sample() {
        let avail = Self.availableMb(), foot = Self.footprintMb()
        let thermal = ProcessInfo.processInfo.thermalState.rawValue
        lock.withLock {
            guard var t = trace else { return }
            var save = false
            if avail >= 0, avail < (t["availMinMb"] as? Int ?? .max) {
                t["availMinMb"] = avail
                if foot >= 0 { t["limitMb"] = avail + foot }   // iOS's limit for this app: what it uses plus what's left
                if avail + 32 <= savedAvailMin { save = true }
            }
            if foot > (t["footMaxMb"] as? Int ?? -1) {
                t["footMaxMb"] = foot
                if foot >= savedFootMax + 32 { save = true }
            }
            if thermal > (t["thermalMax"] as? Int ?? 0) { t["thermalMax"] = thermal; save = true }
            trace = t
            let now = Date().timeIntervalSince1970
            if save || now - savedAt >= 10 { persist(now) }
        }
    }

    /** Writes the trace (lock held). UserDefaults hands it to cfprefsd at once, so it outlives the app being killed. */
    private func persist(_ now: TimeInterval) {
        guard var t = trace else { return }
        t["at"] = now
        trace = t
        savedAt = now
        savedAvailMin = t["availMinMb"] as? Int ?? .max
        savedFootMax = t["footMaxMb"] as? Int ?? 0
        UserDefaults.standard.set(t, forKey: Self.key)
    }

    /** Memory the app can still take before iOS ends it, MB; -1 where there's no such limit (a Mac). */
    static func availableMb() -> Int {
        let b = os_proc_available_memory()
        return b > 0 ? Int(b >> 20) : -1
    }

    /** The app's memory as iOS counts it against that limit (phys_footprint, GPU memory included), MB. */
    static func footprintMb() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return kr == KERN_SUCCESS ? Int(info.phys_footprint >> 20) : -1
    }
}
