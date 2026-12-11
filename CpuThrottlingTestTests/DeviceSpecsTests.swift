import CryptoKit
import SwiftUI
import XCTest
@testable import CpuThrottlingTest

/**
 Device specs: cores and RAM as the app reads them, kept with a saved result, sent next to (never inside) the signed text,
 and shown in plain words. The reading's pure parts (RAM as sold, the core layout) are tested with the numbers an iPhone, an
 iPad and a Mac are expected to report: the iPhone and iPad ones are approximate and were NOT read off real devices.
 */
final class DeviceSpecsTests: XCTestCase {

    private let mac = DeviceSpecs(cpuCores: 10, cpuThreads: 10, cpuLayout: "4+6", ramGb: 16)

    private func gib(_ n: Double) -> UInt64 { UInt64(n * 1_073_741_824) }

    // MARK: RAM as sold

    /// A Mac reports its memory whole: 16 GB is 17,179,869,184 bytes, which the old `bytes / 1e9` rounded to 17.
    func testAMacReportsItsMemoryWholeAndSnapsToTheSizeItWasSoldWith() {
        XCTAssertEqual(DeviceSpecs.soldRamGb(bytes: 17_179_869_184), 16)
        for size in [8, 16, 18, 24, 32, 36, 48, 64, 96, 128, 192, 256, 384, 512] {
            XCTAssertEqual(DeviceSpecs.soldRamGb(bytes: gib(Double(size))), size, "\(size) GB Mac")
        }
    }

    /// An iPhone or iPad reports less than it is sold with. These numbers are the rough ones the brief gave, not read
    /// off devices: a 20 % shortfall below each size is what the function allows.
    func testAnIphoneOrIpadReportsLessAndStillSnapsToTheSizeItWasSoldWith() {
        XCTAssertEqual(DeviceSpecs.soldRamGb(bytes: 1_900_000_000), 2)
        XCTAssertEqual(DeviceSpecs.soldRamGb(bytes: 2_900_000_000), 3)
        XCTAssertEqual(DeviceSpecs.soldRamGb(bytes: 3_800_000_000), 4)
        XCTAssertEqual(DeviceSpecs.soldRamGb(bytes: 5_700_000_000), 6)
        XCTAssertEqual(DeviceSpecs.soldRamGb(bytes: 7_500_000_000), 8)
        XCTAssertEqual(DeviceSpecs.soldRamGb(bytes: 11_200_000_000), 12)
        XCTAssertEqual(DeviceSpecs.soldRamGb(bytes: 16_000_000_000), 16)
        // the nominal sizes themselves
        XCTAssertEqual(DeviceSpecs.soldRamGb(bytes: gib(2)), 2)
        XCTAssertEqual(DeviceSpecs.soldRamGb(bytes: gib(12)), 12)
    }

    /// Between two sizes the answer is the one above, never a size below: 6.05 GiB is still a 6, 6.3 GiB is neither a 6 nor
    /// (past the shortfall) an 8.
    func testTheToleranceIsTwoPercentOverAndTwentyPercentUnder() {
        XCTAssertEqual(DeviceSpecs.soldRamGb(bytes: gib(6.1)), 6)          // 6 * 1.02 = 6.12
        XCTAssertNil(DeviceSpecs.soldRamGb(bytes: gib(6.2)))               // over the 6, under 8 * 0.8 = 6.4
        XCTAssertEqual(DeviceSpecs.soldRamGb(bytes: gib(6.45)), 8)
        XCTAssertEqual(DeviceSpecs.soldRamGb(bytes: gib(8.15)), 8)         // 8 * 1.02 = 8.16
        XCTAssertEqual(DeviceSpecs.soldRamGb(bytes: gib(12.9)), 16)        // 16 * 0.8 = 12.8
        XCTAssertNil(DeviceSpecs.soldRamGb(bytes: gib(12.5)))              // over the 12 by 4 %, under the 16's floor
    }

    /// Past 16 GB only Macs exist, and they report whole: a 20 GiB reading is no Mac's, so it is not guessed at.
    func testAboveSixteenGbOnlyAWholeReadingCounts() {
        XCTAssertNil(DeviceSpecs.soldRamGb(bytes: gib(20)))
        XCTAssertNil(DeviceSpecs.soldRamGb(bytes: gib(28)))
        XCTAssertEqual(DeviceSpecs.soldRamGb(bytes: gib(23)), 24)           // 24 * 0.95 = 22.8
        XCTAssertNil(DeviceSpecs.soldRamGb(bytes: gib(22)))
    }

