import Foundation

/**
 * The AI tests: each model on the CPU, the GPU and the Neural Engine in turn, its result on the stage — Android's
 * runAi. An accelerator that took the app down twice in this build (TensorFlow Lite's and Core ML's crashes can't
 * be caught) is skipped from then on and scores 0.
 */
struct AiSection: BenchmarkSection {
    static let seconds = 1.6                    // measured per model and accelerator, as on Android
    static let showS = 3.5                      // each model's result stays up at least this long
    /// The Neural Engine run, report only, for development (launch argument -npuReport): scoring version 5 doesn't score
    /// the NPU — no way to run it reaches every device yet (BENCHMARK_V5_PLAN.md) — so Store builds never run it.
    static let npuReport = ProcessInfo.processInfo.arguments.contains("-npuReport")
    private static let runningKey = "benchmark.aiRunning"
    private static let crashedKey = "benchmark.aiCrashed"

    private static var build: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?")(\(info?["CFBundleVersion"] as? String ?? "?"))"
    }

    /**
     * Accelerators that took the app down in two runs of this build (BenchmarkEngine's markers). A single one could
     * still be chance — a foreground app ended mid-test — and skipping on it would zero that accelerator for the whole
     * release; a crash that comes back is TensorFlow Lite's or Core ML's own.
     */
    private static func crashedAccels() -> Set<AiAccel> {
        let d = UserDefaults.standard
        var strikes = d.stringArray(forKey: crashedKey) ?? []                   // build:model:accel, one per run that never finished
        if let running = d.string(forKey: runningKey) {
            strikes.append(running)
            d.set(strikes, forKey: crashedKey)
            d.removeObject(forKey: runningKey)
        }
        var count: [AiAccel: Int] = [:]
        for s in strikes {
            let p = s.split(separator: ":")
            if p.count == 3, p[0] == build, let accel = AiAccel.allCases.first(where: { "\($0)" == p[2] }) { count[accel, default: 0] += 1 }
        }
        return Set(count.filter { $0.value >= 2 }.map(\.key))
    }

    /**
     * This model ran on this accelerator: its earlier unfinished runs were something else. Only its own — one model
     * that crashes while the others run fine must still add up to the two strikes.
     */
    private static func clearStrikes(_ test: AiTest, _ accel: AiAccel) {
        let d = UserDefaults.standard
        d.set((d.stringArray(forKey: crashedKey) ?? []).filter { !$0.hasSuffix(":\(test.asset):\(accel)") }, forKey: crashedKey)
    }

    func run(_ engine: BenchmarkEngine, _ r: inout BenchmarkResult) throws {
        engine.publishAi(.classify, accel: nil, progress: 0, rate: -1, detail: "LOADING MODELS")
        let bench = AiBench()
        let inputs = try AiInputs()
        let crashed = Self.crashedAccels()
        // version 5 doesn't score the NPU: Store builds run the models on the CPU and the GPU only (-npuReport: the
        // Neural Engine too, report only)
        let accels: [AiAccel] = Self.npuReport ? AiAccel.allCases : [.cpu, .gpu]
        let npuProblem = accels.contains(.npu) ? AiBench.npuProblem : "not part of the benchmark"
        var runs: [AiRun] = []
        for test in AiTest.allCases {
            guard engine.isActive else { return }
            let (input, picture) = try inputs.input(test)
            engine.publishAi(test, accel: nil, progress: 0, rate: -1, detail: test.model.uppercased())
            engine.publishAiVisual(AiVisual(test: test, picture: picture))
            var decodedAt: UInt64 = 0
            var cpuOutputs: [[UInt8]]? = nil      // this model's answer on the CPU: what the GPU's and the NPU's have to be
            for (k, accel) in accels.enumerated() {
                guard engine.isActive else { return }
                let skip = crashed.contains(accel) ? "crashed the app twice in this version" : accel == .npu ? npuProblem : nil
                if let skip { runs.append(AiRun(test: test, accel: accel, ips: 0, error: skip)); continue }
                let label = accel == .npu ? "NPU · \(AiBench.npuRuntime)" : accel == .gpu ? "GPU · METAL" : "CPU · XNNPACK"
                let precision = accel == .gpu ? "FP16" : "INT8"
                engine.publishAi(test, accel: accel, progress: Double(k) / Double(accels.count), rate: -1, detail: "\(label) · \(precision) · \(test.model.uppercased()) · COMPILING")
                BenchmarkEngine.setRunningMarker("\(Self.build):\(test.asset):\(accel)", forKey: Self.runningKey)
                defer { BenchmarkEngine.clearRunningMarker(Self.runningKey) }
                let measured: AiBench.Measured
                do {
                    measured = try autoreleasepool {   // the model's interpreter and delegate, gone before the next one
                        try bench.run(test, accel, input: input, seconds: Self.seconds, isActive: { engine.isActive }) { f, ips in
                            engine.publishAi(test, accel: accel, progress: (Double(k) + f) / 3, rate: ips, detail: "\(label) · \(precision) · \(test.model.uppercased())")
                        }
                    }
                } catch {
                    runs.append(AiRun(test: test, accel: accel, ips: 0, error: error.localizedDescription))
                    continue
                }
                guard engine.isActive else { return }
                Self.clearStrikes(test, accel)
                if accel == .cpu { cpuOutputs = measured.outputs }
                // a GPU's or an NPU's answer has to be the CPU's: speed with a wrong answer scores 0, and the run says why
                let agreement: Double? = accel != .cpu ? cpuOutputs.map { AiAgreement.of(test, $0, measured.outputs) } : nil
                if let agreement, AiAgreement.isWrong(agreement) {
                    runs.append(AiRun(test: test, accel: accel, ips: 0, error: AiAgreement.wrongAnswer(ips: measured.ips, agreement: agreement), agreement: agreement))
                } else {
                    runs.append(AiRun(test: test, accel: accel, ips: BenchmarkScore.round2(measured.ips), agreement: agreement))
                }
                if decodedAt == 0 {
                    decodedAt = DispatchTime.now().uptimeNanoseconds
                    engine.publishAiVisual(inputs.visual(test, picture: picture, outputs: measured.outputs))
                }
            }
            // where accelerators were skipped the model would flash by: leave its result up long enough to read
            if decodedAt != 0 {
                let left = Self.showS - Double(DispatchTime.now().uptimeNanoseconds - decodedAt) / 1e9
                if left > 0 { engine.publishAi(test, accel: nil, progress: 1, rate: -1, detail: test.model.uppercased()); Thread.sleep(forTimeInterval: left) }
            }
        }
        r.ai = AiResult(runs: Self.fallbackChecked(runs), npuRuntime: npuProblem == nil ? AiBench.npuRuntime : nil, npuProblem: npuProblem)
    }

    /**
     * A "Neural Engine" no faster than the CPU across the models means Core ML ran it on the CPU after all (its
     * fallback is silent): those runs score 0 instead of passing for an NPU — Android's rule.
     */
    private static func fallbackChecked(_ runs: [AiRun]) -> [AiRun] {
        func ips(_ t: AiTest, _ a: AiAccel) -> Double { runs.first { $0.test == t && $0.accel == a }?.ips ?? 0 }
        let ratios = AiTest.allCases.compactMap { t -> Double? in
            let c = ips(t, .cpu), n = ips(t, .npu)
            return c > 0 && n > 0 ? n / c : nil
        }
        guard !ratios.isEmpty else { return runs }
        let speedup = exp(ratios.map(log).reduce(0, +) / Double(ratios.count))
        if speedup >= 1.2 { return runs }
        return runs.map { run in
            guard run.accel == .npu, run.ips > 0 else { return run }
            return AiRun(test: run.test, accel: run.accel, ips: 0,
                         error: String(format: "no faster than the CPU (%.2f×): Core ML fell back to it, so it scores 0 · it ran at %.2f/s", speedup, run.ips),
                         agreement: run.agreement)
        }
    }
}
