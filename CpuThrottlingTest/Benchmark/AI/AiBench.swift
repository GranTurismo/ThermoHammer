import CoreML
import Foundation
import Metal
import ObjectiveC
import TensorFlowLiteC
import TensorFlowLiteCMetal

// ─────────────────────────────────────────────────────────────────────────────
// AI BENCHMARK — the Android app's six 8-bit models (Qualcomm AI Hub w8a8,
// the same .tflite files) on the CPU, the GPU and the Neural Engine.
//
//   CPU: TensorFlow Lite with XNNPACK, 4 threads, in INT8 — as on Android.
//   GPU: TensorFlow Lite's Metal delegate (FP16, the weights dequantized) —
//        Android's LiteRT GPU does the same.
//   NPU: the Neural Engine, which only Core ML reaches: the same models
//        converted op for op (BenchmarkScene/build_coreml_models.py) — the
//        same int8 weights and activation quantization.
//   A run loads/compiles the model (not timed), warms up, then counts
//   inferences for a fixed time. Outputs come back as TFLite's 8-bit tensors,
//   so the stage decodes every accelerator's result the same way.
// ─────────────────────────────────────────────────────────────────────────────

struct AiError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

final class AiBench {
    static let warmupRuns = 3
    static let cpuThreads: Int32 = 4

    /** Inferences per second, and the outputs of the last inference (TFLite's 8-bit tensors). */
    struct Measured { let ips: Double; let outputs: [[UInt8]] }

    /**
     * Why the Neural Engine can't run here, or nil when it can. Core ML is asked which engines the chip really has:
     * A10 iPads run iPadOS 17 without one, and "Core ML fell back to the CPU" would misname that.
     */
    static var npuProblem: String? {
        guard #available(iOS 17.0, *) else { return "the Neural Engine models need iOS 17" }
        #if !targetEnvironment(simulator)                        // the simulator runs Core ML on the CPU: kept for checks
        let devices = MLComputeDevice.allComputeDevices
        let hasNeuralEngine = devices.contains { (device: MLComputeDevice) -> Bool in
            if case .neuralEngine = device { return true }
            return false
        }
        // only a list that names the chip's engines is taken at its word: an empty one mustn't zero a real Neural Engine
        if !devices.isEmpty && !hasNeuralEngine { return "this chip has no Neural Engine" }
        #endif
        return nil
    }

    static var npuRuntime: String {
        #if targetEnvironment(simulator)
        return "Core ML (simulator: no Neural Engine)"
        #else
        return "Apple Neural Engine (Core ML)"
        #endif
    }

    func run(_ test: AiTest, _ accel: AiAccel, input: [UInt8], seconds: Double,
             isActive: () -> Bool, onProgress: (Double, Double) -> Void) throws -> Measured {
        let runner: Runner = accel == .npu ? try CoreMLRunner(test) : try TFLiteRunner(test, gpu: accel == .gpu)
        try runner.set(input)
        for _ in 0..<Self.warmupRuns { try runner.invoke() }
        var n = 0
        let t0 = DispatchTime.now().uptimeNanoseconds
        let limit = UInt64(seconds * 1e9)
        var lastReport = t0
        while DispatchTime.now().uptimeNanoseconds - t0 < limit && isActive() {
            // each inference in an autorelease pool: the GPU delegate makes Metal command buffers that would otherwise
            // pile up for the whole run (the pool costs well under a microsecond, far less than any inference)
            try autoreleasepool { try runner.invoke() }
            n += 1
            let now = DispatchTime.now().uptimeNanoseconds
            if now - lastReport > 150_000_000 {
                lastReport = now
                onProgress(min(1, Double(now - t0) / Double(limit)), Double(n) * 1e9 / Double(now - t0))
            }
        }
        let ips = Double(n) * 1e9 / Double(DispatchTime.now().uptimeNanoseconds - t0)
        return Measured(ips: ips, outputs: try runner.outputs())
    }
}