    func testARamReadingOutOfRangeOrUnsureIsNil() {
        XCTAssertNil(DeviceSpecs.soldRamGb(bytes: 0))
        XCTAssertNil(DeviceSpecs.soldRamGb(bytes: 1))
        XCTAssertNil(DeviceSpecs.soldRamGb(bytes: 500_000_000))
        XCTAssertNil(DeviceSpecs.soldRamGb(bytes: 1_000_000_000))           // 0.93 GiB: no phone this app runs on
        XCTAssertNil(DeviceSpecs.soldRamGb(bytes: gib(600)))
        XCTAssertNil(DeviceSpecs.soldRamGb(bytes: UInt64.max))
    }

    // MARK: the core layout

    func testTheLayoutIsFastestFirstAndAddsUpToTheCores() {
        XCTAssertEqual(DeviceSpecs.layout(coreCounts: [4, 6], cores: 10), "4+6")     // this Mac's levels: Super 4, Efficiency 6
        XCTAssertEqual(DeviceSpecs.layout(coreCounts: [2, 4], cores: 6), "2+4")      // an iPhone
        XCTAssertEqual(DeviceSpecs.layout(coreCounts: [6, 12], cores: 18), "6+12")   // two fast kinds
        XCTAssertEqual(DeviceSpecs.layout(coreCounts: [1, 3, 4], cores: 8), "1+3+4")
        XCTAssertEqual(DeviceSpecs.layout(coreCounts: [2], cores: 2), "2")           // one kind
    }

    func testALayoutThatDoesNotAddUpOrFitIsNil() {
        XCTAssertNil(DeviceSpecs.layout(coreCounts: [4, 6], cores: 8))               // the server would drop it
        XCTAssertNil(DeviceSpecs.layout(coreCounts: [4, 6], cores: nil))             // nothing to check it against
        XCTAssertNil(DeviceSpecs.layout(coreCounts: nil, cores: 10))
        XCTAssertNil(DeviceSpecs.layout(coreCounts: [], cores: 0))
        XCTAssertNil(DeviceSpecs.layout(coreCounts: [-4, 14], cores: 10))
        XCTAssertNil(DeviceSpecs.layout(coreCounts: [1, 1, 1, 1, 1], cores: 5))      // at most four kinds
        XCTAssertEqual(DeviceSpecs.layout(coreCounts: [0, 8], cores: 8), "8")        // an empty level is no kind
    }

    // MARK: putting a reading together

    func testAReadingKeepsWhatCanBeRealAndDropsTheRest() {
        XCTAssertEqual(DeviceSpecs.make(physicalCores: 10, logicalCores: 10, coreCounts: [4, 6], memoryBytes: 17_179_869_184), mac)
        let phone = DeviceSpecs.make(physicalCores: 6, logicalCores: 6, coreCounts: [2, 4], memoryBytes: 7_500_000_000)
        XCTAssertEqual(phone, DeviceSpecs(cpuCores: 6, cpuThreads: 6, cpuLayout: "2+4", ramGb: 8))
        // fewer threads than cores is no reading; a layout that does not add up is not sent; an unsure RAM neither
        let odd = DeviceSpecs.make(physicalCores: 10, logicalCores: 8, coreCounts: [4, 4], memoryBytes: gib(6.2))!
        XCTAssertEqual(odd, DeviceSpecs(cpuCores: 10, cpuThreads: nil, cpuLayout: nil, ramGb: nil))
        XCTAssertNil(DeviceSpecs.make(physicalCores: 0, logicalCores: 5000, coreCounts: nil, memoryBytes: 0))
        XCTAssertNil(DeviceSpecs.make(physicalCores: nil, logicalCores: nil, coreCounts: nil, memoryBytes: nil))
    }

