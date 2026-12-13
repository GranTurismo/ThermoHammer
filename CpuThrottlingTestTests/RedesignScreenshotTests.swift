import SwiftUI
import XCTest
@testable import CpuThrottlingTest

/**
 The redesigned screens that a simulator can't reach without a finished run of their kind: the stress result and a
 below-typical benchmark result. Each renders in a window an iPhone 17e wide and tall enough for the whole scroll; with
 `TEST_RUNNER_SNAPSHOT_DIR=/some/dir xcodebuild test …` the images are written there, to look at.
 */
@MainActor
final class RedesignScreenshotTests: XCTestCase {

    private func snapshot<V: View>(_ view: V, _ name: String, size: CGSize = CGSize(width: 390, height: 844)) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = UIHostingController(rootView: view.preferredColorScheme(.dark))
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
}