/**
 * The GPU name TensorFlow Lite's Metal delegate is shown while it sets a model up.
 *
 * TensorFlow Lite 2.17 (the last build Google published for iOS) picks its GPU kernels from the Metal device's name,
 * looked up in a table that ends at the A17 Pro, the M1 family and the M2. Any other Apple GPU (A18, A19, M2 Pro and
 * up, M3, M4, M5, …) is "unknown", and an unknown Apple GPU gets the A7's kernels (4 cores, no SIMD matrix maths):
 * on an M5 the six models ran 2–6x slower than its GPU can (Upscale 26 vs 161 inferences/s), so a device lost
 * points for being newer than the library. So while a GPU model is set up, the delegate is shown the known GPU
 * nearest to the real one: the same generation of kernels Apple GPUs from the A14 and the M1 on get. Only the
 * setting-up thread sees the stand-in; everything else (the leaderboard's GPU name included) sees the real name.
 */
enum TFLiteGpuName {
    /// TensorFlow Lite 2.17's table (`AppleInfo` in gpu_info.cc): lowercased names it matches exactly.
    static let known: Set<String> = [
        "apple a7 gpu", "apple a8 gpu", "apple a8x gpu", "apple a9 gpu", "apple a9x gpu", "apple a10 gpu",
        "apple a10x gpu", "apple a11 gpu", "apple a12 gpu", "apple a12x gpu", "apple a12z gpu", "apple a13 gpu",
        "apple a14 gpu", "apple a15 gpu", "apple a16 gpu", "apple a17 pro gpu",
        "apple m1 gpu", "apple m1", "apple m1 pro", "apple m1 max", "apple m1 ultra", "apple m2",
    ]

    /**
     * The known name to show for the GPU `name`, or nil to leave it: a name TensorFlow Lite knows, a GPU older than
     * the A14/M1 (`modern`: Metal's Apple 7 family or later), or not an Apple GPU. An M chip gets the M1 of its size,
     * or the M2 when it's a plain one (the delegate sizes its work by the chip's GPU cores); an A chip the A17 Pro.
     */
    static func standIn(for name: String, modern: Bool) -> String? {
        let n = name.lowercased()
        guard modern, n.hasPrefix("apple "), !known.contains(n) else { return nil }
        guard n.hasPrefix("apple m") else { return "Apple A17 Pro GPU" }
        if n.contains("ultra") { return "Apple M1 Ultra" }
        if n.contains("max") { return "Apple M1 Max" }
        if n.contains("pro") { return "Apple M1 Pro" }
        return "Apple M2"
    }

    /// This device's stand-in, if it needs one (launch argument -tfliteRealGpuName: none, for comparisons).
    static let current: String? = {
        guard !ProcessInfo.processInfo.arguments.contains("-tfliteRealGpuName"),
              let device = MTLCreateSystemDefaultDevice() else { return nil }
        return standIn(for: device.name, modern: device.supportsFamily(.apple7))
    }()

    /** Runs `body` with this device's stand-in shown to the Metal delegate (just `body` when it needs none). */
    static func whileSettingUp<T>(_ body: () throws -> T) rethrows -> T {
        guard let current else { return try body() }
        return try showing(current, body)
    }

    private static let key = "TFLiteGpuName.standIn"

    /** Runs `body` with `name` as the Metal device's name on this thread only. */
    static func showing<T>(_ name: String, _ body: () throws -> T) rethrows -> T {
        guard installed else { return try body() }
        Thread.current.threadDictionary[key] = name as NSString
        defer { Thread.current.threadDictionary.removeObject(forKey: key) }
        return try body()
    }

    /// `-[MTLDevice name]` on the device's own class answers the stand-in on a thread that has one, the real name otherwise.
    private static let installed: Bool = {
        guard let device = MTLCreateSystemDefaultDevice(), let cls = object_getClass(device) else { return false }
        let sel = NSSelectorFromString("name")
        guard let method = class_getInstanceMethod(cls, sel) else { return false }
        typealias Name = @convention(c) (AnyObject, Selector) -> NSString
        let real = unsafeBitCast(method_getImplementation(method), to: Name.self)
        let block: @convention(block) (AnyObject) -> NSString = { device in
            Thread.current.threadDictionary[key] as? NSString ?? real(device, sel)
        }
        let imp = imp_implementationWithBlock(block)
        // the device's own class only: added there when it inherits `name`, so no other class changes
        if !class_addMethod(cls, sel, imp, method_getTypeEncoding(method)) { method_setImplementation(method, imp) }
        return true
    }()
}

private protocol Runner {
    func set(_ input: [UInt8]) throws
    func invoke() throws
    func outputs() throws -> [[UInt8]]
}

