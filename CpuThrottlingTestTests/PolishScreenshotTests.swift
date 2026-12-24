import SwiftUI
import XCTest
@testable import CpuThrottlingTest

/**
 The polish round's redesigned screens (SPEC-redesign-polish.md): both compare screens, with real board runs where the
 board answers (read only) and made-up runs otherwise. With `TEST_RUNNER_SNAPSHOT_DIR=/some/dir xcodebuild test …` the
 images are written there; without network the board shots are skipped.
 */
@MainActor
final class PolishScreenshotTests: XCTestCase {

    private func snapshot<V: View>(_ view: V, _ name: String, size: CGSize = CGSize(width: 390, height: 844), wait: Double = 1.2) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = UIHostingController(rootView: view.preferredColorScheme(.light))
        window.isHidden = false
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(wait))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        let png = try XCTUnwrap(image.pngData())
        XCTAssertGreaterThan(png.count, 10_000, "\(name) rendered blank")
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], !dir.isEmpty {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
        }
    }

    /// Two iPhones from the benchmark board: iPhone 14 (2031) and iPhone 11 Pro Max (2039).
    func testBenchmarkCompareRenders() async throws {
        let board: [BenchmarkDto]
        let a: BenchmarkDetail?, b: BenchmarkDetail?
        do {
            board = try await BenchmarkUpload.fetchLeaderboard()
            a = try await BenchmarkUpload.fetchDetail(id: 2031)
            b = try await BenchmarkUpload.fetchDetail(id: 2039)
        } catch { throw XCTSkip("board unreachable: \(error.localizedDescription)") }
        guard let a, let b, let ea = board.first(where: { $0.id == 2031 }), let eb = board.first(where: { $0.id == 2039 }) else {
            throw XCTSkip("those runs are no longer on the board")
        }
        try snapshot(BenchmarkCompareOverlay(a: ea, rankA: 1, b: eb, rankB: 2, onClose: {}, preloaded: (a, b)),
                     "polish-compare-benchmark.png", size: CGSize(width: 390, height: 1500))
    }

    /// Two board stress runs of different lengths: iPhone 17 Pro Max 15 min (1042) and iPhone 15 Pro Max 5 min (1059).
    func testStressCompareRendersBoardRuns() async throws {
        let board: [HammerDto]
        let sa: [DeviceHammerStamp], sb: [DeviceHammerStamp]
        do {
            board = try await LeaderboardService.shared.fetchLeaderboard()
            sa = try await LeaderboardService.shared.fetchStamps(for: 1042)
            sb = try await LeaderboardService.shared.fetchStamps(for: 1059)
        } catch { throw XCTSkip("board unreachable: \(error.localizedDescription)") }
        guard let ea = board.first(where: { $0.id == 1042 }), let eb = board.first(where: { $0.id == 1059 }) else {
            throw XCTSkip("those runs are no longer on the board")
        }
        try snapshot(ComparisonView(preselectedRunA: ea.toPendingTestResult(stampsList: sa), preselectedRunB: eb.toPendingTestResult(stampsList: sb)),
                     "polish-compare-stress.png", size: CGSize(width: 390, height: 1250), wait: 5)
    }

    /// The same model on both sides: "This run keeps …, that run keeps …"; 5 and 15 minutes, each drawn to its own end.
    func testStressCompareSameModel() throws {
        func run(minutes: Int, slowFrom: Int, floor: Double, kept: Double) -> PendingTestResult {
            let n = minutes * 60
            let stamps = (0..<n).map { s -> DeviceHammerStamp in
                let pct = s < slowFrom ? 100 - Double(s % 7) * 0.4 : max(floor, 100 - Double(s - slowFrom) * 0.12) + Double(s % 5) * 0.6
                return DeviceHammerStamp(elapsedMs: s * 1000, score: Int(pct * 400), thermalState: s < n / 3 ? 0 : s < 2 * n / 3 ? 1 : 2)
            }
            return PendingTestResult(id: UUID(), timestamp: 0, durationSeconds: n, testDurationType: minutes == 5 ? 0 : 1,
                                     testThreadingType: 1, minStability: floor, finalStability: kept, worstThermalState: 2, stamps: stamps,
                                     deviceModel: "iPhone 17 Pro", deviceManufacturer: "Apple", osVersion: "26.4", sessionId: 0,
                                     encryptionKey: "")
        }
        try snapshot(ComparisonView(preselectedRunA: run(minutes: 5, slowFrom: 130, floor: 78, kept: 88.2),
                                    preselectedRunB: run(minutes: 15, slowFrom: 200, floor: 64, kept: 71.6)),
                     "polish-compare-stress-same-model.png", size: CGSize(width: 390, height: 1250), wait: 2)
    }
}