    /// Whatever device runs the tests (a simulator takes its Mac's numbers): the reading is there and consistent.
    func testThisDevicesReadingIsPlausible() throws {
        let s = try XCTUnwrap(DeviceSpecs.current)
        let cores = try XCTUnwrap(s.cpuCores)
        XCTAssertTrue((1...512).contains(cores))
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(s.cpuThreads), cores)
        if let layout = s.cpuLayout { XCTAssertEqual(layout.split(separator: "+").compactMap { Int($0) }.reduce(0, +), cores) }
        XCTAssertTrue(DeviceSpecs.soldRamSizes.contains(try XCTUnwrap(s.ramGb)))
        XCTAssertEqual(DeviceSpecs.current, DeviceSpecs.current)             // read once, kept
    }

    // MARK: in words

    /// DeviceSpecs.Rows() on the server: the same words, so a run reads the same here and on its page.
    func testTheRowsReadAsTheServerWordsThem() {
        let rows = mac.rows
        XCTAssertEqual(rows.map(\.label), ["Cores", "RAM"])
        XCTAssertEqual(rows.map(\.value), ["10 cores (4 + 6)", "16 GB"])
        XCTAssertEqual(rows.map(\.number), [10, 16])
        XCTAssertEqual(rows.map(\.better), [nil, nil])
        XCTAssertEqual(DeviceSpecs(cpuCores: 6, cpuThreads: 6, cpuLayout: "6", ramGb: 8).rows.map(\.value), ["6 cores", "8 GB"])
        XCTAssertEqual(DeviceSpecs(cpuCores: 1, cpuThreads: 1).rows.map(\.value), ["1 core"])
        XCTAssertEqual(DeviceSpecs(ramGb: 12).rows.map(\.value), ["12 GB"])               // RAM alone when that is all there is
        XCTAssertEqual(DeviceSpecs(cpuThreads: 8).rows.first?.number, 8)
        XCTAssertTrue(DeviceSpecs().rows.isEmpty)
    }

    // MARK: kept with the saved result

    func testABenchmarkRecordKeepsTheSpecsItRanOn() throws {
        var r = BenchmarkRecord(BenchmarkResult())
        XCTAssertEqual(r.specs, DeviceSpecs.current)
        r.specs = mac
        let again = try JSONDecoder().decode(BenchmarkRecord.self, from: JSONEncoder().encode(r))
        XCTAssertEqual(again.specs, mac)
    }

    /// History saved before the specs existed has no `specs` key: it loads, with none.
    func testARecordSavedWithoutSpecsStillLoads() throws {
        var r = BenchmarkRecord(BenchmarkResult())
        r.specs = mac
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(r)) as! [String: Any]
        XCTAssertNotNil(json["specs"])
        json.removeValue(forKey: "specs")
        let old = try JSONDecoder().decode(BenchmarkRecord.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(old.specs)
        XCTAssertEqual(old.id, r.id)
    }

    private func pending(specs: DeviceSpecs?) -> PendingTestResult {
        PendingTestResult(id: UUID(), timestamp: 1_765_000_000, durationSeconds: 300, testDurationType: 0, testThreadingType: 1,
                          minStability: 80, finalStability: 85, worstThermalState: 1, stamps: [DeviceHammerStamp(elapsedMs: 0, score: 100, thermalState: 0)],
                          deviceModel: "Mac (M5)", deviceManufacturer: "Apple", osVersion: "26.4", sessionId: 0, encryptionKey: "",
                          osBuild: "25E5", specs: specs)
    }

    func testAPendingResultKeepsItsSpecsAndAnOldOneStillLoads() throws {
        let p = pending(specs: mac)
        let again = try JSONDecoder().decode([PendingTestResult].self, from: JSONEncoder().encode([p]))
        XCTAssertEqual(again.first?.specs, mac)
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode([p])) as! [[String: Any]]
        json[0].removeValue(forKey: "specs")
        let old = try JSONDecoder().decode([PendingTestResult].self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(old.count, 1)
        XCTAssertNil(old[0].specs)
        XCTAssertEqual(old[0].osBuild, "25E5")
    }

    // MARK: sent, never signed

    private func jsonObject<T: Encodable>(_ v: T) throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(v)) as! [String: Any]
    }

    private func payload(specs: DeviceSpecs?) -> BenchmarkPayload {
        BenchmarkPayload(
            sessionId: 7, hash: "", benchmarkVersion: 5, deviceManufacturer: "Apple", deviceModel: "Mac (M5)",
            osVersion: "26.4", osBuild: "25E5", socModel: "Apple M5", gpuName: "Apple M5 GPU",
            test1Fps: 123.46, test1LowFps: 98.0, test2Fps: 29.99, test2LowFps: 24.5, test3Fps: 21.5, test3LowFps: 17.25, rayTracing: true,
            webLayout: 180.0, webCanvas: 1400.5, webCss: 700.0, webSvg: 900.0, webJs: 912.34,
            qrRate: 75.2, mlkitQrRate: nil, cpuMath: 61.5, cpuData: 40.25, cpuCrypto: 58.0, cpuMulti: 301.75,
            scrollSpeed: 9100.5, scrollDropped: 3.4, galleryJpeg: 61.2, galleryWebp: 38.75, galleryAvif: 0.0,
            photoEdit: 118.3, videoAvc: 241.5, videoHevc: 180.25, videoVp9: 0.0, videoAv1: 33.1,
            video8kHevc: 64.5, video8kAv1: 0.0, videoHardware: 19,
            exportAvc: 150.25, exportHevc: 140.0, exportAv1: 0.0, export8kHevc: 31.5,
            exportAvcPsnr: 39.87, exportHevcPsnr: 41.2, exportAv1Psnr: 0.0, export8kHevcPsnr: 40.05, exportHardware: 11,
            aiClassifyCpu: 301.5, aiClassifyGpu: 640.25, aiClassifyNpu: 4100.0, aiDetectCpu: 0, aiDetectGpu: 0, aiDetectNpu: 0,
            aiSegmentCpu: 0, aiSegmentGpu: 0, aiSegmentNpu: 0, aiUpscaleCpu: 0, aiUpscaleGpu: 0, aiUpscaleNpu: 0,
            aiDepthCpu: 0, aiDepthGpu: 0, aiDepthNpu: 0, aiSoundCpu: 0, aiSoundGpu: 0, aiSoundNpu: 0, aiNpuRuntime: nil,
            memRead: 52.31, memWrite: 41.0, memCopy: 26.5, memLatency: 142.75, storageSeqRead: 3120.4,
            storageSeqWrite: 2050.0, storageRandomRead: 61234.5, storageRandomWrite: 48000.0, storageDirect: true,
            dbInsert: 812.25, dbUpdate: 790.0, dbQuery: 5120.5,
            validityFlags: 0, appVersion: "2.3.3", specs: specs)
    }

    func testTheBenchmarkJsonCarriesTheSpecsWhenKnownAndNothingWhenNot() throws {
        let with = try jsonObject(payload(specs: mac))
        let specs = try XCTUnwrap(with["specs"] as? [String: Any])
        XCTAssertEqual(specs["cpuCores"] as? Int, 10)
        XCTAssertEqual(specs["cpuThreads"] as? Int, 10)
        XCTAssertEqual(specs["cpuLayout"] as? String, "4+6")
        XCTAssertEqual(specs["ramGb"] as? Int, 16)
        // Apple gives an app no clock and no memory speed, type or module count: they are never in the JSON
        XCTAssertEqual(Set(specs.keys), ["cpuCores", "cpuThreads", "cpuLayout", "ramGb"])
        // a field the OS would not give is left out, not sent as null
        let partial = try jsonObject(payload(specs: DeviceSpecs(cpuCores: 6, ramGb: 8)))["specs"] as? [String: Any]
        XCTAssertEqual(Set(try XCTUnwrap(partial).keys), ["cpuCores", "ramGb"])
        XCTAssertNil(try jsonObject(payload(specs: nil))["specs"])
    }

    func testTheStressJsonCarriesTheSpecsWhenKnownAndNothingWhenNot() throws {
        let with = try jsonObject(stressPayload(specs: mac))
        let specs = try XCTUnwrap(with["specs"] as? [String: Any])
        XCTAssertEqual(specs["cpuLayout"] as? String, "4+6")
        XCTAssertEqual(specs["ramGb"] as? Int, 16)
        XCTAssertEqual(Set(specs.keys), ["cpuCores", "cpuThreads", "cpuLayout", "ramGb"])
        XCTAssertNil(try jsonObject(stressPayload(specs: nil))["specs"])
    }

    private func stressPayload(specs: DeviceSpecs?) -> HammerPayload {
        HammerPayload(stamps: [DeviceHammerStamp(elapsedMs: 0, score: 100, thermalState: 0)], type: 0, testThreadingType: 1,
                      deviceManufacturer: "Apple", deviceModel: "Mac (M5)", os: 3, osVersion: "26.4", sessionId: 7, hash: "h1",
                      schemaVersion: 2, baselineScore: 1000, deliveredCapacity: 92.5, sustainedRatio: 0.9, throttleOnsetSec: 120,
                      confidence: 90, validityFlags: 0, socModel: "Apple M5", clusterTopology: "4xPERF|6xEFF", governor: nil,
                      hashV2: "h2", osBuild: "25E5", specs: specs)
    }

    /// The signed text and its HMAC are the same with and without specs, and nothing else in the JSON moves.
    func testAddingSpecsDoesNotChangeTheSignedBenchmarkHash() throws {
        let plain = payload(specs: nil), withSpecs = payload(specs: mac)
        XCTAssertEqual(withSpecs.canonical(), plain.canonical())
        let key = SymmetricKey(data: Data("session-key".utf8))
        func sign(_ p: BenchmarkPayload) -> Data { Data(HMAC<SHA256>.authenticationCode(for: Data(p.canonical().utf8), using: key)) }
        XCTAssertEqual(sign(withSpecs), sign(plain))
        var rest = try jsonObject(withSpecs)
        rest.removeValue(forKey: "specs")
        XCTAssertEqual(NSDictionary(dictionary: rest), NSDictionary(dictionary: try jsonObject(plain)))
    }

    /// The stress hashes are built from the stamps and the run's metadata, outside the payload: specs touch neither, and
    /// nothing else in the payload's JSON moves.
    func testAddingSpecsDoesNotChangeTheSignedStressHash() throws {
        let stamps = [DeviceHammerStamp(elapsedMs: 0, score: 100, thermalState: 0), DeviceHammerStamp(elapsedMs: 1000, score: 97, thermalState: 1)]
        let meta = "v2|0|1|Apple|Mac (M5)|26.4|1000|92.5000|0"
        let h1 = ThermoHasher.computeHash(encryptionKey: "k", stamps: stamps)
        let h2 = ThermoHasher.computeHashV2(encryptionKey: "k", metaCanonical: meta, stamps: stamps)
        XCTAssertEqual(ThermoHasher.computeHash(encryptionKey: "k", stamps: stamps), h1)
        XCTAssertEqual(ThermoHasher.computeHashV2(encryptionKey: "k", metaCanonical: meta, stamps: stamps), h2)
        var rest = try jsonObject(stressPayload(specs: mac))
        rest.removeValue(forKey: "specs")
        XCTAssertEqual(NSDictionary(dictionary: rest), NSDictionary(dictionary: try jsonObject(stressPayload(specs: nil))))
        XCTAssertEqual(rest["hash"] as? String, "h1")
        XCTAssertEqual(rest["hashV2"] as? String, "h2")
    }

    // MARK: on a run's page

    func testARunsPageShowsTheServersHardwareRowsAndNothingFromAnOlderServer() throws {
        let base = """
            "id": 2036, "createdAt": "2026-12-02T01:15:02.7791714Z", "deviceManufacturer": "Apple", "deviceModel": "Mac (M5)",
            "socModel": "Apple M5", "gpuName": "Apple M5 GPU", "os": 3, "osVersion": "26.4", "osBuild": null, "appVersion": "2.3.3", "totalScore": 32366,
            "sections": [{"key": "cpu", "title": "CPU", "score": 4702, "groups": []}]
            """
        let older = try JSONDecoder().decode(BenchmarkDetail.self, from: Data("{\(base)}".utf8))
        XCTAssertTrue(older.hardware.isEmpty)
        let newer = try JSONDecoder().decode(BenchmarkDetail.self, from: Data("""
            {\(base), "specs": {"cpuCores": 10, "ramGb": 16},
             "hardware": [{"label": "Cores", "value": "10 cores (4 + 6)", "number": 10, "better": null},
                          {"label": "Max clock", "value": "4.61 GHz", "number": 4.61, "better": "higher"},
                          {"label": "RAM", "value": "16 GB", "number": 16}]}
            """.utf8))
        XCTAssertEqual(newer.hardware.map(\.label), ["Cores", "Max clock", "RAM"])      // shown as the server gives them
        XCTAssertEqual(newer.hardware.first?.value, "10 cores (4 + 6)")
        // a hardware field the app can't read is never the reason a run can't be opened
        let odd = try JSONDecoder().decode(BenchmarkDetail.self, from: Data("{\(base), \"hardware\": \"x\"}".utf8))
        XCTAssertTrue(odd.hardware.isEmpty)
    }

    // MARK: looks

    /// The card as My phone and a run's page draw it; with `SNAPSHOT_DIR` set the image is written there, to look at.
    @MainActor
    func testTheHardwareCardRenders() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 200)
        let view = VStack(spacing: 16) { HardwareCard(rows: mac.rows); HardwareCard(rows: []) }
            .padding(16).background(Forge.bg).preferredColorScheme(.dark)
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        let png = try XCTUnwrap(image.pngData())
        XCTAssertGreaterThan(png.count, 2_000, "the card rendered blank")
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], !dir.isEmpty {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("device-specs-card.png"))
        }
    }
}