/** TensorFlow Lite: XNNPACK on the CPU or the Metal delegate on the GPU. */
private final class TFLiteRunner: Runner {
    private let model: OpaquePointer
    private let options: OpaquePointer
    private var delegate: UnsafeMutablePointer<TfLiteDelegate>?
    private let gpu: Bool
    private let interpreter: OpaquePointer

    init(_ test: AiTest, gpu: Bool) throws {
        guard let url = Bundle.main.url(forResource: "ai/\(test.asset).tflite", withExtension: nil),
              let model = TfLiteModelCreateFromFile(url.path) else { throw AiError(message: "\(test.asset).tflite missing") }
        self.model = model
        self.gpu = gpu
        let options: OpaquePointer = TfLiteInterpreterOptionsCreate()
        self.options = options
        do {
            // the Metal delegate reads the GPU's name while it's made and while it compiles the model: its stand-in then
            let made = gpu ? try TFLiteGpuName.whileSettingUp { try Self.make(model, options, gpu: true) }
                           : try Self.make(model, options, gpu: false)
            delegate = made.delegate
            interpreter = made.interpreter
        } catch {
            TfLiteInterpreterOptionsDelete(options); TfLiteModelDelete(model)
            throw error
        }
    }

    /** The delegate, and the interpreter with its tensors allocated; on a failure, what was made here is freed. */
    private static func make(_ model: OpaquePointer, _ options: OpaquePointer, gpu: Bool) throws
        -> (delegate: UnsafeMutablePointer<TfLiteDelegate>, interpreter: OpaquePointer) {
        let delegate: UnsafeMutablePointer<TfLiteDelegate>?
        if gpu {
            var o = TFLGpuDelegateOptionsDefault()
            o.allow_precision_loss = true                  // FP16, as LiteRT's GPU on Android
            o.wait_type = TFLGpuDelegateWaitTypePassive    // an inference ends when the GPU is done
            o.enable_quantization = true
            delegate = TFLGpuDelegateCreate(&o)
        } else {
            var o = TfLiteXNNPackDelegateOptionsDefault()
            o.num_threads = AiBench.cpuThreads
            o.flags |= UInt32(TFLITE_XNNPACK_DELEGATE_FLAG_QS8 | TFLITE_XNNPACK_DELEGATE_FLAG_QU8)
            delegate = TfLiteXNNPackDelegateCreate(&o)
            TfLiteInterpreterOptionsSetNumThreads(options, AiBench.cpuThreads)
        }
        guard let delegate else { throw AiError(message: gpu ? "no Metal delegate" : "no XNNPACK") }
        TfLiteInterpreterOptionsAddDelegate(options, delegate)
        guard let interpreter = TfLiteInterpreterCreate(model, options) else {
            free(delegate, gpu: gpu)
            throw AiError(message: gpu ? "the Metal delegate can't run this model" : "TensorFlow Lite can't run this model")
        }
        guard TfLiteInterpreterAllocateTensors(interpreter) == kTfLiteOk else {
            TfLiteInterpreterDelete(interpreter); free(delegate, gpu: gpu)
            throw AiError(message: "can't allocate the tensors")
        }
        return (delegate, interpreter)
    }

    deinit {
        TfLiteInterpreterDelete(interpreter)
        if let delegate { Self.free(delegate, gpu: gpu) }
        TfLiteInterpreterOptionsDelete(options)
        TfLiteModelDelete(model)
    }

    private static func free(_ d: UnsafeMutablePointer<TfLiteDelegate>, gpu: Bool) {
        if gpu { TFLGpuDelegateDelete(d) } else { TfLiteXNNPackDelegateDelete(d) }
    }

    func set(_ input: [UInt8]) throws {
        let t = TfLiteInterpreterGetInputTensor(interpreter, 0)
        guard TfLiteTensorByteSize(t) == input.count,
              input.withUnsafeBytes({ TfLiteTensorCopyFromBuffer(t, $0.baseAddress, input.count) }) == kTfLiteOk else {
            throw AiError(message: "input is \(input.count) bytes, the model wants \(TfLiteTensorByteSize(t))")
        }
    }

    func invoke() throws {
        guard TfLiteInterpreterInvoke(interpreter) == kTfLiteOk else { throw AiError(message: "inference failed") }
    }

    func outputs() throws -> [[UInt8]] {
        (0..<TfLiteInterpreterGetOutputTensorCount(interpreter)).map { k in
            let t = TfLiteInterpreterGetOutputTensor(interpreter, k)!
            var out = [UInt8](repeating: 0, count: TfLiteTensorByteSize(t))
            _ = out.withUnsafeMutableBytes { TfLiteTensorCopyToBuffer(t, $0.baseAddress, $0.count) }
            return out
        }
    }
}

/**
 * Core ML on the Neural Engine (and the CPU for what it can't run). The model takes TFLite's input values
 * dequantized, planar, as float16 and returns float16 values on TFLite's output grid — turned back into
 * TFLite's 8-bit tensors here (outside the timing).
 */
private final class CoreMLRunner: Runner {
    private struct Meta: Decodable {
        struct Output: Decodable { let shape: [Int]; let scale: Double; let zero: Int }
        let input_shape: [Int]
        let input_scale: Double
        let input_zero: Int
        let outputs: [Output]
    }

    private let model: MLModel
    private let meta: Meta
    private var input: MLFeatureProvider?
    private var last: MLFeatureProvider?

    init(_ test: AiTest) throws {
        guard #available(iOS 17.0, *) else { throw AiError(message: AiBench.npuProblem ?? "") }
        guard let url = Bundle.main.url(forResource: test.asset, withExtension: "mlmodelc") else {
            throw AiError(message: "\(test.asset).mlmodelc missing")
        }
        let config = MLModelConfiguration()
        config.computeUnits = .cpuAndNeuralEngine
        model = try MLModel(contentsOf: url, configuration: config)        // compiles for the Neural Engine
        guard let json = model.modelDescription.metadata[.creatorDefinedKey].flatMap({ ($0 as? [String: String])?["thermohammer"] }),
              let meta = try? JSONDecoder().decode(Meta.self, from: Data(json.utf8)) else {
            throw AiError(message: "\(test.asset): no quantization metadata")
        }
        self.meta = meta
    }

    func set(_ bytes: [UInt8]) throws {
        let s = meta.input_shape                        // NHWC
        let (h, w, c) = (s[1], s[2], s[3])
        let array = try MLMultiArray(shape: [1, c, h, w].map { NSNumber(value: $0) }, dataType: .float16)
        let scale = Float(meta.input_scale), zero = Float(meta.input_zero)
        array.withUnsafeMutableBufferPointer(ofType: Float16.self) { p, strides in
            for y in 0..<h {
                for x in 0..<w {
                    for k in 0..<c {
                        p[k * strides[1] + y * strides[2] + x * strides[3]] = Float16((Float(bytes[(y * w + x) * c + k]) - zero) * scale)
                    }
                }
            }
        }
        input = try MLDictionaryFeatureProvider(dictionary: ["x": MLFeatureValue(multiArray: array)])
    }

    func invoke() throws {
        guard let input else { throw AiError(message: "no input") }
        last = try model.prediction(from: input)
    }

    func outputs() throws -> [[UInt8]] {
        guard let last else { throw AiError(message: "no output") }
        return try meta.outputs.enumerated().map { k, o in
            guard let a = last.featureValue(for: "out\(k)")?.multiArrayValue else { throw AiError(message: "no out\(k)") }
            var out = [UInt8]()
            out.reserveCapacity(a.count)
            a.withUnsafeBufferPointer(ofType: Float16.self) { p in
                // in TFLite's (row-major) order — the Neural Engine may pad rows — and back onto the 8-bit grid
                forEachOffset(shape: a.shape.map(\.intValue), strides: a.strides.map(\.intValue)) { i in
                    let v = Double(p[i])
                    let q = o.scale > 0 ? (v / o.scale).rounded() + Double(o.zero) : v.rounded()
                    out.append(UInt8(max(0, min(255, q))))
                }
            }
            return out
        }
    }
}

/** Calls `body` with every element's offset, in row-major order of `shape`. */
private func forEachOffset(shape: [Int], strides: [Int], _ body: (Int) -> Void) {
    guard !shape.isEmpty, !shape.contains(0) else { return }
    let last = shape.count - 1
    var index = [Int](repeating: 0, count: shape.count)
    var base = 0
    while true {
        for j in 0..<shape[last] { body(base + j * strides[last]) }
        var d = last - 1
        while d >= 0 {
            index[d] += 1
            base += strides[d]
            if index[d] < shape[d] { break }
            base -= strides[d] * shape[d]
            index[d] = 0
            d -= 1
        }
        if d < 0 { return }
    }
}
